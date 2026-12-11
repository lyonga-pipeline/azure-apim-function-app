# Composition, Ownership and Module Lifecycles

This is the implementation-level companion to [ownership](ownership-and-composition.md), [dependency switches](application-dependencies.md) and [ticket 203439](resiliency/README.md). Proposed team responsibilities require named workspace/pipeline owners and approval in each consuming deployment; this document is not evidence that teams have accepted them.

## Screenshot alignment and justified departures

| Screenshot building block | Implemented composition | Decision and reason |
| --- | --- | --- |
| Function App with identity and alerts | `patterns/windows-function-app` consumes an explicit identity and host-storage contract; optional `application-observability` provides Insights and alerts | Keep. Host, identity, telemetry and grants have explicit, independently reported writers. |
| Separate App Service Plan | Function and Web patterns call the base service-plan module only in create mode | Keep. Reusing a shared plan neither adopts it nor changes its lifecycle. |
| Separate App Insights Module | Optional application-owned workspace-based component with explicit create/existing modes | Keep. Central LAW/AMPLS and action groups remain external. Alerts/grants can have a different owner from a reused component. |
| Virtual Network Module containing subnets and NSGs | The foundation owns VNet/subnets/delegation, subnet NSGs/routes and shared DNS once | Keep the boundary, not a second application-owned copy of the foundation. Inject subnet/DNS IDs. |
| App Service Subnet and Integration Subnet | Private endpoint subnet supplies inbound private access; delegated integration subnet supplies outbound VNet integration | Clarify. Ordinary App Service/Functions are not deployed as VMs inside a workload subnet. An ASE is a different architecture and is not implied here. |
| Vault and Storage modules with endpoint modules | `resource-services` composes each new service and its endpoint children as siblings | Keep the capability grouping. Flat composition makes ownership and value dependencies visible without deep wrapper nesting. |
| Private endpoint with separate NIC and NSG | One endpoint child manages the endpoint and its DNS zone group, using the platform subnet/zone | Override. Azure creates the endpoint NIC. Do not independently declare that NIC or create an NSG per endpoint. Apply NSG/UDR policies on the hosting subnet when required. |
| Blob, File, Queue, Table endpoints | Create only declared service-specific endpoints | Keep explicit selection. The dedicated private Function-host profile requires blob/queue/table paths; a file endpoint is not universal, because this profile disables the content share. |

Azure references: [App Service VNet integration](https://learn.microsoft.com/en-us/azure/app-service/overview-vnet-integration), [App Service private endpoints](https://learn.microsoft.com/en-us/azure/app-service/overview-private-endpoint), [private endpoint network policies](https://learn.microsoft.com/en-us/azure/private-link/disable-private-endpoint-network-policy). Terraform references: [module composition](https://developer.hashicorp.com/terraform/language/modules/develop/composition), [targeted hidden dependencies](https://developer.hashicorp.com/terraform/language/meta-arguments/depends_on).

## Dependency graph and state boundaries

```mermaid
flowchart TD
    F[Platform foundation state: RG, VNet, subnets, NSGs, routes, shared DNS]
    M[Platform management state: central LAW, AMPLS and action groups]
    R[Application root: one state per application environment and lifecycle]
    S[resource-services: selected create or existing dependencies]
    H[Function or Web host: create or reuse plan, consume identity and storage]
    E[Service-scoped private endpoints and DNS zone groups]
    O[Application observability: optional Insights, publishing grants and alerts]
    D[EE delivery: code, packages and approved runtime data]
    F -->|approved subnet, DNS and RG outputs| R
    M -->|approved nonsecret monitoring IDs| R
    R -->|composes once| S
    R -->|composes host| H
    S -->|identity and host-storage contracts| H
    S --> E
    H -->|host endpoint| E
    H --> O
    D -->|deploy after network, IAM and readiness checks| H
```

`implementations/function-stack` and `web-stack` instantiate `resource-services` once and inject outputs directly into the host. They explicitly disable dependency-layer Insights so the host is the one selected telemetry component owner. `vmss-stack` keeps dependency and VM-monitoring inputs separate; VMSS does not auto-instrument an application merely by creating Insights.

Resource ID references establish the resource graph. Targeted output dependencies carry hidden endpoint/RBAC readiness ordering where needed; this does not prove Azure propagation or application health. Do not replace direct references with a broad module `depends_on`, a sleep resource or copied IDs. Cross-state orchestration must wait for producer apply, compatible outputs and approved access, then verify connectivity and runtime readiness separately.

## Exact writer boundaries

| Surface | Sole writer | Consumer contract |
| --- | --- | --- |
| RG, VNet/subnets, delegation, NSG/UDR association and shared DNS zone/links | Named foundation workspace | Approved IDs; no foundation resources declared by the application pattern |
| New storage/vault/configuration/UAMI | Named application workspace | `mode=create`, stable role key; tags are not proof of ownership transfer |
| Existing dependencies | Existing creating workspace | `mode=existing`, `existing_owner`; no matching create resource, endpoint or diagnostics here |
| New service private endpoint and DNS zone group | Application service lifecycle | Explicit subnet and approved zone IDs; the group is distinct from the shared zone/link |
| DNS registration authorization | Named DNS owner/delegated workflow | Least privilege to the selected zone only; no permission to manage the DNS estate merely to join a zone group |
| Data-plane role assignment | One named authorization/application workspace per principal, scope and role | `manage_access` delegates only the declared assignment, not the underlying resource |
| Function host-storage assignments | Function pattern or external authorization owner, selected by `host_rbac_owner` | Generic `access_bindings` cannot repeat reserved host roles for the selected host identity/account |
| Diagnostics and collection associations | Terraform OR policy, selected for the managed target | Existing services remain with their owner; an external policy selection requires evidence, not a fabricated workspace name |
| Insights component, publishing grants and alert | Recorded owner of each object | `owner`, `publisher_role_assignment_owner`, `alert_owner` are distinct outputs; reused component ownership is unchanged |
| Host infrastructure, runtime version and settings map | Named infrastructure pipeline | EE must not concurrently write the same provider-managed map/revision |
| Code/images, nonsecret config data, secret values/rotation, database schema/data | Approved EE/application/data/secret workflow | Explicit artifact versions and data-plane boundaries; infrastructure carries references, not secret values |

Network owner IDs are not inferred from ARM IDs. Record actual foundation/DNS/management workspace names in the deployment handoff. Similarly, `external` host RBAC and `policy` diagnostics require a named producer and proof of the required assignments/settings before release. Output metadata does not grant access or verify those claims.

## Mapping for all 11 patterns

All paths below are relative to `patterns/`. An application-scoped instance is written by its declared `owner`; if AKS/APIM or another service is shared, its platform instance is owned by the platform state and applications consume it instead of redeclaring it.

| Pattern | Created capability and dependencies | Reuse and lifecycle boundary |
| --- | --- | --- |
| `resource-services` | identity/storage/vault/configuration modules, their endpoints, declared containers, grants and diagnostics | Per-entry enabled/create/existing. Data resources outlive code releases. Exposes `composition_contract` with actual enabled resource owners, endpoint edges and grant writers. |
| `windows-function-app` | Function host, optional plan, host roles, endpoint, diagnostics and optional telemetry | Reuse plan/host storage/identity/endpoint with recorded owners. Host-role writer explicit. Code is separate from host infrastructure; settings remain single-writer IaC. |
| `web-app` | Windows/Linux host, optional plan, endpoint, diagnostics and optional telemetry | Reuse plan and identity. Endpoint is app-owned. App package rollout differs from host/plan replacement. |
| `azure-sql` | Logical server if selected, database modules, create-mode server endpoint and database diagnostics | Existing logical server retains its owner. Databases declared here are owned here even on a reused server. Data migrations, retention and restore gate retirement. |
| `service-bus` | Premium namespace if selected, queues/topics/subscriptions/rules, grants, create-mode endpoint/diagnostics | Existing namespace retains its owner; declared child entities and grants remain application-owned. Drain/replay and client contracts gate entity retirement. |
| `vmss-application` | Regional scale-set releases, VM applications/extensions and selected collection association | Consumes identity, subnet, image/package versions and monitoring IDs. Rebuildable compute is not a backup strategy. EE owns certified artifacts; rollout/drain precedes retirement. |
| `aks` | Managed cluster, selected node pools, diagnostics and optional telemetry | No cluster-reuse switch. A shared cluster is consumed outside this creating pattern. Managed node images/upgrades are AKS-supported; manifests/PVs have their own delivery/protection lifecycle. |
| `container-apps` | Environment if selected, apps/revisions, diagnostics and optional telemetry | Existing environment retains its owner. Zone/region/environment changes can require migration; Terraform owns the current selected revision surface until a deliberate ownership split is approved. |
| `api-management` | Classic Premium internal service, diagnostics and optional telemetry | No service-reuse switch. Shared service is consumed, not recreated by each app. API/policy content has a separate writer/state; certificates and backend recovery need coordination. |
| `cosmos-db` | Account, databases/containers, data roles, endpoint, diagnostics and optional telemetry | No account-reuse switch. Account/region/partition-key and container changes require data migration review. Restore/failover and routine Terraform reconciliation are distinct workflows. |
| `postgresql` | Server, databases, Entra access, endpoint, diagnostics and optional telemetry | No server-reuse switch. Server/zone/region and restore changes require migration/failback review; schema and data delivery are separate from the infrastructure owner. |

## Module and resource lifecycles

| Phase | Required action | Do not do |
| --- | --- | --- |
| Design | Identify business targets, every dependency, exact state/pipeline owners, scope, create/reuse mode, diagnostics/RBAC writer and retirement requirements | Infer ownership from names or assume central subscription Contributor permits DNS/RBAC changes |
| Publish | Test base modules and patterns together, preserve frozen input contracts, publish immutable semantic versions with release notes | Change an already-published version or silently point a registry consumer at another team's source checkout |
| Compose | Pin an approved release in each app/environment root. Resolve foundation outputs and inject typed dependency contracts | Create a foundation copy, declare the same service twice, or make one state per leaf solely because a box exists in the diagram |
| Provision | Apply producer first, then resource services/host/selected children through Terraform's graph; review actual replacement and deletion actions | Treat enabling a module or a green plan as proof of network, role propagation, seed or application readiness |
| Deliver | EE deploys approved code/artifacts and verifies transactions, probes, telemetry and data access | Write a second copy of Terraform-managed app settings or Container Apps revision configuration |
| Upgrade | Review release/API/provider compatibility, pin changes, drift, replacement and migrations; rehearse rollback | Blanket `ignore_changes`, automatic destructive remediation, or universal `create_before_destroy` on globally unique names/data resources |
| Recover | Use approved failover/restore runbook, fencing and message reconciliation; then review IaC drift/failback | Let an unattended apply reverse a promoted topology or use Terraform resource creation as the incident runbook |
| Transfer | Freeze both writers; verify backup/state access and plan. Coordinate source removal without destroy and destination import; verify one writer before resuming | Assume `mode=existing` or a `moved` block alone transfers between states, manually copy state secrets, or briefly allow both states to manage the same object |
| Retire | Approve retention/legal-hold and restore evidence; drain traffic/messages/jobs, remove consumers/grants/endpoints, then delete only owned service resources and finally dedicated network capacity | Use `enabled=false`, map removal/rekeying or create-to-existing as a harmless pause switch; destroy a shared plan/subnet/zone or retained data automatically |

The precise order follows the reviewed graph and service semantics. Back up/export data before approved destructive steps and preserve required immutable/retained copies. Resource locks and `prevent_destroy` can be additional controls where supported, but are not substitutes for approval; removing configuration can remove Terraform lifecycle protection. No new blanket lock or forced replacement is introduced by this change.

For within-state address/key refactoring, use reviewed `moved` blocks. For cross-state transfer, use a version-supported source `removed` block with `destroy=false` and destination `import` workflow (Terraform 1.7+), reviewing the plan in each state and protecting state backups. A `moved` block does not by itself transfer ownership between states. Follow [HashiCorp's state-refactoring procedure](https://developer.hashicorp.com/terraform/language/state/refactor); this change performs no transfer.

## Handoff and evidence

For each producer/consumer edge, record: resource/settings address, resource ID, producer repository/workspace and contact, consumer repository/workspace, contract version, exact permitted writer, IAM scope/role, deployment ordering, readiness evidence, version/retention/replacement constraints and retirement approver. Track foundation, DNS, central monitoring, external authorization, runtime config and secret rotation explicitly. Use scoped nonsecret outputs, not state-wide access merely to obtain one ID.

`resource-services.composition_contract` exposes deployed selection, not organizational acceptance or a complete live graph. Disabled entries are omitted. Reused service owners and delegated role writers remain distinct. The Function stack forwards that contract and its host/plan/telemetry selection; Web/VMSS expose it under `services.composition_contract`. Central network/monitoring and external runtime dependencies must still be recorded in the handoff.

No composition changes adopt deployed resources, change frozen self-service input schemas, auto-enable app dependencies or complete live recovery/security approvals. See [validation and remaining release gates](resiliency/validation.md).
