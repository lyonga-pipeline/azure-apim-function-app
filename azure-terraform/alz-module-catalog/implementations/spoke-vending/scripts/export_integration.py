"""Package the generator for Compeer's existing bootstrap checkout, without a second state."""

import argparse
from pathlib import Path
import shutil

from vending import BLUEPRINT, ROOT, require


def export(destination):
    destination = Path(destination).resolve()
    require(
        (destination / "vending.tf").is_file(),
        "Install the reviewed bootstrap integration first",
    )
    target = destination / "spoke-vending"
    # Never clobber operational configuration or approved request history.
    for folder in ("config", "examples", "scripts", "tests", "pipelines"):
        for source in (ROOT / folder).glob("*"):
            if not source.is_file() or source.name in (
                "export_integration.py",
                "verify_generated.py",
            ):
                continue
            output = target / folder / source.name
            output.parent.mkdir(parents=True, exist_ok=True)
            if folder == "config" and not source.name.endswith(".example.json"):
                continue
            content = source.read_text().replace(
                "azure-terraform/alz-module-catalog/implementations/spoke-vending/",
                "spoke-vending/",
            )
            output.write_text(content)
    for folder in ("requests", "manifests", "bundles", "contracts"):
        (target / folder).mkdir(parents=True, exist_ok=True)
    for folder in ("requests", "manifests", "bundles"):
        (target / folder / ".gitkeep").touch()
    shutil.copyfile(
        BLUEPRINT / "variables.tf", target / "contracts/blueprint-variables.tf"
    )
    shutil.copyfile(ROOT / "README.md", target / "README.md")
    shutil.copyfile(ROOT / ".gitignore", target / ".gitignore")
    print(
        f"Exported spoke intake/generator to {target}; no credentials, requests or state copied"
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("bootstrap_checkout", type=Path)
    export(parser.parse_args().bootstrap_checkout)
