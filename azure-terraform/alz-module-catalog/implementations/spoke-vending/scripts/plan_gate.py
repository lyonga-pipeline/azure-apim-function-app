"""Never delete or replace foundation bootstrap resources through normal vending."""

import json
import sys


plan = json.load(sys.stdin)
blocked = [
    r["address"]
    for r in plan.get("resource_changes", [])
    if "delete" in r["change"]["actions"]
]
if blocked:
    sys.exit("Refusing deletes/replacements: " + ", ".join(blocked))
print("Bootstrap plan contains no deletes or replacements")
