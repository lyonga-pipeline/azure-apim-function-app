# Reusable Workload Patterns 2.0

Deployable Terraform compositions for a defined first set of workload types. Local validation and mocked plans are not Azure deployment certification.

## Implemented Portfolio

| Pattern / deployable root | Composes | Deliberate boundary |
|---|---|---|
| `resource-services` | Dedicated or reused Key Vault, Standard StorageV2 accounts, user-assigned identities; private endpoints and central diagnostics for created services | Existing services stay in their current state; no secrets or shared network creation |
| `windows-function-app` | Dedicated/reused Windows Premium v3 plan, .NET isolated Function App, identity-based host storage, private ingress, diagnostics and host RBAC | No Consumption/Elastic Premium, Linux Functions or automatic code release |
| `web-app` | Windows/Linux .NET and Node.js, Linux Python Web App, dedicated/reused Premium v3 plan, private ingress and telemetry | Other runtime/container profiles require explicit extensions and tests |
| `azure-sql` | Entra-only logical server or reused server, workload databases, backup retention, private endpoint, diagnostics | No SQL VM/Managed Instance, schema deployment, automatic failover or data migration |
| `service-bus` | Premium namespace or reuse, queues/topics/subscriptions, filters, scoped Sender/Receiver RBAC, private access and diagnostics | No automatic message replication, application replay or runtime consumer deployment |
| `vmss-application` | Windows/Linux VMSS releases, pinned gallery image/application versions, private NICs, health repair, optional AMA/DCR ownership | Image Builder/gallery publication and app packaging belong to Engineering Enablement |
| `aks` | Private Standard AKS, zoned system/user pools, Entra RBAC, workload identity, managed node maintenance and monitoring | EE owns Kubernetes workloads; nodes use AKS-supported images, not custom gallery OS images |
| `container-apps` | Internal zoned environment or reuse, digest-pinned apps, UAMI registry/secret references, probes and scaling bounds | Single-revision delivery; shared DNS/RBAC supplied by their owners |
| `api-management` | Zoned classic Premium internal gateway, UAMI, TLS baseline and diagnostics | EE separately owns APIs/policies; no automatic multi-region gateway |
| `cosmos-db` | Private Entra-only NoSQL account, databases/containers, autoscale RU, data roles, continuous backup and ordered regions | Data migration and tested restore/failback remain operational gates |
| `postgresql` | Private Entra-only Flexible Server, zonal HA, databases, maintenance and retained/geo backups | Schema/users and recovery endpoint handoff remain delivery-owned |

Each entry has `patterns/<name>` and `implementations/<name>` with typed variables, outputs, tests and example tfvars. Copy neither shared resources nor states. The root wrappers intentionally mirror pattern inputs; update them together when evolving the interface.

The additional `implementations/function-stack` root demonstrates composing services and a Function App in one state with direct output-to-input references. Newly created private storage uses the ARM-only `modules/private-storage-account` child to avoid a private-endpoint/data-plane provisioning bootstrap dependency.

The eleven documented compositions are implemented with deployment roots, examples and tests. Other data platforms, optional service profiles and fully automated regional recovery are not implied. See [production qualification and scope](production-readiness.md). Existing catalogue modules are not automatically 2.0-certified.

## Recommended Ownership

**Recommended for Compeer: platform-owned spoke foundation and application-owned infrastructure in separate repositories, roots, HCP workspaces and states.** The reusable patterns remain in this catalogue and are published as pinned releases. The `implementations/` directories are application deployment-root templates, not additional spoke foundations. Existing foundation vaults, identities, storage and endpoints remain with their current owner; introducing 2.0 does not transfer them.

See [repository layouts, trade-offs and deployment sequence](repository-layouts/README.md) for the recommended structure and supported alternatives. Repository separation governs review/access boundaries; state separation governs deployment lifecycle and blast radius. Neither replaces scoped Azure credentials and apply authorization.

Use the [application dependency switches and ownership guide](application-dependencies.md). Function, Web and VMSS stack roots can create or reuse app-specific resources in the same state using enabled/mode switches and direct dependency wiring.

Use [application-owned observability](application-observability.md) for optional
workspace-based Application Insights and app alerts. New app components belong
in the existing app infrastructure state; the central LAW and enterprise routing
stay platform-owned. Existing spoke-owned components are not migrated.

- Spoke/foundation state: its resource groups, VNets, subnets, routes, NSGs and blueprint-provided vaults, identities, optional storage and endpoints. Shared DNS zones/links stay with their designated platform owner.
- Application infrastructure state: dedicated application identity, vault/storage where needed, application host, application-specific endpoint, approved RBAC and diagnostics where not policy-owned.
- Existing spoke-owned vault/storage/identity: consume it using explicit reuse mode. Do not redeclare or silently recreate it.
- Engineering Enablement: Image Builder configuration, certified Compute Gallery image versions, Gallery Application packages/versions, application delivery and validation.
- Cloud Enablement: resource patterns, infrastructure provisioning, private connectivity and infrastructure controls.
- One authorized Terraform workflow writes each Azure model. Engineering Enablement supplies approved release inputs; it does not also patch Terraform-owned image/application/settings/capacity fields through another API.

Dedicated application identities reduce cross-application permissions. Dedicated Function host storage avoids coupling unrelated applications. A vault is an application/environment security boundary, not necessarily one shared vault for every app in a spoke. See [ownership](ownership-and-composition.md) and [deployment](deployment.md).

## Deploy

Foundation deployment precedes application infrastructure on initial onboarding; application releases do not require a foundation apply unless its inputs actually change. Stack roots compose application dependencies with application hosts, not shared networking. Maintain separate production and nonproduction states and deployment identities.

1. Confirm existing resource groups, network/DNS contracts, approved central LAW or DCR, telemetry create/reuse ownership, identities, and deployment permissions.
2. Select an implementation root and configure its approved remote state/HCP workspace and federated identity. Examples deliberately contain no organization/backend secrets.
3. Replace dummy example values with client details. Provision application dependencies with resource-services if not already owned elsewhere; feed its non-secret outputs into the consumer root through approved output sharing or same-root module references.
4. Run `terraform init`, `terraform validate`, `terraform plan -var-file=terraform.tfvars.example`. Inspect replacements and permissions before an approved apply. Never apply dummy values.
5. Engineering Enablement validates code installation, authentication, readiness and recovery through its deployment workflow.

Local source paths reference existing catalogue modules. Keep the repository hierarchy; do not extract this folder alone without dependencies. Publish approved modules/patterns to versioned registry releases before production consumer adoption.

## Verification and Limits

Run `bash scripts/verify.sh` for format checks, provider initialization, validation and mocked Terraform tests. It does not deploy Azure. Windows VMSS password must be a protected workspace variable and is still sensitive state material. No secret values are exported.

Read [deployment](deployment.md), [VMSS handoff](vmss-delivery.md), [ownership](ownership-and-composition.md) and [story/recovery gates](delivery-and-resilience.md). Architecture approval, live network/identity checks, representative workload testing, migrations and measured recovery remain release gates.

See the [ticket 203439 resiliency assessment](resiliency/README.md) for the 13-question evidence checklist, service capability inventory, composition decisions and optional blob PITR contract. This is not a claim of completed regional DR or live recovery certification.

The [composition and lifecycle mapping](composition-and-lifecycle.md) aligns the screenshot's reusable modules with actual state owners, dependency edges, create/reuse modes and release/retirement procedures across all 11 patterns.

The new profiles pin AzureRM 4.81.0 for reproducibility. Provider upgrades are reviewed and tested changes. A clean mock plan is not proof of supported regional SKU capacity, network paths or a successful client deployment.

The .NET application profiles default to .NET 10; applications must target a supported compatible runtime before deployment. This does not change the Engineering Enablement-owned VM image requirements.

References: [module composition](https://developer.hashicorp.com/terraform/language/modules/develop/composition), [Functions storage](https://learn.microsoft.com/en-us/azure/azure-functions/storage-considerations), [VM Applications](https://learn.microsoft.com/en-us/azure/virtual-machines/vm-applications).
