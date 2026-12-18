# Architecture Review: Ten-Page Edition

Open `../../Compeer-Module-2.0-Architecture-Review.drawio` in diagrams.net.
It is the self-contained, editable presentation copy. Its current companion is
`../../Compeer-Module-2.0-Resiliency-Design-DR-aligned.docx`. Both supplied Word
files, user-edited comparison copies, previous publications and Terraform remain
unchanged. All diagram pages use a 2000 x 1125, 16:9 canvas.

## DR Framework Alignment

Reviewed December 16, 2026 against the supplied **Compeer Azure DR Framework and
Runbook**, Sections 4-8 and Appendix C. The aligned Word keeps the user's format,
removes repeated summaries and renders as 12 pages instead of 14 (4,328 versus
4,970 words). Its styles, themes, numbering, headers, footers and existing links
are preserved; only document content and one added hyperlink relationship change.

- Tier 0 is shared platform infrastructure; applications use Tiers 1-3.
  `business_impact_analysis` and `dr_tier` do not configure recovery resources.
  Proposed defaults and unresolved Appendix C decisions are not approvals.
- Central US / East US 2 is the framework scope, not proof that a secondary
  platform exists. Tier 0 readiness precedes workload recovery. Tier 1/2 PaaS
  needs architecture approval; VM ASR / SQL Server-on-VM is not a PaaS design.
- The approved workload profile owns targets and strategy. RTO measures outage
  onset to business acceptance; declaration-to-acceptance is recorded separately.
  The module guide retains transaction RPO, reprotection and control-plane access.
- Framework contacts, incident commands, communications, full tier register and
  drill cadence stay in the framework/runbook, not duplicated in this guide.
- The existing offline assessment's illustrative tiers predate this framework.
  Neither its labels nor exit 0 establish enterprise compliance. Migrating that
  policy profile needs an approved decision; no tool or Terraform behavior changes
  are included in this document/diagram update.
- Before production, resolve governance tags, standby cost-automation protection,
  architecture and declaring authority, security findings and live drill evidence.
  Do not generalize planned zero-loss failover or VM-specific backup windows to
  PaaS services or a complete application transaction.

`align_design.py` records source/output hashes and scoped edits in
`document-alignment.json`. The supplied root-level documents remain unchanged.
The aligned code excerpt matches `implementations/web-stack/main.tf`; omitted
required inputs are explicit, rather than presenting invented registry inputs.

## Review Flow

| Page | Purpose | Consolidated material |
| --- | --- | --- |
| 01 Overview | Publish, compose, deliver, prove; owners, failure concerns, lifecycle and acceptance gate | Comparison 01; v3 01, 03, 05, 07, 21 |
| 02 Composition and owners | Concrete Function stack, peer contracts, reuse, scope and responsibility layers | Comparison 02, 03, 14; v3 03-05 |
| 03 Private connectivity | Ingress, egress, DNS ownership, endpoint NICs and observability | Comparison 04; v3 02, 14 |
| 04 Capability matrix | All 11 patterns, five per-row dimensions + common immutable-backup disposition; detail pointers | Comparison 05, 09; v3 11-14 |
| 05 Two-region example | Icon-led private Function warm standby; one Cosmos account owner | Comparison 06; v3 08, 16 |
| 06 Data and messages | Transaction RPO, DLQs/replay, clean restore, Resource Guard/MUA and separate Event Grid assessment | Comparison 07, 10; v3 13, 19, 20 |
| 07 Recovery operations | Zone/regional/cyber cases, six-stage runbook, failback, tooling and timers | Comparison 05, 06, 11; v3 15, 17, 18 |
| 08 Module lifecycle | Adopt/change, transfer, retention, lifecycle/name safeguards and optional state isolation | Comparison 08, 15; v3 06 |
| 09 Resiliency design | Dedicated failure/control/evidence view: host/zone, regional outage, corruption; all 13 questions and signed profile | Comparison 12; v3 07, 09, 10; framework 4-8 |
| 10 Cost and acceptance | Workload BOM, approvers, evidence gaps and approved-profile strategy choices | Comparison 13; v3 07, 21; framework 8 |

The v3 page-to-document index (23) becomes this source/readme material, rather
than another presentation page. Clickable standards links are restored on
page 10 and relevant headings on pages 6 and 8. Detailed
service prose remains in the companion DR-aligned Word and the code inventory;
the matrix is a deliberately condensed review view, not a replacement for them.

## Deliberate Corrections

- Preserved the user's removal of repeated branding, code-baseline footers
  and the overview's long page-navigation sentence. Uses "Engineering / app"
  rather than the unexplained EE abbreviation.
- Function/Web PaaS is outside the VNet; inbound private endpoints and outbound
  delegated integration are separate. Private client text has ample padding.
- Azure creates the endpoint NIC. Platform owns subnet NSG/UDR and shared DNS
  zones/links; the new endpoint's owner owns its DNS zone group.
- Cosmos regional copies are one account under one Terraform owner, not an
  account independently declared in both regional states.
- Recovery strategies are choices from approved targets, not a prescribed
  T0-to-active-active or T1-to-warm-standby rule. A multi-region single-writer
  data service can support multiple serving app regions; this does not make
  Cosmos multi-write available in the pattern.
- New/reused resources and existing endpoint/diagnostic owners remain distinct.
  Application Insights is optional and app-owned; the central destination is
  platform-owned. The shared observability helper is not a twelfth pattern.
- Both VMSS timers, default-on PostgreSQL geo backups, SQL Basic's retention
  limit, transaction-wide RPO and post-failover protection remain visible.
- Regional state isolation is optional and proposed. Common resiliency input
  contracts and automated promotion policies are not implemented; omitted as
  a separate roadmap slide rather than implied to exist.
- A successful assessment is completeness for human review, not live readiness.
  Historical scanner versions are not compared as evidence of remediation.

## Final Review Disposition

All reported content omissions and the three specific layout concerns were
confirmed. Corrections live in the generator, not hand-edited XML:

- Page 3: increased DNS/client padding and moved the outbound label clear of
  its route. All body labels now have at least 8px bottom padding.
- Page 5: taller service rows, larger body text, and relationship connectors
  placed between title/body bands; gutter labels no longer cross arrows.
- Page 7: return connector explicitly begins `FAILBACK:` and retains the
  resynchronization, protection and IaC reconciliation conditions.
- Page 6: dead-letter alerting/triage/replay has an app/operator owner. Event
  Grid remains outside the catalog and needs separate service-type review.
  Backup isolation and Resource Guard/MUA are additional, service-supported
  Azure Backup design, not features provisioned by these patterns.
- Page 8: scoped `ignore_changes`, the limits of `prevent_destroy`, unique-name
  migration, no universal `create_before_destroy`, and Security approval of
  irreversible protection settings are explicit. DLQ backlog is drained at
  retirement. A separate Backup/Security authorization boundary is not a
  reason to grant the application operator control over Resource Guard.
- Page 4: matrix type increased from 17px to 21px. The identical immutable
  backup result is stated once for all 11 patterns; no dimension is dropped.
- Page 9: fully focused on resiliency, with three failure lanes, accountable
  design/evidence handoffs and all 13 topics. Old numerical prototype tier bands
  are removed; framework classification and signed-profile authority are explicit.
- Page 10: shorter 22px body copy and actual reference links. Historical
  numerical results remain in the detailed Word/validation record, along with
  the fact that the security baseline is not green and live drills are open.
- Page 1: explicit tier/targets, 13 questions, cost/Security, drills and
  accountable acceptance gate; no assertion that live qualification exists.

Projection readability is improved, not certified for every room or projector.
The matrix remains a reference view; the Word is the detailed service record.

## Editing and Rebuilding

`build_review.mjs` is the layout/content source. `icons/` contains the unchanged
Azure SVGs actually used, from the same diagrams.net asset paths as the supplied
v3. Icons are embedded in the Draw.io; there are no remote image dependencies.
Text, containers and bound connectors remain native editable graph objects.
Labels and children move with their service container. Connector endpoints move
with their bound objects; fixed waypoints can be adjusted during major relayout.

With an existing Node runtime providing `skia-canvas` (or the artifact-tool's
copy), `playwright` and `sharp`, plus Python with `lxml`:

```sh
python3 -B visual-sources/review-presentation/align_design.py
RUNTIME_NODE_MODULES=/path/to/existing/node_modules node visual-sources/review-presentation/build_review.mjs
RUNTIME_NODE_MODULES=/path/to/existing/node_modules \
DIAGRAMS_VIEWER_SCRIPT=/tmp/viewer-static.min.js \
CHROMIUM_EXECUTABLE=/path/to/chromium \
node visual-sources/review-presentation/validate_native.mjs
python3 -B -m unittest discover -s visual-sources/review-presentation -p 'test_*.py'
```

The official renderer is loaded from a local copy of
`https://viewer.diagrams.net/js/viewer-static.min.js`. The browser is offline
while rendering; the diagram is never uploaded. The runtime, browser, viewer
bundle and ten PNG proofs stay outside the module folder, under `/private/tmp`.
Do not vendor caches, providers or Node dependencies into this source directory.
Do not rebuild while the input files are being edited in another application.
The two user-edited comparison copies are optional inputs for preservation
checks, not runtime dependencies of the new Draw.io or its build.
The Word alignment builder requires the two supplied Word files at the workspace
root. It refuses to overwrite an aligned output with unmerged manual edits.
Rebuild the Word before the diagram; diagram evidence verifies its current hash.
The builder compares the current output hash with its previous evidence before
writing. If someone edited the Draw.io directly, rebuilding stops without
overwriting it. Merge the edit into this source or preserve the edited copy
before adopting a deliberate new generated baseline.

`validation.json` records native renders, connector movement, label bounds,
body padding, arrow/label clearance, decoded links, offline SVG loading and icon
pixel checks. `evidence.json` records hashes of the
inputs and code sources consulted. Neither proves live Azure deployment or
recovery. Historical infrastructure/scanner counts remain in the aligned
Word and `resiliency/validation.md`, not fresh infrastructure or security runs.
To include the functional manual-edit overwrite regression test, set
`NODE_BINARY` and `RUNTIME_NODE_MODULES` for the Python test command too.

December 16 verification: 24 publication/alignment tests, 27 offline assessment
tests and 8 prior-comparison regressions passed. All ten pages rendered in the
official engine with 46 bound connectors and 55 offline icons; no measured text
overflow, connector movement failures or icon loading errors. The six original
visuals still pass their hash, text and connector checks. All 12 final Word pages
were visually checked (unchanged pages verified by rendered-image hashes).
No new live cloud, Terraform apply or security scan was performed.

Render proofs and dependencies remain under `/private/tmp` or the existing host
runtime. Do not include Office `~$` lock files in a handoff archive; an existing
lock beside the original Word was left untouched rather than disrupting an open
document. The two publication files themselves contain no runtime dependencies.

## Design References

Composition references reviewed December 14; DR alignment and service-specific
clarifications checked December 16, 2026:

- [HashiCorp module composition](https://developer.hashicorp.com/terraform/language/modules/develop/composition)
- [App Service private endpoints and outbound integration](https://learn.microsoft.com/en-us/azure/app-service/overview-private-endpoint)
- [Azure disaster-recovery strategy](https://learn.microsoft.com/en-us/azure/well-architected/reliability/disaster-recovery)
- [Service Bus data versus metadata replication](https://learn.microsoft.com/en-us/azure/service-bus-messaging/service-bus-geo-replication)
- [Storage failover and resulting protection](https://learn.microsoft.com/en-us/azure/storage/common/storage-disaster-recovery-guidance)
- [Azure icon usage and terms](https://learn.microsoft.com/en-us/azure/architecture/icons/)
- [Terraform lifecycle limits and naming](https://developer.hashicorp.com/terraform/language/meta-arguments/lifecycle)
- [Service Bus dead-letter handling](https://learn.microsoft.com/en-us/azure/service-bus-messaging/service-bus-dead-letter-queues)
- [Resource Guard and multi-user authorization](https://learn.microsoft.com/en-us/azure/backup/multi-user-authorization)
- [Separate Event Grid reliability assessment](https://learn.microsoft.com/en-us/azure/well-architected/service-guides/azure-event-grid)
- [Key Vault regional reliability limits](https://learn.microsoft.com/en-us/azure/reliability/reliability-key-vault)
- [Block-blob object replication scope](https://learn.microsoft.com/en-us/azure/storage/blobs/object-replication-overview)
- [Region pairing is not automatic workload recovery](https://learn.microsoft.com/en-us/azure/reliability/regions-paired)

Azure SVGs are used for architecture documentation, with service names nearby,
without cropping, rotation or distortion. No icon is an additional deployment
commitment. Examples still require service/SKU/region validation and owner approval.
