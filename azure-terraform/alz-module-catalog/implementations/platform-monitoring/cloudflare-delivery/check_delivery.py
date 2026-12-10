#!/usr/bin/env python3
"""Read Logpush runtime health. Run every five minutes in the approved monitoring runner."""
import argparse
import json
import os
import re
import time
from datetime import datetime, timezone
from urllib.error import HTTPError, URLError
from urllib.request import HTTPRedirectHandler, Request, build_opener


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def cloudflare_get(path):
    token = os.environ["CLOUDFLARE_API_TOKEN"]
    request = Request("https://api.cloudflare.com/client/v4/" + path,
                      headers={"Authorization": "Bearer " + token, "Accept": "application/json"})
    for attempt in range(4):
        try:
            with build_opener(NoRedirect).open(request, timeout=30) as response:
                data = json.load(response)
            if not data.get("success"):
                raise RuntimeError("Cloudflare health read unsuccessful")
            return data["result"]
        except HTTPError as error:
            if error.code not in (429, 500, 502, 503, 504) or attempt == 3:
                raise RuntimeError("Cloudflare health read failed") from None
        except URLError:
            if attempt == 3:
                raise RuntimeError("Cloudflare health read failed") from None
        time.sleep(2 ** attempt)
    raise RuntimeError("Cloudflare health read exhausted retries")


def validate(inventory, getter=cloudflare_get, now=None):
    now = now or datetime.now(timezone.utc)
    checks = []
    for key, item in inventory.items():
        if not item["enabled"]:
            continue
        if item["scope_type"] not in ("accounts", "zones") or not re.fullmatch(r"[a-fA-F0-9]{32}", item["scope_id"]) or not str(item["id"]).isdigit():
            raise ValueError("Invalid Logpush resource metadata")
        try:
            job = getter(f"{item['scope_type']}/{item['scope_id']}/logpush/jobs/{item['id']}")
            recent = False
            if job.get("last_complete"):
                completed = datetime.fromisoformat(job["last_complete"].replace("Z", "+00:00"))
                recent = 0 <= (now - completed).total_seconds() <= 1800
            healthy = bool(job.get("enabled")) and not job.get("last_error") and not job.get("error_message")
            healthy = healthy and (recent or not item["require_recent_delivery"])
        except (RuntimeError, KeyError, ValueError, TypeError):
            healthy = False
        checks.append({"job": key, "healthy": bool(healthy)})
    # A disabled rollout is not proof of working delivery.
    return {"checked_at_utc": now.isoformat(), "passed": bool(checks) and all(check["healthy"] for check in checks), "checks": checks}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("inventory")
    args = parser.parse_args()
    with open(args.inventory, encoding="utf-8") as handle:
        result = validate(json.load(handle))
    print(json.dumps(result, indent=2))
    raise SystemExit(0 if result["passed"] else 1)
