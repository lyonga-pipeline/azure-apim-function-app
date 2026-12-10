"""Validate all generated root interfaces against local blueprint source, never Azure.

Only temporary test copies replace the private registry pin with the catalogue
source. This is not a fallback supported by the vending deployment workflow.
"""

import json
import os
from pathlib import Path
import re
import subprocess
import tempfile

from test_vending import ROOT, fixture
from vending import render

BLUEPRINT = ROOT.parents[1] / "patterns/terraform-azurerm-compeer-spoke-landing-zone"


def run(*args, cwd):
    subprocess.run(["terraform", *args], cwd=cwd, check=True)


request, config, _ = fixture()
original = request["environments"]["dev"]
request["environments"] = {}
for i, env in enumerate(("dev", "test", "uat", "prod")):
    spec = json.loads(json.dumps(original))
    spec["address_space"] = [f"10.200.{i}.0/24"]
    spec["subnets"]["application"]["address_prefixes"] = [f"10.200.{i}.0/26"]
    spec["subnets"]["private_endpoints"]["address_prefixes"] = [f"10.200.{i}.64/27"]
    request["environments"][env] = spec

with tempfile.TemporaryDirectory(prefix="spoke-vending-generated-") as folder:
    destination = Path(folder).resolve()
    for path, content in render(request, config).items():
        file = destination / path
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(content)
    for env in request["environments"]:
        root = destination / "environments" / env
        main = root / "main.tf"
        run("fmt", "-check", cwd=root)
        content = re.sub(
            r"  source\s*= .*\n",
            "  source = " + json.dumps(os.path.relpath(BLUEPRINT, root)) + "\n",
            main.read_text(),
        )
        main.write_text(re.sub(r"  version\s*= .*\n", "", content))
        (root / "backend.tf").unlink()
        (root / "tests").mkdir()
        (root / "tests/root.tftest.hcl").write_text(
            'mock_provider "azurerm" {\n  mock_data "azurerm_client_config" {\n    defaults = {\n      subscription_id = "00000000-0000-4000-8000-000000000002"\n      tenant_id = "00000000-0000-4000-8000-000000000001"\n    }\n  }\n}\nrun "generated_root_plan" {\n  command = plan\n  assert {\n    condition = output.context.environment == "'
            + env
            + '"\n    error_message = "Root must remain bound to its requested environment."\n  }\n}\n'
        )
        run("fmt", cwd=root)
        run("init", "-backend=false", "-input=false", "-no-color", cwd=root)
        run("validate", "-no-color", cwd=root)
        run("test", "-no-color", cwd=root)
print(
    "Four generated root interface/mock plans passed; private registry publication still requires a client pilot"
)
