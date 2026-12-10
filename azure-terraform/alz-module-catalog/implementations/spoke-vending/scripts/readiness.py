"""Offline readiness audit. Never treats local tests or configuration as live evidence."""

import argparse
import datetime as dt
import json
from pathlib import Path

from automation import verify
from vending import ROOT, read


def audit(root):
    root = Path(root)
    checks = []
    values = {}
    for name in ("platform", "ipam"):
        path = root / "config" / f"{name}.json"
        try:
            values[name] = read(path)
            checks.append({"check": f"{name}_configuration", "status": "passed"})
        except (OSError, ValueError):
            checks.append(
                {
                    "check": f"{name}_configuration",
                    "status": "blocked",
                    "action": f"Provide reviewed config/{name}.json; examples are not live configuration.",
                }
            )
    if len(values) == 2:
        try:
            if not values["platform"].get("blueprint_contract_verified"):
                raise ValueError("Private blueprint contract has not been verified")
            result = verify(
                root, values["platform"], values["ipam"], check_published=False
            )
            if not result["applications"]:
                raise ValueError("No approved pilot request exists")
            checks.append(
                {"check": "request_and_bundle_validation", "status": "passed"}
            )
        except (OSError, ValueError, KeyError, TypeError):
            checks.append(
                {
                    "check": "request_and_bundle_validation",
                    "status": "blocked",
                    "action": "Verify the private module, refresh IPAM and validate an approved pilot request through intake.",
                }
            )
    external = [
        {
            "check": "private_registry_1_0_2",
            "status": "not_verified",
            "owner": "platform",
            "evidence": "Real pinned module init/validate; local-source tests are insufficient.",
        },
        {
            "check": "optional_application_infrastructure",
            "status": "not_verified",
            "owner": "application/platform/IAM",
            "evidence": "If selected: published pinned 2.0 pattern, two distinct repos/eight states in one HCP project, app/environment/phase-scoped principals, workspace-only app-team grants, approved foundation_contract, HCP agent 1.12+ credential-file injection for AzureRM/AzAPI, app pilot and no-change second plan. Not applicable when the option is off.",
        },
        {
            "check": "bootstrap_and_branch_controls",
            "status": "not_verified",
            "owner": "platform/ADO administrators",
            "evidence": "Dedicated compeer-spoke-self-service-bootstrap state with no imports/migrations; protected LZ Azure Repos intake/validation, variable-group isolation, no ordinary direct push or bypass, full-package VCS triggers and fresh approved plan for new resources only.",
        },
        {
            "check": "IAM_and_inherited_access",
            "status": "not_verified",
            "owner": "central IAM",
            "evidence": "Exact phase subjects and scoped permissions from platform-handoff.json; audit global variable sets and inherited HCP teams.",
        },
        {
            "check": "network_and_DNS",
            "status": "not_verified",
            "owner": "central connectivity",
            "evidence": "Current authoritative IPAM reservation, DNS/private resolution, central attachment, symmetric routing and diagnostic delivery.",
        },
        {
            "check": "pilot_and_idempotency",
            "status": "not_verified",
            "owner": "platform",
            "evidence": "Request/PR/bootstrap/spoke apply evidence, failure retry without overwrites, blocked negative policy tests, no-change second plan.",
        },
    ]
    return {
        "schema_version": 1,
        "observed_at": dt.datetime.now(dt.timezone.utc).isoformat(),
        "mode": "offline_no_remote_changes",
        "local_validation": (
            "passed"
            if all(check["status"] == "passed" for check in checks)
            else "blocked"
        ),
        "rollout_ready": False,
        "local_checks": checks,
        "live_gates": external,
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", type=Path, default=ROOT)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    report = audit(args.root)
    content = json.dumps(report, indent=2) + "\n"
    if args.output:
        args.output.write_text(content)
    print(content, end="")
    raise SystemExit(2 if not report["rollout_ready"] else 0)
