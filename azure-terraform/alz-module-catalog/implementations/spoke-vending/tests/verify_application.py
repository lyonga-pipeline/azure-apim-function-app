"""Validate all 2.0 consumer interfaces and guarded plans in temporary copies only."""

import json
import os
from pathlib import Path
import subprocess
import tempfile

from test_app_infra import app_fixture
from test_vending import ROOT
from app_infra import PATTERNS, PREFIX
from vending import names, render
from verify_bootstrap import run_case, write_json

NATIVE = ROOT.parents[1] / "module-composition-2.0/patterns"
MOCKS = 'mock_provider "azurerm" {}\nmock_provider "azapi" {}\n'


def run(root, *arguments):
    environment = {
        key: value
        for key, value in os.environ.items()
        if not key.startswith(("ARM_", "TFC_", "TF_TOKEN_", "SYSTEM_"))
        and key not in ("TFE_TOKEN", "HCP_DIRECTORY_TOKEN", "AZURE_DEVOPS_EXT_PAT")
    }
    result = subprocess.run(
        ["terraform", *arguments, "-no-color"],
        cwd=root,
        env=environment,
        capture_output=True,
        text=True,
    )
    if result.returncode:
        raise RuntimeError(str(root) + "\n" + result.stdout + result.stderr)
    return result.stdout


def main():
    validations = 0
    with tempfile.TemporaryDirectory(prefix="compeer-app-roots-") as folder:
        cases = [(pattern, "base") for pattern in PATTERNS]
        cases.append(("resource-services", "application-insights-v1"))
        cases.append(("resource-services", "resiliency-v1"))
        for pattern, revision in cases:
            environments = (
                ("dev", "test", "uat", "prod")
                if pattern == "resource-services"
                else ("dev",)
            )
            request, config, _ = app_fixture(environments, pattern=pattern)
            if revision != "base":
                config["application_infrastructure"]["patterns"][pattern][
                    "contract_revisions"
                ] = {"2.0.0": revision}
                for env in environments:
                    request["application_infrastructure"]["environments"][env][
                        "inputs"
                    ]["monitoring"]["application_insights"] = {
                        "enabled": True,
                        "private_link_ready": True,
                        "entra_instrumentation_ready": True,
                        "telemetry_identity_keys": ["application"],
                    }
                    if revision == "resiliency-v1":
                        subscription = request["environments"][env]["subscription_id"]
                        request["application_infrastructure"]["environments"][env][
                            "inputs"
                        ]["storage_accounts"] = {
                            "data": {
                                "mode": "create",
                                "name": f"example{env}pitr",
                                "blob_point_in_time_restore_days": 7,
                                "private_endpoints": {
                                    "blob": {
                                        "name": "data-blob-pe",
                                        "subnet_id": f"/subscriptions/{subscription}/resourceGroups/demo-{env}/providers/Microsoft.Network/virtualNetworks/spoke/subnets/endpoints",
                                        "private_dns_zone_id": f"/subscriptions/{subscription}/resourceGroups/management/providers/Microsoft.Network/privateDnsZones/privatelink.blob.core.windows.net",
                                    }
                                },
                            }
                        }
            if pattern != "resource-services":
                request["application_infrastructure"]["environments"]["dev"][
                    "inputs"
                ] = {}
            files = render(request, config)
            for env in environments:
                root = Path(folder).resolve() / revision / pattern / env
                prefix = PREFIX + f"environments/{env}/"
                for path, content in files.items():
                    if not path.startswith(prefix) or path.endswith("backend.tf.json"):
                        continue
                    target = root / path[len(prefix) :]
                    target.parent.mkdir(parents=True, exist_ok=True)
                    target.write_text(content)
                # Deployment pins stay untouched; only these test copies use native modules.
                main_file = root / "main.tf.json"
                module = json.loads(main_file.read_text())
                module["module"]["application"]["source"] = os.path.relpath(
                    NATIVE / pattern, root
                )
                del module["module"]["application"]["version"]
                write_json(main_file, module)
                run(root, "init", "-backend=false", "-input=false")
                run(root, "validate")
                validations += 1
                if pattern != "resource-services":
                    continue
                subscription = request["environments"][env]["subscription_id"]
                foundation = {
                    "workspace": names(request, config)["workspaces"][env],
                    "contract_version": "0.1.0",
                    "resource_group_id": f"/subscriptions/{subscription}/resourceGroups/demo-{env}",
                    "evidence_reference": "fixture-approved-pilot",
                }
                auth = {
                    "default": {
                        "client_id_file_path": "mock-client-file",
                        "oidc_token_file_path": "mock",
                    },
                    "aliases": {},
                }
                ready = {
                    "foundation_ready": True,
                    "foundation_contract": foundation,
                    "tfc_azure_dynamic_credentials": auth,
                }
                mocks = MOCKS
                if revision == "resiliency-v1":
                    mocks = mocks.replace(
                        'mock_provider "azurerm" {}',
                        'mock_provider "azurerm" {\n mock_data "azurerm_resource_group" {\n defaults = { id = '
                        + json.dumps(
                            f"/subscriptions/{subscription}/resourceGroups/demo-{env}"
                        )
                        + " }\n }\n}",
                    )
                tests = mocks + run_case(
                    "blocked_until_foundation_and_iam_review",
                    None,
                    {"foundation_ready": False},
                    expected=["terraform_data.foundation_guard"],
                )
                approved_checks = [
                    "output.deployment_context.environment == " + json.dumps(env),
                    "length(module.application.identities) == 1",
                    "var.owner == "
                    + json.dumps(
                        names(request, config)["application_infrastructure"][
                            "workspaces"
                        ][env]
                    ),
                ]
                if revision != "base":
                    approved_checks.extend(
                        [
                            "module.application.application_insights.managed_here",
                            "module.application.application_insights.owner == var.owner",
                            "module.application.application_insights.workspace_id == var.monitoring.log_analytics_workspace_id",
                        ]
                    )
                if revision == "resiliency-v1":
                    approved_checks.append(
                        'module.application.storage_data_protection["data"].blob_point_in_time_restore_days == 7'
                    )
                tests += run_case(
                    "approved_matching_environment",
                    None,
                    ready,
                    approved_checks,
                )
                for label, changes in {
                    "reject_other_foundation_workspace": {
                        "foundation_contract": {
                            **foundation,
                            "workspace": "another-prod-workspace",
                        }
                    },
                    "reject_other_subscription": {
                        "foundation_contract": {
                            **foundation,
                            "resource_group_id": "/subscriptions/00000000-0000-4000-8000-000000000999/resourceGroups/other",
                        }
                    },
                    "reject_missing_hcp_credentials": {
                        "tfc_azure_dynamic_credentials": None
                    },
                    "reject_networking_owner": {
                        "owner": names(request, config)["workspaces"][env]
                    },
                }.items():
                    tests += run_case(
                        label,
                        None,
                        {**ready, **changes},
                        expected=["terraform_data.foundation_guard"],
                    )
                (root / "tests").mkdir()
                (root / "tests/app.tftest.hcl").write_text(tests)
                run(root, "test")
                print(
                    f"{revision}/{env}: six guarded app-root plans passed", flush=True
                )
    print(
        f"{validations} generated consumer validations across all 11 patterns and 72 app-root mock plans passed, including telemetry and resiliency revisions; no live deployment or registry fallback."
    )


if __name__ == "__main__":
    main()
