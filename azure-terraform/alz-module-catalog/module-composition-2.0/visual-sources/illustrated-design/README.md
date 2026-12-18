# Illustrated Pattern Design

The companion Word is `../../Compeer-Module-2.0-Pattern-Design-Illustrated.docx`.
It starts from the user's December 17 Downloads copy, preserves its formatting,
and focuses on pattern design, composition, ownership, lifecycle and resiliency.
The source Word and all prior publications remain unchanged.

## Scope

- All 11 pattern profiles have an inline design immediately below their recovery
  text, followed by a short caption and smaller supporting reference links.
- Additional figures cover peer composition, lifecycle/ownership transfer and
  transaction-level resiliency: 14 figures in total.
- Native Azure icons identify services. Green means configured, blue selectable,
  grey external or application-owned, and dashed amber additional composition
  not provisioned by the current pattern. Region A/B are schematic, not a claim
  about deployed regions.
- The supplied illustrative registry example is replaced with an excerpt from
  `implementations/web-stack/main.tf`; omitted required inputs are explicit.
- Enterprise tier/tag policy, detailed incident steps, approval matrices,
  full cost formulas, legacy assessment-policy notes and historical scanner
  counts are removed. SKU/capacity/replica cost implications remain in the
  technical design checklist. There is no change to Terraform behavior.
- Event Grid remains an external dependency to assess, not a twelfth pattern.
  Cosmos regions have one account owner; APIM expansion has one service owner;
  SQL/PostgreSQL geo backup is not a warm replica; messaging options distinguish
  data replication from metadata-only recovery.
- Storage redundancy is a setting on one account; Functions consume supplied
  host storage. SQL/PostgreSQL geo-restore uses the latest available replicated
  backup, distinct from regional PITR. Transaction behavior is application-owned,
  and the workload storage owner supplies the AKS volume-recovery contract.
- Optional Standard App Configuration, secured Application Insights and
  root-owned provider/backend configuration have concise interface coverage.
  Detailed operations and enterprise DR policy remain outside this guide.

## Editable Sources

`Compeer-Module-2.0-Pattern-Design-Figures.drawio` is a 14-page **figure library**,
not a replacement for the separate ten-page architecture-review presentation.
All labels, service boxes, groupings and connectors are native editable objects;
only the unchanged service icons are embedded SVG images. `figures/` contains
the high-resolution PNGs actually embedded in Word (2400 x 680 pixels).

`build_figures.mjs` is the layout source. `render_figures.mjs` renders it with the
official diagrams.net engine in an offline browser, checks text bounds, label
collisions, terminal movement and icon pixel variance, then exports the PNGs.
`build_document.py` patches the source package in place, adds those PNGs and
preserves styles, theme, numbering, section geometry, headers/footers and links.
The three changed existing parts are body XML, its relationships and content
types; all other existing package parts stay byte-identical.

Both builders refuse to overwrite unmanaged manual edits. Merge changes into
the appropriate source before regenerating. `document-evidence.json` records
scoped text changes, removals, source/output hashes and figure insertion points.

## Rebuild

Run from `module-composition-2.0` using the existing bundled runtimes; do not
install dependencies into this folder:

```sh
RUNTIME_NODE_MODULES=/path/to/node_modules node visual-sources/illustrated-design/build_figures.mjs
RUNTIME_NODE_MODULES=/path/to/node_modules \
DIAGRAMS_VIEWER_SCRIPT=/path/to/local/viewer-static.min.js \
CHROMIUM_EXECUTABLE=/path/to/chromium \
node visual-sources/illustrated-design/render_figures.mjs
python3 -B visual-sources/illustrated-design/build_document.py
python3 -B -m unittest discover -s visual-sources/illustrated-design -p 'test_*.py'
```

The document builder requires the supplied Downloads Word at its recorded hash.
The two publication files and PNGs open without a local runtime. Render proofs,
intermediate PDFs and browsers stay outside the module directory. This source
folder contains no dependency caches or temporary files. No cloud deployment,
recovery drill, policy approval or live recovery guarantee is implied.

## Verification

December 17: all 14 final Word pages visually inspected after the last scoped
correction, including every embedded diagram and its surrounding text.
All 13 design questions and all 11 pattern names appear in the final rendered
document. Compact table groups avoid exporter continuation loss. The document
contains 3,655 prose/caption words versus 4,293 in the supplied copy, plus the
14 embedded diagrams. It is about 2.1 MB.

All 14 figure pages passed offline native rendering, text/label bounds, targeted
arrow-label clearance, connector attachment/movement and icon pixel checks:
33 bound connectors and 44 embedded icons. The media audit finds 14 inline
images at 6.50 x 1.84 inches, with unique IDs and alternative descriptions.
PNG hashes match the image bytes embedded in Word.

Thirteen illustrated-document tests, 24 prior publication/alignment tests,
27 offline assessment tests and eight prior comparison tests passed: 72 total,
with no skips. The publication tests used `NODE_BINARY` and
`RUNTIME_NODE_MODULES` to include both manual-edit overwrite guards. The original six
visuals also retain their verified hashes and pass their visual/source checks.
No infrastructure or other team's repository was modified. The prior ten-page
architecture-review presentation is preserved; these figures are its separate,
document-specific editable source library.
