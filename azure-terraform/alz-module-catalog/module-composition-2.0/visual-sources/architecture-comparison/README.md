# Architecture Comparison Edition

This combined technical architecture and recovery qualification edition keeps the
original six-page `Compeer-Module-2.0-Resiliency-Visuals.drawio` unchanged. Open
`Compeer-Module-2.0-Architecture-Comparison.drawio` from the 2.0 directory.
The extension is `.drawio`, the editable diagrams.net format; `.oi` is not used
as an assumed format conversion.

## Why This Structure Is Clearer

The overview provides one mental model: publish, compose, prove. Details are
progressively disclosed. Module call graphs, state ownership, runtime traffic,
failure domains and operational procedures are separate views with explicit
arrow semantics. A module box does not imply another state or a network hop.

Native containers keep their labels and children together. Edges reference actual
source/target cells with connection anchors, rather than only absolute points.
All labels, shapes, groups and connectors remain editable. The 16:9 canvas fits
an engineering walkthrough; the capability reference and recovery deep dives are
separate from the overview. Dashed boundaries indicate additional recovery design, not a feature
already provisioned by the catalog.

| Page | Purpose |
| --- | --- |
| 01 Start here | Clean overview: versioned catalog, external foundation, app root, delivery and recovery proof |
| 02 Module composition | Concrete Function stack, peer-pattern contracts and service-scoped children |
| 03 Ownership and states | State, identity and delivery boundaries; important reuse exceptions |
| 04 Private connectivity | Separate private ingress from outbound VNet integration; DNS and endpoint ownership |
| 05 Zone failure | Selected zonal profile, service HA, remaining capacity and distinct VMSS timers |
| 06 Regional outage | Explicit recovery design, data choices, endpoint handoff, control-plane survival and reprotection |
| 07 Data and messages | Isolated clean-data recovery versus message replay; end-to-end transaction RPO |
| 08 Controlled lifecycle | Release, cross-state transfer and retirement with one writer |
| 09 Capability and qualification | All 11 patterns, the 13 questions and evidence-based acceptance |
| 10 Replication and RPO | Transaction commit/reconciliation path, copy versus restore, readiness and loss-window timeline |
| 11 Recovery orchestration | Six accountable recovery/failback stages, RTO boundary, control-plane prerequisites and reprotection |
| 12 Criticality and governance | Catalog-derived proposed T0-T3 bands and mandatory/conditional evidence |
| 13 Cost and acceptance | Workload cost terms, incremental/multiplier formulas and accountable approval roles |
| 14 Five-layer evolution | Current architecture versus proposed contracts, enforcement and recovery compositions |
| 15 Optional regional isolation | Primary/secondary/global state example, independent recovery execution and single ownership |

The [comparative-review disposition](review-disposition.md) maps each substantive
suggestion to its treatment, corrections and remaining limits. The original's
RPO, recovery-sequence, criticality, FinOps and acceptance guidance is now carried
forward without duplicating its overview or weakening the clearer composition
and networking views. The reader-facing page 04 note and client padding are retained.

## Architectural Basis And Limits

- [HashiCorp composition](https://developer.hashicorp.com/terraform/language/modules/develop/composition): keep dependencies visible at the root and inject contracts. Use small service-scoped children, not arbitrarily deep wrappers or a rigid one-module-per-state rule.
- [HashiCorp state refactoring](https://developer.hashicorp.com/terraform/language/state/refactor): choose state boundaries around lifecycle/ownership and use a reviewed source relinquish plus destination import when transferring resources. A create/reuse switch is not migration.
- [Azure Well-Architected disaster recovery](https://learn.microsoft.com/en-us/azure/well-architected/reliability/disaster-recovery): plan for the whole workload, service-specific recovery, accessible recovery tooling, rehearsals and post-failover work.
- [App Service private endpoints](https://learn.microsoft.com/en-us/azure/app-service/overview-private-endpoint): private ingress and outbound integration are different paths and use different subnets.

This is a defensible architecture representation, not a claim of one universally
best topology. Business targets, service constraints, cost and operational
ownership determine the actual design. The diagram does not add a second region,
immutable backup, accepted team responsibilities or production readiness.
The implementation baseline is `152ebe3`; source hashes and per-page references are in
`evidence.json`. Existing security and live-deployment/recovery gates remain open.
The refined Word and original diagrams are intentionally unchanged.

The overview groups external foundation and monitoring for readability; it does
not merge their states. The concrete Function example is not a universal dependency
tree for AKS, APIM, databases or other portfolio entries. The named owner must
resolve every reusable service and child resource separately. Proposed criticality
bands remain proposals, not approved Compeer policy or timing guarantees.

The L1-L5 structure describes responsibilities, not a mandatory call tree or state
hierarchy. L4 recovery compositions and a common resiliency pattern input are
future work, not interfaces introduced by these diagrams. Candidate Function/Web,
SQL and AKS recovery compositions need service-specific design and tests. Existing
deployment roots must not become deeply nested callable modules. Existing typed
inputs and validation are recognized; no new Azure resources, Terraform interfaces,
policy enforcement or live recovery proof are implied by this documentation change.

## Rebuild And Verify

Use a Node runtime with `sharp` and `skia-canvas` (or the bundled artifact-tool's
skia dependency). Keep dependencies and render output outside the module folder:

```sh
RUNTIME_NODE_MODULES=/absolute/path/to/node_modules \
PREVIEW_DIR=/private/tmp/compeer-architecture-comparison \
node visual-sources/architecture-comparison/build_architecture.mjs
```

The builder checks required current-code facts, original-file preservation,
11-pattern scope, cell IDs, connected-edge terminals, canvas bounds, parent/child
bounds and text collisions. Shared-geometry SVG/PNG previews stay in a temporary
directory. A separate native check uses the official diagrams.net graph engine
loaded locally, with an offline browser context and no diagram upload:

```sh
RUNTIME_NODE_MODULES=/absolute/path/to/node_modules \
DIAGRAMS_VIEWER_SCRIPT=/private/tmp/viewer-static.min.js \
CHROMIUM_EXECUTABLE=/absolute/path/to/chromium \
node visual-sources/architecture-comparison/validate_native.mjs
```

The official viewer script is available from
`https://viewer.diagrams.net/js/viewer-static.min.js`. It and the browser are not
bundled in this folder. `validation.json` records the exact engine and diagram
hashes, all fifteen rendered pages, label/container bounds, and a move-and-restore
test for every connector. Native screenshots were reviewed page by page.
This is not a manual desktop editor/save-roundtrip test. Inspect layout after
further rearranging cells. No runtimes, caches, preview exports, provider state
or temporary files are bundled.

Run the focused regression tests after rebuilding and native validation:

```sh
PYTHONDONTWRITEBYTECODE=1 python3 visual-sources/architecture-comparison/test_architecture.py
```
