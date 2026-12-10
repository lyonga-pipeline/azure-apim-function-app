"""Intake opens a PR; reconciliation only seeds repositories from reviewed manifests."""

import argparse
import datetime as dt
import json
import os
from pathlib import Path
import sys
from urllib.request import Request, urlopen

from ado import Client
from registry_preflight import validate_registry_roots
from ownership import assert_new_resources
from app_infra import (
    PREFIX,
    enabled as application_enabled,
    profile as application_profile,
)
from vending import (
    ROOT,
    bootstrap_application,
    bootstrap_scope,
    build_all,
    digest,
    latest_approved,
    names,
    parse_json,
    read,
    render,
    require,
    validate,
)


def published_versions(config):
    source = config["blueprint_source"].split("/", 1)[1]
    url = f"https://app.terraform.io/api/registry/v1/modules/{source}/versions"
    with urlopen(
        Request(url, headers={"Authorization": "Bearer " + os.environ["TFE_TOKEN"]}),
        timeout=60,
    ) as response:
        data = json.load(response)
    return [
        version["version"]
        for module in data["modules"]
        for version in module["versions"]
    ]


def bundle_files(root, appcode):
    path = root / "bundles" / appcode
    result = {}
    for file in path.rglob("*"):
        require(not file.is_symlink(), "Symlinks are not allowed in generated bundles")
        if file.is_file():
            result[file.relative_to(path).as_posix()] = file.read_text()
    return result


def verify_bundle(root, request):
    manifest = read(root / "manifests" / f'{request["appcode"]}.json')
    require(
        manifest["request_sha256"] == digest(request),
        "Request changed after generation; regenerate through intake",
    )
    files = bundle_files(root, request["appcode"])
    require(
        manifest["files_sha256"] == digest(files),
        "Generated files differ from reviewed manifest",
    )
    return files, manifest


def repository_bundle(files, manifest, kind):
    require(kind in ("foundation", "application"), "Unknown repository seed kind")
    if kind == "application":
        require(
            "application_infrastructure" in manifest["names"],
            "Application repository was not approved",
        )
        selected = {
            path[len(PREFIX) :]: content
            for path, content in files.items()
            if path.startswith(PREFIX)
        }
        repository = manifest["names"]["application_infrastructure"]["repository"]
    else:
        selected = {
            path: content
            for path, content in files.items()
            if not path.startswith(PREFIX)
        }
        repository = manifest["names"]["repository"]
    require(bool(selected), "Approved repository seed cannot be empty")
    return selected, repository


def intake(root, config, inventory):
    require(
        os.environ.get("BUILD_REPOSITORY_PROVIDER") == "TfsGit",
        "Intake must run from the LZ team's Azure Repos checkout",
    )
    require(
        os.environ.get("BUILD_REPOSITORY_ID") == config["intake_repository_id"],
        "Intake is not running from the approved LZ repository",
    )
    request = parse_json(os.environ["REQUEST_JSON"])
    require(
        "release" not in request, "Release selection belongs to platform automation"
    )
    require(
        "release" not in request.get("application_infrastructure", {}),
        "Application pattern release selection belongs to platform automation",
    )
    validate(
        request,
        config,
        inventory,
        [read(p) for p in (root / "requests").glob("*.json")],
    )
    client = Client(config["ado_organization"], config["ado_project"])
    assert_new_resources(request, config, client)
    request["release"] = {
        "source": config["blueprint_source"],
        "version": latest_approved(config, published_versions(config)),
    }
    if application_enabled(request):
        approved = application_profile(request, config)
        selection = {
            **config,
            "blueprint_source": approved["source"],
            "approved_blueprint_versions": approved["approved_versions"],
        }
        request["application_infrastructure"]["release"] = {
            "source": approved["source"],
            "version": latest_approved(selection, published_versions(selection)),
        }
    # Freeze the creation date in generated content for stable tagging.
    config = {**config, "request_created_on": dt.date.today().isoformat()}
    files = render(request, config)
    validate_registry_roots(files)
    appcode = request["appcode"]
    manifest = {
        "bootstrap_state": bootstrap_scope(config),
        "request_sha256": digest(request),
        "files_sha256": digest(files),
        "names": names(request, config),
        "bootstrap": bootstrap_application(request, config),
    }
    changes = {
        f"requests/{appcode}.json": json.dumps(request, indent=2) + "\n",
        f"manifests/{appcode}.json": json.dumps(manifest, indent=2) + "\n",
    }
    changes.update(
        {f"bundles/{appcode}/{path}": content for path, content in files.items()}
    )
    relative = root.resolve().relative_to(
        Path(os.environ["BUILD_SOURCESDIRECTORY"]).resolve()
    )
    changes = {
        f"{relative.as_posix()}/{path}": content for path, content in changes.items()
    }
    pr = client.request_pr(os.environ["BUILD_REPOSITORY_ID"], appcode, changes)
    print(
        f'Created request PR {pr["pullRequestId"]}; no Azure or HCP resources deployed'
    )


def verify(root, config, inventory, check_published=None):
    scope = bootstrap_scope(config)
    requests = {path.stem for path in (root / "requests").glob("*.json")}
    manifests = {path.stem for path in (root / "manifests").glob("*.json")}
    bundles = {path.name for path in (root / "bundles").iterdir() if path.is_dir()}
    require(
        requests == manifests == bundles,
        "Requests, manifests and bundles must match exactly; orphaned or missing entries need review",
    )
    result = build_all(root, config, inventory)
    versions = (
        published_versions(config)
        if (
            check_published
            if check_published is not None
            else os.environ.get("VERIFY_PUBLISHED_RELEASE") == "true"
        )
        else None
    )
    for path in (root / "requests").glob("*.json"):
        request = read(path)
        files, manifest = verify_bundle(root, request)
        require(
            manifest.get("bootstrap_state") == scope,
            "Manifest belongs to another bootstrap state; do not copy existing requests or adopt their resources",
        )
        require(
            manifest["names"] == names(request, config),
            "Naming configuration changed; do not rename existing repos/workspaces",
        )
        require(
            manifest["bootstrap"] == result["applications"][request["appcode"]],
            "Bootstrap inputs changed; review a dedicated platform configuration migration",
        )
        for env in request["environments"]:
            values = json.loads(files[f"environments/{env}/terraform.tfvars.json"])
            expected_config = {
                **config,
                "request_created_on": values["workload_tags"]["created_on"],
            }
            require(
                {
                    key: value
                    for key, value in files.items()
                    if not key.endswith("/.terraform.lock.hcl")
                }
                == render(request, expected_config),
                "Bundle no longer matches the approved generator/platform contract; stop for explicit migration",
            )
        if versions is not None:
            require(
                request["release"]["version"] in versions,
                "Pinned blueprint release is not published",
            )
            if application_enabled(request):
                release = request["application_infrastructure"]["release"]
                require(
                    release["version"]
                    in published_versions(
                        {**config, "blueprint_source": release["source"]}
                    ),
                    "Pinned 2.0 app pattern release is not published",
                )
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("command", choices=("intake", "verify", "seed"))
    parser.add_argument("--root", type=Path, default=ROOT)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    config = read(args.root / "config/platform.json")
    inventory = read(args.root / "config/ipam.json")
    if args.command == "intake":
        intake(args.root, config, inventory)
        return
    result = verify(args.root, config, inventory)
    if args.command == "seed":
        require(
            os.environ.get("TFC_WORKSPACE_NAME") == config["bootstrap_workspace"]
            and os.environ.get("TFC_WORKSPACE_SLUG")
            == f'{config["hcp_organization"]}/{config["bootstrap_workspace"]}'
            and os.environ.get("TFC_RUN_ID", "").startswith("run-"),
            "Seeding runs only inside the dedicated self-service HCP bootstrap workspace",
        )
        require(
            os.environ.get("TFC_CONFIGURATION_VERSION_GIT_BRANCH") == "main",
            "Seeding requires the bootstrap workspace's protected main VCS configuration",
        )
        appcode = os.environ["SPOKE_APP_CODE"]
        require(appcode in result["applications"], "Unknown approved application")
        request = read(args.root / "requests" / f"{appcode}.json")
        require(
            digest(request) == os.environ["SPOKE_REQUEST_SHA256"],
            "Terraform request digest differs from reviewed request",
        )
        files, manifest = verify_bundle(args.root, request)
        kind = os.environ.get("SPOKE_REPOSITORY_KIND", "foundation")
        files, repository_name = repository_bundle(files, manifest, kind)
        marker = {
            "appcode": appcode,
            "request_sha256": digest(request),
            "initial_files_sha256": digest(files),
            "bootstrap_state": bootstrap_scope(config),
        }
        if kind == "application":
            marker["repository_kind"] = kind
        client = Client(config["ado_organization"], config["ado_project"])
        repo = client.seed_existing(
            os.environ["SPOKE_REPOSITORY_ID"],
            repository_name,
            files,
            marker,
            config["ado_project_id"],
        )
        print(
            f'Confirmed Terraform-owned repository {repo["name"]}; initial content only'
        )
    if args.output:
        args.output.write_text(json.dumps(result, indent=2) + "\n")
    print("Request validation complete")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, KeyError, TypeError, RuntimeError) as exc:
        sys.exit(str(exc))
