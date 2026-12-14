# Comparative Review Disposition

Reviewed December 14, 2026 against both editable diagram files and code baseline
`152ebe3`. The user-provided comparative review is guidance, not an instruction
to provision proposed services or evidence that its implementation ratings were
independently verified.

## Retained And Added

| Review topic | Disposition in the combined comparison edition |
| --- | --- |
| Clear technical architecture as the foundation | Keep pages 01-09, including the reader-facing page 04 ownership note and taller client box. The overview stays concise. |
| Stronger replication/RPO explanation from the original | Page 10 adds a transaction path, service-specific replication versus restore distinctions, seed/readiness evidence and a committed-loss timeline. |
| More detailed recovery orchestration/failback | Page 11 adds six accountable stages, the RTO boundary, surviving control-plane prerequisites and post-failover protection. |
| Explicit proposed T0-T3 planning profiles | Page 12 derives bands and mandatory-question counts directly from `resiliency/catalog.json`; they remain proposals, not approved company policy. |
| FinOps and enterprise acceptance | Page 13 adds cost components, incremental/ratio formulas, comparable pricing assumptions and named acceptance roles. No universal cost multiplier is asserted. |
| Five-layer standard | Page 14 separates current L1-L3 structure, proposed L4 recovery compositions and L5 evidence/acceptance. These are responsibilities, not five nested Terraform modules or states. |
| Standardized resiliency input and more enforcement | Page 14 records them as proposed design work, not an input that existing patterns accept. Existing typed inputs, guards and tests are acknowledged. |
| Optional regional state isolation | Page 15 illustrates primary/secondary/global ownership, scoped identities, output contracts and independent recovery execution. The split is justified by lifecycle/permissions/blast radius, not by region count alone. |

## Corrections And Qualifications

- The review's numerical scores are subjective and are not reproduced as
  architecture certification, implementation coverage percentages or workload
  readiness evidence.
- `application-observability` exists under `modules/`; it is a shared helper,
  not another member of the 11-pattern portfolio.
- Publishing pinned releases to a private registry is the intended operating
  model. These diagrams do not verify an HCP registry publication or live owner
  acceptance.
- Proposed recovery compositions must reuse callable patterns/modules. Do not
  nest deployment roots containing backend/provider execution configuration as
  if they were ordinary reusable child modules. Optional orchestration joins
  regional roots through approved contracts and explicit authorization.
- A multi-region Cosmos account or coupled failover relationship still needs
  one named Terraform owner. A regional state split does not license duplicate
  ownership of the same Azure object.
- The existing schema 1.1.0 assessment tool already captures tiers, targets,
  transaction evidence, control-plane access and reprotection. It checks record
  completeness and recorded measurements, not source authenticity, production
  approval or guaranteed RTO/RPO. A proposed common pattern input is a separate
  change requiring interface design, migration and service-specific tests.
- Exact Azure SKU/region/API capability and quota remain deployment gates.
  Broader governance policies, new regional DR compositions and live recovery
  drills are not implemented by this documentation change.

## Traceability

The original six-page publication remains unchanged as a historical companion.
Its footer references `99515d8 + corrections`; the combined comparison uses the
current implementation baseline `152ebe3`. `evidence.json` records exact source
hashes, so those historical labels do not imply separate live deployment states.
No Terraform resources, frozen inputs, provider locks or Word files are changed.

The design distinctions were checked against
[HashiCorp composition](https://developer.hashicorp.com/terraform/language/modules/develop/composition),
[state refactoring](https://developer.hashicorp.com/terraform/language/state/refactor),
[Azure disaster recovery guidance](https://learn.microsoft.com/en-us/azure/well-architected/reliability/disaster-recovery)
and [Storage failover guidance](https://learn.microsoft.com/en-us/azure/storage/common/storage-disaster-recovery-guidance).
All security-disposition, live deployment/recovery, registry release and actual
team-acceptance gates remain open unless separately evidenced and approved.
