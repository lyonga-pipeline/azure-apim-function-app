"""Test only this package in a temporary copy; never reads another checkout or state."""

import argparse
import copy
import datetime as dt
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from test_vending import ROOT, fixture
from test_app_infra import app_fixture
from vending import bootstrap_application, bootstrap_scope, digest, names, render


MOCKS = """
mock_provider "azuredevops" {}
mock_provider "null" {}
mock_provider "tfe" {
  mock_data "tfe_oauth_client" { defaults = { oauth_token_id = "ot-test" } }
}
"""


def run_case(name, source, variables, assertions=(), expected=()):
    body = [f'run "{name}" {{', "  command = plan"]
    if source:
        body.append(f'  module {{ source = "{source}" }}')
    body.append("  variables {")
    body.extend(f"    {key} = {json.dumps(value)}" for key, value in variables.items())
    body.append("  }")
    for condition in assertions:
        body.append(
            "  assert {\n    condition = "
            + condition
            + '\n    error_message = "Self-service isolation contract failed."\n  }'
        )
    if expected:
        body.append("  expect_failures = [" + ", ".join(expected) + "]")
    return "\n".join(body + ["}"]) + "\n"


def write_json(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2) + "\n")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--plugin-dir", type=Path)
    parser.add_argument("--with-application", action="store_true")
    parser.add_argument("--all-selected", action="store_true")
    args = parser.parse_args()
    if args.all_selected and not args.with_application:
        parser.error("--all-selected requires --with-application")
    with tempfile.TemporaryDirectory(prefix="spoke-self-contained-") as folder:
        package = Path(folder) / "spoke-vending"
        excluded = [
            ".git",
            ".terraform",
            "__pycache__",
            "*.tfstate*",
            "*.tfplan",
            "platform.json",
            "ipam.json",
            "requests",
            "manifests",
            "bundles",
        ]
        if args.plugin_dir:
            excluded.append(".terraform.lock.hcl")
        shutil.copytree(ROOT, package, ignore=shutil.ignore_patterns(*excluded))
        # Tests use only local state; the real cloud binding remains unchanged in Git.
        (package / "bootstrap/backend.tf").unlink()
        request, config, inventory = (
            app_fixture(
                ("dev", "test", "uat", "prod") if args.all_selected else ("dev",)
            )
            if args.with_application
            else fixture()
        )
        inventory["observed_at"] = dt.datetime.now(dt.timezone.utc).isoformat()
        files = render(request, config)
        write_json(package / "config/platform.json", config)
        write_json(package / "config/ipam.json", inventory)
        write_json(package / "requests/demoapp.json", request)
        manifest = {
            "bootstrap_state": bootstrap_scope(config),
            "request_sha256": digest(request),
            "files_sha256": digest(files),
            "names": names(request, config),
            "bootstrap": bootstrap_application(request, config),
        }
        write_json(package / "manifests/demoapp.json", manifest)
        for path, content in files.items():
            target = package / "bundles/demoapp" / path
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text(content)
        root = package / "bootstrap"
        tests = root / "tests"
        tests.mkdir(exist_ok=True)
        root_tests = MOCKS + run_case(
            "new_resources_only",
            None,
            {"pat_token": "mock-only"},
            [
                "length(module.repos) == 1 && length(module.projects) == 1 && length(module.workspaces) == 1",
                "length(module.application_repos) == "
                + str(int(args.with_application))
                + " && length(module.application_workspaces) == "
                + str(int(args.with_application)),
                'local.bootstrap_workspace == "compeer-spoke-self-service-bootstrap"',
                'length(output.vended_foundations["compeer-demoapp-foundation"].workspaces) == 4',
                'length(output.vended_foundations["compeer-demoapp-foundation"].workspaces.prod.oidc_subjects) == '
                + str(2 if args.all_selected else 0),
                'output.vended_foundations["compeer-demoapp-foundation"].workspaces.dev.oidc_subjects.apply == "organization:Compeer-Financial-Services:project:compeer-demoapp-foundation:workspace:demoapp-dev-spoke-infrastructure:run_phase:apply"',
            ],
        )
        if args.with_application:
            root_tests += """
override_resource {
  target = module.projects["compeer-demoapp-foundation"].tfe_project.project
  override_during = plan
  values = { id = "prj-shared-fixture" }
}
"""
            root_tests += run_case(
                "application_shares_project_not_repo_credentials_or_state",
                None,
                {"pat_token": "mock-only"},
                [
                    'local.application_workspaces["demoapp"].project_id == "prj-shared-fixture" && local.workspaces["demoapp"].project_id == "prj-shared-fixture"',
                    'length(output.vended_application_infrastructure["compeer-demoapp-foundation"].workspaces) == 4',
                    'output.vended_application_infrastructure["compeer-demoapp-foundation"].workspaces.dev.name == "demoapp-dev-app-infrastructure"',
                    'length(output.vended_application_infrastructure["compeer-demoapp-foundation"].workspaces.prod.oidc_subjects) == '
                    + str(2 if args.all_selected else 0),
                    'local.application_projects["compeer-demoapp-foundation"].reviewed_seed.repository_kind == "application"',
                    'local.application_workspaces["demoapp"].environment_settings.dev.plan_client_id != local.workspaces["demoapp"].environment_settings.dev.plan_client_id',
                ],
            )
        root_tests += run_case(
            "reject_provider_organization_mismatch",
            None,
            {"pat_token": "mock-only", "organization_name": "other-org"},
            expected=["terraform_data.ownership_guard"],
        )
        root_tests += run_case(
            "reject_provider_ado_mismatch",
            None,
            {
                "pat_token": "mock-only",
                "azuredevops_org_service_url": "https://dev.azure.com/other-org",
            },
            expected=["terraform_data.ownership_guard"],
        )
        (tests / "root.tftest.hcl").write_text(root_tests)
        project = manifest["bootstrap"]
        workspace = project["workspaces"]["demoapp"]
        workspace = {**workspace, "appcode": "demoapp", "project_id": "prj-test"}
        repo_variables = {
            "project_id": config["ado_project_id"],
            "project_name": config["ado_project"],
            "repo_name": project["repository_name"],
            "azuredevops_org_service_url": "https://dev.azure.com/Compeer-financial-cloud",
            "vending_root": str(package),
            "pat_token": "mock-only",
            "reviewed_seed": project["reviewed_seed"],
        }
        module_tests = MOCKS + run_case(
            "local_repo_and_mandatory_policies",
            "./modules/repo",
            repo_variables,
            [
                'azuredevops_git_repository.repository.default_branch == "refs/heads/main"',
                "null_resource.seed_reviewed_bundle.triggers.request_sha256 == "
                + json.dumps(digest(request)),
                "length(azuredevops_branch_policy_auto_reviewers.spoke) == 2",
                "azuredevops_branch_policy_min_reviewers.spoke[0].settings[0].reviewer_count == 2",
                'azuredevops_branch_policy_status_check.spoke["dev"].settings[0].applicability == "default" && azuredevops_branch_policy_status_check.spoke["dev"].settings[0].invalidate_on_update',
            ],
        )
        bad_repo = copy.deepcopy(repo_variables)
        bad_repo["reviewed_seed"]["reviewer_group_ids"] = [
            config["required_reviewer_group_ids"][0]
        ]
        module_tests += run_case(
            "reject_incomplete_reviewer_groups",
            "./modules/repo",
            bad_repo,
            expected=["var.reviewed_seed"],
        )
        module_tests += run_case(
            "local_project_without_project_credentials",
            "./modules/projects",
            {
                "organization_name": config["hcp_organization"],
                "project_name": "compeer-demoapp-foundation",
                "project_config": project,
                "platform_team_id": "team-fixture",
            },
            [
                'tfe_project.project.name == "compeer-demoapp-foundation"',
                'tfe_team_project_access.platform.workspace_access[0].runs == "apply"',
            ],
        )
        workspace_vars = {
            "organization_name": config["hcp_organization"],
            "repo_identifier": "org/project/_git/repo",
            "workspace": workspace,
        }
        module_tests += run_case(
            "four_isolated_local_workspaces",
            "./modules/workspaces",
            workspace_vars,
            [
                'toset(keys(tfe_workspace.workspace)) == toset(["dev", "test", "uat", "prod"])',
                'tfe_workspace.workspace["dev"].working_directory == "environments/dev" && tfe_workspace.workspace["dev"].vcs_repo[0].branch == "main"',
                (
                    'length(tfe_workspace.workspace["prod"].vcs_repo) == 1 && tfe_workspace_settings.settings["prod"].execution_mode == "agent"'
                    if args.all_selected
                    else 'length(tfe_workspace.workspace["prod"].vcs_repo) == 0 && tfe_workspace_settings.settings["prod"].execution_mode == "remote" && var.workspace.environment_settings.prod.agent_pool_id == null'
                ),
                "length(tfe_variable.federated_credentials) == "
                + str(3 * len(request["environments"])),
                "alltrue([for settings in tfe_workspace_settings.settings : !settings.auto_apply && !settings.global_remote_state && !settings.project_remote_state])",
            ],
        )
        bad_workspace = copy.deepcopy(workspace_vars)
        bad_workspace["workspace"]["environment_settings"]["prod"]["selected"] = False
        bad_workspace["workspace"]["environment_settings"]["prod"][
            "apply_client_id"
        ] = "must-not-exist"
        module_tests += run_case(
            "reject_reserved_environment_credentials",
            "./modules/workspaces",
            bad_workspace,
            expected=["var.workspace"],
        )
        if args.with_application:
            app_workspace = manifest["bootstrap"]["application_infrastructure"][
                "workspaces"
            ]["demoapp"]
            app_workspace = {
                **app_workspace,
                "appcode": "demoapp",
                "project_id": "prj-shared-fixture",
            }
            module_tests += run_case(
                "application_team_has_only_selected_workspace_access",
                "./modules/workspaces",
                {**workspace_vars, "workspace": app_workspace},
                [
                    "length(tfe_team_access.application) == "
                    + str(len(request["environments"]))
                    + ' && tfe_team_access.application["dev"].team_id == "team-app-dev"',
                    'tfe_team_access.application["dev"].permissions[0].state_versions == "read-outputs" && !tfe_team_access.application["dev"].permissions[0].policy_overrides',
                    "length(tfe_workspace.workspace) == 4 && length(tfe_variable.federated_credentials) == "
                    + str(3 * len(request["environments"])),
                    (
                        'length(tfe_workspace.workspace["prod"].vcs_repo) == 1 && var.workspace.environment_settings.prod.team_id == "team-app-prod"'
                        if args.all_selected
                        else 'length(tfe_workspace.workspace["prod"].vcs_repo) == 0 && var.workspace.environment_settings.prod.team_id == null'
                    ),
                ],
            )
        (tests / "modules.tftest.hcl").write_text(module_tests)
        environment = {
            key: value
            for key, value in os.environ.items()
            if not key.startswith(("ARM_", "TFC_", "TF_TOKEN_", "SYSTEM_"))
            and key not in ("TFE_TOKEN", "HCP_DIRECTORY_TOKEN", "AZURE_DEVOPS_EXT_PAT")
        }
        environment["PYTHONDONTWRITEBYTECODE"] = "1"
        init = ["terraform", "init", "-backend=false", "-input=false", "-no-color"]
        if args.plugin_dir:
            environment["TF_CLI_CONFIG_FILE"] = "/dev/null"
            environment.pop("TF_PLUGIN_CACHE_DIR", None)
            init.append(f"-plugin-dir={args.plugin_dir.resolve()}")
        for command in (
            ["terraform", "fmt", "-recursive"],
            init,
            ["terraform", "validate", "-no-color"],
            ["terraform", "test", "-no-color"],
        ):
            subprocess.run(command, cwd=root, env=environment, check=True)
        # No API calls or provisioners: all resource providers above are mocked.
        mutations = {
            "tampered bundle": lambda: (
                package / "bundles/demoapp/environments/dev/main.tf"
            ).write_text("# unreviewed"),
            "foreign state manifest": lambda: write_json(
                package / "manifests/demoapp.json",
                {
                    **manifest,
                    "bootstrap_state": {
                        "organization": config["hcp_organization"],
                        "workspace": "other-team-bootstrap",
                    },
                },
            ),
            "wrong bootstrap configuration": lambda: write_json(
                package / "config/platform.json",
                {**config, "bootstrap_workspace": "compeer-terraform-repo-workspace"},
            ),
        }
        if args.with_application:

            def shared_identity():
                from app_infra import credentials

                changed = copy.deepcopy(config)
                credentials(request, changed, "dev")["plan_client_id"] = changed[
                    "environments"
                ]["dev"]["subscriptions"][
                    request["environments"]["dev"]["subscription_id"]
                ][
                    "plan_client_id"
                ]
                write_json(package / "config/platform.json", changed)

            mutations["tampered application bundle"] = lambda: (
                package
                / "bundles/demoapp/application-infrastructure/environments/dev/main.tf.json"
            ).write_text("{}")
            mutations["shared application identity"] = shared_identity
        for label, mutate in mutations.items():
            write_json(package / "config/platform.json", config)
            write_json(package / "manifests/demoapp.json", manifest)
            for path, content in files.items():
                (package / "bundles/demoapp" / path).write_text(content)
            mutate()
            rejected = subprocess.run(
                ["terraform", "test", "-no-color", "-filter=tests/root.tftest.hcl"],
                cwd=root,
                env=environment,
                capture_output=True,
                text=True,
            )
            if (
                rejected.returncode == 0
                or "failed plan-time validation"
                not in rejected.stdout + rejected.stderr
            ):
                raise RuntimeError(f"{label} was not rejected before apply")
        write_json(package / "config/platform.json", config)
        for name in ("requests", "manifests", "bundles"):
            shutil.rmtree(package / name)
            (package / name).mkdir()
        (tests / "root.tftest.hcl").write_text(
            MOCKS
            + run_case(
                "empty_new_state_has_no_app_resources",
                None,
                {"pat_token": "mock-only"},
                [
                    "length(module.repos) == 0 && length(module.projects) == 0 && length(module.workspaces) == 0 && length(module.application_repos) == 0 && length(module.application_workspaces) == 0"
                ],
            )
        )
        subprocess.run(
            ["terraform", "test", "-no-color", "-filter=tests/root.tftest.hcl"],
            cwd=root,
            env=environment,
            check=True,
        )
        print(
            f"{11 if args.with_application else 9} plan-only checks and {len(mutations)} real plan-time rejection checks passed; no live resources or state access."
        )


if __name__ == "__main__":
    main()
