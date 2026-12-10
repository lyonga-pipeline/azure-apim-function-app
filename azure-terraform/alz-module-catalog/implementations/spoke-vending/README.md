# Compeer Spoke Vending

This intake/generator extends **compeer-terraform-repo-workspace**. Its existing
`modules/repo`, `modules/projects`, `modules/workspaces` and HCP backend remain
the sole owners of repository and HCP resources. There is no second bootstrap
state, REST repository creator, or standalone provision/apply pipeline.

## Workflow

1. The Azure DevOps Run form collects application metadata, dev/test/uat/prod
   checkboxes, and per-environment network/services JSON.
2. Intake validates the request against platform allowlists, other requests and
   a fresh, complete IPAM export with an exact owner/CIDR/reservation match.
3. It selects the highest published, platform-approved stable blueprint release,
   validates its actual private-registry interface, and opens a PR containing
   the request, immutable initial bundle, provider locks and content manifest.
4. Blocking validation and platform/network review precede merge to protected
   main. The **existing HCP bootstrap workspace** plans those manifests alongside
   `var.projects`. A read-only Python validator executes through the pinned
   external provider during planning, checking the exact configuration/bundles
   and current IPAM before any control-plane apply. It does not call cloud APIs.
   A normal approved apply then creates the repo and HCP control plane.
5. The existing create-only trigger synchronously commits the reviewed bundle
   for new spoke repos. Its `repo_identifier` dependency gates HCP VCS binding
   until seeding and the Terraform-owned review/status policies succeed.
6. IAM configures federation/RBAC. Platform manually queues and reviews the
   first foundation plan/apply. Central networking owns hub attachment/routes.

Merge alone does not apply Azure infrastructure. Bootstrap auto-apply must stay
off. Existing applications retain their np1/np2/np3/prd profile, variable sets,
tfvars arguments and legacy seed pipeline. Nothing converts their state.

## Layout

Install this package as `spoke-vending/` in the integrated bootstrap repository:

```text
main.tf, locals.tf, vending.tf, providers.tf     existing root/state
modules/{repo,projects,workspaces}/             existing owners
spoke-vending/
  config/{platform,ipam}.json                   reviewed platform configuration
  requests/<appcode>.json                       approved request and release pin
  manifests/<appcode>.json                      hashes and existing-module inputs
  bundles/<appcode>/                            exact initial seed reviewed in PR
  bundles/<appcode>/platform-handoff.json        phase-specific IAM/network handoff
  contracts/blueprint-variables.tf              typed interface snapshot
  pipelines/{request,validate}.yml              intake and no-write PR validation
```

Generated repo: **`compeer-terraform-<app-name>-networking`**. `app_name` is an
explicit lowercase hyphenated slug, distinct from short `appcode` and the human
application name. Project/workspace templates use appcode. Selected environments
contain `environments/<env>/{main.tf,variables.tf,terraform.tfvars.json,outputs.tf,
backend.tf,versions.tf}`; all Azure resources come from the pinned blueprint.

Four HCP workspaces are created: dev/test/uat/prod. Unselected environments have
only a README, no Terraform root, VCS binding, Azure credentials or private-agent
assignment. Selected workspaces use main and their own root, approved private
agent, explicit plan/apply identities and only their approved variable-set IDs.
There are no legacy project-wide credentials or hidden CLI tfvars in this profile.

## Configuration and Gates

The examples intentionally fail closed. No live `config/platform.json` or
`config/ipam.json` is supplied. Before enabling intake:

- Verify the confirmed source
  `app.terraform.io/Compeer-Financial-Services/compeer-workload-spoke/azurerm`,
  approved pin **1.0.2**, and actual published input/output contract. Only then
  enable `blueprint_contract_verified`. The exported typed interface is a local
  catalogue snapshot, not proof of private-module compatibility. Intake runs
  init/validate against the real pin without Azure plan/apply and fails on mismatch.
- Confirm `InfrastructureAutomation` and its project GUID from the supplied
  bootstrap; configure the platform HCP team and ADO reviewer identity GUIDs.
  OAuth lookup stays in the existing workspace module.
- Configure approved domain/region/subscription allowlists, private agent IDs,
  phase-specific federated client IDs and non-broad variable sets. HCP organization
  global sets and inherited team access require a separate administrator audit:
  omitting project sets does not neutralize globally inherited permissions.
- Configure each selected profile's `hcp_status_check`: `name_template` must
  contain `{workspace}`; `genre` and `author_id` must match the real HCP publisher
  observed in Azure DevOps. Do not guess these values. The generated blocking
  status policies apply by default, reset on changes and cover the environment
  directory. They do not wait for the first status before becoming mandatory.
- Supply deployed LAW/hub/DNS/NVA contracts under `platforms.<env>`. The expected
  management/connectivity contract versions are 0.1.0. Policy DNS mode requires
  confirmed central policy, permissions and resolution. These are reviewed
  snapshots, not live platform discovery.
- Refresh complete IPAM inventory within 24 hours by default. `reserved_ranges`
  covers external hubs/on-prem/spokes; `allocations` contains pending and approved
  vending allocations with appcode, environment, address_space and reference.
  Do not duplicate vending allocations in reserved_ranges. Central IPAM owns
  reservations; this ledger is not a global reservation service.

Use `examples/request.example.json`: metadata without `environments` goes into
the application field; each selected environment object goes into its network
field. The native pipeline form has checkboxes and JSON fields, not a custom UI.
Requests require explicit subnet count/names/CIDRs (2-64), canonical RFC1918 IPv4,
containment, no VNet/subnet overlaps, approved subscription/region and a dedicated
foundation vault. Private-endpoint subnets cannot be delegated; Web integration
requires at least /26. Initial custom routes/NSG rules and privileged role grants
are rejected. Runtime resources remain in separate application repositories.

## Operational Setup

- Keep the existing backend `compeer-terraform-repo-workspace` and its state.
  Never create another owner or apply this with an empty replacement state.
  Bind it to protected main and keep auto-apply off. Its execution agent needs
  Python 3, network access to ADO and the complete checkout including bundles.
  Seeding requires HCP run/workspace identity and main VCS branch metadata.
- Existing sensitive `pat_token` authenticates Terraform and the initial commit/
  policies. It needs the existing repository-management permissions plus policy
  administration; never expose it to request/PR-validation jobs. Legacy seeding
  still needs Azure CLI. Spoke seeding does not run the legacy seed pipeline.
- Register `spoke-vending/pipelines/request.yml` with protected agent pool
  `platform-vending-protected`, Python 3 and Terraform 1.11.4. Variable group
  `spoke-vending-intake` supplies a registry-read-only `spokeRegistryReadToken`.
  Build Service may open request branches/PRs, not approve, merge or bypass them.
- Register `spoke-vending/pipelines/validate.yml` as a required **Azure Repos build
  policy**. Require platform/network reviewers, reset votes on source updates,
  expire validation on target changes, and deny direct-main writes/policy bypass.
  Include root, modules and spoke-vending paths in that policy. The validation
  pipeline installs checksum-pinned Terraform and runs the plan-only integration
  suite as well as request validation; do not enable continue-on-error.
  Validation gets no write/registry/Azure credentials. Protect generator/config/
  pipeline changes with their owners. The existing security scan is retained.
- Repositories, HCP projects and workspaces now have native `prevent_destroy`
  guards, including legacy assets. Removal/replacement requires a separately
  reviewed lifecycle change, not a self-service request. Full plan-time input
  validation is wired into Terraform, not just an optional pipeline step.
  `scripts/plan_gate.py` remains an additional plan-JSON review control; no hosted
  HCP run-task service is installed. Do not remove manifests to retire apps.
  The existing workspace state lock serializes applies; use current-main plans
  and refresh IPAM before each approval. It cannot serialize external IPAM writers.
- `modules/repo/policies.tf` manages the two-approver policy, one independently
  blocking policy per reviewer group, and the required HCP status for each
  selected environment. Drift remains visible in Terraform. The seed script
  does not write competing REST policies. Administrators must still deny bypass/
  direct pushes and verify the real HCP publisher before handing repos to teams.
  The legacy generated validation pipeline is intentionally not created for
  blueprint-only repos because its YAML/runtime scaffold was not in the ZIP.
- IAM creates exact phase-scoped OIDC subjects:
  `organization:<org>:project:<project>:workspace:<workspace>:run_phase:plan`
  and `...:run_phase:apply`. Confirm scoped Azure deployment and constrained
  role-assignment permissions. No Entra federation, Azure RBAC or central hub
  attachment is provisioned by bootstrap. Do not default to Owner.
  The root `vended_foundations` output exposes workspace IDs and exact subjects
  for this handoff without granting IAM permissions.
  Each reviewed bundle also contains `platform-handoff.json` with the exact
  subjects, public client IDs, subscription, reservation/CIDRs/subnets and platform
  snapshot for the existing IAM/connectivity owners. It grants no permissions
  and does not create competing identity or central-network resources.

`queue_all_runs=false`, `auto_apply=false`, no destroy plans, and no broad state
sharing are explicit for the new profile. Platform manually queues the first
run after IAM, inherited HCP policy/access, agent access, DNS and checks are ready.

## Lifecycle and Verification

Initialization is an optimistic, atomic commit to the exact Terraform repository
ID/project/name. An unmarked target is accepted only with a single parentless
Clean initialization on main containing README/.gitignore only. The marker binds
the request and initial bundle hashes. Retry verifies it and preserves later
team changes. Extra branches, a different marker or unmarked team commits stop
for administrator review. No force pushes, file resources or REST repo creation.
Intake creates its request branch and commit atomically. A retry after a lost PR
response verifies the exact branch diff/content and returns the active PR, or
resumes PR creation without overwriting the branch. Unrelated changes or a stale
base require manual review/rebase.

Two child-module `moved` blocks preserve existing branch/build-definition state
when adding optional creation. The seed trigger retains its original address and
legacy timestamp ignore. The older Calm Services move destinations explicitly
include `[0]` to avoid a cycle with those child moves. Review a fresh live plan: existing resources must not
be deleted, replaced, reseeded, or assigned the spoke profile. Local mock tests
cannot establish live state migration safety.

New intake is additive only. Environment activation, renaming, retirement,
address changes and updating already-vended apps need separate reviewed lifecycle
changes. Vending never rewrites generated repositories after initialization.

From the integrated bootstrap root:

```sh
python3 -m unittest discover -s spoke-vending/tests -v
terraform init -backend=false
terraform validate
terraform test
python3 tests/verify_integration.py
python3 spoke-vending/scripts/readiness.py --output readiness.local.json
```

The readiness command is intentionally offline and returns exit code 2 while
live gates remain unverified. It never turns local tests, populated configuration
or a checked checkbox into evidence of a successful deployment. The generated
report names the remaining owners/evidence for private registry, branch/HCP
controls, IAM/inherited access, networking/DNS and a pilot/no-change second plan.
The integration suite runs the real read-only plan validator and includes an
expected rejection of a deliberately tampered bundle. All provider writes and
seed provisioners remain mocked or unexecuted.

The catalogue additionally tests four generated roots against its native local
blueprint. Neither those tests nor mocks verify private registry 1.0.2, actual
permissions, DNS, connectivity or successful Azure deployment. Complete a pilot,
retry/policy tests, first apply and a no-change second plan before rollout.

On macOS, the downloaded TFE 0.82.0 executable was blocked by the host. Local
plan tests used an isolated temporary copy with a local execution signature;
the deliverable retains official registry checksums for Linux amd64 and macOS
arm64, with no modified provider binary or test checksum. No live provider
authentication, bootstrap apply or seed provisioner was used in these tests.

References: [HCP run metadata](https://developer.hashicorp.com/terraform/enterprise/workspaces/run/run-environment),
[Azure Git atomic pushes](https://learn.microsoft.com/en-us/rest/api/azure/devops/git/pushes/create?view=azure-devops-rest-7.1),
[HCP workspace settings](https://registry.terraform.io/providers/hashicorp/tfe/0.82.0/docs/resources/workspace_settings),
[Terraform status policies](https://registry.terraform.io/providers/microsoft/azuredevops/0.11.0/docs/resources/branch_policy_status_check),
[Terraform external-data runtime requirements](https://registry.terraform.io/providers/hashicorp/external/2.3.5/docs/data-sources/external).
