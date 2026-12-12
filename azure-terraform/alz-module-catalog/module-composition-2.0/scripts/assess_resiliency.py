"""Lint a workload recovery review record offline; never certify live recovery."""

import argparse
import json
import math
from datetime import date
from pathlib import Path

BASE = Path(__file__).resolve().parents[1]
CATALOG = BASE / "resiliency/catalog.json"
RECORD_VERSION = "1.1.0"


def load_catalog():
    catalog = json.loads(CATALOG.read_text())
    assert len(catalog["patterns"]) == 11
    assert {q["id"] for q in catalog["questions"]} == {
        "R01",
        "R02",
        "R03",
        "T01",
        "T02",
        "T03",
        "T04",
        "P01",
        "P02",
        "P03",
        "F01",
        "F02",
        "F03",
    }
    for pattern in catalog["patterns"]:
        assert pattern["live_recovery_verified"] is False
        assert pattern["rto_guarantee_seconds"] is None
        assert pattern["rpo_guarantee_seconds"] is None
        assert all(s in catalog["sources"] for s in pattern["source_ids"])
        assert all((BASE / p).exists() for p in pattern["code_references"])
    questions = {q["id"] for q in catalog["questions"]}
    assert {t["id"] for t in catalog["criticality_tiers"]} == {
        "tier-0", "tier-1", "tier-2", "tier-3"
    }
    for tier in catalog["criticality_tiers"]:
        assert set(tier["mandatory_question_ids"]) <= questions
    assert {p["id"] for p in catalog["patterns"]} == {
        row["pattern"] for row in catalog["capability_matrix"]
    }
    return catalog


def template(catalog):
    return {
        "schema_version": RECORD_VERSION,
        "workload": "",
        "environment": "",
        "business_tier": "",
        "tier_selection": {"rationale": "", "approved_by": "", "approval_reference": ""},
        "approved_targets": {
            "rto_seconds": None,
            "rpo_seconds": None,
            "approved_by": "",
            "approval_reference": "",
        },
        "failure_scopes": ["zone", "region", "data_corruption"],
        "failback_runbook_reference": "",
        "recovery_control_plane": {
            field: "" for field in (
                "hcp_terraform_reference", "pipeline_reference", "runner_and_network_reference",
                "state_and_artifact_access_reference", "identity_and_break_glass_reference",
                "outage_fallback_reference", "failed_region_unavailable_test_reference", "owner",
            )
        },
        "transaction_recovery": {
            "business_transaction": "", "component_ids": [],
            "external_dependency_services": [], "commit_and_reconciliation_reference": "",
            "evidence_reference": "", "owner": "",
        },
        "security_review_reference": "",
        "components": [
            {
                "id": "component-1",
                "pattern": "resource-services",
                "owner": "",
                "sku": "",
                "primary_region": "",
                "pinned_module_reference": "",
                "answers": {
                    q["id"]: {
                        "status": "open",
                        "answer": "",
                        "evidence_reference": "",
                        "owner": "",
                        "not_applicable_approval_reference": "",
                    }
                    for q in catalog["questions"]
                },
            }
        ],
        "external_dependencies": [],
        "recovery_tests": [
            {
                "scope": scope, "rto_seconds": None, "rpo_seconds": None,
                "report_reference": "", "transaction_evidence_reference": "",
                "tested_on": "", "failback_verified": False,
                "post_failover_protection": {
                    "actual_redundancy": "", "backup_and_retention_state": "",
                    "reprotection_status": "open", "reprotection_reference": "", "owner": "",
                    "risk_acceptance_reference": "", "reprotection_due_on": "",
                },
            } for scope in ("zone", "region", "data_corruption")
        ],
    }


def populated(value):
    return isinstance(value, str) and bool(value.strip())


def number(value, minimum):
    try:
        return type(value) in (int, float) and math.isfinite(value) and value >= minimum
    except OverflowError:
        return False


def iso_date(value):
    try:
        return isinstance(value, str) and date.fromisoformat(value).isoformat() == value
    except ValueError:
        return False


def assess(record, catalog):
    issues = []

    def require(condition, message):
        if not condition:
            issues.append(message)

    if not isinstance(record, dict):
        return {
            "record_status": "incomplete",
            "issues": ["Record must be an object"],
            "live_verification_performed_by_tool": False,
        }
    require(
        record.get("schema_version") == RECORD_VERSION,
        f"Review record requires schema_version {RECORD_VERSION}; migrate older records using --template",
    )
    for field in (
        "workload",
        "environment",
        "business_tier",
        "failback_runbook_reference",
        "security_review_reference",
    ):
        require(populated(record.get(field)), f"Missing {field}")
    tiers = {tier["id"]: tier for tier in catalog["criticality_tiers"]}
    tier_id = record.get("business_tier")
    selected_tier = tiers.get(tier_id) if isinstance(tier_id, str) else None
    require(selected_tier is not None, "business_tier must name tier-0, tier-1, tier-2 or tier-3")
    mandatory = set(selected_tier["mandatory_question_ids"]) if selected_tier else set()
    tier_selection = record.get("tier_selection")
    tier_selection = tier_selection if isinstance(tier_selection, dict) else {}
    for field in ("rationale", "approved_by", "approval_reference"):
        require(populated(tier_selection.get(field)), f"Missing tier_selection.{field}")
    control = record.get("recovery_control_plane")
    control = control if isinstance(control, dict) else {}
    for field in template(catalog)["recovery_control_plane"]:
        require(populated(control.get(field)), f"Missing recovery_control_plane.{field}")
    targets = record.get("approved_targets")
    targets = targets if isinstance(targets, dict) else {}
    for field, minimum in (("rto_seconds", 1), ("rpo_seconds", 0)):
        require(
            number(targets.get(field), minimum), f"Invalid approved_targets.{field}"
        )
    for field in ("approved_by", "approval_reference"):
        require(populated(targets.get(field)), f"Missing approved_targets.{field}")
    scopes = record.get("failure_scopes")
    scopes = scopes if isinstance(scopes, list) else []
    require(
        bool(scopes) and all(populated(s) for s in scopes), "Name each failure scope"
    )
    require(
        len({s for s in scopes if isinstance(s, str)}) == len(scopes),
        "Failure scopes must be unique strings",
    )
    components = record.get("components")
    components = components if isinstance(components, list) else []
    require(bool(components), "At least one assessed component is required")
    patterns = {p["id"] for p in catalog["patterns"]}
    component_ids = []
    for index, component in enumerate(components):
        label = f"components[{index}]"
        if not isinstance(component, dict):
            issues.append(f"{label} must be an object")
            continue
        component_id = component.get("id")
        require(populated(component_id), f"{label}: missing id")
        if populated(component_id):
            component_ids.append(component_id)
        pattern = component.get("pattern")
        require(
            isinstance(pattern, str) and pattern in patterns,
            f"{label}: unsupported pattern",
        )
        for field in ("owner", "sku", "primary_region", "pinned_module_reference"):
            require(populated(component.get(field)), f"{label}: missing {field}")
        answers = component.get("answers")
        answers = answers if isinstance(answers, dict) else {}
        for question in catalog["questions"]:
            key = question["id"]
            answer = answers.get(key)
            answer = answer if isinstance(answer, dict) else {}
            require(
                answer.get("status") in ("answered", "not_applicable"),
                f"{label}.{key}: unresolved answer",
            )
            for field in ("answer", "evidence_reference", "owner"):
                require(populated(answer.get(field)), f"{label}.{key}: missing {field}")
            if key in mandatory and answer.get("status") == "not_applicable":
                require(
                    populated(answer.get("not_applicable_approval_reference")),
                    f"{label}.{key}: mandatory-question N/A needs an approval reference",
                )
    require(len(set(component_ids)) == len(component_ids), "Component IDs must be unique")
    external = record.get("external_dependencies")
    require(
        isinstance(external, list), "external_dependencies must be an explicit list"
    )
    for index, dependency in enumerate(external if isinstance(external, list) else []):
        dependency = dependency if isinstance(dependency, dict) else {}
        for field in ("service", "owner", "assessment_reference"):
            require(
                populated(dependency.get(field)),
                f"external_dependencies[{index}]: missing {field}",
            )
    transaction = record.get("transaction_recovery")
    transaction = transaction if isinstance(transaction, dict) else {}
    for field in ("business_transaction", "commit_and_reconciliation_reference", "evidence_reference", "owner"):
        require(populated(transaction.get(field)), f"Missing transaction_recovery.{field}")
    transaction_ids = transaction.get("component_ids")
    require(
        isinstance(transaction_ids, list) and bool(transaction_ids)
        and all(populated(value) for value in transaction_ids)
        and len(set(value for value in transaction_ids if isinstance(value, str))) == len(transaction_ids)
        and set(value for value in transaction_ids if isinstance(value, str)) == set(component_ids),
        "transaction_recovery.component_ids must account for all assessed components once",
    )
    services = transaction.get("external_dependency_services")
    external_services = [d.get("service") for d in external if isinstance(d, dict)] if isinstance(external, list) else []
    require(
        isinstance(services, list) and all(populated(value) for value in services)
        and len(set(value for value in services if isinstance(value, str))) == len(services)
        and set(value for value in services if isinstance(value, str)) == {value for value in external_services if populated(value)},
        "transaction_recovery.external_dependency_services must account for all external dependencies",
    )
    tests = record.get("recovery_tests")
    tests = tests if isinstance(tests, list) else []
    for scope in scopes:
        candidates = [
            t for t in tests if isinstance(t, dict) and t.get("scope") == scope
        ]
        require(bool(candidates), f"Missing recovery drill for {scope}")
        for test in candidates:
            require(
                populated(test.get("report_reference")),
                f"{scope}: missing drill report",
            )
            require(populated(test.get("transaction_evidence_reference")), f"{scope}: missing end-to-end transaction evidence")
            require(
                iso_date(test.get("tested_on")),
                f"{scope}: drill date must be YYYY-MM-DD",
            )
            require(
                test.get("failback_verified") is True, f"{scope}: failback not recorded"
            )
            for field in ("rto_seconds", "rpo_seconds"):
                measured, target = test.get(field), targets.get(field)
                require(number(measured, 0), f"{scope}: invalid measured {field}")
                if number(measured, 0) and number(target, 0):
                    require(
                        measured <= target,
                        f"{scope}: measured {field} exceeds approved target",
                    )
            protection = test.get("post_failover_protection")
            protection = protection if isinstance(protection, dict) else {}
            for field in ("actual_redundancy", "backup_and_retention_state", "reprotection_reference", "owner"):
                require(populated(protection.get(field)), f"{scope}: missing post_failover_protection.{field}")
            status = protection.get("reprotection_status")
            require(status in ("restored", "accepted_degraded"), f"{scope}: post-failover protection unresolved")
            if status == "accepted_degraded":
                require(populated(protection.get("risk_acceptance_reference")), f"{scope}: degraded protection needs risk acceptance")
                due = protection.get("reprotection_due_on")
                require(iso_date(due), f"{scope}: degraded protection needs a reprotection deadline")
                if iso_date(due) and iso_date(test.get("tested_on")):
                    require(due >= test["tested_on"], f"{scope}: reprotection deadline precedes drill")
    return {
        "record_status": "incomplete" if issues else "complete_for_human_review",
        "issues": issues,
        "live_verification_performed_by_tool": False,
        "tier_policy_status": "Proposed profiles; illustrative planning bands are not enforced as approved policy or guarantees.",
        "limitation": "Evidence references and recorded measurements require human verification; this is not production certification.",
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("record", nargs="?", type=Path)
    parser.add_argument("--template", action="store_true")
    args = parser.parse_args()
    catalog = load_catalog()
    if args.template:
        print(json.dumps(template(catalog), indent=2))
        return 0
    if args.record is None:
        parser.error("provide a review record or --template")
    try:
        result = assess(json.loads(args.record.read_text()), catalog)
    except (OSError, ValueError) as error:
        parser.error(str(error))
    print(json.dumps(result, indent=2))
    return 1 if result["issues"] else 0


if __name__ == "__main__":
    raise SystemExit(main())
