"""Convert the Azure Pipelines Run form into a request without shell interpolation."""

import json
import os
import subprocess
import sys
from pathlib import Path

from vending import ENVIRONMENTS, parse_json, require


def main():
    request = parse_json(os.environ["APPLICATION_JSON"])
    require(
        "environments" not in request and "release" not in request,
        "Form selects environments and platform selects release",
    )
    request["environments"] = {}
    for env in ENVIRONMENTS:
        if os.environ[f"{env.upper()}_SELECTED"].lower() == "true":
            request["environments"][env] = parse_json(
                os.environ[f"{env.upper()}_NETWORK"]
            )
    environment = dict(os.environ, REQUEST_JSON=json.dumps(request))
    subprocess.run(
        [sys.executable, str(Path(__file__).with_name("automation.py")), "intake"],
        env=environment,
        check=True,
    )


if __name__ == "__main__":
    main()
