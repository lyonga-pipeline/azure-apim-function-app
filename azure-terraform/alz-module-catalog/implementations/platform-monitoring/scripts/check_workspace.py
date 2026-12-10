#!/usr/bin/env python3
"""External, read-only workspace canary. Run outside the workspace being monitored."""
import argparse
import json
import subprocess
import time
from datetime import datetime, timezone
from validate_monitoring import az_json


def validate(workspace_id, runner=az_json):
    started = time.monotonic()
    try:
        rows = runner(["monitor", "log-analytics", "query", "--workspace", workspace_id,
                       "--analytics-query", "union isfuzzy=true Heartbeat,Perf,Event,Syslog,SecurityEvent,AzureActivity | where TimeGenerated > ago(15m) | summarize Recent=count()",
                       "--timespan", "PT15M"])
        healthy = bool(rows) and int(rows[0]["Recent"]) > 0
    except (RuntimeError, KeyError, ValueError, TypeError, subprocess.TimeoutExpired):
        healthy = False
    return {"checked_at_utc": datetime.now(timezone.utc).isoformat(), "passed": healthy,
            "end_to_end_seconds": round(time.monotonic() - started, 3)}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("workspace_id")
    result = validate(parser.parse_args().workspace_id)
    print(json.dumps(result))
    raise SystemExit(0 if result["passed"] else 1)
