# Resiliency review and composition standard

User story 203439 is **partly implemented**, not a production disaster-recovery certification. The 11 patterns provide regional availability and selected data-retention controls. Most do not create a regional standby, routing, isolated backup or failover orchestration. Cosmos DB exposes ordered multi-region, single-write configuration. The remaining regional designs require workload-specific approval and implementation. Event Grid is not a pattern in this portfolio.

The engineering ticket's 13 questions are appropriate. Use the refined questions in [catalog.json](catalog.json), which separates native Azure options, actual pinned-pattern behavior, endpoint effects and qualification evidence. A service's uptime SLA, typical restoration time or replication interval is not an unconditional workload RPO/RTO guarantee. Review service documentation again at design approval because tiers, regions and APIs change.

## Implemented changes

- New Standard StorageV2 accounts can opt into eligible **block blob** PITR with `blob_point_in_time_restore_days`. The default is null and emits no restore policy. Versioning, change feed and soft delete remain prerequisites. The configured integer must be 1-364 and strictly shorter than `retention_days` (soft delete). This does not cover Azure Files, queues or tables and is not an isolated immutable backup.
- Resource-services rejects a PITR request on a reused account or without a blob private endpoint. Reused resources retain their existing owner and protection assessment.
- `storage_data_protection` reports configured controls for created accounts only. It explicitly reports no isolated immutable backup and no live restore test.
- Web App rejects zonal plans with fewer than two workers and rejects health-check eviction outside the supported 2-10 range. Health checks still require a meaningful application readiness path.
- Cosmos DB rejects a mismatch between the primary location and the first ordered region, and duplicate regional aliases after normalization.
- SQL short-term retention must be integral; Basic is limited to 1-7 days rather than the general 1-35 range. Selecting Basic with the default 35 days is rejected rather than silently changing the requested retention.
- Self-service passes the new storage input only for an approved immutable release marked `resiliency-v1`. Earlier base and `application-insights-v1` snapshots are frozen. Publish and qualify the new module release before enabling that revision in the client profile. No registry release or live profile is changed by these edits.

Example for an existing **create-mode** storage entry with its blob private endpoint already declared:

```hcl
retention_days                     = 30
blob_point_in_time_restore_days     = 7
```

Do not enable retention changes or immutable locks on existing production data without change approval and an impact assessment. PITR becomes useful only after its prerequisites have accumulated recoverable history.

## Composition decision

The [implementation-level composition and lifecycle mapping](../composition-and-lifecycle.md) covers all 11 patterns, exact writer boundaries, screenshot decisions, dependency edges and publish/upgrade/transfer/retirement procedures. Additive `composition_contract` outputs expose selected ownership and resource relationships without claiming live readiness or external approvals. Function-stack guards prevent duplicate host roles and missing private host-storage service paths; telemetry outputs distinguish component, alert and publisher-grant owners.

Follow HashiCorp's flat module-composition and dependency-injection approach. Publish small secured base modules and opinionated application patterns. Use create/reuse contracts and stable outputs, not duplicated ownership.

| Boundary | Resource and state owner | Lifecycle |
| --- | --- | --- |
| Foundation | Platform network state owns VNet, subnets, subnet NSGs, routes and shared DNS zone/link ownership | Approved foundation changes, independent from application releases |
| Application dependencies | Application state owns new identities, vault/storage dependencies and private endpoints; reuse references remain owned by their creating state | Same-state direct outputs where lifecycle and access align |
| Host and observability | Application infrastructure state owns hosting and optional workspace-based Application Insights; central Log Analytics remains platform-owned | Secured defaults with explicit reviewed overrides |
| Delivery | Engineering Enablement/app team owns code, certified images/packages, API content and operational runbooks | Do not let two tools manage the same revision or resource settings |
| Recovery operations | Named incident operator owns promotion, traffic cutover, fencing, reconciliation and failback | Approved service API/runbook, followed by Terraform reconciliation |

Keep the screenshot's reusable plan, Insights, vault, storage and private-endpoint building blocks. Change the following:

1. An NSG is associated with a subnet or supported NIC, not with each private endpoint. The endpoint NIC is Azure-created. Configure private-endpoint network policies on the hosting subnet when NSG/UDR enforcement is required. Do not create an independent NIC/NSG per endpoint.
2. Foundation owns subnet security and shared DNS once. Application patterns consume IDs. Separate integration and endpoint subnets as required by delegation, routing and trust, not a subnet per service merely to mirror a diagram.
3. Keep application-scoped endpoints with their service lifecycle, but inject subnet/DNS IDs. Central DNS changes need an approved single writer or delegated workflow rather than broad application permissions over the DNS estate.
4. Use separate state for different owners, permissions or lifecycles. Do not create a state for every leaf module or nest the foundation inside the application. Stack examples intentionally share application dependencies and hosts in one state when their lifecycle aligns.
5. App teams control application telemetry within the published secure interface. Moving existing spoke telemetry requires an explicit state/ownership migration, not a second creation. These changes do not move existing resources.
6. AKS nodes use supported AKS-managed images and upgrade controls. Generic VMSS golden-image contracts do not apply to managed AKS nodes.
7. Container Apps Terraform currently owns the selected revision/settings surface. A separate code-delivery system must not concurrently mutate it. Split ownership explicitly before changing that workflow; blanket `ignore_changes` is not the default solution.

## Recovery design and release gates

For each component, record topology and failure scope (instance, zone, region, corruption, compromised administrator and external dependency). Distinguish data, configuration, secrets, message state and artifacts. Approve business RTO/RPO before selecting a tier; zero must be justified, not assumed.

Recovery sequence: detect and declare, authorize/fence, confirm secondary seeding and lag or select a clean restore point, recover data and identity/secret access, verify regional network/DNS/capacity, deploy hosts/artifacts, activate consumers, cut over traffic, validate business transactions and reconcile messages. Rehearse failback separately. Steps can run in parallel, but measure elapsed critical-path time from the agreed incident start to transaction recovery.

Health probes require meaningful readiness, intervals, thresholds, timeouts, retries and client/DNS cache behavior. App Service checks run on service-defined intervals; the pattern's 2-10 eviction range is not a regional RTO. VMSS has a 15-second probe interval, 3 consecutive probes, a default **600-second application-health grace**, and a separate hardcoded **PT30M automatic-repair grace**. `recovery_configuration` reports both without changing defaults. Do not add these timers to claim an outage RTO. AKS/Container Apps probes cannot prove that external state is recoverable.

SQL failover-group listeners can preserve endpoint names when a group is actually configured; this pattern does not create one. PostgreSQL geo-restore creates a new server and requires endpoint/identity handoff. Cosmos clients need supported SDK region preferences and retry/consistency behavior. APIM, Functions, Web Apps, AKS, Container Apps and VMSS require an explicit routing and data strategy for regional recovery.

Service Bus Premium **Geo-Replication** can replicate messages/state; metadata-only **Geo-Disaster Recovery** cannot. Neither is provisioned here. Validate selected mode, secondary readiness, lag, promotion and client reconnect. Producers/consumers still need idempotency, duplicate handling, DLQ inspection and reconciliation. Event Grid needs a separate delivery, retry/dead-letter and replay assessment; do not claim automatic cross-region message durability from this portfolio.

Replication also copies corruption and deletions. Soft delete, PITR and purge protection are not proof of immutable isolated backups. Assess supported vault backup, immutability/soft delete, separate authorization via Resource Guard/MUA and clean-room restore. Do not auto-enable irreversible vault locks without security approval, workload-support verification and tested recovery. No backup vault or lock is created by this change.

Minimum tiers and regional support must be verified per component: Service Bus regional data replication requires Premium; the current host defaults use Premium v3, APIM uses classic Premium, AKS uses Standard control-plane tier, PostgreSQL uses General Purpose and Storage uses Standard StorageV2. These selections alone do not establish a regional recovery solution.

Estimate cost from quantities and current contracted rates: primary compute/data + secondary capacity/storage + replication transfer/operations + router/private connectivity + backup/retention + monitoring + recovery drills. Divide the total by the approved single-region baseline for the multiplier. Model steady-state and disaster burst separately. A universal 2x or 2.5x estimate is not defensible without workload volume, tier, geography and discounts.

## Offline evidence record

### Criticality profiles and proportionate evidence

The four profiles in `catalog.json` are **proposals and illustrative planning targets**, not approved Compeer policy, guarantees or infrastructure defaults. Business impact analysis and the business owner select the actual targets and approve the classification. A tier does not automatically enable replication, change SKUs, write Azure tags or authorize added cost. A zero-RPO target can require capabilities this catalogue does not expose.

| Profile | Example use | Illustrative RTO / RPO upper target | Mandatory questions |
| --- | --- | --- | --- |
| tier-0 | Mission-critical transaction | 15 minutes / zero committed-transaction loss | All 13 |
| tier-1 | Business-critical production | 1 hour / 15 minutes | All 13 |
| tier-2 | Standard recoverable service | 24 hours / 4 hours | R02, T01-T03, P01-P02, F01-F03 |
| tier-3 | Noncritical / reproducible development | 72 hours / 24 hours | R02, T02, P01-P02, F02-F03 |

Every question needs a disposition. Mandatory means a substantive answer or an explicit approved applicability exception, not a mandatory multi-region deployment. Other questions are conditional on the selected capability and failure scope: concise N/A with a reason, owner and evidence is enough when not applicable. Mandatory N/A additionally requires `not_applicable_approval_reference`. This prevents scratch data from inheriting a tier-0 replication design while preserving an accountable decision. Security requirements and applicable legal retention are not waived by tier.

### Transaction consistency and post-failover protection

R02 also asks: **After recovery of the app, database and queue, which acknowledged business transactions are still complete and consistent?** Record the commit boundary, checkpoints, transactional outbox/inbox, deduplication and reconciliation evidence. Do not calculate combined RPO by simply choosing the largest component RPO. Drill measurements refer to the agreed end-to-end transaction, not independently healthy services.

T02 must inventory the **actual** post-failover redundancy, retention, backup health and replication lag before normal risk posture is declared restored. Customer-managed unplanned Storage failover leaves LRS until geo protection is re-enabled; planned failover retains geo redundancy but can change zonal coverage. PostgreSQL geo backups are **on by default** here but remain configurable; geo restore and HA/identity/grants/protection must be rechecked. These service-specific effects are not a generic safe Terraform apply. See [Microsoft Storage failover](https://learn.microsoft.com/en-us/azure/storage/common/storage-disaster-recovery-guidance) and [PostgreSQL backup/restore](https://learn.microsoft.com/en-us/azure/postgresql/backup-restore/concepts-backup-restore).

Record reprotection as `restored` with evidence, or `accepted_degraded` with a named owner, risk-acceptance reference and deadline. The latter permits human review of an exception, not production certification. Reviewers must confirm approvals remain valid and escalate overdue reprotection.

### Deployment-path survivability

F03 explicitly covers HCP Terraform organization/workspaces, scoped outputs/state access, VCS and pipeline, recovery-region/private runner network/DNS/egress, artifacts/providers, workload identity and break-glass access. Exercise the path with primary-region runners and their network/dependencies unavailable. Also plan for HCP/VCS/pipeline unavailability: pre-approved service API/restore runbooks may be the incident path, followed by state reconciliation when the control plane returns. Do not copy state secrets to an unmanaged location or assume SaaS availability because compute is in another region. A reference to an untested runbook is not control-plane recovery proof.

```sh
python3 scripts/assess_resiliency.py --template > /tmp/workload-review.json
python3 scripts/assess_resiliency.py /tmp/workload-review.json
```

Review records now use **schema 1.1.0**. Migrate older 1.0.0 records with the new template; they no longer qualify as complete without the added evidence. This is an assessment-record change, not a Terraform input/schema or frozen self-service snapshot change.

The template deliberately starts incomplete. Fill all 13 dispositions for every selected pattern according to the chosen profile. `tier_selection` records rationale/approval. Give components stable IDs; `transaction_recovery` accounts for every assessed component and external dependency and links the commit/reconciliation evidence. `recovery_control_plane` records the HCP/pipeline/runner/access/fallback exercise. Each `recovery_tests` entry includes transaction evidence, measured end-to-end RPO/RTO, failback and `post_failover_protection`. Remove scopes only with an explicit reviewed applicability decision. A drill exceeding an approved target fails the record check. Illustrative tier targets are not enforced as policy or copied into approved targets.

Exit 0 means `complete_for_human_review`, **not production-ready**. The tool never connects to Azure, fetches reports, verifies approvals or certifies measurements. A reviewer must validate provenance, dates, scenario realism, data-loss accounting and test results. Unknown dependencies cannot be discovered by this offline linter.

## Outstanding deployment gates

| Gate | Accountable owner | Required evidence |
| --- | --- | --- |
| Workload-specific DR topology and supported SKU/regions | App architect and platform | Approved design with all downstream dependencies and capacity |
| Backup/cyber recovery | Security and data owner | Isolation/immutability design and clean-data restore drill |
| Routing, secrets and replay | EE and application operator | End-to-end regional failover and failback reports |
| Targets and cost | Business owner and FinOps | Approved RPO/RTO and priced baseline/DR bill of materials |
| Module release | Platform maintainers | Immutable publication, compatibility tests and reviewed profile revision |
| Live deployment qualification | Cloud Enablement and application team | Credentialed pilot plan/apply, probes, restored transactions and measured data loss |
| Security findings | Platform and security | Resolve or formally disposition the Checkov findings; do not label the current baseline green |

No live deployment, recovery drill, registry publication, Confluence publication or ticket closure is performed by this local work. The Word briefing and slide deck are for design review, not operational certification.
