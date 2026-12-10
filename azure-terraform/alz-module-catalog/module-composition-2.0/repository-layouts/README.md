# Repository and State Architecture

## Recommended Operating Model

Use a platform repository for spoke foundations and an application repository for application infrastructure. Publish reusable 2.0 patterns from this catalogue. Each deployable root has its own workspace, state and scoped deployment identity; production and nonproduction never share state.

The layout directories below are ownership and repository scaffolds, not deployable Terraform roots. The real application root templates remain in `../implementations/` to preserve their tested local module paths. Do not move or flatten those paths and assume they still resolve. When publishing consumer repositories, replace development-local module sources with approved, pinned registry releases and validate the resulting consumer root.

## Options and Trade-offs

| Layout | Advantages | Costs and risks | Fit |
|---|---|---|---|
| Same repository, same state | Direct references; simplest initial orchestration | Shared locks, credentials and blast radius; coupled release lifecycle | Small workload with one owner and matching lifecycles |
| Same repository, separate states | Unified visibility; independent plans and permissions | Requires protected paths, required reviews, scoped triggers and independent apply authorization | Acceptable where repository governance supports both owners |
| Platform foundation repository plus application infrastructure repository | Clear change authority; independent releases; protects centrally governed networking | Requires a stable output contract and automated onboarding | **Compeer default** |
| Separate repository for every layer | Strong administrative isolation | Coordination overhead and additional contracts | Use only for actual organizational or compliance boundaries |

No repository count is universally required. Separate state by ownership, privilege, lifecycle and blast radius. Select repositories according to who can approve and execute changes, not merely who needs to read the code.

## Recommended Physical Structure

```text
catalogue-repository/
  patterns/                         # Versioned reusable patterns
  implementations/                  # Tested consumer-root templates

platform-foundation-repository/
  workloads/<application>/<environment>/
    main.tf                         # Pinned existing spoke blueprint
    variables.tf
    outputs.tf                      # Approved nonsecret foundation contract
    terraform.tfvars

application-infrastructure-repository/
  infrastructure/<environment>/
    main.tf                         # Pinned 2.0 application compositions
    variables.tf
    outputs.tf
    terraform.tfvars                # Create/reuse choices and reviewed overrides
  pipelines/
```

Foundation roots can remain in the existing platform-managed catalogue repository where that is the established operating model. A dedicated platform repository is a logical ownership boundary, not a mandate to relocate already deployed roots. Application source and delivery may share the application repository or remain in an existing delivery repository.

## Ownership Contract

| Surface | Writer |
|---|---|
| VNet, subnets, NSGs, routes and existing foundation services | Current platform/foundation state |
| Hub, peering, IPAM and shared DNS | Designated platform/network state |
| Application hosts, databases and additional dedicated storage/vault/identity | Application infrastructure state |
| Existing foundation vault/storage/identity | Foundation remains writer; application uses explicit reuse |
| Private endpoint | Service-owning state unless an explicit platform endpoint service owns it |
| Private DNS zone group | Exactly one of policy or Terraform; confirm implementation support before adoption |
| Golden images and Gallery Application packages | Engineering Enablement publication workflow |
| App releases and runtime data | Delivery workflow within the documented Terraform setting boundaries |

Application `create` switches apply only to new, dedicated dependencies. `existing` mode resolves a known dependency without taking ownership. Do not disable a foundation resource switch to transfer an existing resource: perform a reviewed state handoff/import with a non-destructive plan. Resource groups may be foundation- or application-owned, but never both.

**DNS release constraint:** current 2.0 profiles manage private DNS zone groups through Terraform. The desired policy-owned DNS model must not be activated against the same groups. Before using these profiles with a DNS-injecting policy, implement and test an explicit policy-owned mode, or obtain an approved ownership exception. This guide does not claim that mode is already implemented.

## Initial Deployment Sequence

The [Git-based spoke vending implementation](../../implementations/spoke-vending/README.md) provides the platform-side request form, validation, generated foundation repository and HCP project/four-workspace bootstrap. Its optional application-infrastructure switch defaults off. When enabled for a new request, it additionally creates an application repository and four application workspaces in the same HCP project, using separately scoped deployment identities and workspace-only application team grants. Application roots consume an approved pinned 2.0 pattern and remain gated on the foundation output contract; no existing state is adopted and no Azure infrastructure is applied by bootstrap.

1. Platform approves application/environment scope, address allocation, foundation configuration, owners and deployment identities.
2. Foundation workspace provisions or updates the existing blueprint and publishes approved nonsecret IDs and contract version. Never publish secret values or give full state access just to share IDs.
3. Application root consumes the contract through approved output sharing or explicit reviewed inputs. Current templates accept typed inputs; client-specific output adapters require the actual producer contract.
4. Application workspace creates runtime infrastructure and only the additional dependencies selected for creation. Reused resources remain unchanged under their owning state. Apply delegated RBAC only through its authorized writer.
5. Engineering Enablement deploys approved packages/image versions. Validate private DNS, authorization, readiness, diagnostics, a second no-change plan and recovery before production release.

Subsequent app releases do not rerun the foundation by default. A network change runs its owning workspace, followed by affected consumer validation. Avoid bidirectional output dependencies. Retire application consumers before foundation dependencies; review destructive plans and retention requirements explicitly.

## Same-repository Alternative

```text
application-repository/
  infrastructure/spoke/<environment>/        # Foundation workspace/state
  infrastructure/application/<environment>/  # Application workspace/state
  pipelines/
```

Require platform/network CODEOWNERS with enforced reviews on the spoke paths, protected branches, controlled pipeline definitions, path-scoped workspace triggers and separate apply authorization. CODEOWNERS and path filters are not security boundaries by themselves: enforce HCP workspace permissions and least-privilege federated Azure identities. Changes to shared inputs/modules must trigger every affected consumer validation.

## Mapping to This Catalogue

- `implementations/function-stack`, `web-stack`, `vmss-stack`: compose application dependencies and hosts within application state.
- Other `implementations/<workload>` roots: workload-specific consumers; receive foundation/dependency contracts as typed inputs.
- `implementations/resource-services`: optional dedicated dependency root when there is a genuinely independent owner/lifecycle, not a mandatory extra state per application.
- `patterns/` and `modules/`: reusable code, not separate state owners merely because they are modules.

References: [HashiCorp workspace structure](https://developer.hashicorp.com/terraform/cloud-docs/recommended-practices/part1), [Microsoft platform and workload team responsibilities](https://learn.microsoft.com/en-us/azure/cloud-adoption-framework/ready/considerations/devops-teams-topologies).
