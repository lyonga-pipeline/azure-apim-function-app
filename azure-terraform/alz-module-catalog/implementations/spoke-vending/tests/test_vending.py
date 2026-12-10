import copy
import datetime as dt
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
from types import SimpleNamespace

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
from vending import (
    bootstrap_application,
    digest,
    latest_approved,
    names,
    read,
    render,
    validate,
)
from automation import verify_bundle
from ado import Client
from registry_preflight import validate_registry_roots

NOW = dt.datetime(2026, 12, 9, 12, tzinfo=dt.timezone.utc)


def fixture():
    config = read(ROOT / "config/platform.example.json")
    config.update(
        naming_approved=True,
        blueprint_contract_verified=True,
        approved_blueprint_versions=["1.0.0", "1.0.2"],
        request_created_on="2026-12-09",
        hcp_platform_team_id="team-fixture",
        intake_repository_id="00000000-0000-4000-8000-000000000011",
        required_reviewer_group_ids=[
            "00000000-0000-4000-8000-000000000005",
            "00000000-0000-4000-8000-000000000006",
        ],
    )
    request = read(ROOT / "examples/request.example.json")
    request["release"] = {"source": config["blueprint_source"], "version": "1.0.2"}
    for env in ("dev", "test", "uat", "prod"):
        config["environments"][env] = {
            "agent_pool_id": "apool-fixture",
            "hcp_status_check": {
                "name_template": "{workspace}",
                "genre": "fixture-hcp",
                "author_id": "00000000-0000-4000-8000-000000000010",
            },
            "subscriptions": {
                request["environments"]["dev"]["subscription_id"]: {
                    "plan_client_id": "00000000-0000-4000-8000-000000000007",
                    "apply_client_id": "00000000-0000-4000-8000-000000000008",
                    "variable_set_ids": [],
                }
            },
        }
        config["platforms"][env] = {
            "private_endpoint_dns_mode": "policy",
            "policy_dns_registration_approved": True,
            "egress_next_hop_ip": "10.102.4.42",
            "platform": {
                "management_contract_version": "1.0.0",
                "connectivity_contract_version": "1.0.0",
                "log_analytics_workspace_id": "/subscriptions/00000000-0000-4000-8000-000000000009/resourceGroups/monitor/providers/Microsoft.OperationalInsights/workspaces/central",
                "hub_virtual_network_id": "/subscriptions/00000000-0000-4000-8000-000000000009/resourceGroups/hub/providers/Microsoft.Network/virtualNetworks/hub",
                "hub_address_space": ["10.102.0.0/21"],
                "dns_server_ips": ["10.102.8.4", "10.102.8.5"],
            },
        }
    for platform in config["platforms"].values():
        platform["platform"]["management_contract_version"] = "0.1.0"
        platform["platform"]["connectivity_contract_version"] = "0.1.0"
    inventory = {
        "observed_at": NOW.isoformat(),
        "complete": True,
        "reserved_ranges": [{"owner": "existing", "cidr": "10.210.0.0/16"}],
        "allocations": [
            {
                "appcode": "demoapp",
                "environment": "dev",
                "address_space": ["10.200.0.0/24"],
                "reference": "IPAM-DEMO-001",
            }
        ],
    }
    return request, config, inventory


class ValidationTests(unittest.TestCase):
    def setUp(self):
        self.request, self.config, self.inventory = fixture()

    def validate(self, others=()):
        return validate(self.request, self.config, self.inventory, others, now=NOW)

    def test_valid(self):
        self.validate()

    def test_status_check_cannot_be_omitted_or_shared_between_workspaces(self):
        status = self.config["environments"]["dev"].pop("hcp_status_check")
        with self.assertRaisesRegex(ValueError, "HCP status"):
            self.validate()
        status["name_template"] = "shared-status"
        self.config["environments"]["dev"]["hcp_status_check"] = status
        with self.assertRaisesRegex(ValueError, "exact workspace"):
            self.validate()

    def test_handoff_has_exact_phase_claims_and_only_selected_environments(self):
        handoff = json.loads(render(self.request, self.config)["platform-handoff.json"])
        self.assertFalse(handoff["grants_access"])
        self.assertEqual(set(handoff["environments"]), {"dev"})
        phases = handoff["environments"]["dev"]["federation"]["phases"]
        self.assertTrue(phases["plan"]["subject"].endswith(":run_phase:plan"))
        self.assertTrue(phases["apply"]["subject"].endswith(":run_phase:apply"))
        self.assertNotEqual(phases["plan"]["client_id"], phases["apply"]["client_id"])

    def test_offline_readiness_never_claims_live_completion(self):
        from readiness import audit

        with tempfile.TemporaryDirectory() as folder, patch(
            "automation.published_versions",
            side_effect=AssertionError("No network allowed"),
        ):
            report = audit(Path(folder))
        self.assertFalse(report["rollout_ready"])
        self.assertEqual(report["local_validation"], "blocked")
        self.assertTrue(
            all(gate["status"] == "not_verified" for gate in report["live_gates"])
        )

    def test_json_symlink_is_rejected(self):
        with tempfile.TemporaryDirectory() as folder:
            source = Path(folder) / "source.json"
            source.write_text("{}")
            link = Path(folder) / "link.json"
            link.symlink_to(source)
            with self.assertRaisesRegex(ValueError, "symlinks"):
                read(link)

    def test_request_branch_and_commit_are_created_in_one_push(self):
        client = Client("org", "project", "fake")
        with patch.object(
            client,
            "call",
            side_effect=[
                {
                    "value": [
                        {"name": "refs/heads/main", "objectId": "a" * 40},
                        {"name": "refs/heads/main-feature", "objectId": "b" * 40},
                    ]
                },
                {"value": []},
                {"pullRequestId": 7},
            ],
        ) as call, patch.object(client, "push") as push:
            self.assertEqual(
                client.request_pr("repo", "demoapp", {"request.json": "approved"})[
                    "pullRequestId"
                ],
                7,
            )
            self.assertEqual(push.call_args.args[2], "a" * 40)
            writes = [
                entry
                for entry in call.call_args_list
                if len(entry.args) > 1 and entry.args[1] != "GET"
            ]
            self.assertEqual(len(writes), 1)
            self.assertTrue(writes[0].args[0].endswith("/pullrequests"))

    def test_request_retry_returns_existing_pr_without_writes(self):
        client = Client("org", "project", "fake")
        with patch.object(
            client,
            "call",
            side_effect=[
                {"value": [{"name": "refs/heads/main", "objectId": "a" * 40}]},
                {
                    "value": [
                        {
                            "name": "refs/heads/spoke-request/demoapp",
                            "objectId": "b" * 40,
                        }
                    ]
                },
                {
                    "allChangesIncluded": True,
                    "changes": [{"item": {"path": "/request.json"}}],
                },
                {"value": [{"pullRequestId": 7}]},
            ],
        ) as call, patch.object(client, "item", return_value="approved"), patch.object(
            client, "push"
        ) as push:
            self.assertEqual(
                client.request_pr("repo", "demoapp", {"request.json": "approved"})[
                    "pullRequestId"
                ],
                7,
            )
            self.assertTrue(all(len(entry.args) == 1 for entry in call.call_args_list))
            push.assert_not_called()

    def test_request_retry_never_adopts_unrelated_branch_changes(self):
        client = Client("org", "project", "fake")
        with patch.object(
            client,
            "call",
            side_effect=[
                {"value": [{"name": "refs/heads/main", "objectId": "a" * 40}]},
                {
                    "value": [
                        {
                            "name": "refs/heads/spoke-request/demoapp",
                            "objectId": "b" * 40,
                        }
                    ]
                },
                {
                    "allChangesIncluded": True,
                    "changes": [{"item": {"path": "/other.py"}}],
                },
            ],
        ), patch.object(client, "push") as push:
            with self.assertRaisesRegex(ValueError, "differs"):
                client.request_pr("repo", "demoapp", {"request.json": "approved"})
            push.assert_not_called()

    def test_four_isolated_workspaces_only_selected_get_credentials(self):
        result = bootstrap_application(self.request, self.config)
        envs = result["workspaces"]["demoapp"]["environment_settings"]
        self.assertEqual(set(envs), {"dev", "test", "uat", "prod"})
        self.assertTrue(envs["dev"]["selected"])
        self.assertIsNone(envs["prod"]["apply_client_id"])
        self.assertIsNone(envs["prod"]["agent_pool_id"])
        self.assertEqual(result["project_variable_sets"], [])
        self.assertEqual(result["workspace_profile"], "spoke")
        self.assertEqual(result["branch_name"], "main")
        self.assertEqual(
            result["reviewed_seed"]["request_sha256"], digest(self.request)
        )

    def test_only_blueprint_creates_azure_resources(self):
        files = render(self.request, self.config)
        self.assertIn('module "blueprint"', files["environments/dev/main.tf"])
        self.assertRegex(files["environments/dev/main.tf"], r'version\s*= "1.0.2"')
        self.assertNotIn('resource "azurerm_', "".join(files.values()))
        self.assertNotIn("environments/prod/main.tf", files)
        self.assertIn(
            names(self.request, self.config)["workspaces"]["dev"],
            files["environments/dev/backend.tf"],
        )

    def test_deterministic(self):
        self.assertEqual(
            render(self.request, self.config), render(self.request, self.config)
        )

    def test_confirmed_compeer_repository_name_and_source(self):
        self.assertEqual(
            names(self.request, self.config)["repository"],
            "compeer-terraform-demo-application-networking",
        )
        main = render(self.request, self.config)["environments/dev/main.tf"]
        self.assertIn(
            '"app.terraform.io/Compeer-Financial-Services/compeer-workload-spoke/azurerm"',
            main,
        )
        self.assertRegex(main, r'version\s*= "1.0.2"')

    def test_app_name_must_be_explicit_safe_slug(self):
        for value in ("Invalid Name", "../other", "app--name", "app_name"):
            with self.subTest(value=value):
                self.request["app_name"] = value
                with self.assertRaisesRegex(ValueError, "app_name"):
                    self.validate()

    def test_private_registry_preflight_keeps_pin_and_never_plans(self):
        files = render(self.request, self.config)
        with patch.dict(
            os.environ,
            {
                "TFE_TOKEN": "fake-read-token",
                "SYSTEM_ACCESSTOKEN": "fake-write-token",
                "HCP_DIRECTORY_TOKEN": "fake-directory-token",
                "AZURE_DEVOPS_EXT_PAT": "fake-pat",
            },
        ), patch(
            "registry_preflight.subprocess.run",
            return_value=SimpleNamespace(stdout='{"terraform_version":"1.11.4"}'),
        ) as run:
            validate_registry_roots(files)
        commands = [call.args[0] for call in run.call_args_list]
        self.assertEqual(
            [command[1] for command in commands], ["version", "init", "validate"]
        )
        self.assertNotIn("SYSTEM_ACCESSTOKEN", run.call_args_list[-1].kwargs["env"])
        self.assertNotIn("HCP_DIRECTORY_TOKEN", run.call_args_list[-1].kwargs["env"])
        self.assertNotIn("AZURE_DEVOPS_EXT_PAT", run.call_args_list[-1].kwargs["env"])
        self.assertIn('"1.0.2"', files["environments/dev/main.tf"])

    def test_private_registry_preflight_blocks_wrong_tool_version(self):
        with patch(
            "registry_preflight.subprocess.run",
            return_value=SimpleNamespace(stdout='{"terraform_version":"0.1.0"}'),
        ):
            with self.assertRaisesRegex(ValueError, "Terraform 1.11.4"):
                validate_registry_roots(render(self.request, self.config))

    def test_all_four_environments_validate_and_generate(self):
        base = copy.deepcopy(self.request["environments"]["dev"])
        self.request["environments"] = {}
        self.inventory["allocations"] = []
        for i, env in enumerate(("dev", "test", "uat", "prod")):
            spec = copy.deepcopy(base)
            spec["address_space"] = [f"10.200.{i}.0/24"]
            spec["subnets"]["application"]["address_prefixes"] = [f"10.200.{i}.0/26"]
            spec["subnets"]["private_endpoints"]["address_prefixes"] = [
                f"10.200.{i}.64/27"
            ]
            self.request["environments"][env] = spec
            self.inventory["allocations"].append(
                {
                    "appcode": "demoapp",
                    "environment": env,
                    "address_space": spec["address_space"],
                    "reference": spec["ipam_reference"],
                }
            )
        self.validate()
        files = render(self.request, self.config)
        self.assertEqual(len([name for name in files if name.endswith("/main.tf")]), 4)

    def test_web_subnet_capacity(self):
        subnet = self.request["environments"]["dev"]["subnets"]["application"]
        subnet["address_prefixes"] = ["10.200.0.0/27"]
        subnet["delegations"] = {"web": {"name": "Microsoft.Web/serverFarms"}}
        with self.assertRaisesRegex(ValueError, "/26"):
            self.validate()

    def test_unknown_service_input(self):
        self.request["environments"]["dev"]["services"]["key_vault"]["enabledd"] = True
        with self.assertRaisesRegex(ValueError, "Unknown"):
            self.validate()

    def test_unknown_nested_input(self):
        self.request["environments"]["dev"]["services"]["monitoring"] = {
            "existing_application_insights": {
                "id": "id",
                "workspace_id": "id",
                "secret": "unexpected",
            }
        }
        with self.assertRaisesRegex(ValueError, "Unknown"):
            self.validate()

    def test_hcp_seed_uses_pat_basic_auth_without_logging_token(self):
        with patch.dict(os.environ, {"AZURE_DEVOPS_EXT_PAT": "fake-pat"}, clear=True):
            client = Client("org", "project")
            self.assertTrue(client.authorization.startswith("Basic "))
            self.assertNotIn("fake-pat", client.authorization)

    def test_latest_is_approved_numeric_and_stable(self):
        self.config["approved_blueprint_versions"] += ["1.9.0", "1.10.0", "2.0.0-beta"]
        self.assertEqual(
            latest_approved(self.config, ["1.9.0", "1.10.0", "9.0.0", "2.0.0-beta"]),
            "1.10.0",
        )

    def test_no_fabricated_registry_version(self):
        with self.assertRaises(ValueError):
            latest_approved(self.config, ["8.0.0"])

    def test_overlap_reserved(self):
        self.inventory["reserved_ranges"][0]["cidr"] = "10.200.0.0/25"
        with self.assertRaisesRegex(ValueError, "overlaps reserved"):
            self.validate()

    def test_overlap_environment(self):
        self.request["environments"]["prod"] = copy.deepcopy(
            self.request["environments"]["dev"]
        )
        with self.assertRaisesRegex(ValueError, "VNet/environment overlap"):
            self.validate()

    def test_overlap_existing_requests(self):
        other = copy.deepcopy(self.request)
        other["appcode"] = "another"
        with self.assertRaisesRegex(ValueError, "overlaps reserved"):
            self.validate([other])

    def test_duplicate_application(self):
        with self.assertRaisesRegex(ValueError, "already vended"):
            self.validate([self.request])

    def test_subnet_overlap(self):
        self.request["environments"]["dev"]["subnets"]["private_endpoints"][
            "address_prefixes"
        ] = ["10.200.0.32/27"]
        with self.assertRaisesRegex(ValueError, "subnet overlap"):
            self.validate()

    def test_outside_vnet(self):
        self.request["environments"]["dev"]["subnets"]["application"][
            "address_prefixes"
        ] = ["10.201.0.0/26"]
        with self.assertRaisesRegex(ValueError, "outside VNet"):
            self.validate()

    def test_host_bits(self):
        self.request["environments"]["dev"]["address_space"] = ["10.200.0.1/24"]
        with self.assertRaises(ValueError):
            self.validate()

    def test_public_cidr(self):
        self.request["environments"]["dev"]["address_space"] = ["8.8.8.0/24"]
        with self.assertRaisesRegex(ValueError, "RFC1918"):
            self.validate()

    def test_wrong_subnet_count(self):
        self.request["environments"]["dev"]["subnet_count"] = 3
        with self.assertRaisesRegex(ValueError, "subnet_count"):
            self.validate()

    def test_missing_ipam_reservation(self):
        self.inventory["allocations"] = []
        with self.assertRaisesRegex(ValueError, "exact allocation"):
            self.validate()

    def test_wrong_ipam_owner(self):
        self.inventory["allocations"][0]["appcode"] = "another"
        with self.assertRaisesRegex(ValueError, "overlaps reserved"):
            self.validate()

    def test_duplicate_json_keys(self):
        from vending import parse_json

        with self.assertRaisesRegex(ValueError, "Duplicate"):
            parse_json('{"appcode":"one","appcode":"two"}')

    def test_endpoint_delegation(self):
        self.request["environments"]["dev"]["subnets"]["private_endpoints"][
            "service_endpoints"
        ] = ["Microsoft.Storage"]
        with self.assertRaisesRegex(ValueError, "Endpoint subnet"):
            self.validate()

    def test_stale_inventory(self):
        self.inventory["observed_at"] = "2000-01-01T00:00:00Z"
        with self.assertRaisesRegex(ValueError, "stale"):
            self.validate()

    def test_unknown_field(self):
        self.request["environments"]["dev"]["subnets"]["application"][
            "address_prefxes"
        ] = []
        with self.assertRaisesRegex(ValueError, "Unknown"):
            self.validate()

    def test_privilege_escalation(self):
        self.request["environments"]["dev"]["services"]["workload_access_group_ids"] = {
            "admin": {
                "principal_id": "00000000-0000-4000-8000-000000000005",
                "role": "Owner",
            }
        }
        with self.assertRaisesRegex(ValueError, "privileged"):
            self.validate()

    def test_unapproved_subscription(self):
        self.request["environments"]["dev"][
            "subscription_id"
        ] = "00000000-0000-4000-8000-000000000099"
        with self.assertRaisesRegex(ValueError, "allowlisted"):
            self.validate()

    def test_no_naming_guess(self):
        self.config["naming_approved"] = False
        with self.assertRaisesRegex(ValueError, "naming"):
            self.validate()

    def test_platform_and_network_reviewers_must_be_distinct(self):
        group = self.config["required_reviewer_group_ids"][0]
        self.config["required_reviewer_group_ids"] = [group, group]
        with self.assertRaisesRegex(ValueError, "reviewer groups"):
            self.validate()

    def test_policy_dns_approval(self):
        self.config["platforms"]["dev"]["policy_dns_registration_approved"] = False
        with self.assertRaisesRegex(ValueError, "DNS rollout"):
            self.validate()

    def test_vault_retained(self):
        self.request["environments"]["dev"]["services"]["key_vault"]["enabled"] = False
        with self.assertRaisesRegex(ValueError, "dedicated vault"):
            self.validate()

    def test_no_custom_route_bypass(self):
        self.request["environments"]["dev"]["subnets"]["application"]["routes"] = {
            "default": {"address_prefix": "0.0.0.0/0", "next_hop_type": "Internet"}
        }
        with self.assertRaisesRegex(ValueError, "Custom routes"):
            self.validate()

    def test_bundle_tampering(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / "bundles/demoapp").mkdir(parents=True)
            (root / "manifests").mkdir()
            (root / "bundles/demoapp/main.tf").write_text("unexpected resource")
            (root / "manifests/demoapp.json").write_text(
                json.dumps(
                    {"request_sha256": digest(self.request), "files_sha256": digest({})}
                )
            )
            with self.assertRaisesRegex(ValueError, "differ"):
                verify_bundle(root, self.request)

    def test_orphan_manifest_is_rejected(self):
        from automation import verify

        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            for name in ("requests", "manifests", "bundles"):
                (root / name).mkdir()
            (root / "manifests/orphan.json").write_text("{}")
            with self.assertRaisesRegex(ValueError, "orphaned"):
                verify(root, self.config, self.inventory)

    def test_seed_cannot_run_from_cli_or_non_main_hcp_configuration(self):
        from automation import main

        for environment in (
            {},
            {
                "TFC_WORKSPACE_NAME": self.config["bootstrap_workspace"],
                "TFC_RUN_ID": "run-fake",
                "TFC_CONFIGURATION_VERSION_GIT_BRANCH": "development",
            },
        ):
            with self.subTest(environment=environment), patch.dict(
                os.environ, environment, clear=True
            ), patch("sys.argv", ["automation.py", "seed"]), patch(
                "automation.read", side_effect=[self.config, self.inventory]
            ), patch(
                "automation.verify", return_value={"applications": {}}
            ), patch(
                "automation.Client"
            ) as client:
                with self.assertRaises(ValueError):
                    main()
                client.assert_not_called()

    def test_no_overwrite_existing_repository(self):
        client = Client("org", "project", "not-a-real-token")
        with patch.object(
            client,
            "call",
            side_effect=[
                {"id": "repo", "name": "repo", "project": {"id": "project"}},
                {"value": [{"name": "refs/heads/main", "objectId": "a" * 40}]},
                {"value": [{"path": "/.vending-owner.json"}]},
            ],
        ), patch.object(client, "item", return_value='{"other":"owner"}'), patch.object(
            client, "push"
        ) as push:
            with self.assertRaisesRegex(ValueError, "not owned"):
                client.seed_existing(
                    "repo", "repo", {}, {"appcode": "demoapp"}, "project"
                )
            push.assert_not_called()

    def test_existing_empty_repository_not_adopted(self):
        client = Client("org", "project", "not-a-real-token")
        with patch.object(
            client,
            "call",
            side_effect=[
                {"id": "repo", "name": "repo", "project": {"id": "project"}},
                {"value": []},
            ],
        ), patch.object(client, "push") as push:
            with self.assertRaisesRegex(ValueError, "initialized main"):
                client.seed_existing(
                    "repo", "repo", {}, {"appcode": "demoapp"}, "project"
                )
            push.assert_not_called()

    def test_clean_terraform_initialization_seeded_without_creating_repository(self):
        client = Client("org", "project", "fake")
        with patch.object(
            client,
            "call",
            side_effect=[
                {"id": "repo", "name": "target", "project": {"id": "project"}},
                {"value": [{"name": "refs/heads/main", "objectId": "a" * 40}]},
                {"value": [{"path": "/", "isFolder": True}, {"path": "/README.md"}]},
                {"parents": []},
            ],
        ) as call, patch.object(client, "push") as push:
            client.seed_existing(
                "repo",
                "target",
                {"README.md": "foundation"},
                {"owner": "approved"},
                "project",
            )
            self.assertTrue(all(len(c.args) == 1 for c in call.call_args_list))
            self.assertEqual(push.call_args.args[2], "a" * 40)
            self.assertEqual(push.call_args.kwargs["edit_paths"], {"/README.md"})

    def test_marker_retry_preserves_team_changes(self):
        client = Client("org", "project", "fake")
        marker = {"owner": "approved"}
        with patch.object(
            client,
            "call",
            side_effect=[
                {"id": "repo", "name": "target", "project": {"id": "project"}},
                {"value": [{"name": "refs/heads/main", "objectId": "a" * 40}]},
                {
                    "value": [
                        {"path": "/.vending-owner.json"},
                        {"path": "/team-change.tf"},
                    ]
                },
            ],
        ), patch.object(client, "item", return_value=json.dumps(marker)), patch.object(
            client, "push"
        ) as push:
            client.seed_existing("repo", "target", {}, marker, "project")
            push.assert_not_called()

    def test_unmarked_team_commit_is_never_overwritten(self):
        client = Client("org", "project", "fake")
        with patch.object(
            client,
            "call",
            side_effect=[
                {"id": "repo", "name": "target", "project": {"id": "project"}},
                {"value": [{"name": "refs/heads/main", "objectId": "a" * 40}]},
                {"value": [{"path": "/README.md"}]},
                {"parents": ["earlier-commit"]},
            ],
        ), patch.object(client, "push") as push:
            with self.assertRaisesRegex(ValueError, "pristine"):
                client.seed_existing("repo", "target", {}, {}, "project")
            push.assert_not_called()

    def test_seed_rejects_wrong_project_identity(self):
        client = Client("org", "project", "fake")
        with patch.object(
            client,
            "call",
            return_value={"id": "repo", "name": "target", "project": {"id": "other"}},
        ), patch.object(client, "push") as push:
            with self.assertRaisesRegex(ValueError, "identity"):
                client.seed_existing("repo", "target", {}, {}, "project")
            push.assert_not_called()

    def test_plan_gate(self):
        for actions, allowed in [
            (["create"], True),
            (["update"], True),
            (["delete"], False),
            (["create", "delete"], False),
        ]:
            plan = {
                "resource_changes": [
                    {
                        "address": "tfe_workspace.foundation",
                        "change": {"actions": actions},
                    }
                ]
            }
            result = subprocess.run(
                [sys.executable, str(ROOT / "scripts/plan_gate.py")],
                input=json.dumps(plan),
                text=True,
                capture_output=True,
            )
            self.assertEqual(result.returncode == 0, allowed)


if __name__ == "__main__":
    unittest.main()
