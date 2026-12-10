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
        "environments" not in request
        and "release" not in request
        and "application_infrastructure" not in request,
        "Form selects environments and platform selects release",
    )
    request["environments"] = {}
    for env in ENVIRONMENTS:
        if os.environ[f"{env.upper()}_SELECTED"].lower() == "true":
            request["environments"][env] = parse_json(
                os.environ[f"{env.upper()}_NETWORK"]
            )
    include_application = os.environ.get(
        "INCLUDE_APPLICATION_INFRASTRUCTURE", "false"
    ).lower()
    require(
        include_application in ("true", "false"),
        "Application infrastructure selection must be boolean",
    )
    if include_application == "true":
        option = parse_json(os.environ["APPLICATION_INFRASTRUCTURE_JSON"])
        require(
            "enabled" not in option and "release" not in option,
            "Form owns selection; automation owns pattern release",
        )
        request["application_infrastructure"] = {"enabled": True, **option}
    else:
        require(
            parse_json(os.environ.get("APPLICATION_INFRASTRUCTURE_JSON", "{}")) == {},
            "Disabled app infrastructure must not contain configuration",
        )
    environment = dict(os.environ, REQUEST_JSON=json.dumps(request))
    subprocess.run(
        [sys.executable, str(Path(__file__).with_name("automation.py")), "intake"],
        env=environment,
        check=True,
    )


if __name__ == "__main__":
    main()
