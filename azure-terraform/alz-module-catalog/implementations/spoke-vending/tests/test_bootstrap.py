"""Ownership and independence regressions for the local self-service fork."""

import copy
import io
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import Mock, patch
from urllib.error import HTTPError, URLError

from test_vending import ROOT, NOW, fixture
from automation import intake, main, verify
from ado import Client
from ownership import HcpDirectory, assert_new_resources
from vending import (
    bootstrap_application,
    bootstrap_scope,
    digest,
    names,
    render,
    validate,
)


class LocalBootstrapTests(unittest.TestCase):
    def setUp(self):
        self.request, self.config, self.inventory = fixture()

    def test_only_dedicated_state_and_organization_allowed(self):
        for key, value in (
            ("bootstrap_workspace", "compeer-terraform-repo-workspace"),
            ("hcp_organization", "other-team"),
        ):
            with self.subTest(key=key), self.assertRaises(ValueError):
                validate(
                    self.request, {**self.config, key: value}, self.inventory, now=NOW
                )
        self.assertEqual(
            bootstrap_scope(self.config)["workspace"],
            "compeer-spoke-self-service-bootstrap",
        )

    def test_intake_repository_guid_must_be_reviewed(self):
        self.config["intake_repository_id"] = "REPLACE_LZ_AZURE_REPOS_GUID"
        with self.assertRaises(ValueError):
            validate(self.request, self.config, self.inventory, now=NOW)

    def test_missing_local_contract_has_no_outside_fallback(self):
        with tempfile.TemporaryDirectory() as folder, patch(
            "vending.ROOT", Path(folder)
        ):
            with self.assertRaisesRegex(ValueError, "contract"):
                render(self.request, self.config)

    def test_bootstrap_cannot_load_legacy_inputs_or_remote_modules(self):
        root = ROOT / "bootstrap"
        backend = (root / "backend.tf").read_text()
        self.assertIn('name = "compeer-spoke-self-service-bootstrap"', backend)
        self.assertNotIn("compeer-terraform-repo-workspace", backend)
        self.assertFalse(list(root.glob("*.tfvars*")))
        for path in root.rglob("*.tf"):
            content = path.read_text()
            with self.subTest(path=path):
                self.assertNotIn('variable "projects"', content)
                self.assertNotRegex(content, r"(?m)^\s*(import|moved)\s*\{")
                self.assertNotRegex(content, r'source\s*=\s*"(?:git::|https://|\.\./)')
        self.assertEqual(
            (root / "main.tf")
            .read_text()
            .count("depends_on = [terraform_data.ownership_guard]"),
            3,
        )

    def test_foreign_manifest_is_rejected_without_network(self):
        files = render(self.request, self.config)
        manifest = {
            "request_sha256": digest(self.request),
            "files_sha256": digest(files),
            "names": names(self.request, self.config),
            "bootstrap": bootstrap_application(self.request, self.config),
            "bootstrap_state": {
                "organization": self.config["hcp_organization"],
                "workspace": "other-team",
            },
        }
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            for path, value in {
                "requests/demoapp.json": self.request,
                "manifests/demoapp.json": manifest,
            }.items():
                target = root / path
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_text(json.dumps(value))
            for path, content in files.items():
                target = root / "bundles/demoapp" / path
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_text(content)
            with patch(
                "automation.build_all",
                return_value={"applications": {"demoapp": manifest["bootstrap"]}},
            ), self.assertRaisesRegex(ValueError, "another bootstrap state"):
                verify(root, self.config, self.inventory, check_published=False)

    def test_intake_rejects_other_repository_before_api_calls(self):
        for provider, repository in (
            ("GitHub", self.config["intake_repository_id"]),
            ("TfsGit", "other-team"),
        ):
            with self.subTest(provider=provider), patch.dict(
                os.environ,
                {
                    "BUILD_REPOSITORY_PROVIDER": provider,
                    "BUILD_REPOSITORY_ID": repository,
                },
                clear=True,
            ), patch("automation.Client") as client:
                with self.assertRaises(ValueError):
                    intake(ROOT, self.config, self.inventory)
                client.assert_not_called()

    def test_successful_intake_targets_only_lz_repo_and_records_scope(self):
        request = copy.deepcopy(self.request)
        request.pop("release")
        environment = {
            "BUILD_REPOSITORY_PROVIDER": "TfsGit",
            "BUILD_REPOSITORY_ID": self.config["intake_repository_id"],
            "BUILD_SOURCESDIRECTORY": str(ROOT.parents[3]),
            "REQUEST_JSON": json.dumps(request),
        }
        with patch.dict(os.environ, environment, clear=True), patch(
            "automation.validate"
        ), patch("automation.Client") as client, patch(
            "automation.assert_new_resources"
        ) as admission, patch(
            "automation.published_versions", return_value=["1.0.2"]
        ), patch(
            "automation.validate_registry_roots"
        ) as preflight:
            client.return_value.request_pr.return_value = {"pullRequestId": 5}
            intake(ROOT, self.config, self.inventory)
        admission.assert_called_once()
        preflight.assert_called_once()
        repository, appcode, changes = client.return_value.request_pr.call_args.args
        self.assertEqual(repository, self.config["intake_repository_id"])
        self.assertEqual(appcode, "demoapp")
        manifest = json.loads(
            next(
                value
                for path, value in changes.items()
                if path.endswith("manifests/demoapp.json")
            )
        )
        self.assertEqual(manifest["bootstrap_state"], bootstrap_scope(self.config))

    def test_intake_collision_cannot_open_pr(self):
        request = copy.deepcopy(self.request)
        request.pop("release")
        with patch.dict(
            os.environ,
            {
                "BUILD_REPOSITORY_PROVIDER": "TfsGit",
                "BUILD_REPOSITORY_ID": self.config["intake_repository_id"],
                "REQUEST_JSON": json.dumps(request),
            },
            clear=True,
        ), patch("automation.validate"), patch("automation.Client") as client, patch(
            "automation.assert_new_resources", side_effect=ValueError("already exists")
        ), patch(
            "automation.published_versions"
        ) as releases:
            with self.assertRaisesRegex(ValueError, "already exists"):
                intake(ROOT, self.config, self.inventory)
            releases.assert_not_called()
            client.return_value.request_pr.assert_not_called()

    def test_seed_wrong_workspace_slug_never_writes(self):
        for slug in (
            "",
            "another-org/compeer-spoke-self-service-bootstrap",
            "Compeer-Financial-Services/compeer-terraform-repo-workspace",
        ):
            environment = {
                "TFC_WORKSPACE_NAME": self.config["bootstrap_workspace"],
                "TFC_WORKSPACE_SLUG": slug,
                "TFC_RUN_ID": "run-fixture",
                "TFC_CONFIGURATION_VERSION_GIT_BRANCH": "main",
            }
            with self.subTest(slug=slug), patch.dict(
                os.environ, environment, clear=True
            ), patch("sys.argv", ["automation.py", "seed"]), patch(
                "automation.read", side_effect=[self.config, self.inventory]
            ), patch(
                "automation.verify", return_value={"applications": {}}
            ), patch(
                "automation.Client"
            ) as client:
                with self.assertRaisesRegex(ValueError, "dedicated"):
                    main()
                client.assert_not_called()

    def test_seed_exact_workspace_records_state_scope_and_identity(self):
        files = render(self.request, self.config)
        manifest = {"names": names(self.request, self.config)}
        environment = {
            "TFC_WORKSPACE_NAME": self.config["bootstrap_workspace"],
            "TFC_WORKSPACE_SLUG": f'{self.config["hcp_organization"]}/{self.config["bootstrap_workspace"]}',
            "TFC_RUN_ID": "run-fixture",
            "TFC_CONFIGURATION_VERSION_GIT_BRANCH": "main",
            "SPOKE_APP_CODE": "demoapp",
            "SPOKE_REQUEST_SHA256": digest(self.request),
            "SPOKE_REPOSITORY_ID": "new-repo-id",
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
                "name": manifest["names"]["repository"]
            }
            main()
        repository_id, repository_name, _, marker, project_id = (
            client.return_value.seed_existing.call_args.args
        )
        self.assertEqual(repository_id, "new-repo-id")
        self.assertEqual(repository_name, manifest["names"]["repository"])
        self.assertEqual(marker["bootstrap_state"], bootstrap_scope(self.config))
        self.assertEqual(project_id, self.config["ado_project_id"])


class AdmissionTests(unittest.TestCase):
    def setUp(self):
        self.request, self.config, _ = fixture()
        self.ado = Mock()
        self.ado.repo.return_value = None
        self.hcp = Mock()
        self.hcp.project_exists.return_value = False
        self.hcp.workspace_exists.return_value = False

    def test_new_names_checked_including_all_reserved_workspaces(self):
        assert_new_resources(self.request, self.config, self.ado, self.hcp)
        self.assertEqual(self.hcp.workspace_exists.call_count, 4)
        self.assertEqual(
            {call.args[1] for call in self.hcp.workspace_exists.call_args_list},
            set(names(self.request, self.config)["workspaces"].values()),
        )
        self.assertTrue(
            all(
                call[0] in ("project_exists", "workspace_exists")
                for call in self.hcp.mock_calls
            )
        )

    def test_existing_repository_not_adopted(self):
        self.ado.repo.return_value = {"id": "legacy"}
        with self.assertRaisesRegex(ValueError, "Repository already exists"):
            assert_new_resources(self.request, self.config, self.ado, self.hcp)
        self.hcp.project_exists.assert_not_called()

    def test_existing_project_not_adopted(self):
        self.hcp.project_exists.return_value = True
        with self.assertRaisesRegex(ValueError, "HCP project already exists"):
            assert_new_resources(self.request, self.config, self.ado, self.hcp)

    def test_each_existing_workspace_not_adopted(self):
        for index in range(4):
            with self.subTest(index=index):
                self.hcp.workspace_exists.side_effect = [False] * index + [True]
                with self.assertRaisesRegex(ValueError, "HCP workspace already exists"):
                    assert_new_resources(self.request, self.config, self.ado, self.hcp)

    def test_directory_failure_stops_admission(self):
        self.hcp.project_exists.side_effect = RuntimeError("directory unavailable")
        with self.assertRaises(RuntimeError):
            assert_new_resources(self.request, self.config, self.ado, self.hcp)

    def test_directory_token_required(self):
        with patch.dict(os.environ, {}, clear=True), self.assertRaises(KeyError):
            HcpDirectory()

    def test_ado_lookup_uses_name_and_only_get_404_is_missing(self):
        client = Client("org", "project", "fake")
        with patch.object(client, "call", return_value=None) as call:
            self.assertIsNone(client.repo("new repo"))
        call.assert_called_once_with(
            "git/repositories/new%20repo", allow_not_found=True
        )
        for status in (403, 404, 500):
            error = HTTPError("https://dev.azure.com", status, "test", {}, None)
            with self.subTest(status=status), patch("ado.urlopen", side_effect=error):
                if status == 404:
                    self.assertIsNone(client.repo("new"))
                else:
                    with self.assertRaises(RuntimeError):
                        client.repo("new")
            with patch("ado.urlopen", side_effect=error), self.assertRaises(
                RuntimeError
            ):
                client.call("git/repositories", "POST", {}, allow_not_found=True)

    def test_project_pagination_checks_all_pages_case_insensitively(self):
        directory = HcpDirectory("fake-token")
        with patch.object(
            directory,
            "get",
            side_effect=[
                {
                    "data": [{"attributes": {"name": "unrelated"}}],
                    "links": {"next": "/api/v2/projects?page=2"},
                },
                {"data": [{"attributes": {"name": "TARGET"}}]},
            ],
        ) as get:
            self.assertTrue(directory.project_exists("org", "target"))
            self.assertEqual(get.call_count, 2)

    def test_missing_pagination_link_fails_closed(self):
        directory = HcpDirectory("fake-token")
        with patch.object(
            directory,
            "get",
            return_value={
                "data": [],
                "meta": {"pagination": {"current-page": 1, "total-pages": 2}},
            },
        ), self.assertRaisesRegex(ValueError, "Incomplete"):
            directory.project_exists("org", "target")

    def test_completed_project_directory_allows_new_name(self):
        directory = HcpDirectory("fake-token")
        with patch.object(
            directory,
            "get",
            return_value={
                "data": [],
                "links": {"next": None},
                "meta": {"pagination": {"current-page": 1, "total-pages": 1}},
            },
        ):
            self.assertFalse(directory.project_exists("org", "target"))

    def test_pagination_never_sends_token_to_other_hosts(self):
        directory = HcpDirectory("fake-token")
        for path in (
            "https://evil.invalid/api/v2/projects",
            "http://app.terraform.io/api/v2/projects",
            "https://app.terraform.io/not-api",
            "//evil.invalid/api/v2/projects",
        ):
            with self.subTest(path=path), patch(
                "ownership.urlopen"
            ) as urlopen, self.assertRaisesRegex(ValueError, "Untrusted"):
                directory.get(path)
            urlopen.assert_not_called()

    def test_read_only_directory_uses_bearer_header(self):
        directory = HcpDirectory("fake-token")
        with patch("ownership.urlopen") as urlopen:
            urlopen.return_value.__enter__.return_value = io.StringIO('{"data": []}')
            directory.get("organizations/org/projects")
        request = urlopen.call_args.args[0]
        self.assertEqual(request.get_method(), "GET")
        self.assertEqual(request.get_header("Authorization"), "Bearer fake-token")

    def test_404_only_means_missing_when_explicitly_allowed(self):
        directory = HcpDirectory("fake-token")
        for status in (401, 403, 404, 500):
            error = HTTPError("https://app.terraform.io", status, "test", {}, None)
            with self.subTest(status=status), patch(
                "ownership.urlopen", side_effect=error
            ):
                if status == 404:
                    self.assertFalse(directory.workspace_exists("org", "new"))
                else:
                    with self.assertRaisesRegex(RuntimeError, str(status)):
                        directory.workspace_exists("org", "new")
            with patch("ownership.urlopen", side_effect=error), self.assertRaises(
                RuntimeError
            ):
                directory.get("organizations/org/projects")

    def test_network_failure_is_sanitized_and_fail_closed(self):
        with patch(
            "ownership.urlopen", side_effect=URLError("secret")
        ), self.assertRaisesRegex(RuntimeError, "unavailable") as caught:
            HcpDirectory("fake-token").get("organizations/org/projects")
        self.assertNotIn("secret", str(caught.exception))


if __name__ == "__main__":
    unittest.main()
