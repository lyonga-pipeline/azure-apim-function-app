"""Validate the actual pinned private module before a request PR is opened.

Only the backend is omitted in temporary copies. Module source/version are never
rewritten here. Init/validate do not plan or apply Azure resources.
"""

import json
import os
from pathlib import Path
import subprocess
import tempfile

from vending import require


def validate_registry_roots(files):
    version = subprocess.run(
        ["terraform", "version", "-json"],
        check=True,
        capture_output=True,
        text=True,
    )
    require(
        json.loads(version.stdout)["terraform_version"] == "1.11.4",
        "Intake agent requires Terraform 1.11.4",
    )
    environment = {
        key: value
        for key, value in os.environ.items()
        if not key.startswith(("SYSTEM_", "ARM_", "TFC_AZURE_"))
        and key
        not in (
            "TFE_TOKEN",
            "HCP_DIRECTORY_TOKEN",
            "AZURE_DEVOPS_EXT_PAT",
            "REQUEST_JSON",
            "APPLICATION_JSON",
            "APPLICATION_INFRASTRUCTURE_JSON",
        )
    }
    environment["TF_TOKEN_app_terraform_io"] = os.environ["TFE_TOKEN"]
    environment["TF_IN_AUTOMATION"] = "true"
    with tempfile.TemporaryDirectory(prefix="spoke-registry-preflight-") as folder:
        root = Path(folder)
        for path, content in files.items():
            if path.endswith(("/backend.tf", "/backend.tf.json")):
                continue
            target = root / path
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text(content)
        consumers = sorted(
            {
                main.parent
                for main in [*root.rglob("main.tf"), *root.rglob("main.tf.json")]
            }
        )
        for directory in consumers:
            for args in (
                ["init", "-backend=false", "-input=false", "-no-color"],
                ["validate", "-no-color"],
            ):
                subprocess.run(
                    ["terraform", *args],
                    cwd=directory,
                    env=environment,
                    check=True,
                )
        # Publish only nonsecret provider checksums with the reviewed roots.
        for directory in consumers:
            lock = directory / ".terraform.lock.hcl"
            if lock.is_file():
                files[lock.relative_to(root).as_posix()] = lock.read_text()
