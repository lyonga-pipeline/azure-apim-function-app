"""Read-only admission checks. Existing resources are never adopted or imported."""

import json
import os
from urllib.error import HTTPError, URLError
from urllib.parse import quote, urljoin, urlsplit
from urllib.request import Request, urlopen

from vending import names, require


class HcpDirectory:
    def __init__(self, token=None):
        self.token = token or os.environ["HCP_DIRECTORY_TOKEN"]

    def get(self, path, missing_ok=False):
        url = urljoin("https://app.terraform.io/api/v2/", path)
        parsed = urlsplit(url)
        require(
            parsed.scheme == "https"
            and parsed.netloc == "app.terraform.io"
            and parsed.path.startswith("/api/v2/"),
            "Untrusted HCP directory pagination URL",
        )
        try:
            with urlopen(
                Request(
                    url,
                    headers={
                        "Authorization": "Bearer " + self.token,
                        "Accept": "application/vnd.api+json",
                    },
                ),
                timeout=60,
            ) as response:
                return json.load(response)
        except HTTPError as exc:
            if missing_ok and exc.code == 404:
                return None
            raise RuntimeError(
                f"HCP directory read failed HTTP {exc.code}; admission stopped"
            ) from None
        except URLError:
            raise RuntimeError("HCP directory unavailable; admission stopped") from None

    def project_exists(self, organization, name):
        path = (
            f"organizations/{quote(organization, safe='')}/projects?page%5Bsize%5D=100"
        )
        for _ in range(1000):
            result = self.get(path)
            if any(
                item["attributes"]["name"].casefold() == name.casefold()
                for item in result["data"]
            ):
                return True
            path = result.get("links", {}).get("next")
            if not path:
                pagination = result.get("meta", {}).get("pagination", {})
                require(
                    pagination.get("current-page", 1)
                    >= pagination.get("total-pages", 1),
                    "Incomplete HCP project directory; admission stopped",
                )
                return False
        raise ValueError(
            "HCP project directory pagination limit reached; admission stopped"
        )

    def workspace_exists(self, organization, name):
        return (
            self.get(
                f"organizations/{quote(organization, safe='')}/workspaces/{quote(name, safe='')}",
                missing_ok=True,
            )
            is not None
        )


def assert_new_resources(request, config, ado, hcp=None):
    naming = names(request, config)
    directory = hcp or HcpDirectory()
    groups = [naming]
    if "application_infrastructure" in naming:
        groups.append(naming["application_infrastructure"])
    for group in groups:
        require(
            ado.repo(group["repository"]) is None,
            "Repository already exists; keep its current owner/state",
        )
    require(
        not directory.project_exists(config["hcp_organization"], naming["project"]),
        "HCP project already exists; keep its current owner/state",
    )
    for group in groups:
        for workspace in group["workspaces"].values():
            require(
                not directory.workspace_exists(config["hcp_organization"], workspace),
                "HCP workspace already exists; keep its current owner/state",
            )
