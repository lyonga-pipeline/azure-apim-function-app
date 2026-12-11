# Ownership and Composition

See the [screenshot mapping, all-pattern dependency matrix and lifecycle procedures](composition-and-lifecycle.md) for the implementation-level boundaries and handoff requirements.

## One Writer per Resource or Setting

Default repository boundary: platform repository for the existing spoke foundation, application repository for the consuming application infrastructure, and catalogue for reusable versioned patterns. See [deployment layouts](repository-layouts/README.md). Keep blueprint-provided vaults, identities and storage in foundation state; only additional dedicated application dependencies are created in application state. Existing-resource mode does not transfer ownership.

| Surface | Proposed writer | Consumer responsibility |
|---|---|---|
| Shared hub, routing, DNS zones, central LAW | Owning platform workspace | Consume approved IDs; request changes through owner |
| Workload subnets, NSG/route associations and shared DNS zones/links | Named foundation/network workspace | Applications consume IDs; one writer per association |
| New application private endpoints and DNS zone groups | Named application service workspace | Endpoint NIC is Azure-created; the zone group does not transfer ownership of the shared zone/link |
| Function App, dedicated hosting/storage | Workload Terraform workspace | Size and configure within policy; own lifecycle |
| Shared hosting, vault, identity | Existing owner workspace | Read contract; do not adopt by declaring another resource |
| RBAC assignments | Named authorization owner per assignment | Specify principal, scope, role and assignment owner |
| Diagnostic setting and DCR association | Policy OR Terraform, selected explicitly | Do not let both deploy the same setting/association |
| Application packages, slots and releases | Application delivery pipeline | Version, rollout, health checks and rollback |
| App configuration | Terraform OR app pipeline per provider-owned surface | Agree writer before first deployment; no overlapping map writes |
| Secret values and rotations | Approved secret lifecycle automation | Terraform passes references, not secret values |
| Recovery operations and failback | Service-specific operations workflow | Platform/app teams approve and exercise runbook |

These are proposed responsibilities, not assertions of team acceptance. Record actual workspace/pipeline identifiers, contacts and escalation paths in each consumer repository.

## Dependency Modes

1. **Create:** root invokes a child module and passes its typed output to the pattern. Only the creating state manages that object.
2. **Reuse:** root resolves an approved resource/output contract and passes its object to the pattern. No matching create resource is instantiated.
3. **Same-state composition:** direct module output references establish dependencies; avoid broad module `depends_on` unless there is a documented hidden dependency.
4. **Cross-workspace consumption:** explicit producer organization/workspace and contract version, least-privilege output sharing and pipeline ordering. Outputs do not authorize changes or guarantee runtime health. Avoid full-state access where scoped outputs suffice.

Reject ambiguous create+reuse inputs, circular dependencies, inferred ownership from names, catch-all lookup fallbacks, arbitrary provider resource-body overrides and cross-environment references without approval. A module call is mandatory for a capability the pattern creates, not for a reused platform resource. Validate actual tenant, region, subnet delegation/capacity, SKU and identity compatibility through Azure data/API checks in the deployable root; string shape alone is insufficient.

## Overrides without Hidden Configuration

Precedence: pattern defaults < explicit typed workload overrides; platform security requirements remain enforced. Publish supported fields, default, allowed values, impact and owner. Reject protected overrides and misspelled setting keys. Avoid deep untyped maps and `try(..., default)` that masks malformed input. `merge` is shallow: merge nested objects explicitly where supported.

Separate configuration into:

- **Platform constraints:** private access, TLS floor, allowed regions, required diagnostics; no ordinary override. Exceptions have approver, reason, compensating control, expiry and remediation owner, enforced by policy/release gates.
- **Workload infrastructure inputs:** supported SKU, capacity, runtime version and recovery profile. App teams propose values; workload IaC applies them.
- **Application runtime inputs:** feature flags, application endpoints and release-specific configuration. App pipeline owns them only where Terraform genuinely does not manage that surface.

Do not assume omitting `app_settings` makes it externally owned. Provider update semantics may still manage the entire collection. If ownership cannot be split reliably, use one pipeline as the writer for the whole map, or a separate application configuration store with clearly separate data-plane ownership. Secret references can be configuration; secret contents remain externally rotated. Sensitive Terraform inputs can still be stored in state.

## Drift and Changes

No blanket `ignore_changes`, no ignore-all and no routine suppression to make plans green. Normal OS/app data changes outside Terraform's managed surface are not infrastructure drift. For real conflicts, remove duplicate writers or redesign the boundary. If a provider requires a narrowly scoped ignore for an unavoidable split, do not claim zero-ignore compliance: document and approve the exception or choose another ownership design.

Run scheduled refresh plans, route findings to the recorded owner, and reconcile approved emergency changes into code. Report out-of-band changes; do not auto-apply destructive remediation. Use import/moved blocks for adoption, preserve backups/state access controls, inspect replacements and follow dependency order. Never transfer ownership by merely removing a resource block without a reviewed state handoff.
