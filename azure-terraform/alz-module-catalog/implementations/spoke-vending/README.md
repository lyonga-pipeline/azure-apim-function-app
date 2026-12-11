# Compeer Spoke Self-Service

This LZ-owned package contains its own repository, HCP project and workspace
creation modules. It has **no runtime dependency on the other team's repository**.
The copied modules are independently maintained here; source snapshots and local
adaptations are recorded in [bootstrap/PROVENANCE.md](bootstrap/PROVENANCE.md).

## Ownership and State

The bootstrap root is `bootstrap/`. Its fixed HCP cloud binding is:

- Organization: `Compeer-Financial-Services`
- Workspace: **`compeer-spoke-self-service-bootstrap`**
- Scope: approved **new** application repositories/projects/workspaces only

This is separate state, not a replacement backend for the other team. Do not
import, migrate or copy their state, backend, project tfvars, request ledger or
historical `moved` blocks. Never bind this root to
`compeer-terraform-repo-workspace`. The package refuses another bootstrap scope.
An empty approved-request ledger creates no application resources.

Intake reads Azure Repos and the HCP directory and rejects an existing repository,
project or any of the four workspace names, including reserved environments.
Directory failures stop admission. The directory credential must have complete
organization-wide project/workspace visibility; audit this before enabling intake.
These checks are not atomic reservations. A collision between intake and apply
must fail creation and be reconciled by administrators, never imported/adopted.
Use exclusive naming ownership and a fresh reviewed plan before each apply.

Terraform owns resources it creates here. Native `prevent_destroy` guards protect
repositories, projects and workspaces. Removal, renaming, environment activation,
configuration changes for existing apps and retirement require separate reviewed
lifecycle work. Do not delete a manifest to retire an application.

## Layout

Paths below are relative to this package in the LZ repository:

```text
bootstrap/
  backend.tf, versions.tf, main.tf, variables.tf, outputs.tf
  .terraform.lock.hcl
  modules/{repo,projects,workspaces}/
  PROVENANCE.md
config/{platform,ipam}.json          reviewed client configuration (not supplied)
contracts/*.tf.snapshot             typed interfaces, not standalone TF roots
contracts/application/<pattern>/    2.0 pattern input snapshots
requests/<appcode>.json             approved request and exact release pin
manifests/<appcode>.json            scope, hashes and local-module inputs
bundles/<appcode>/                  reviewed initial seed, including IAM handoff
pipelines/{request,validate}.yml     intake and no-write validation
scripts/, tests/                    local automation and regression coverage
```

Do not run an installation/export script into the other repository. There is no
automatic upstream synchronization. Each team can evolve its modules independently;
adopt upstream improvements through an explicit diff, tests and provenance update.

## Workflow

1. The protected-main Azure DevOps Run form collects application metadata,
   dev/test/uat/prod checkboxes and per-environment network/services JSON.
2. Intake validates allowlists, naming, current complete IPAM reservations and
   overlap with other approved requests. It checks remote names without writes.
3. It selects the highest published platform-approved stable blueprint release,
   runs init/validate against the real private pin, and opens a PR in the **LZ
   Azure Repos repository**, containing the request, bundle, locks and manifest.
4. Blocking validation and independent platform/network review precede merge.
   The dedicated bootstrap workspace runs the real local read-only validator
   during planning; its guard is a dependency of every creation module.
5. An approved bootstrap apply creates the approved repositories and one HCP project. A
   synchronous create-only seed commits the reviewed bundle, then Terraform
   installs review/status policies before HCP VCS binding becomes available.
6. IAM configures exact phase-scoped federation/RBAC. Platform manually queues
   and reviews the first Azure foundation plan/apply after network checks.

Merge alone does not deploy Azure. Bootstrap and spoke auto-apply stay off.
The Azure blueprint is still the approved private-registry module, not a local
deployment fallback:
`app.terraform.io/Compeer-Financial-Services/compeer-workload-spoke/azurerm`,
currently approved at **1.0.2**. Local creation modules are for the HCP/ADO control
plane, not a replacement for the Azure module release process.

Generated repository: **`compeer-terraform-<app_name>-networking`**. `app_name` is
an explicit lowercase hyphenated slug, separate from appcode/human name. The HCP
project/workspace templates use appcode. Four foundation workspaces are created for
dev/test/uat/prod. Selected environments have roots at `environments/<env>` on
main, approved private agents and distinct plan/apply identities. Reserved
environments have no Terraform root, VCS binding, Azure credentials or agent
assignment. There are no project-wide credential sets or legacy CLI tfvars.

## Optional Application Infrastructure

The Run form's **Include app-infra repo and four additional HCP workspaces**
checkbox defaults **off**. Off preserves the existing one-repo/four-workspace
behavior and needs no application configuration. When selected, paste the
pattern/environment object from `examples/application-infrastructure.example.json`
into the app-infrastructure JSON field. The form owns `enabled`; automation owns
release selection. Raw JSON requests instead include:

```json
{
  "application_infrastructure": {
    "enabled": true,
    "pattern": "resource-services",
    "environments": {
      "dev": {"inputs": {}}
    }
  }
}
```

App environments must exactly match the selected foundation environments. Empty
inputs are an onboarding scaffold, not a deployable workload: required inputs
must be supplied and reviewed before the first app plan. The eleven supported
2.0 pattern interfaces are checked in locally; add only the approved profiles to
platform configuration. The initial request chooses one pattern consistently
across environments. Application teams can subsequently evolve their own root
composition through protected PRs and approved pinned releases.

Enabled creates **two repos, eight workspaces, eight independent states and one
HCP project**. The original project name and all foundation resource addresses
remain unchanged. The second repo is
`compeer-terraform-<app_name>-app-infrastructure`; workspaces are
`<appcode>-<environment>-app-infrastructure`, bound to that repo's
`environments/<environment>` roots. Only selected environments get VCS, agents,
identities and team grants. The remaining environments are reserved without them.
No app resources or second HCP project are added when the option is off.

The ledger keeps the second initial seed under
`bundles/<appcode>/application-infrastructure/`. Each repo receives only its own
files and has an exact ID/name/project/kind ownership check. Both seeds and
provider locks are reviewed in the same request PR. Both repositories and all
eight HCP names are collision-checked before admission; neither existing repo
nor existing state is adopted.

Configure `application_infrastructure` in the protected platform configuration:

- Naming templates, distinct platform/application reviewer groups and observed
  per-environment HCP status publishers. App repo policies cover its own roots.
- `patterns.<pattern>`: actual published private-registry `source`, stable exact
  `approved_versions`, `contract_verified=true` and `dns_ownership_verified=true`.
  Example source/version values are deliberately absent. Intake independently
  queries this module's published versions, pins the highest approved stable
  release and init/validates both consumer roots. No local-source deployment
  fallback or unverified 2.0 release is generated.
- Verify DNS ownership against the real published pattern and central policy.
  Current native 2.0 profiles can own DNS zone groups. Do not approve a competing
  policy writer; require a tested policy-owned release or an approved exception.
- `environments.<env>`: private agent and observed status publisher. Its identity
  allowlist is per subscription **and application**, as below. Use actual IDs in
  the reviewed config, never secrets:

```json
{
  "subscriptions": {
    "<subscription-guid>": {
      "applications": {
        "<appcode>": {
          "plan_client_id": "<app-env-plan-client-guid>",
          "apply_client_id": "<app-env-apply-client-guid>",
          "hcp_team_id": "team-<approved-app-environment-team>",
          "variable_set_ids": []
        }
      }
    }
  }
}
```

App deployment identities cannot be shared with networking, other applications,
subscriptions, environments or phases. Networking identities must also be
environment/phase-distinct when enabling this option. App credential variable
sets cannot overlap networking or other environments. Central IAM must verify
actual narrow Azure RBAC scopes; client IDs and distinct names do not prove them.
Deployment principals are separate from application runtime identities.

App teams receive custom grants on selected **app workspaces only**: apply,
read variables, read outputs, lock; no policy overrides, full-state access,
run-task administration or project-wide grants. Audit inherited organization/
project grants and global variable sets before rollout; this module cannot
revoke privileges granted elsewhere. Keep production team/apply approvals
separate. Trusted platform administrators retain their existing project access.

The initial `platform-handoff.json` includes both layers in one coordinated IAM/
connectivity request, with distinct exact workspace/phase subjects. It does not
request one broadly privileged principal or grant permissions automatically.

Generated app roots use standard Terraform JSON configuration plus typed HCL
variables from the approved contract. They start with `foundation_ready=false`.
After the foundation apply, obtain its approved nonsecret outputs and add a
reviewed `foundation_contract` with `workspace`, `contract_version` (`0.1.0`),
`resource_group_id` and `evidence_reference`. Its workspace, RG, subscription,
tenant and resource owner must match this environment. Supply all remaining
pattern inputs, using explicit reuse for resources owned by another state.
Only then approve the readiness change and first application plan/apply.
There is no full-state sharing or automatic dependency adoption.

AzureRM and AzAPI consume HCP-injected credential file paths, with local CLI/MSI
fallback disabled. Use protected HCP agents **1.12+**, enable the generated
phase-specific Azure auth variables and pre-register required Azure resource
providers centrally. Never commit credential files, token values, passwords or
connection strings; protected sensitive workspace variables belong with their
authorized owners. The bootstrap itself still has no Azure deployment identity.

Adding this option to an already-vended application, enabling another environment
or changing its pinned pattern/identities is separate reviewed lifecycle work.
Do not edit an immutable initial manifest to adopt an existing app repository.

## Client Setup

Examples intentionally fail closed. No live platform/IPAM configuration is
included. Before enabling intake:

- Supply reviewed `config/platform.json` and `config/ipam.json`. Verify the
  published private 1.0.2 contract before setting `blueprint_contract_verified`.
  The local typed snapshot and local-source tests are not proof of that release.
- Confirm the existing `InfrastructureAutomation` project/GUID, platform HCP
  team, OAuth client and two distinct ADO reviewer group GUIDs. This root creates
  application HCP projects, not a replacement Azure DevOps organization/project.
- Configure `intake_repository_id` with the **LZ Azure Repos** repository GUID.
  Intake requires `TfsGit` and that exact checkout. Publishing code to GitHub does
  not create this Azure Repos setup; do not point it at the other team's repo.
- Approve naming, subscriptions, regions, domains, private agents, separate
  plan/apply client IDs and narrowly scoped variable-set IDs. Audit inherited HCP
  teams and global variable sets independently; this root cannot neutralize them.
- Configure each environment's exact HCP status context/publisher in
  `hcp_status_check`. `name_template` must contain `{workspace}`. Observe the real
  `genre` and `author_id`; do not guess them. Policies are blocking by default,
  reset on changes and cover that environment directory.
- Supply deployed LAW, hub, DNS and NVA snapshots under `platforms.<env>` with
  management/connectivity contract version 0.1.0. Policy-managed endpoint DNS
  requires confirmed central policy and resolution, not a configuration promise.
- Refresh authoritative complete IPAM within 24 hours by default. Reservations
  must match appcode, environment, CIDRs and reference exactly. `reserved_ranges`
  covers external networks; do not duplicate vending allocations there. This
  package validates reservations but is not a global IPAM allocation service.

Use `examples/request.example.json`: metadata without `environments` goes into
the application field; each selected environment object goes into its network
field. Requests require 2-64 explicit subnets, canonical RFC1918 IPv4, containment,
non-overlap, approved subscriptions/regions and a dedicated vault. Endpoint subnets
cannot be delegated; Web integration needs /26 or larger. Initial custom routes,
NSG rules and privileged grants are rejected. Runtime resources belong elsewhere.

## Operational Setup

An administrator must create a **new, empty** HCP workspace with the exact name
above. Configure protected-main VCS against the LZ Azure Repos repository and:

- Working directory:
  `azure-terraform/alz-module-catalog/implementations/spoke-vending/bootstrap`
- Trigger patterns: the **whole package**, for example
  `/azure-terraform/alz-module-catalog/implementations/spoke-vending/**/*`.
  Bootstrap-only triggers miss sibling requests/manifests/config/bundles/scripts.
- Terraform 1.11.4; auto-apply off; no destroy plans or broad state sharing.
  Use a protected private agent with Python **3.9+**, complete repository checkout
  and access to ADO/HCP APIs. Do not provide Azure deployment credentials here.
- A scoped HCP management token for the TFE provider and a sensitive Terraform
  `pat_token` for ADO repository creation, initial commit and policy administration.
  Never expose these bootstrap write credentials to intake or validation jobs.
  Seeding requires HCP run ID, exact workspace slug and main VCS branch metadata.

Register this package's `pipelines/request.yml` with `platform-vending-protected`,
Python 3.9+ and Terraform 1.11.4. Its protected variable group
`spoke-vending-intake` supplies registry-read-only `spokeRegistryReadToken` and
directory-read-only `spokeDirectoryReadToken` (`HCP_DIRECTORY_TOKEN`). The latter
needs complete org visibility, not HCP write access. Build Service can create
request branches/PRs, not approve/merge/bypass. Secrets are never request fields.

Register `pipelines/validate.yml` as a required **Azure Repos build policy** over
the whole package. Require platform/network reviewers, reset votes on source
updates, expire validation on target changes and deny direct main writes/bypass.
Validation receives no registry, HCP, ADO write or Azure credentials. Protect
generator/config/pipeline changes with their owners. The checksum-pinned local
mock suite is required, not continue-on-error.

The repo module installs two-approver review, an independent required policy per
reviewer group and required HCP status checks per selected environment. The seed
script does not compete with Terraform by writing REST policies. Administrators
must still enforce denial of direct pushes/bypass and test the real publisher.

IAM creates the plan/apply OIDC subjects and constrained Azure RBAC from
`platform-handoff.json` and `vended_foundations`. Neither output grants access.
Bootstrap creates no Entra federation, Azure RBAC or central hub attachment;
these remain with IAM/connectivity owners. Do not default to Owner. Selected
workspaces explicitly disable auto-apply/destroy plans/broad state sharing; queue
the first run only after permissions, policies, DNS, routing and agents are ready.

## Application Telemetry Releases

The optional app infrastructure repository can deploy app-owned Application
Insights through the seven supported 2.0 application patterns. It uses the same
selected app workspace and state, not a fifth workspace or a shared networking
identity. See [configuration and live gates](../../module-composition-2.0/application-observability.md).

Publish and verify a new immutable release first. For its protected pattern
profile, map the actual approved version in `contract_revisions` to
`"application-insights-v1"`. Leave the example mapping empty until that real
release exists. Unmapped versions use frozen `variables.tf.snapshot`; mapped
versions use `variables.application-insights-v1.tf.snapshot`. Do not relabel an
old release or overwrite the base snapshot: previously approved bundles and
independent app roots must stay reproducible.

Request inputs may opt into `monitoring.application_insights.enabled` and tune
sampling, daily cap, publisher IDs and optional alerts. Generation binds LAW,
naming and mandatory tags to protected platform/request metadata. A supplied LAW
or naming value cannot select another destination. An
`approved_security_exception` must exactly match
`application_insights_security_exception` in the protected environment,
subscription and application credential allowlist; pattern-wide exceptions do
not authorize a caller. Requests cannot self-approve public
access or local authentication. Protect that configuration with security/platform
review and independent policy/RBAC. No exceptions are configured by default.

For new requests, do not enable both spoke and app creation of Application
Insights. Existing spoke telemetry requires explicit app `mode = "existing"`
with owner/security evidence; no ownership transfer occurs. Registry preflight
and the foundation/IAM approval gates still apply. Local source substitutions are
test-only, never a production fallback.

## Retry and Verification

Initial seeding uses an optimistic atomic commit to the exact Terraform-owned
repo ID/name/project. Only pristine single-commit main with README/.gitignore is
accepted without an ownership marker. The marker binds state scope, request and
initial hashes. Retries preserve later team changes. Unmarked edits, another
marker or extra initial branches stop for review. No force pushes or REST repo
creation. Intake retries verify the existing request branch before returning or
opening its PR; unrelated/stale changes are never overwritten.

From this package directory:

```sh
python3 -B -m unittest discover -s tests -v
terraform -chdir=bootstrap fmt -check -recursive
python3 -B tests/verify_bootstrap.py
python3 -B tests/verify_bootstrap.py --with-application
python3 -B tests/verify_bootstrap.py --with-application --all-selected
python3 -B tests/verify_generated.py
python3 -B tests/verify_application.py
python3 -B scripts/readiness.py --output readiness.local.json
```

Bootstrap tests copy only this package into a temporary directory, remove the
cloud binding **only in that copy**, use mock resource providers, and execute the
real read-only plan validator. They include negative tamper/scope checks and an
empty-ledger plan. Provisioners never run. Generated-root tests use the native
catalogue blueprint in temporary test copies only. They do not change deployment
pins. Production locks retain official Linux amd64/macOS arm64 provider hashes.

Readiness is deliberately offline and exits 2 while live gates are unverified.
Before rollout, record real private-registry validation, branch/access policy
tests, new-resource bootstrap apply, IAM/network/DNS checks, pilot spoke apply,
failure retry and a no-change second plan. Local tests cannot establish these.
