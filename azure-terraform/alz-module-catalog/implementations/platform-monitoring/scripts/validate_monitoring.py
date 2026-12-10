#!/usr/bin/env python3
"""Read-only validation using the agent's Azure CLI identity. Emit metadata only."""
import argparse
import json
import re
import subprocess
from datetime import datetime, timezone


def az_json(arguments):
    result = subprocess.run(
        ["az", *arguments, "--only-show-errors", "--output", "json"],
        capture_output=True, text=True, timeout=180, check=False,
    )
    if result.returncode:
        # Azure errors can echo queries or tenant details. Do not include them in evidence.
        raise RuntimeError("Azure read failed; check access, table existence and network connectivity")
    return json.loads(result.stdout)


def query_count(workspace_id, query, runner):
    rows = runner(["monitor", "log-analytics", "query", "--workspace", workspace_id,
                   "--analytics-query", query, "--timespan", "P2D"])
    return int(rows[0]["Records"]) if rows else 0


def validate(inventory, runner=az_json):
    evidence = []

    def check(name, operation):
        try:
            passed, detail = operation()
            evidence.append({"check": name, "passed": bool(passed), "detail": detail})
        except (RuntimeError, KeyError, ValueError, TypeError, subprocess.TimeoutExpired):
            evidence.append({"check": name, "passed": False, "detail": "Read/query failed; inspect access and prerequisites securely"})

    workspace = inventory["workspace_id"]
    for key, agent in inventory.get("agents", {}).items():
        for table in agent["expected_tables"]:
            if not re.fullmatch(r"[A-Za-z][A-Za-z0-9_]*", table):
                raise ValueError("Invalid table identifier")
            query = (f"{table} | where TimeGenerated > ago(30m) "
                     f"and tolower(_ResourceId) == {json.dumps(agent['virtual_machine_id'].lower())} "
                     "| summarize Records=count()")
            check(f"{key}/{table}", lambda q=query: (
                query_count(workspace, q, runner) > 0, "Recent VM-scoped telemetry required"))
        for counter in agent.get("expected_perf_counters", []):
            query = ("Perf | where TimeGenerated > ago(30m) "
                     f"and tolower(_ResourceId) == {json.dumps(agent['virtual_machine_id'].lower())} "
                     f"and CounterName == {json.dumps(counter)} | summarize Records=count()")
            check(f"{key}/counter/{counter}", lambda q=query: (
                query_count(workspace, q, runner) > 0, "Required guest performance counter is arriving"))

    for key, source in inventory.get("expected_sources", {}).items():
        if not re.fullmatch(r"[A-Za-z][A-Za-z0-9_]*", source["table"]):
            raise ValueError("Invalid source table")
        where = ""
        if source.get("field"):
            if not re.fullmatch(r"[A-Za-z][A-Za-z0-9_]*", source["field"]):
                raise ValueError("Invalid source field")
            where = f"| where tostring({source['field']}) == {json.dumps(source['value'])} "
        query = (f"{source['table']} | where TimeGenerated > ago({int(source['silence_minutes'])}m) "
                 f"{where}| summarize Records=count()")
        check(f"source/{key}", lambda q=query: (
            query_count(workspace, q, runner) > 0, "Source has recent data"))

    for key, resource_id in inventory.get("flow_log_ids", {}).items():
        def flow_check(rid=resource_id):
            data = runner(["rest", "--method", "get", "--url", f"https://management.azure.com{rid}?api-version=2024-05-01"])
            props = data["properties"]
            target = props.get("targetResourceId", "").lower()
            analytics = props.get("flowAnalyticsConfiguration", {}).get("networkWatcherFlowAnalyticsConfiguration", {})
            return (props.get("enabled") and "/virtualnetworks/" in target and analytics.get("enabled"),
                    "VNet flow log and Traffic Analytics enabled; validate real flow arrival separately")
        check(f"flow/{key}", flow_check)

    for key, resource_id in inventory.get("connection_monitor_ids", {}).items():
        def path_check(rid=resource_id):
            data = runner(["monitor", "metrics", "list", "--resource", rid,
                           "--metric", "ChecksFailedPercent", "--aggregation", "Average",
                           "--interval", "PT1M", "--offset", "15m"])
            samples = [sample["average"] for metric in data.get("value", [])
                       for series in metric.get("timeseries", [])
                       for sample in series.get("data", []) if sample.get("average") is not None]
            threshold = inventory.get("connection_thresholds", {}).get(key, 10)
            return (bool(samples) and max(samples) <= threshold, "Recent path samples present and within failure threshold")
        check(f"path/{key}", path_check)

    # Parse every deployed alert query against actual tables, but emit no returned records.
    for key, query in inventory.get("alert_queries", {}).items():
        def query_check(q=query):
            runner(["monitor", "log-analytics", "query", "--workspace", workspace,
                    "--analytics-query", q.rstrip("; \r\n") + "\n| count", "--timespan", "P2D"])
            return True, "Alert KQL executed successfully"
        check(f"query/{key}", query_check)

    return {
        "validated_at_utc": datetime.now(timezone.utc).isoformat(),
        "passed": bool(evidence) and all(item["passed"] for item in evidence),
        "checks": evidence,
        "manual_gates": ["Action-group test reaches on-call and ticket queue", "Traffic Analytics contains actual target-VNet flows", "Defender portal confirms sensor health", "Collection and retention approvals recorded"],
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("inventory", help="JSON from terraform output -json validation_inventory")
    args = parser.parse_args()
    with open(args.inventory, encoding="utf-8") as handle:
        inventory = json.load(handle)
    result = validate(inventory)
    print(json.dumps(result, indent=2))
    return 0 if result["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
