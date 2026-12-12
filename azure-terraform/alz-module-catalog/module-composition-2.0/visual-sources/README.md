# Editable Resiliency Diagram Sources

The authoritative narrative is the refined Word document in the parent folder.
The publication map is [Resiliency-Visuals.md](../Resiliency-Visuals.md). This is a
visual explanation of the checked code baseline, not a deployment or recovery
test record.

## Files

- `../Compeer-Module-2.0-Resiliency-Visuals.drawio`: six editable diagrams.net pages, with native shapes, text and connector waypoints.
- `Resiliency-01-*.svg` through `Resiliency-06-*.svg`: individually editable vectors with native text, titles and accessible descriptions.
- `build_visuals.mjs`: shared drawing definitions that produce all PNGs, SVGs, the multi-page drawio file and evidence manifest.
- `evidence.json`: reviewed document/code hashes, publication section mapping and authoritative external reference URLs.
- `validate_visuals.py`: checks source hashes, all six output pairs, editable text parity, dimensions, nonblank pixels and the catalogue's qualification boundaries.

No node_modules, provider downloads, fonts, binaries, render caches or PDFs are
bundled. The SVGs/drawio source can be edited without the generator. Keep the
editable source and publication PNG synchronized: direct edits in drawio/SVG do
not automatically update `build_visuals.mjs` or the other source formats.

## Code And Ownership Checks

Review baseline: `99515d8c59528b4752a3ca1f6770a6806f10f284` plus the enterprise
review corrections, reviewed December 12, 2026. The manifest records exact
content hashes of the refined document and listed code/reference files. Important
implementation edges checked for the diagrams include:

| Edge Or Claim | Local Evidence |
| --- | --- |
| One dependency pattern feeds the Function host through typed identity/storage outputs | `implementations/function-stack/main.tf` |
| Dependency-layer Insights disabled; host selects its component writer | `implementations/function-stack/main.tf`, `modules/application-observability/main.tf` |
| Host RBAC writer selected explicitly; generic bindings cannot duplicate reserved host roles | `implementations/function-stack/composition.tf` |
| Disabled dependencies omitted and existing owners retained | `patterns/resource-services/main.tf`, `variables.tf`, `outputs.tf` |
| New-service endpoint children are distinct from shared DNS/network ownership | `patterns/resource-services/main.tf`, `composition-and-lifecycle.md` |
| Cosmos ordered regions, one writer, conditional automatic failover | `patterns/cosmos-db/main.tf`, `variables.tf` |
| Storage replication selection, opt-in eligible-blob PITR, no isolated backup or restore-proof claim | `modules/private-storage-account/main.tf`, `patterns/resource-services/variables.tf` |
| SQL/PostgreSQL backup/HA controls are not cross-region warm replicas | Their pattern `main.tf` and `variables.tf` files |
| Service Bus does not configure data Geo-Replication or metadata Geo-DR | `patterns/service-bus/main.tf`, `resiliency/catalog.json` |
| All 11 catalogue entries retain unspecified RPO/RTO guarantees and unverified live recovery | `resiliency/catalog.json` |
| Proposed tier requirements, transaction RPO, HCP/pipeline failure evidence and post-failover protection | `resiliency/catalog.json`, `scripts/assess_resiliency.py` |
| Separate 600-second health and PT30M repair clocks, without changing VMSS defaults | `patterns/vmss-application/main.tf`, `variables.tf`, `outputs.tf` |

`composition_contract` is declared selection/owner metadata, not a complete live
dependency graph or evidence of organizational owner acceptance. Foundation,
central monitoring, DNS authorization and runtime/data-plane owners require
separate handoff records. No state transfer or adoption is performed.

## External References

These primary references support the design corrections and native-capability
distinctions. They do not prove that this repository provisions the capability.

- [HashiCorp module composition](https://developer.hashicorp.com/terraform/language/modules/develop/composition): dependency injection and avoiding unnecessarily deep module trees.
- [Microsoft private endpoint subnet network policy](https://learn.microsoft.com/en-us/azure/private-link/disable-private-endpoint-network-policy): supported subnet-level NSG/route policies, not an independently managed NIC/NSG for each endpoint.
- [Microsoft Storage redundancy](https://learn.microsoft.com/en-us/azure/storage/common/storage-redundancy): primary-region versus asynchronous geo copies and data-loss considerations.
- [Microsoft Service Bus Geo-Replication](https://learn.microsoft.com/en-us/azure/service-bus-messaging/service-bus-geo-replication): message-data/state replication differs from metadata-only Geo-DR.
- [Microsoft immutable vault](https://learn.microsoft.com/en-us/azure/backup/backup-azure-immutable-vault-concept): workload-supported deletion/retention protection and irreversible locking considerations.
- [Microsoft Resource Guard and multi-user authorization](https://learn.microsoft.com/en-us/azure/backup/multi-user-authorization-concept): separate authorization for protected backup operations.

## Regeneration And Validation

For the reproducible build, use Node with `sharp` and `skia-canvas` already
available in an approved tool environment, plus Arial. On the Codex bundled
runtime, `skia-canvas` is resolved from the first-party artifact-tool dependency.
No package installation into this module directory is needed.

```sh
RUNTIME_NODE_MODULES=/path/to/approved/node_modules node visual-sources/build_visuals.mjs
PYTHONDONTWRITEBYTECODE=1 python3 visual-sources/validate_visuals.py
```

The proposed tier labels/numbers are read from `resiliency/catalog.json`, the
same source used for the Word capability matrix and assessment contract. They
are not company-approved timing policy, live measurements or automatic topology
switches. The native diagram remains six pages; the one-page matrix is in Word.

The Python verifier needs Pillow in the approved environment. It reads but does
not modify the refined document or infrastructure. The builder checks text fit,
container boundaries, text overlap, key implementation evidence and catalogue
qualification flags. Hash changes require human review; do not regenerate only
to overwrite evidence of a changed code contract. Review every final image for
readability, routing and status semantics before republication.

Store temporary renders and logs outside `module-composition-2.0`. Preserve
committed Terraform dependency lockfiles. Never bundle Terraform state, plan
files, provider/module caches, Office lockfiles or local credentials. An Office
lockfile held by an open document should be left alone until the application
closes; omit it from any distribution archive.
