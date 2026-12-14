# Resiliency Visual Companion

Companion to `Compeer-Module-2.0-Resiliency-Design-refined.docx`. The refined
document's section order and format are retained. The December 12 review adds
proposed criticality profiles, the one-page capability matrix, end-to-end RPO,
reprotection and HCP/pipeline survivability evidence, and corrects VMSS timing
and the PostgreSQL geo-backup default. The PNGs explain the design and do not replace
the detailed service inventory, required evidence or release gates in the Word
document.

## Combined Architecture Edition

For the technical walkthrough, start with the
[15-page combined architecture and recovery edition](Compeer-Module-2.0-Architecture-Comparison.drawio).
It keeps a concise overview and distinct composition, ownership and networking
views, then brings forward the original's detailed RPO, recovery/failback,
criticality, cost and acceptance guidance. Proposed contracts, recovery
compositions and regional state examples are clearly marked as future work.

The [editable builder, tests and evidence](visual-sources/architecture-comparison/README.md)
include a [comparative-review disposition](visual-sources/architecture-comparison/review-disposition.md).
The original six-page source, PNGs and refined Word remain unchanged as the
publication companion described below. No additional Terraform capability or
live recovery approval is implied by the combined diagrams.

## Publication Map

| Visual | Place With Word Section | Purpose |
| --- | --- | --- |
| [01 Enterprise overview](Resiliency-01-enterprise-overview.png) | 1.0 and 2.0 | Platform, application infrastructure, delivery and incident-operation boundaries. |
| [02 Composition and lifecycle](Resiliency-02-composition-lifecycle.png) | 2.0 and 3.0 | Concrete Function stack, create/reuse boundaries, endpoint ownership and controlled lifecycle. |
| [03 Replication and RPO](Resiliency-03-replication-rpo.png) | 4.1 R01-R03 and 5.2 | Cosmos regional data, Storage geo selections, database restore and the recoverable-data timeline. |
| [04 Outage recovery and RTO](Resiliency-04-outage-recovery-rto.png) | 4.1 T01-T04 and 6.0-6.2 | Recovery sequence, HCP/pipeline prerequisites, endpoint handoff, actual resulting protection and controlled failback. |
| [05 Data and message protection](Resiliency-05-data-message-protection.png) | 4.2 P01-P03 and 6.0 | Clean-data recovery, separate backup security, Service Bus replay and the Event Grid scope boundary. |
| [06 Design, cost and acceptance](Resiliency-06-resiliency-cost-acceptance.png) | 1.1, 4.2 F01-F03 and 7.0-7.2 | Proposed tier examples and proportionate evidence, regional/cyber design, cost comparison and acceptance. |

Each PNG is 2700 x 2040 pixels, with a white background and lossless palette
compression. Upload the original PNG to Confluence and retain full-resolution
viewing. These are detailed reference diagrams, not six diagrams to shrink onto
one presentation slide. The overview is the entry point; section diagrams carry
the implementation and recovery detail.

## Reading The Visuals

- Solid green: an implemented interface, configured capability or declared owner boundary, not evidence of a live deployment.
- Dashed blue: a supported explicit selection, not a promise that it is enabled in a workload.
- Dashed amber: separate workload design or operating capability not provisioned by the pictured pattern.
- Red: evidence or accountable approval required.
- Purple: delivery/incident workflow responsibility, not another implied Terraform state.

Owners shown are the documented responsibility model. Each consumer still needs
named, accepted workspace/pipeline owners and operating contacts. Arrows show
resource contracts or recovery sequencing; they are not packet-flow diagrams or
an assertion that outputs verify connectivity, permissions or runtime readiness.

The Function composition is the concrete example, not a universal create/reuse
switch for all 11 patterns. SQL can own a database on a reused server; Service
Bus can own messaging entities on a reused namespace. The AKS, APIM and Cosmos
creating patterns do not expose a shared-parent reuse switch. See the Word
service inventory and `composition-and-lifecycle.md` for those distinctions.

## Editable Sources

Open [the six-page diagrams.net source](Compeer-Module-2.0-Resiliency-Visuals.drawio)
in diagrams.net/draw.io. Text, boundaries and connector waypoints are editable;
the source contains no flattened image slides or remote image dependencies.

Individual vector sources, the reproducible builder, evidence hashes and
validation script are in [visual-sources](visual-sources/README.md). SVG text
remains editable. Follow the maintenance instructions there to keep PNGs and
sources synchronized after a code or document change.

## Important Limits

The diagrams distinguish native service capability, module configuration and
measured evidence. They do not add standby resources, routing, backup vaults or
application code. They do not establish a universal RPO/RTO, cost multiplier,
backup-isolation guarantee or live recovery certification. Event Grid remains a
separate dependency assessment. No other team's repository was changed.
