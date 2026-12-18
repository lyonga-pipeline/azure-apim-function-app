# Pattern Architecture: Six Review Pages

Open `../../Compeer-Module-2.0-Pattern-Architecture.drawio` for the condensed,
deeper architecture review. This is the new review edition aligned to the
illustrated Word, not a replacement of the 14-page inline-figure library.
Previous ten-page and earlier comparison Draw.io files remain unchanged.

## Page Guide

| Page | Purpose and detail |
| --- | --- |
| 01 Architecture overview | The complete composition, ownership and qualification model; regional building blocks; zone, region and corruption scenarios; lifecycle and verification invariants. |
| 02 Private composition | Private ingress versus delegated outbound integration, PE/NIC/subnet/DNS ownership, identity and readiness contracts, central LAW/AMPLS, optional secured Application Insights, alerts and one-writer controls. |
| 03 Lifecycle and handoff | Producer/consumer states, scoped identities and outputs, service-local children, runtime defaults, App Configuration and AKS storage ownership, normal release lifecycle, cross-state transfer, import and retirement guards. |
| 04 Regional composition | An illustrative private Function workload with separate regional roots for failure-domain isolation; host storage, secrets, grants and message readiness; one Cosmos account owner; single-service APIM expansion. |
| 05 Resiliency deep dive | SQL/PostgreSQL PITR versus geo-restore and replicas; Storage redundancy on one account; message data versus metadata recovery; transaction consistency, DLQ/replay, Event Grid, clean backup isolation, reprotection and deployment control-plane survival. |
| 06 Capabilities and verification | All 11 patterns across zone, region, restore, authority and endpoint dimensions; immutable-backup limits; all 13 design questions; VMSS health/repair timings; qualification and references. |

The 2560 x 1680 pages are detailed review canvases rather than sparse slides.
They keep 20-28px supporting text and 44px titles; zoom into the area under
discussion instead of compressing all details into a small projected slide.
Labels, service boundaries, icons and connectors remain individually editable.
Azure service icons are embedded unchanged SVGs, so the file opens offline.

## Alignment and Boundaries

- `evidence.json` binds this artifact to the reviewed illustrated Word hash and
  checked-in pattern source hashes. The Word and infrastructure are not edited.
- Provision status is separate from ownership: green configured, blue
  selectable, dashed amber additional design, grey external/application
  contracts, red verification. Named labels identify the responsible owner.
- Shared services keep one Terraform writer. Cosmos regions are one account;
  Storage geo-redundancy is one account setting; APIM locations extend one
  service. Regional application roots do not take competing ownership of them.
- Function host storage is supplied. ZRS is the resource-services new-storage
  default, not a claim that the Function host module creates storage.
- SQL/PostgreSQL regional PITR can select a retained point; geo-restore uses the
  latest available replicated backup. It creates a new resource, not a warm
  replica. PostgreSQL geo-backup is default-on and a creation-time choice.
- Service Bus data Geo-Replication and metadata-only Geo-DR are alternatives,
  neither configured by the current pattern. A message replay/reconciliation
  contract and safe consumers are still required. Event Grid is assessed as an
  external dependency, not presented as a twelfth implemented pattern.
- Application outbox/inbox, commit markers, idempotency and transaction recovery
  are application behavior, not automatically provisioned infrastructure.
- Independent immutable backup and supported Resource Guard/multi-user
  authorization are additional designs. No RPO/RTO, universal cost multiplier,
  live recovery claim or new enterprise criticality policy is introduced.

The page 6 Word link is relative; keep the reviewed illustrated Word alongside
the Draw.io when sharing. Service headings on pages 3-5 link to primary
Terraform/Microsoft references. Those links support service capabilities, not
claims that this code deploys every referenced capability.

## Sources and Regeneration

`build_architecture.mjs` is the layout/content source. It embeds existing local
Azure SVG assets and refuses to overwrite manual Draw.io edits or an unmanaged
artifact lacking its build manifest. Merge manual changes into the builder
before regeneration. Do not silently discard user edits or delete the manifest
to bypass this protection.

Run from `module-composition-2.0` using the configured bundled runtimes:

```sh
RUNTIME_NODE_MODULES=/path/to/bundled/node_modules \
  /path/to/bundled/node visual-sources/pattern-architecture/build_architecture.mjs
RUNTIME_NODE_MODULES=/path/to/bundled/node_modules \
DIAGRAMS_VIEWER_SCRIPT=/path/to/local/viewer-static.min.js \
CHROMIUM_EXECUTABLE=/path/to/bundled/chromium \
  /path/to/bundled/node visual-sources/pattern-architecture/validate_native.mjs
NODE_BINARY=/path/to/bundled/node \
RUNTIME_NODE_MODULES=/path/to/bundled/node_modules \
  /path/to/bundled/python3 -B -m unittest discover \
  -s visual-sources/pattern-architecture -p 'test_*.py'
```

Native rendering uses the official diagrams.net engine in an offline browser,
with one fresh page per model. It checks every label, text bounds/collisions,
minimum body padding, arrow/text clearance, bound connector movement, embedded
icon loading/pixels and reference decoding. Render PNG proofs stay under
`/private/tmp/compeer-pattern-architecture`, outside the publication directory.
The source folder contains no installed runtime, caches or temporary exports.

Primary service references include
[Terraform composition](https://developer.hashicorp.com/terraform/language/modules/develop/composition),
[SQL restore](https://learn.microsoft.com/en-us/azure/azure-sql/database/recovery-using-backups?view=azuresql),
[PostgreSQL backup/restore](https://learn.microsoft.com/en-us/azure/postgresql/backup-restore/concepts-backup-restore),
[Storage redundancy](https://learn.microsoft.com/en-us/azure/storage/common/storage-redundancy),
[Service Bus reliability](https://learn.microsoft.com/en-us/azure/reliability/reliability-service-bus),
and [Azure icon terms](https://learn.microsoft.com/en-us/azure/architecture/icons/).

This package validates document/source alignment and editable diagram quality.
It is not a desktop-editor save roundtrip, a live Azure deployment or a workload
recovery certification. Enterprise DR policy and detailed incident procedures
remain outside the module-design scope.

## Verification

December 17: all six final pages visually inspected. The official native engine
reports no missing labels, overflow, text/arrow collisions, padding failures,
connector-movement failures or blank/unavailable icons. The artifact contains
37 bound connectors, 61 embedded service icons and 11 native reference links.
All 11 patterns and 13 questions are retained.

All 88 focused tests passed with no skips: 16 new architecture checks, 13
illustrated-document checks, 24 prior publication/alignment checks, 27 offline
assessment checks and eight prior comparison checks. Both new manual-edit
overwrite guards and both prior publication guards ran with bundled Node paths.
The original six visual/source validations also passed. These are publication
and design-alignment checks, not a new Terraform mock suite or security scan.

The Draw.io is about 391 KB; editable source and validation files add about
90 KB. No runtime dependencies, PNG proof exports or caches are included in
this source folder. Word, prior publications and all 31 recorded code/source
inputs retain their verified hashes.
