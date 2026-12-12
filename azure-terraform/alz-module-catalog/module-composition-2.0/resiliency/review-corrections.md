# Enterprise Review Corrections

Reviewed December 12, 2026 against the current code, the refined Word document,
and authoritative Microsoft sources. The prior publication is tracked in Git at
`99515d8`; the claim that the folder exists only as untracked local files was
outdated. Original Word/PPTX copies and the distribution ZIP are local-only, not
the refined publication or pattern source.

## Confirmed Changes

| Review item | Disposition |
| --- | --- |
| VMSS timing | Name the 600-second default health-extension grace separately from PT30M repair grace, plus 15-second interval/3 probes. Add a configured-timer output and a mock override test; no timing/default or incident behavior change. |
| PostgreSQL geo backups | State on by default, explicitly configurable. Do not call this a warm regional replica or Azure's native default. |
| SQL retention spot-check | Reject fractional retention and Basic requests above 7 days; keep the General Purpose/35-day default and validate valid Basic/7-day use. |
| Criticality | Four proposed profiles and example planning targets, with mandatory/conditional question requirements. Actual targets require business impact analysis and approval. |
| Capability matrix | One-page Word summary of all 11 patterns, sourced from `catalog.json`; C/S/N with exact scope qualifiers. Reuse still requires assessment of the existing owner's configuration. |
| End-to-end RPO | Extend R02 within the same 13-question mapping and require a complete transaction dependency inventory and commit/reconciliation evidence. |
| Post-failover protection | Extend T02 and drill records with actual redundancy, backup/retention health, owner and reprotection evidence; time-bound risk acceptance for a degraded posture. |
| Control-plane survivability | Explicit HCP Terraform, pipeline/VCS, runner/network, state/artifact, IAM/break-glass and failed-region exercise fields, plus an approved outage fallback. |

## Microsoft Spot-Checks

- [VMSS application health extension](https://learn.microsoft.com/en-us/azure/virtual-machine-scale-sets/virtual-machine-scale-sets-health-extension): probe settings and health grace are distinct from [automatic repair grace](https://learn.microsoft.com/en-us/azure/virtual-machine-scale-sets/virtual-machine-scale-sets-automatic-instance-repairs). The 600-second health default is this pattern's selection, not a universal Azure default.
- [Storage planned/unplanned failover](https://learn.microsoft.com/en-us/azure/storage/common/storage-disaster-recovery-guidance): unplanned customer failover loses geo redundancy and leaves LRS. Planned failover retains geo redundancy but can alter zonal coverage. Verify the actual resulting profile before reprotection/failback.
- [PostgreSQL backup and restore](https://learn.microsoft.com/en-us/azure/postgresql/backup-restore/concepts-backup-restore): 7-35-day native retention, geo-backup creation-time constraints, asynchronous regional copies and post-restore work. This pattern selects 35 days and geo backups on by default; no universal five-minute regional RPO is asserted.
- [SQL automated backups](https://learn.microsoft.com/en-us/azure/azure-sql/database/automated-backups-overview): most SQL databases support 1-35-day short-term retention, while Basic supports only 1-7 days. The catalogue's default is not proof that a chosen SKU can use it.
- [Service Bus Geo-Replication](https://learn.microsoft.com/en-us/azure/service-bus-messaging/service-bus-geo-replication): Premium-only data/message-state replication differs from metadata-only Geo-DR; neither regional mode is provisioned here.
- [Key Vault reliability](https://learn.microsoft.com/en-us/azure/reliability/reliability-key-vault): service-managed regional behavior depends on supported paired regions; Microsoft initiates failover on a best-effort basis. Do not assume an app can force that failover or that post-failover operations are unrestricted.
- [App Service reliability](https://learn.microsoft.com/en-us/azure/reliability/reliability-app-service): zonal support needs a suitable tier, region/scale unit and at least two workers; it does not provision regional standby or a global traffic strategy.

These checks validate the design distinctions, not a live subscription, SKU
availability, recovery time or deployment. Exact region/quota/API constraints
remain a deployment gate.

## Remaining Release Gates

The historical evidence is 149 Terraform mock tests and a Checkov baseline of
75 passed / 24 failed. See [validation.md](validation.md) for this follow-up's
actual rerun results. No live deployment, HCP outage exercise, recovery drill,
registry release or organization-wide tier approval is performed. Security
findings require remediation or explicit approved disposition; the baseline is
not green. No finding is silently suppressed by these corrections.
