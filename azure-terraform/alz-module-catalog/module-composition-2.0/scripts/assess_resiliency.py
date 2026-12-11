"""Lint a workload recovery review record offline; never certify live recovery."""

import argparse
import json
import math
from datetime import date
from pathlib import Path

BASE = Path(__file__).resolve().parents[1]
CATALOG = BASE / "resiliency/catalog.json"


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
    return catalog


def template(catalog):
    return {
        "schema_version": "1.0.0",
        "workload": "",
        "environment": "",
        "business_tier": "",
        "approved_targets": {
            "rto_seconds": None,
            "rpo_seconds": None,
            "approved_by": "",
            "approval_reference": "",
        },
        "failure_scopes": ["zone", "region", "data_corruption"],
        "failback_runbook_reference": "",
        "recovery_control_plane_reference": "",
        "security_review_reference": "",
        "components": [
            {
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
                    }
                    for q in catalog["questions"]
                },
            }
        ],
        "external_dependencies": [],
        "recovery_tests": [],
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
    require(record.get("schema_version") == "1.0.0", "Unsupported schema_version")
    for field in (
        "workload",
        "environment",
        "business_tier",
        "failback_runbook_reference",
        "recovery_control_plane_reference",
        "security_review_reference",
    ):
        require(populated(record.get(field)), f"Missing {field}")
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
    for index, component in enumerate(components):
        label = f"components[{index}]"
        if not isinstance(component, dict):
            issues.append(f"{label} must be an object")
            continue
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
    return {
        "record_status": "incomplete" if issues else "complete_for_human_review",
        "issues": issues,
        "live_verification_performed_by_tool": False,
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
