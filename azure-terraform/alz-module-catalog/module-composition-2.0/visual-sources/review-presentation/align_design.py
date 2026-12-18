"""Apply scoped, format-preserving DR alignment to the supplied design DOCX."""

from copy import deepcopy
import hashlib
import json
from pathlib import Path
from zipfile import ZipFile
from lxml import etree as ET

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
WORKSPACE = ROOT.parents[3]
SOURCE = WORKSPACE / "Compeer-Module-2.0-Resiliency-Design-refined.docx"
FRAMEWORK = WORKSPACE / "Compeer Azure DR Framework and Runbook.docx"
OUTPUT = ROOT / "Compeer-Module-2.0-Resiliency-Design-DR-aligned.docx"
NS = {"w": "http://schemas.openxmlformats.org/wordprocessingml/2006/main"}
W = "{" + NS["w"] + "}"
X = "{http://www.w3.org/XML/1998/namespace}space"


def digest(data):
    return hashlib.sha256(data).hexdigest()


def plain(p):
    return "".join(p.xpath(".//w:t/text()", namespaces=NS))


def bold(node):
    value = node.getparent().find("w:rPr/w:b", NS)
    return value is not None and value.get(W + "val", "true") not in ("0", "false")


def replace(p, text, lead=None):
    """Retain original paragraph/run properties, including an emphasized lead."""
    nodes = p.findall(".//w:t", NS)
    if not nodes or p.findall(".//w:hyperlink", NS):
        raise ValueError("Expected a plain paragraph, not a linked/structured paragraph")
    normal = next((n for n in nodes if not bold(n)), nodes[0])
    strong = next((n for n in nodes if bold(n)), None)
    for n in nodes:
        n.text = ""
    if lead:
        if strong is None or not text.startswith(lead):
            raise ValueError("Expected existing bold lead formatting")
        strong.text = lead
        strong.set(X, "preserve")
        normal.text = text[len(lead):]
    else:
        normal.text = text
    normal.set(X, "preserve")


source_bytes = SOURCE.read_bytes()
framework_hash = digest(FRAMEWORK.read_bytes())
if OUTPUT.exists():
    record = HERE / "document-alignment.json"
    if not record.exists() or digest(OUTPUT.read_bytes()) != json.loads(record.read_text())["output_sha256"]:
        raise ValueError("The aligned Word has unmanaged edits. Preserve/merge them before rebuilding; it was not overwritten.")
with ZipFile(SOURCE) as archive:
    parts = {item.filename: archive.read(item.filename) for item in archive.infolist()}
    entries = archive.infolist()
tree = ET.fromstring(parts["word/document.xml"])
body = tree.find("w:body", NS)
blocks = list(body)
expected = {
    0: "Application Patterns 2.0: Resiliency and Composition",
    16: "Use the approved workload disaster recovery",
    67: "Use the snapshot to compare patterns",
    129: "RTO is the maximum acceptable time",
}
for index, prefix in expected.items():
    if not plain(blocks[index]).startswith(prefix):
        raise ValueError(f"Supplied design changed at block {index}; review before rebuilding")

changes = []


def update(index, text, lead=None):
    before = plain(blocks[index])
    replace(blocks[index], text, lead)
    changes.append({"source_block": index, "before": before, "after": text})


update(1, "This guide defines how application and platform teams compose Azure workloads, select supported resiliency controls, and validate recovery. Sections 2-3 cover composition and lifecycle; Sections 4-6 cover capabilities and recovery evidence; Section 7 covers acceptance.")
update(16, "Use the signed workload profile under the Compeer Azure DR Framework and Runbook (Sections 4-8) for classification, approved targets and recovery strategy. Tier 0 is shared platform infrastructure; application workloads use Tiers 1-3. business_impact_analysis describes criticality; dr_tier selects none, bronze, silver or gold. These tags do not configure replication or failover. Disposition all 13 questions in Section 4; explain exclusions and obtain approval for material exceptions. Proposed defaults and Appendix C decisions are not approvals.")
scope = deepcopy(blocks[16])
replace(scope, "Framework scope is Central US to East US 2. Verify the recovery platform before depending on it. Until a Tier 1/2 PaaS recovery pattern is approved, obtain architecture review. The framework's VM/Site Recovery and SQL Server-on-VM techniques do not automatically apply to App Service, Azure SQL Database, AKS or messaging. Zero data loss requires explicit workload evidence.")
blocks[16].addnext(scope)
update(19, "Application teams compose approved peer patterns at an application/environment root; the platform keeps shared infrastructure in its own state. Pass outputs directly between peers. Patterns may group their service-local plan, private endpoint and telemetry children; do not create duplicate root-owned copies. Select create or reuse explicitly. Reuse does not transfer ownership.", "Application teams")
update(20, "Example: Loan-processing application. The root composes resource-services with web-app and selected SQL/messaging patterns. web-app owns its selected plan, host endpoint and optional Insights; resource-services supplies identity, storage and vault contracts. Use published, tested registry releases when available; the checked-in implementation currently uses local sources.", "Example: Loan-processing application.")
update(21, "Composition excerpt from implementations/web-stack/main.tf:")
code = '''module "services" {
  source     = "../../patterns/resource-services"
  identities = var.identities
  # Other required inputs omitted.
}
module "application" {
  source   = "../../patterns/web-app"
  plan     = var.application.plan
  identity = module.services.identities[var.application.identity_key]
  # Other required inputs omitted.
}'''
code_p = blocks[22].find(".//w:p", NS)
code_rpr = deepcopy(code_p.find("w:r/w:rPr", NS))
for child in list(code_p):
    if child.tag != W + "pPr":
        code_p.remove(child)
run = ET.SubElement(code_p, W + "r")
if code_rpr is not None:
    run.append(code_rpr)
for i, line in enumerate(code.splitlines()):
    if i:
        ET.SubElement(run, W + "br")
    node = ET.SubElement(run, W + "t")
    node.set(X, "preserve")
    node.text = line
update(24, "Excerpt only, not a deployable configuration. Supply the complete required inputs from the implementation; use the actual published registry contract when adopting an approved versioned release.")
update(33, "An app-owned service endpoint needs its service ID and approved subnet/DNS IDs. The app owns the endpoint and DNS zone group; the platform keeps shared DNS zones, VNet links and subnet controls. Azure creates the endpoint NIC. Apply supported NSG/route policy to the subnet, not a separate endpoint NIC resource.")
update(41, "Use the nonsecret composition_contract output where exposed to review declared owners and dependency/grant edges; it does not prove readiness. Record producer/consumer workspaces, contract version, scoped access, readiness evidence and retirement approval for cross-workspace handoffs. An HCP project can group workspaces without sharing one deployment identity.")
update(67, "The snapshot describes the pinned Terraform code, not an approved enterprise DR service. Defaults apply to new resources; verify reused settings with their owner. Keep module capability (C/S/N) separate from the framework's approved workload strategy and architecture-review gate.")
update(97, "Recovery design and evidence: Geo Storage is asynchronous; block-blob object replication does not protect queues, tables or files. Validate the selected data type and restore path. For Tier 1/2 workloads, the framework expects a separate recovery-region workload vault and prepared access/content; Microsoft-managed Key Vault failover is not a customer-triggered RTO guarantee. Test lag, private access and backup isolation.", "Recovery design and evidence:")
update(101, "Recovery design and evidence: PITR restores a new database. Geo backup is not a warm replica; this pattern creates no geo-replica or failover-group listener. Test seeding/lag, restore, client handoff and authority. Do not apply the framework's SQL Server-on-VM/Always On technique to Azure SQL Database.", "Recovery design and evidence:")
update(105, "Pattern configuration: Private, Microsoft Entra-only NoSQL accounts with one write region, selectable ordered regions, and automatic failover when multiple regions are selected. Session, Eventual and ConsistentPrefix are exposed. Continuous30Days is the default; Continuous7Days is selectable. Keep a multi-region account under one Terraform owner.", "Pattern configuration:")
update(125, "Verify recovery-region Tier 0 readiness, identity/DNS, private connectivity, keys/certificates, artifacts/registries, monitoring, and upstream/on-premises/partner access. Regional pairing alone provides none of these application recovery capabilities.")
update(129, "RTO runs from outage onset to business acceptance of the agreed transaction, not from DR declaration. Record both outage-to-acceptance and declaration-to-acceptance times. Latest decision time from outage onset is RTO minus tested declaration-to-acceptance recovery time. RPO is acceptable data loss in time; record approved targets separately from measured transaction loss.")
update(130, "Illustrative drill: trace a synthetic loan submission from the web app through an Azure SQL commit and Service Bus message to downstream processing. Check Section 5 for missing standby hosting, routing and data/message replication. Restore data and reconcile messages before activating consumers; then reconnect clients, measure outage-to-acceptance time and reconcile acknowledged loss against the approved profile.")
update(134, "Run independent tasks in parallel, but measure the critical path. The approved framework and workload runbook own declaration, detailed commands, test cadence and communications; this guide defines module dependencies and required evidence.")
update(144, "Schema 1.1.0 is an offline record-completeness check, not enterprise DR-policy validation. Its illustrative tier labels/gates predate this framework; do not use them to classify Compeer workloads or replace the signed profile. Migrate older records and align the tool's policy profile before automating framework compliance. Exit 0 is not approval or production readiness.")
update(148, "Production readiness: Record the pinned release, signed DR profile, architecture approval, Tier 0 readiness, drill results and accountable acceptance or a time-bound exception. Resolve standby cost-automation protection and required governance tags before relying on recovery capacity. Module tests and plans do not prove recovery.", "Production readiness:")
update(151, "Incremental monthly cost = selected design cost - approved single-region baseline cost. Multiplier = selected design cost / the same baseline; percentage increase = incremental cost / baseline x 100%. A ratio requires a positive baseline. Include services, transfer, private connectivity, backup, telemetry, operations and drills; price temporary recovery capacity separately.", "Incremental monthly cost")

# Reuse the source's reference styling for the new service-specific citation.
rels_name = "word/_rels/document.xml.rels"
rels = ET.fromstring(parts[rels_name])
rel_ns = "{http://schemas.openxmlformats.org/package/2006/relationships}"
ref_id = "rIdBlockBlobReplication"
ET.SubElement(rels, rel_ns + "Relationship", {
    "Id": ref_id,
    "Type": "http://schemas.openxmlformats.org/officeDocument/2006/relationships/hyperlink",
    "Target": "https://learn.microsoft.com/en-us/azure/storage/blobs/object-replication-overview",
    "TargetMode": "External",
})
references = blocks[98]
references.append(deepcopy(references.findall("w:r", NS)[0]))
link = deepcopy(references.find("w:hyperlink", NS))
link.set("{http://schemas.openxmlformats.org/officeDocument/2006/relationships}id", ref_id)
link.find(".//w:t", NS).text = "Block-blob object replication"
references.append(link)
parts[rels_name] = ET.tostring(rels, xml_declaration=True, encoding="UTF-8", standalone=True)

readiness_props = blocks[148].find("w:pPr", NS)
if readiness_props is None:
    readiness_props = ET.Element(W + "pPr")
    blocks[148].insert(0, readiness_props)
if readiness_props.find("w:keepLines", NS) is None:
    ET.SubElement(readiness_props, W + "keepLines")

# Keep the existing table presentation while correcting the specific owner/action.
owner_cell = blocks[26].findall("w:tr", NS)[-1].findall("w:tc", NS)[1]
replace(owner_cell.find("w:p", NS), "Cloud Ops/SRE coordinates; application teams run workload steps, with platform/network operators owning shared dependencies and routing. Use the approved declaring authority. Reconcile operational changes into Terraform before routine applies resume.")
recovery_rows = blocks[132].findall("w:tr", NS)
replace(recovery_rows[2].findall("w:tc", NS)[1].find("w:p", NS), "Authorize and fence. Confirm the approved declaration and recovery-region Tier 0 readiness. Prevent competing writers/consumers; record planned/forced action and accepted loss risk.")
replace(recovery_rows[6].findall("w:tc", NS)[1].find("w:p", NS), "Reprotect, then plan failback. Verify backups, monitoring and redundancy; resynchronize and test the return path. Reconcile approved changes into IaC without undoing recovery.")

# Move the identical immutable-backup result into the existing all-pattern note.
matrix = blocks[70]
widths = [1500, 1300, 1750, 1400, 1700, 1710]
grid = matrix.find("w:tblGrid", NS)
for node in list(grid):
    grid.remove(node)
for width in widths:
    ET.SubElement(grid, W + "gridCol").set(W + "w", str(width))
for row in matrix.findall("w:tr", NS):
    cells = row.findall("w:tc", NS)
    row.remove(cells[4])
    for cell, width in zip(row.findall("w:tc", NS), widths):
        cell.find("w:tcPr/w:tcW", NS).set(W + "w", str(width))
        cell.find("w:tcPr/w:tcW", NS).set(W + "type", "dxa")
    props = row.find("w:trPr", NS)
    if props is None:
        props = ET.Element(W + "trPr")
        row.insert(0, props)
    if props.find("w:cantSplit", NS) is None:
        ET.SubElement(props, W + "cantSplit")
update(71, "Immutable backup is N for all 11 patterns: none provisions independently isolated immutable protection. Test authority, client behavior and reprotection even when Azure keeps a stable endpoint.")

removed = set(range(2, 9)) | {17} | set(range(28, 32)) | set(range(49, 52)) | set(range(60, 66)) | {145} | set(range(156, 161))
for index in sorted(removed, reverse=True):
    body.remove(blocks[index])

# Avoid orphaned service headings without restyling the retained heading system.
for p in body.findall("w:p", NS):
    style = p.find("w:pPr/w:pStyle", NS)
    if style is not None and style.get(W + "val", "").startswith("Heading") and plain(p):
        props = p.find("w:pPr", NS)
        if props.find("w:keepNext", NS) is None:
            ET.SubElement(props, W + "keepNext")

parts["word/document.xml"] = ET.tostring(tree, xml_declaration=True, encoding="UTF-8", standalone=True)
with ZipFile(OUTPUT, "w") as target:
    for item in entries:
        target.writestr(item, parts[item.filename])

with ZipFile(OUTPUT) as result, ZipFile(SOURCE) as original:
    changed_parts = [name for name in result.namelist() if result.read(name) != original.read(name)]
if set(changed_parts) != {"word/document.xml", rels_name}:
    raise ValueError(f"Unexpected package change: {changed_parts}")
if digest(SOURCE.read_bytes()) != digest(source_bytes) or digest(FRAMEWORK.read_bytes()) != framework_hash:
    raise ValueError("An input changed during review")

def word_count(doc):
    return len(" ".join(doc.xpath(".//w:t/text()", namespaces=NS)).split())

report = {
    "reviewed_on": "2026-12-16", "source": str(SOURCE), "source_sha256": digest(source_bytes),
    "framework": str(FRAMEWORK), "framework_sha256": framework_hash,
    "output": OUTPUT.name, "output_sha256": digest(OUTPUT.read_bytes()),
    "source_words": word_count(ET.fromstring(ZipFile(SOURCE).read("word/document.xml"))),
    "output_words": word_count(tree), "changed_package_parts": changed_parts,
    "removed_repeated_blocks": sorted(removed), "paragraph_changes": changes,
    "bounds": "Framework unchanged. Module/cloud behavior and legacy assessment profiles unchanged; their non-authoritative status is explicit. No live deployment, drill or policy approval.",
}
(HERE / "document-alignment.json").write_text(json.dumps(report, indent=2) + "\n")
print(json.dumps({k: report[k] for k in ("output", "source_words", "output_words", "changed_package_parts")}))
