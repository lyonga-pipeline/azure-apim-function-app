# Delivery and Resilience

## Story Coverage and Remaining Evidence

| Story | Deliverable in this folder | Still required |
|---|---|---|
| 185958 consumption modes | Ownership/composition standard | Consumer and platform review |
| 185964 validation | Composition, root example and negative tests | Live Azure compatibility and workload integration tests |
| 185968 governance | Ownership, exceptions, drift and release rules | Architecture approval and publication |
| 185972 repository structure | Eleven typed workload/support roots plus a same-root Function stack example | Publish approved consumer repository template |
| 185975 integration | Explicit dependency inputs, modules, private access, diagnostics ownership | Wire actual client producer output contracts and validate live access |
| 185977 golden deployment template | Composed Function App root using catalogue resource modules | Deploy pilot, validate security, publish version; not a golden OS image |
| 188244 DR network design | Required network decisions below | Network architect design, verified region/IP plan and approval |
| 203439 resiliency questions | Revised assessment below | Service/SKU evidence and measured recovery results |

Documentation or contract tests alone do not close deployment or approval acceptance criteria.

## Consumer Repository Layout

```text
application-infrastructure/
  README.md                 # owner, dependencies, deployment and recovery
  environments/
    nonprod/                # independent state and federated identity
      backend.tf
      versions.tf           # Terraform/provider constraints
      providers.tf
      dependencies.tf       # platform output adapters and Azure validation
      main.tf               # pinned registry pattern call
      variables.tf
      outputs.tf            # non-secret, versioned consumer contract
      terraform.tfvars.example
    prod/                   # same schema; separate values and approvals
  tests/                    # unit/negative and integration test definitions
  pipelines/                # validation, security, plan, approval, apply
  docs/
    ownership.md
    recovery.md
```

Keep secrets and state out of Git. Commit provider locks per root, pin module releases, validate examples in CI and upgrade with reviewed release notes. Stable keys represent business roles, not list indexes. Reuse pipeline templates; environment state/permissions remain separate.

## Release Gates

1. Format, validate, tests for create/reuse, invalid combinations, defaults, overrides and protected settings.
2. Secret/IaC scanning, policy gates, provider/module compatibility checks, dependency ownership review.
3. Nonprod deployment with approved subscriptions, private runners, DNS/Key Vault reachability and least-privilege control/data-plane roles.
4. Verify app authentication, private origin access, log delivery, alerts, runtime configuration, rejected public paths and one configuration writer.
5. Verify repeat plan is clean; exercise import/move and upgrade paths, rollback and restore. Record evidence before registry release and production approval.

## Resiliency Assessment per Workload

Start with business-approved recovery tier, RTO/RPO and dependency inventory. A resource SLA or replication latency is not an end-to-end recovery guarantee.

| Area | Questions and required evidence |
|---|---|
| Failure scope | Which process, VM, zone, region, identity, network and cyber scenarios must survive? What is excluded? |
| Data/RPO | Which data/configuration/messages replicate, synchronously or asynchronously? Is any RPO guaranteed or only targeted? Initial seed time, lag alert and consistency/replay behavior? |
| Service/RTO | Who detects and declares failure? Which API/runbook performs cutover? Include detection, approval, restore, capacity, DNS/client cache, retries and application validation in measured RTO. |
| Routing/dependencies | Secondary ingress, private endpoints/DNS, firewalls, routes, certificates, secrets, identity, registries and on-prem dependencies available independently? Is return routing symmetric? |
| State/messages | Does the exact service/SKU replicate messages or only metadata? Define replay, ordering, duplicate handling, dead letters and consumer idempotency. Do not assume Event Grid and Service Bus behave identically. |
| Recovery protection | Actual PITR support/retention, backup isolation, immutable/soft-delete controls, authorized restore path and recovery from compromised credentials? Replication is not a backup. |
| Operations | Failback/resynchronization, split-brain prevention, data reconciliation, rollback limits, degraded capacity and observable health gates? |
| Cost/support | Supported region/SKU, quota/capacity reservation, licenses, storage, operations, egress and tested cost model. No universal 2x multiplier. |

Record for every component: owner, exact service/SKU/version, provider support, source/date, configured inputs, unsupported capabilities, target versus measured RTO/RPO, test evidence and outstanding decisions. Terraform provisions recovery capability; it is not the default emergency failover orchestrator. Use service-specific approved workflows and reconcile resulting infrastructure state afterward.

## DR Network Design Inputs

Network architecture must confirm primary/secondary regions, non-overlapping CIDRs, hub/spoke and inter-region topology, gateway/SD-WAN/BGP advertisements, inspection and symmetric failover routes, DNS forwarding/private-zone links, Cloudflare/ingress health routing and recovery management access. Include isolated restore-test networks and failback sequence. Do not fabricate secondary-region prefixes or enable failover from generic defaults.

Platform recovery should not depend solely on runners, state access, DNS or credentials in the failed region. Test recovery control-plane access and application transactions, not merely successful Terraform apply.
