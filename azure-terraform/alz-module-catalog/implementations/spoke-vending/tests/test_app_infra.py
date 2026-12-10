"""Optional app-repository isolation, release and intake contracts."""

import copy
import datetime as dt
import json
import os
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch

from test_vending import ROOT, NOW, fixture
from app_infra import PATTERNS, PREFIX, credentials, enabled
from automation import intake, main as automation_main, repository_bundle
from ownership import assert_new_resources
from registry_preflight import validate_registry_roots
from vending import bootstrap_application, digest, names, render, validate


def app_fixture(environments=("dev",), pattern="resource-services"):
    request, config, inventory = fixture()
    original = copy.deepcopy(request["environments"]["dev"])
    subscription = original["subscription_id"]
    request["environments"] = {}
    inventory["allocations"] = []
    settings = config["application_infrastructure"]
    settings["required_reviewer_group_ids"] = config["required_reviewer_group_ids"]
    settings["patterns"] = {
        key: {
            "source": f"app.terraform.io/Compeer-Financial-Services/test-2-0-{key}/azurerm",
            "approved_versions": ["2.0.0"],
            "contract_verified": True,
            "dns_ownership_verified": True,
        }
        for key in PATTERNS
    }
    option = {
        "enabled": True,
        "pattern": pattern,
        "environments": {},
        "release": {
            "source": settings["patterns"][pattern]["source"],
            "version": "2.0.0",
        },
    }
    for i, env in enumerate(("dev", "test", "uat", "prod")):
        net = config["environments"][env]["subscriptions"][subscription]
        net["plan_client_id"] = f"00000000-0000-4000-8000-{100 + i * 2:012d}"
        net["apply_client_id"] = f"00000000-0000-4000-8000-{101 + i * 2:012d}"
        settings["environments"][env] = {
            "agent_pool_id": "apool-app-fixture",
            "hcp_status_check": copy.deepcopy(
                config["environments"][env]["hcp_status_check"]
            ),
            "subscriptions": {
                subscription: {
                    "applications": {
                        request["appcode"]: {
                            "plan_client_id": f"00000000-0000-4000-8000-{200 + i * 2:012d}",
                            "apply_client_id": f"00000000-0000-4000-8000-{201 + i * 2:012d}",
                            "variable_set_ids": [],
                            "hcp_team_id": f"team-app-{env}",
                        }
                    }
                }
            },
        }
        if env not in environments:
            continue
        spec = copy.deepcopy(original)
        spec["address_space"] = [f"10.200.{i}.0/24"]
        spec["subnets"]["application"]["address_prefixes"] = [f"10.200.{i}.0/26"]
        spec["subnets"]["private_endpoints"]["address_prefixes"] = [f"10.200.{i}.64/27"]
        request["environments"][env] = spec
        inventory["allocations"].append(
            {
                "appcode": request["appcode"],
                "environment": env,
                "address_space": spec["address_space"],
                "reference": spec["ipam_reference"],
            }
        )
        option["environments"][env] = {
            "inputs": {
                "resource_group_name": f"demo-{env}",
                "identities": {
                    "application": {"mode": "create", "name": f"demo-{env}-app"}
                },
                "monitoring": {
                    "log_analytics_workspace_id": config["platforms"][env]["platform"][
                        "log_analytics_workspace_id"
                    ],
                    "diagnostics_owner": "policy",
                },
            }
        }
    request["application_infrastructure"] = option
    return request, config, inventory


class ApplicationInfrastructureTests(unittest.TestCase):
    def setUp(self):
        self.request, self.config, self.inventory = app_fixture()

    def check(self):
        return validate(self.request, self.config, self.inventory, now=NOW)

    def test_default_off_needs_no_application_configuration(self):
        request, config, inventory = fixture()
        config.pop("application_infrastructure")
        validate(request, config, inventory, now=NOW)
        self.assertFalse(enabled(request))
        self.assertNotIn("application_infrastructure", names(request, config))
        self.assertNotIn(
            "application_infrastructure", bootstrap_application(request, config)
        )
        self.assertFalse(
            any(path.startswith(PREFIX) for path in render(request, config))
        )
        request["application_infrastructure"] = {"enabled": False}
        validate(request, config, inventory, now=NOW)
        self.assertNotIn("application_infrastructure", names(request, config))

    def test_valid_optional_configuration(self):
        self.check()

    def test_unapproved_dns_ownership_stops_admission(self):
        self.config["application_infrastructure"]["patterns"]["resource-services"][
            "dns_ownership_verified"
        ] = False
        with self.assertRaisesRegex(ValueError, "DNS ownership"):
            self.check()

    def test_missing_pattern_profile_is_actionable(self):
        self.config["application_infrastructure"]["patterns"] = {}
        with self.assertRaisesRegex(ValueError, "not been approved"):
            self.check()

    def test_option_cannot_be_coerced_or_hide_configuration(self):
        for option in (
            True,
            {"enabled": "false"},
            {"enabled": False, "pattern": "web-app"},
            {"enabled": True, "unexpected": True},
        ):
            self.request["application_infrastructure"] = option
            with self.subTest(option=option), self.assertRaises(ValueError):
                self.check()

    def test_second_repository_and_eight_unique_workspace_names(self):
        result = names(self.request, self.config)
        app = result["application_infrastructure"]
        self.assertEqual(
            app["repository"], "compeer-terraform-demo-application-app-infrastructure"
        )
        self.assertEqual(
            len(set(result["workspaces"].values()) | set(app["workspaces"].values())), 8
        )

    def test_naming_collision_between_layers_rejected(self):
        for field, replacement in (
            ("repository_name_template", self.config["repository_name_template"]),
            ("workspace_name_template", self.config["workspace_name_template"]),
        ):
            config = copy.deepcopy(self.config)
            config["application_infrastructure"][field] = replacement
            with self.subTest(field=field), self.assertRaisesRegex(
                ValueError, "distinct"
            ):
                names(self.request, config)

    def test_selected_and_reserved_app_workspaces_isolated(self):
        app = bootstrap_application(self.request, self.config)[
            "application_infrastructure"
        ]
        envs = app["workspaces"]["demoapp"]["environment_settings"]
        self.assertEqual(len(envs), 4)
        self.assertEqual(envs["dev"]["team_id"], "team-app-dev")
        self.assertEqual(app["reviewed_seed"]["repository_kind"], "application")
        for env in ("test", "uat", "prod"):
            self.assertFalse(envs[env]["selected"])
            for field in (
                "plan_client_id",
                "apply_client_id",
                "team_id",
                "agent_pool_id",
            ):
                self.assertIsNone(envs[env][field])
            self.assertEqual(envs[env]["variable_set_ids"], [])

    def test_app_identity_cannot_equal_networking(self):
        credentials(self.request, self.config, "dev")["plan_client_id"] = self.config[
            "environments"
        ]["dev"]["subscriptions"][
            self.request["environments"]["dev"]["subscription_id"]
        ][
            "plan_client_id"
        ]
        with self.assertRaisesRegex(ValueError, "distinct"):
            self.check()

    def test_plan_and_apply_identities_cannot_be_shared(self):
        auth = credentials(self.request, self.config, "dev")
        auth["apply_client_id"] = auth["plan_client_id"]
        with self.assertRaisesRegex(ValueError, "distinct"):
            self.check()

    def test_identity_cannot_be_shared_with_another_application(self):
        env = self.config["application_infrastructure"]["environments"]["dev"]
        applications = next(iter(env["subscriptions"].values()))["applications"]
        applications["otherapp"] = copy.deepcopy(applications["demoapp"])
        with self.assertRaisesRegex(ValueError, "shared between applications"):
            self.check()

    def test_app_environment_must_match_foundation_selection(self):
        self.request["application_infrastructure"]["environments"]["prod"] = {
            "inputs": {}
        }
        with self.assertRaisesRegex(ValueError, "match selected"):
            self.check()

    def test_four_selected_environments_have_distinct_phase_identities(self):
        request, config, inventory = app_fixture(("dev", "test", "uat", "prod"))
        validate(request, config, inventory, now=NOW)
        clients = [
            credentials(request, config, env)[field]
            for env in request["environments"]
            for field in ("plan_client_id", "apply_client_id")
        ]
        self.assertEqual(len(set(clients)), 8)

    def test_cross_environment_identity_reuse_rejected(self):
        self.request, self.config, self.inventory = app_fixture(("dev", "prod"))
        credentials(self.request, self.config, "prod")["apply_client_id"] = credentials(
            self.request, self.config, "dev"
        )["apply_client_id"]
        with self.assertRaisesRegex(ValueError, "distinct"):
            self.check()

    def test_missing_application_allowlist_rejected(self):
        next(
            iter(
                self.config["application_infrastructure"]["environments"]["dev"][
                    "subscriptions"
                ].values()
            )
        )["applications"] = {}
        with self.assertRaisesRegex(ValueError, "allowlisted"):
            self.check()

    def test_network_variable_sets_not_inherited_by_app(self):
        sub = self.request["environments"]["dev"]["subscription_id"]
        self.config["environments"]["dev"]["subscriptions"][sub]["variable_set_ids"] = [
            "varset-network"
        ]
        credentials(self.request, self.config, "dev")["variable_set_ids"] = [
            "varset-network"
        ]
        with self.assertRaisesRegex(ValueError, "cannot be shared"):
            self.check()

    def test_application_team_cannot_be_platform_team(self):
        credentials(self.request, self.config, "dev")["hcp_team_id"] = self.config[
            "hcp_platform_team_id"
        ]
        with self.assertRaisesRegex(ValueError, "workspace-scoped"):
            self.check()

    def test_unverified_or_local_pattern_cannot_be_vended(self):
        approved = self.config["application_infrastructure"]["patterns"][
            "resource-services"
        ]
        approved["contract_verified"] = False
        with self.assertRaisesRegex(ValueError, "published 2.0"):
            self.check()
        approved["contract_verified"] = True
        approved["source"] = "../../module-composition-2.0/patterns/resource-services"
        with self.assertRaisesRegex(ValueError, "private-registry"):
            self.check()

    def test_unapproved_or_floating_app_release_rejected(self):
        for version in ("latest", "~> 2.0", "99.0.0"):
            self.request["application_infrastructure"]["release"]["version"] = version
            with self.subTest(version=version), self.assertRaisesRegex(
                ValueError, "approved pin"
            ):
                self.check()

    def test_unknown_platform_owned_and_secret_inputs_rejected(self):
        inputs = self.request["application_infrastructure"]["environments"]["dev"][
            "inputs"
        ]
        for key, value in (
            ("typo", True),
            ("owner", "networking"),
            ("foundation_ready", True),
            ("storage_accounts", {"app": {"client_secret": "never-commit"}}),
        ):
            inputs[key] = value
            with self.subTest(key=key), self.assertRaises(ValueError):
                self.check()
            del inputs[key]

    def test_snapshot_contracts_match_local_2_0_patterns(self):
        native = ROOT.parents[1] / "module-composition-2.0/patterns"
        for pattern in PATTERNS:
            self.assertEqual(
                (
                    ROOT / "contracts/application" / pattern / "variables.tf.snapshot"
                ).read_text(),
                (native / pattern / "variables.tf").read_text(),
            )

    def test_generated_app_root_is_pinned_and_foundation_gated(self):
        files = render(self.request, self.config)
        main = json.loads(files[PREFIX + "environments/dev/main.tf.json"])["module"][
            "application"
        ]
        self.assertEqual(main["version"], "2.0.0")
        self.assertTrue(main["source"].startswith("app.terraform.io/"))
        self.assertEqual(main["depends_on"], ["terraform_data.foundation_guard"])
        values = json.loads(files[PREFIX + "environments/dev/terraform.tfvars.json"])
        self.assertFalse(values["foundation_ready"])
        self.assertEqual(values["owner"], "demoapp-dev-app-infrastructure")
        self.assertNotIn(PREFIX + "environments/prod/main.tf.json", files)

    def test_both_providers_use_hcp_files_without_cli_or_msi_fallback(self):
        files = render(self.request, self.config)
        providers = json.loads(files[PREFIX + "environments/dev/versions.tf.json"])[
            "provider"
        ]
        for name in ("azurerm", "azapi"):
            self.assertFalse(providers[name]["use_cli"])
            self.assertFalse(providers[name]["use_msi"])
            self.assertIn(
                "tfc_azure_dynamic_credentials", providers[name]["client_id_file_path"]
            )
            self.assertIn(
                "tfc_azure_dynamic_credentials", providers[name]["oidc_token_file_path"]
            )

    def test_one_handoff_has_both_layers_without_granting_access(self):
        handoff = json.loads(render(self.request, self.config)["platform-handoff.json"])
        self.assertFalse(handoff["grants_access"])
        app = handoff["application_infrastructure"]
        self.assertFalse(app["grants_access"])
        self.assertEqual(app["project"], "compeer-demoapp-foundation")
        dev = app["environments"]["dev"]
        self.assertEqual(
            dev["foundation_workspace"], "demoapp-dev-spoke-infrastructure"
        )
        self.assertIn(
            ":workspace:demoapp-dev-app-infrastructure:run_phase:apply",
            dev["federation"]["phases"]["apply"]["subject"],
        )

    def test_seeding_splits_files_and_never_crosses_repo_identity(self):
        files = render(self.request, self.config)
        manifest = {"names": names(self.request, self.config)}
        net_files, net_name = repository_bundle(files, manifest, "foundation")
        app_files, app_name = repository_bundle(files, manifest, "application")
        self.assertNotEqual(net_name, app_name)
        self.assertFalse(any(path.startswith(PREFIX) for path in net_files))
        self.assertIn("environments/dev/main.tf", net_files)
        self.assertNotIn("environments/dev/main.tf.json", net_files)
        self.assertIn("environments/dev/main.tf.json", app_files)
        self.assertNotIn("environments/dev/main.tf", app_files)
        with self.assertRaises(ValueError):
            repository_bundle(files, manifest, "other-team")

    def test_hcp_seed_routes_application_content_to_only_application_repo(self):
        files = render(self.request, self.config)
        manifest = {"names": names(self.request, self.config)}
        environment = {
            "TFC_WORKSPACE_NAME": self.config["bootstrap_workspace"],
            "TFC_WORKSPACE_SLUG": f'{self.config["hcp_organization"]}/{self.config["bootstrap_workspace"]}',
            "TFC_RUN_ID": "run-app-fixture",
            "TFC_CONFIGURATION_VERSION_GIT_BRANCH": "main",
            "SPOKE_APP_CODE": "demoapp",
            "SPOKE_REQUEST_SHA256": digest(self.request),
            "SPOKE_REPOSITORY_ID": "exact-new-app-repo-id",
            "SPOKE_REPOSITORY_KIND": "application",
        }
        with patch.dict(os.environ, environment, clear=True), patch(
            "sys.argv", ["automation.py", "seed"]
        ), patch(
            "automation.read", side_effect=[self.config, self.inventory, self.request]
        ), patch(
            "automation.verify", return_value={"applications": {"demoapp": {}}}
        ), patch(
            "automation.verify_bundle", return_value=(files, manifest)
        ), patch(
            "automation.Client"
        ) as client:
            client.return_value.seed_existing.return_value = {
                "name": manifest["names"]["application_infrastructure"]["repository"]
            }
            automation_main()
        repository_id, repository_name, seed, marker, project_id = (
            client.return_value.seed_existing.call_args.args
        )
        self.assertEqual(repository_id, "exact-new-app-repo-id")
        self.assertEqual(
            repository_name,
            manifest["names"]["application_infrastructure"]["repository"],
        )
        self.assertIn("environments/dev/main.tf.json", seed)
        self.assertNotIn("environments/dev/main.tf", seed)
        self.assertEqual(marker["repository_kind"], "application")
        self.assertEqual(project_id, self.config["ado_project_id"])

    def test_application_seed_is_impossible_when_option_off(self):
        request, config, _ = fixture()
        with self.assertRaisesRegex(ValueError, "not approved"):
            repository_bundle(
                render(request, config),
                {"names": names(request, config)},
                "application",
            )

    def test_all_eight_names_and_both_repos_checked_before_admission(self):
        ado, hcp = Mock(), Mock()
        ado.repo.return_value = None
        hcp.project_exists.return_value = False
        hcp.workspace_exists.return_value = False
        assert_new_resources(self.request, self.config, ado, hcp)
        self.assertEqual(ado.repo.call_count, 2)
        self.assertEqual(hcp.project_exists.call_count, 1)
        self.assertEqual(hcp.workspace_exists.call_count, 8)

    def test_existing_reserved_app_workspace_stops_admission(self):
        ado, hcp = Mock(), Mock()
        ado.repo.return_value = None
        hcp.project_exists.return_value = False
        hcp.workspace_exists.side_effect = [False] * 7 + [True]
        with self.assertRaisesRegex(ValueError, "already exists"):
            assert_new_resources(self.request, self.config, ado, hcp)

    def test_existing_app_repository_stops_admission(self):
        ado, hcp = Mock(), Mock()
        ado.repo.side_effect = [None, {"id": "legacy-app"}]
        with self.assertRaisesRegex(ValueError, "already exists"):
            assert_new_resources(self.request, self.config, ado, hcp)
        hcp.project_exists.assert_not_called()

    def test_registry_preflight_validates_network_and_app_json_root(self):
        files = render(self.request, self.config)
        with patch.dict(os.environ, {"TFE_TOKEN": "fake"}), patch(
            "registry_preflight.subprocess.run",
            return_value=SimpleNamespace(stdout='{"terraform_version":"1.11.4"}'),
        ) as run:
            validate_registry_roots(files)
        self.assertEqual(
            [call.args[0][1] for call in run.call_args_list],
            ["version", "init", "validate", "init", "validate"],
        )
        self.assertTrue(
            any(
                "application-infrastructure" in str(call.kwargs.get("cwd"))
                for call in run.call_args_list
            )
        )

    def test_registry_preflight_publishes_only_consumer_locks_not_module_cache(self):
        files = render(self.request, self.config)

        def run(arguments, **kwargs):
            if arguments[1] == "init":
                directory = kwargs["cwd"]
                (directory / ".terraform.lock.hcl").write_text("fixture root lock")
                nested = directory / ".terraform/modules/application"
                nested.mkdir(parents=True)
                (nested / ".terraform.lock.hcl").write_text(
                    "do not seed provider cache"
                )
            return SimpleNamespace(stdout='{"terraform_version":"1.11.4"}')

        with patch.dict(
            os.environ,
            {
                "TFE_TOKEN": "fake-read",
                "APPLICATION_INFRASTRUCTURE_JSON": "never-forward",
            },
        ), patch("registry_preflight.subprocess.run", side_effect=run) as commands:
            validate_registry_roots(files)
        locks = [path for path in files if path.endswith(".terraform.lock.hcl")]
        self.assertEqual(len(locks), 2)
        self.assertFalse(any("/.terraform/" in path for path in files))
        self.assertNotIn(
            "APPLICATION_INFRASTRUCTURE_JSON", commands.call_args.kwargs["env"]
        )

    def test_intake_pins_both_releases_and_reviews_both_seeds(self):
        request = copy.deepcopy(self.request)
        request.pop("release")
        request["application_infrastructure"].pop("release")
        inventory = {
            **self.inventory,
            "observed_at": dt.datetime.now(dt.timezone.utc).isoformat(),
        }
        environment = {
            "BUILD_REPOSITORY_PROVIDER": "TfsGit",
            "BUILD_REPOSITORY_ID": self.config["intake_repository_id"],
            "BUILD_SOURCESDIRECTORY": str(ROOT.parents[3]),
            "REQUEST_JSON": json.dumps(request),
        }
        with patch.dict(os.environ, environment, clear=True), patch(
            "automation.Client"
        ) as client, patch("automation.assert_new_resources"), patch(
            "automation.published_versions", side_effect=[["1.0.2"], ["2.0.0"]]
        ), patch(
            "automation.validate_registry_roots"
        ):
            client.return_value.request_pr.return_value = {"pullRequestId": 8}
            intake(ROOT, self.config, inventory)
        changes = client.return_value.request_pr.call_args.args[2]
        approved = json.loads(
            next(
                value
                for path, value in changes.items()
                if path.endswith("requests/demoapp.json")
            )
        )
        self.assertEqual(
            approved["application_infrastructure"]["release"]["version"], "2.0.0"
        )
        self.assertTrue(
            any(PREFIX + "environments/dev/main.tf.json" in path for path in changes)
        )

    def test_form_option_is_off_unless_explicitly_selected(self):
        request, _, _ = fixture()
        network = request.pop("environments")["dev"]
        request.pop("release")
        environment = {
            "APPLICATION_JSON": json.dumps(request),
            **{
                env.upper() + "_SELECTED": str(env == "dev")
                for env in ("dev", "test", "uat", "prod")
            },
            "DEV_NETWORK": json.dumps(network),
        }
        for selected in (False, True):
            option = copy.deepcopy(self.request["application_infrastructure"])
            option.pop("enabled")
            option.pop("release")
            values = {
                **environment,
                "INCLUDE_APPLICATION_INFRASTRUCTURE": str(selected),
                "APPLICATION_INFRASTRUCTURE_JSON": json.dumps(
                    option if selected else {}
                ),
            }
            with patch.dict(os.environ, values, clear=True), patch(
                "form.subprocess.run"
            ) as run:
                from form import main

                main()
            generated = json.loads(run.call_args.kwargs["env"]["REQUEST_JSON"])
            self.assertEqual(enabled(generated), selected)


if __name__ == "__main__":
    unittest.main()
