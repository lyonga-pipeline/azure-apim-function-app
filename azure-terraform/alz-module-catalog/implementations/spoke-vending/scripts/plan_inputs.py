"""Read-only Terraform external-data protocol; no network, subprocesses or writes."""

import json
from pathlib import Path
import sys

from automation import verify
from vending import bootstrap_scope, parse_json, read, require


def main():
    query = parse_json(sys.stdin.read())
    root = Path(query["root"]).resolve()
    require(len(query["input_digest"]) == 64, "Invalid plan input digest")
    config = read(root / "config/platform.json")
    verify(
        root,
        config,
        read(root / "config/ipam.json"),
        check_published=False,
    )
    scope = bootstrap_scope(config)
    print(
        json.dumps(
            {
                "verified": "true",
                "input_digest": query["input_digest"],
                "bootstrap_workspace": scope["workspace"],
                "organization": scope["organization"],
            }
        )
    )


if __name__ == "__main__":
    try:
        main()
    except (ValueError, KeyError, TypeError, OSError, RuntimeError):
        sys.exit(
            "Spoke inputs failed plan-time validation; run automation.py verify for details. No resources were applied."
        )
