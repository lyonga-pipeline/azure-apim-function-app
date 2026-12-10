"""Azure DevOps REST operations with bounded retries and atomic initial repository seed."""

import base64
import json
import os
import time
from urllib.error import HTTPError
from urllib.parse import quote
from urllib.request import Request, urlopen

from vending import require


class Client:
    def __init__(self, organization, project, token=None):
        self.base = f'https://dev.azure.com/{quote(organization, safe="")}/{quote(project, safe="")}/_apis/'
        bearer = token or os.environ.get("SYSTEM_ACCESSTOKEN")
        self.authorization = (
            "Bearer " + bearer
            if bearer
            else "Basic "
            + base64.b64encode(
                (":" + os.environ["AZURE_DEVOPS_EXT_PAT"]).encode()
            ).decode()
        )

    def call(self, path, method="GET", body=None, allow_not_found=False):
        separator = "&" if "?" in path else "?"
        url = self.base + path + separator + "api-version=7.1"
        headers = {
            "Authorization": self.authorization,
            "Content-Type": "application/json",
            "Accept": "application/json",
        }
        for attempt in range(4):
            try:
                with urlopen(
                    Request(
                        url,
                        data=None if body is None else json.dumps(body).encode(),
                        headers=headers,
                        method=method,
                    ),
                    timeout=60,
                ) as response:
                    data = response.read()
                    return json.loads(data) if data else {}
            except HTTPError as exc:
                if method == "GET" and allow_not_found and exc.code == 404:
                    return None
                # Retrying writes blindly can duplicate operations after an uncertain response.
                if method == "GET" and exc.code in (429, 502, 503, 504) and attempt < 3:
                    time.sleep(min(int(exc.headers.get("Retry-After", "2")), 20))
                    continue
                raise RuntimeError(
                    f"Azure DevOps {method} failed HTTP {exc.code}; rerun reconciliation, never log token/response body"
                ) from None

    def repo(self, name):
        return self.call(
            f'git/repositories/{quote(name, safe="")}', allow_not_found=True
        )

    def push(self, repository_id, branch, old_id, files, message, edit_paths=()):
        return self.call(
            f"git/repositories/{repository_id}/pushes",
            "POST",
            {
                "refUpdates": [{"name": branch, "oldObjectId": old_id}],
                "commits": [
                    {
                        "comment": message,
                        "changes": [
                            {
                                "changeType": (
                                    "edit" if "/" + path in edit_paths else "add"
                                ),
                                "item": {"path": "/" + path},
                                "newContent": {
                                    "content": content,
                                    "contentType": "rawtext",
                                },
                            }
                            for path, content in sorted(files.items())
                        ],
                    }
                ],
            },
        )

    def item(self, repository_id, path, commit_id=None):
        version = (
            ""
            if commit_id is None
            else f"&versionDescriptor.version={commit_id}&versionDescriptor.versionType=commit"
        )
        result = self.call(
            f'git/repositories/{repository_id}/items?path={quote(path, safe="")}&includeContent=true{version}'
        )
        return result["content"]

    def seed_existing(self, repository_id, name, files, marker, project_id):
        # Terraform creates the repository; this client owns only its first bundle commit.
        repo = self.call(f"git/repositories/{quote(repository_id, safe='')}")
        require(
            repo["name"] == name
            and repo["id"] == repository_id
            and repo["project"]["id"] == project_id,
            "Repository identity differs from Terraform's approved target",
        )
        refs = self.call(f'git/repositories/{repo["id"]}/refs?filter=heads/')["value"]
        main = [ref for ref in refs if ref["name"] == "refs/heads/main"]
        require(
            len(main) == 1,
            "Expected initialized main branch; administrator recovery required",
        )
        commit_id = main[0]["objectId"]
        entries = self.call(
            f'git/repositories/{repo["id"]}/items?recursionLevel=Full&versionDescriptor.version={commit_id}&versionDescriptor.versionType=commit'
        )["value"]
        paths = {entry["path"] for entry in entries if not entry.get("isFolder", False)}
        if "/.vending-owner.json" in paths:
            existing = json.loads(
                self.item(repo["id"], "/.vending-owner.json", commit_id)
            )
            require(
                existing == marker,
                "Existing repository is not owned by this exact approved request; stop for review",
            )
        else:
            require(
                len(refs) == 1,
                "Unmarked repository has additional branches; administrator recovery required",
            )
            commit = self.call(f'git/repositories/{repo["id"]}/commits/{commit_id}')
            require(
                not commit["parents"] and paths <= {"/README.md", "/.gitignore"},
                "Repository is not a pristine Terraform Clean initialization; never overwrite team files",
            )
            self.push(
                repo["id"],
                "refs/heads/main",
                commit_id,
                {**files, ".vending-owner.json": json.dumps(marker, indent=2) + "\n"},
                "Initialize approved spoke foundation",
                edit_paths=paths,
            )
        return repo

    def request_pr(self, repo_id, appcode, files):
        main = [
            ref
            for ref in self.call(f"git/repositories/{repo_id}/refs?filter=heads/main")[
                "value"
            ]
            if ref["name"] == "refs/heads/main"
        ]
        require(
            len(main) == 1 and main[0]["name"] == "refs/heads/main",
            "Intake needs a main branch",
        )
        branch = f"refs/heads/spoke-request/{appcode}"
        refs = self.call(
            f'git/repositories/{repo_id}/refs?filter={quote(branch.removeprefix("refs/"), safe="")}'
        )["value"]
        refs = [ref for ref in refs if ref["name"] == branch]
        require(len(refs) <= 1, "Ambiguous request branch")
        if refs:
            commit = refs[0]["objectId"]
            diff = self.call(
                f"git/repositories/{repo_id}/diffs/commits?baseVersion={main[0]['objectId']}&baseVersionType=commit&targetVersion={commit}&targetVersionType=commit&diffCommonCommit=false&$top=10000"
            )
            changed = {
                item["item"]["path"]
                for item in diff["changes"]
                if not item["item"].get("isFolder", False)
            }
            require(
                diff["allChangesIncluded"]
                and changed == {"/" + path for path in files},
                "Existing request branch differs from this intake; review/rebase it manually",
            )
            require(
                all(
                    self.item(repo_id, "/" + path, commit) == content
                    for path, content in files.items()
                ),
                "Existing request content differs; never overwrite it",
            )
            prs = self.call(
                f"git/repositories/{repo_id}/pullrequests?searchCriteria.status=active&searchCriteria.sourceRefName={quote(branch, safe='')}&searchCriteria.targetRefName=refs%2Fheads%2Fmain"
            )["value"]
            require(len(prs) <= 1, "Ambiguous request PR")
            if prs:
                return prs[0]
        else:
            # Azure Git creates the new branch and commit atomically from this base.
            self.push(
                repo_id,
                branch,
                main[0]["objectId"],
                files,
                f"Request spoke foundation for {appcode}",
            )
        return self.call(
            f"git/repositories/{repo_id}/pullrequests",
            "POST",
            {
                "sourceRefName": branch,
                "targetRefName": "refs/heads/main",
                "title": f"Vend spoke foundation: {appcode}",
                "description": "## Approval checklist\n- [ ] IPAM allocation/reference and overlap evidence reviewed\n- [ ] Environment subscriptions and naming approved\n- [ ] Subnet sizing/delegation and DNS owner reviewed\n- [ ] Services, costs, owner and tags approved\n- [ ] Blueprint release and generated roots reviewed\n- [ ] platform-handoff.json assigned to IAM and connectivity owners\n\nMerge makes this new request available to the dedicated self-service bootstrap plan; an approved HCP apply provisions its repository/project/workspaces in separate state. Existing resources are never adopted. Azure spoke applies remain separate approvals. Checklist text is evidence, not authorization; blocking policies enforce reviews.\n",
            },
        )
