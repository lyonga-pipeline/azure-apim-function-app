"""Scope the user's latest Word to pattern design and embed native-rendered figures."""

from copy import deepcopy
from io import BytesIO
import hashlib
import json
from pathlib import Path
from zipfile import ZipFile

from docx import Document
from docx.shared import Inches
from lxml import etree as E

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
SOURCE = Path("/Users/charleslyonga/Downloads/Compeer-Module-2.0-Resiliency-Design-DR-aligned.docx")
OUTPUT = ROOT / "Compeer-Module-2.0-Pattern-Design-Illustrated.docx"
EXPECTED = "8426cd73ade1c877811fd2088251716a273b661fb8ea7342d6a1a30fb163ca3d"
NS = {"w": "http://schemas.openxmlformats.org/wordprocessingml/2006/main",
      "r": "http://schemas.openxmlformats.org/officeDocument/2006/relationships",
      "wp": "http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing",
      "a": "http://schemas.openxmlformats.org/drawingml/2006/main"}
W = "{" + NS["w"] + "}"
R = "{" + NS["r"] + "}"
REL = "{http://schemas.openxmlformats.org/package/2006/relationships}"


def sha(data):
    return hashlib.sha256(data).hexdigest()


def plain(node):
    return "".join(node.xpath(".//w:t/text()", namespaces=NS))


def replace(node, value, lead=None):
    texts = node.findall(".//w:t", NS)
    if not texts or node.find(".//w:hyperlink", NS) is not None:
        raise ValueError("Expected a plain styled paragraph")
    def strong(t):
        b = t.getparent().find("w:rPr/w:b", NS)
        return b is not None and b.get(W + "val", "true") not in ("0", "false")
    normal = next((t for t in texts if not strong(t)), texts[0])
    bold = next((t for t in texts if strong(t)), None)
    for t in texts:
        t.text = ""
    if lead:
        if bold is None or not value.startswith(lead):
            raise ValueError("Missing styled lead")
        bold.text = lead
        normal.text = value[len(lead):]
    else:
        normal.text = value
    normal.set("{http://www.w3.org/XML/1998/namespace}space", "preserve")


def props(p):
    result = p.find("w:pPr", NS)
    if result is None:
        result = E.Element(W + "pPr")
        p.insert(0, result)
    return result


def flag(p, name, enabled=True):
    pp = props(p)
    value = pp.find("w:" + name, NS)
    if value is None:
        value = E.SubElement(pp, W + name)
    value.set(W + "val", "1" if enabled else "0")


source_data = SOURCE.read_bytes()
if sha(source_data) != EXPECTED:
    raise ValueError("The supplied Word changed; review its edits before rebuilding.")
audit_path = HERE / "document-evidence.json"
if OUTPUT.exists() and (not audit_path.exists() or sha(OUTPUT.read_bytes()) != json.loads(audit_path.read_text())["output_sha256"]):
    raise ValueError("The illustrated Word contains unmanaged edits; it was not overwritten.")
with ZipFile(BytesIO(source_data)) as z:
    entries = z.infolist()
    parts = {i.filename: z.read(i.filename) for i in entries}
baseline = dict(parts)
tree = E.fromstring(parts["word/document.xml"])
body = tree.find("w:body", NS)
blocks = list(body)
if len(blocks) != 139 or not plain(blocks[55]).startswith("Windows Function Apps"):
    raise ValueError("Unexpected document structure")
edits = []


def update(i, text, lead=None):
    edits.append({"source_block": i, "before": plain(blocks[i]), "after": text})
    style = blocks[i].find("w:pPr/w:pStyle", NS)
    texts = blocks[i].findall(".//w:t", NS)
    if style is not None and style.get(W + "val", "").startswith("Heading") and len(texts) > 1 and text[0].isdigit():
        number, heading = text.split(" ", 1)
        for t in texts:
            t.text = ""
        texts[0].text = number
        texts[-1].text = " " + heading
        texts[-1].set("{http://www.w3.org/XML/1998/namespace}space", "preserve")
        return
    replace(blocks[i], text, lead)


update(0, "Application Patterns 2.0: Design and Resiliency")
update(1, "Compose secure application patterns, manage their lifecycle and select resiliency controls. Each service profile pairs the current module configuration with a design diagram; dashed components require additional composition.")
update(4, "Application patterns provide secured regional building blocks and data protection options. Most do not provision a secondary runtime or cross-region routing. Cosmos DB exposes selectable single-write, multi-region replication. No pattern provisions independently isolated immutable backups.")
update(7, "Design for each failure scenario: Select zones, standby capacity, routing and retained clean recovery points to match workload requirements. Check service, SKU, region and provider constraints.", "Design for each failure scenario:")
update(9, "1.1 Module design scope")
update(10, "This guide covers pattern interfaces, composition, ownership, lifecycle and resiliency. Workload recovery targets are external design inputs, not module guarantees. Enterprise tier policy and detailed incident procedures remain in the DR framework and workload runbooks.")
update(14, "Example: Loan-processing application. The root composes resource-services with web-app and passes the selected identity output to the host. The host pattern owns its service-local plan, endpoint and optional Application Insights. Existing dependencies keep their declared owner.", "Example: Loan-processing application.")
update(15, "Contract excerpt from implementations/web-stack/main.tf (other required inputs omitted):")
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
code_p = blocks[16].find(".//w:p", NS)
run_props = deepcopy(code_p.find("w:r/w:rPr", NS))
for child in list(code_p):
    if child.tag != W + "pPr":
        code_p.remove(child)
run = E.SubElement(code_p, W + "r")
if run_props is not None:
    run.append(run_props)
for i, line in enumerate(code.splitlines()):
    if i:
        E.SubElement(run, W + "br")
    t = E.SubElement(run, W + "t")
    t.set("{http://www.w3.org/XML/1998/namespace}space", "preserve")
    t.text = line
update(23, "For private SQL connectivity, the endpoint consumes the service ID plus approved subnet and DNS zone IDs. The application owns newly created SQL resources, endpoints and zone groups; the platform retains subnets, shared zones and VNet links. Azure creates the endpoint NIC. App Service and Functions use separate inbound private endpoints and delegated outbound integration.")
update(32, "Use composition_contract where exposed to review declared owners and dependency/grant edges. It does not grant access or prove readiness. Cross-workspace contracts identify producer, consumer, version, scoped access and readiness; same-project HCP workspaces retain independently scoped identities.")
observability = deepcopy(blocks[1])
replace(observability, "Optional observability: Workspace-based Application Insights uses the existing central Log Analytics workspace. Secure defaults require private access and Entra instrumentation readiness; weaker settings require explicit exception inputs. Assign one writer for the component, telemetry grants, diagnostics and alerts; do not duplicate it across host and resource-services patterns.")
blocks[32].addnext(observability)
update(33, "A module is reusable source code, not a state boundary. Split workspaces when ownership, permissions, lifecycle or blast radius differ; keep tightly coupled, same-owner resources together. Execution roots configure backends and providers; child patterns declare requirements, not credentials.")
update(41, "Map the application transaction to its pattern dependencies and owners. For zone loss, regional loss and corruption, record native Azure capability, the selected module configuration and the required integration test. The following 13 questions form the module-design checklist; exclude inapplicable cases explicitly.")
update(45, "4.2 Data protection and dependency constraints")
update(49, "The snapshot describes the checked-in patterns, not an approved workload DR service. Defaults apply to new resources; verify reused settings with their owner. Additional components in the diagrams are composition requirements, not resources automatically created by a pattern.")
update(51, "C = configured; S = selectable; N = not provisioned. Service diagrams use green for configured resources, blue for selectable controls, grey for external or application-owned contracts and dashed amber for additional composition. A geo-backup is not a standby replica.")
update(57, "Recovery design: Add a second regional host and a separate routing/readiness contract. Give each host its own storage account; recover host, trigger and Durable orchestration state deliberately. Fence consumers and validate idempotent replay before activation.", "Recovery design:")
update(61, "Recovery design: Compose a second app and routing separately. Make private paths, regional secrets and external data ready before exposing the origin. Test authenticated health, retries and data recovery; app rollback does not restore data.", "Recovery design:")
update(65, "Recovery design: Compose another regional scale set and ingress using available gallery images and packages. Keep durable state outside replaceable instances. Verify image access, capacity and transaction readiness; host repair is not regional recovery.", "Recovery design:")
update(70, "Recovery design: Compose secondary clusters and ingress separately. Application delivery supplies manifests, topology spread, disruption budgets and replica counts; the workload storage owner supplies the persistent-volume recovery contract. Verify registry access, workload identities and private dependencies.", "Recovery design:")
update(74, "Recovery design: Compose a secondary environment, app and routing. Recover external state; replica-local files are ephemeral. Validate pinned image access, regional secrets, revision ownership and dependency readiness.", "Recovery design:")
update(78, "Pattern configuration: Creates/reuses identities, Key Vault and Standard StorageV2. New storage defaults: ZRS, versioning, change feed and 30-day soft delete; optional eligible-blob PITR must be shorter. New vaults enable purge protection. Optional Standard App Configuration is create/reuse; delivery owns keys and feature flags.", "Pattern configuration:")
update(79, "Recovery design: Geo redundancy asynchronously copies one account, not a second app-owned account. Object replication is separate and block-blob-only. Prepare regional vault secrets, grants and private access; Microsoft-managed failover has no customer-triggered RTO guarantee. App Configuration needs a regional recovery contract. Isolated immutable backup is additional design.", "Recovery design:")
update(83, "Recovery design: Regional PITR restores a retained point; geo-restore uses the latest available geo-replicated backup to create a new database. Neither is a warm replica. The pattern creates no geo-replica or failover-group listener. Verify backup recency, private access, grants and client handoff.", "Recovery design:")
update(87, "Pattern configuration: Private, Microsoft Entra-only NoSQL accounts with one write region, selectable ordered regions, and automatic failover when multiple regions are selected. Session, Eventual and ConsistentPrefix are exposed. Continuous30Days is the default; Continuous7Days is selectable.", "Pattern configuration:")
update(88, "Recovery design: Keep all configured regions of an account under one Terraform owner. Multi-write, Strong and Bounded Staleness are not exposed. Test lag, SDK region preferences, retries and write promotion. Clean restore creates a new resource; continuous backup is not isolated protection.", "Recovery design:")
update(92, "Recovery design: Zonal HA can retain the endpoint. Regional PITR selects a retained point; geo-restore uses the latest available replicated backup and creates a new server with an endpoint handoff. Enable geo backup at server creation. The pattern creates no cross-region replica or promotion workflow; recheck HA, backup and grants after restore.", "Recovery design:")
update(97, "Recovery design: Choose data Geo-Replication or metadata-only Geo-DR as a separate composition; neither is configured here and they cannot be combined. Geo-Replication can preserve the namespace hostname. Metadata Geo-DR does not copy messages. Test lag, DLQ recovery, ordering, replay and consumer fencing.", "Recovery design:")
update(101, "Recovery design: Extending classic Premium to another region is additional service configuration under the same Terraform owner; this pattern adds no location. Prepare private backends, certificates, DNS and API/policy releases in the recovery design. Do not assume Premium v2 equivalence.", "Recovery design:")
update(107, "Both regional compositions need ready identity, DNS, private routes, keys/certificates, artifact registries and monitoring. Publish those dependencies as scoped contracts. Regional pairing alone does not create application recovery capabilities.")
update(109, "Prioritize missing capabilities against workload targets. Reused resources and external services need their own owner and recovery contract; assess uncatalogued dependencies such as Event Grid separately. Then verify the complete composition, not just each module in isolation.")
update(110, "6.0 Resiliency composition and verification")
update(111, "Recovery is a composition contract, not a routine Terraform apply. Data, keys, private access and artifacts must be ready before consumers and routing are activated. Prevent competing writers; reconcile promoted topology into IaC before routine applies resume.")
update(112, "Transaction design: Track an acknowledged loan submission across the app, SQL commit, Service Bus message and consumer effect. Commit markers, outbox/inbox and idempotent replay are application behavior, not deployed by the patterns. Use them to identify the last complete recoverable transaction; the largest component RPO is not the workload RPO.")
update(113, "Verification: Measure RTO from outage onset to acceptance of the agreed transaction and report committed data loss separately. Test private connectivity, regional recovery, clean restore, client reconnect and reprotection. Planned failover is not a universal zero-loss guarantee.")
update(118, "Clean-data design: Replication can copy corruption. Retained clean points, key access and separate deletion authority must survive compromised application credentials. Add supported immutable backup and Resource Guard/multi-user authorization where required; these are not provisioned by the patterns.", "Clean-data design:")
update(121, "The recovery composition must restore protection as well as service: verify actual redundancy, backup/retention, lag, grants and monitoring. Unplanned customer-managed Storage failover leaves local redundancy until geo protection is re-enabled. Re-seed and verify the return path before failback; retain one Terraform writer.")
update(125, "The deployment path is itself a dependency. Keep source, HCP Terraform state/output access, Azure DevOps pipelines, runners, identities and artifacts usable without the primary region. Test a supported fallback and review the recovery topology before applying again; do not export secrets to unmanaged state.")
update(127, "7.0 Pattern qualification")

# Remove enterprise policy, operating procedure and historical status material.
removed = {24,26,103,104,105,114,115,116,117,122,126} | set(range(129,138))
for i in sorted(removed, reverse=True):
    body.remove(blocks[i])

boundary_rows = blocks[19].findall("w:tr", NS)
replace(boundary_rows[-1].findall("w:tc", NS)[0].find("w:p", NS), "Recovery contracts")
replace(boundary_rows[-1].findall("w:tc", NS)[1].find("w:p", NS), "Each owner publishes recovery prerequisites and supported actions for its resources. Application composition consumes these contracts; the detailed incident runbook is separate.")
questions = blocks[46].findall("w:tr", NS)
replace(questions[5].findall("w:tc", NS)[1].find("w:p", NS), "Which selected components add capacity, replica, backup, transfer or connectivity cost? Record their SKU and quantity implications; do not assume a universal multi-region multiplier.")
for row in blocks[35].findall("w:tr", NS):
    cells = row.findall("w:tc", NS)
    if plain(cells[0]) == "Publish":
        replace(cells[1].find("w:p", NS), "Test base modules and patterns together. Publish immutable semantic versions, release notes, input/output contracts and migration guidance.")
qualification = deepcopy(blocks[1])
replace(qualification, "Qualify each release with input/negative tests, dependency-contract checks, private-path and identity integration, upgrade/import plans, and retained-data retirement. Record provider/module versions and unsupported features. Verify selected resilience settings in a complete composition; module tests do not prove workload RPO/RTO.")
body.replace(blocks[128], qualification)

# Merge reference strips and keep references subordinate to the diagrams.
for first, second in ((66,67),(84,85)):
    separator = E.SubElement(blocks[first], W + "r")
    separator_props = E.SubElement(separator, W + "rPr")
    E.SubElement(separator_props, W + "sz").set(W + "val", "18")
    sep_text = E.SubElement(separator, W + "t")
    sep_text.text = "; "
    sep_text.set("{http://www.w3.org/XML/1998/namespace}space", "preserve")
    for child in list(blocks[second]):
        if child.tag != W + "pPr":
            blocks[first].append(child)
    body.remove(blocks[second])

reference_indices = [18,31,58,62,66,71,75,80,84,89,93,98,102,119,123]
for i in reference_indices:
    p = blocks[i]
    for rpr in p.findall(".//w:rPr", NS):
        for name in ("sz", "szCs"):
            value = rpr.find("w:" + name, NS)
            if value is None:
                value = E.SubElement(rpr, W + name)
            value.set(W + "val", "18")
    flag(p, "keepNext", False)

manifest = json.loads((HERE / "figures.json").read_text())
validation = json.loads((HERE / "figure-validation.json").read_text())
if manifest["drawio_sha256"] != validation["drawio_sha256"]:
    raise ValueError("Render validation does not match figure source")
rels_name = "word/_rels/document.xml.rels"
rels = E.fromstring(parts[rels_name])
types = E.fromstring(parts["[Content_Types].xml"])
CT = "{http://schemas.openxmlformats.org/package/2006/content-types}"
if not any(n.get("Extension") == "png" for n in types):
    E.SubElement(types, CT + "Default", {"Extension": "png", "ContentType": "image/png"})
anchors = [13,39,57,61,65,70,74,79,83,88,92,97,101,112]
figure_anchors = []
for n, (meta, render, anchor) in enumerate(zip(manifest["pages"], validation["pages"], anchors), 1):
    png = (HERE / "figures" / render["file"]).read_bytes()
    if sha(png) != render["sha256"]:
        raise ValueError("A figure changed after validation")
    scratch = Document()
    image_p = scratch.add_paragraph()
    image = image_p.add_run().add_picture(BytesIO(png), width=Inches(6.5))
    image._inline.docPr.set("id", str(100 + n))
    image._inline.docPr.set("name", meta["title"])
    image._inline.docPr.set("descr", meta["caption"])
    paragraph = deepcopy(image_p._p)
    rid = "rIdPatternFigure" + str(n)
    paragraph.find(".//a:blip", NS).set(R + "embed", rid)
    media_name = f"word/media/pattern-{meta['id']}.png"
    parts[media_name] = png
    E.SubElement(rels, REL + "Relationship", {"Id": rid, "Type": NS["r"] + "/image", "Target": media_name.removeprefix("word/")})
    flag(paragraph, "keepNext")
    flag(paragraph, "keepLines")
    spacing = E.SubElement(props(paragraph), W + "spacing")
    spacing.set(W + "before", "60")
    spacing.set(W + "after", "40")
    caption = deepcopy(blocks[1])
    replace(caption, f"Figure {n}. {meta['title']}.")
    flag(caption, "keepNext", 3 <= n <= 13)
    flag(caption, "keepLines")
    for rpr in caption.findall(".//w:rPr", NS):
        for name in ("sz", "szCs"):
            t = rpr.find("w:" + name, NS)
            if t is None:
                t = E.SubElement(rpr, W + name)
            t.set(W + "val", "18")
    blocks[anchor].addnext(paragraph)
    paragraph.addnext(caption)
    flag(blocks[anchor], "keepNext")
    figure_anchors.append({"figure": n, "source_block": anchor, "id": meta["id"], "pattern": meta["pattern"]})

# Keep each service's configuration, recovery design and image together.
for start, stop in ((55,57),(59,61),(63,65),(68,70),(72,74),(77,79),(81,83),(86,88),(90,92),(95,97),(99,101)):
    for i in range(start, stop + 1):
        flag(blocks[i], "keepNext")
for p in body.findall("w:p", NS):
    style = p.find("w:pPr/w:pStyle", NS)
    if style is not None and style.get(W + "val", "").startswith("Heading"):
        flag(p, "keepNext")

# Keep compact reference tables intact; continuation at a near-full page can
# suppress rows in Word-compatible exporters despite their presence in XML.
for table_index in (43, 52):
    rows = blocks[table_index].findall("w:tr", NS)
    for row_index, row in enumerate(rows):
        for p in row.findall(".//w:p", NS):
            flag(p, "keepNext", row_index < len(rows) - 1)
            flag(p, "keepLines")

parts["word/document.xml"] = E.tostring(tree, xml_declaration=True, encoding="UTF-8", standalone=True)
parts[rels_name] = E.tostring(rels, xml_declaration=True, encoding="UTF-8", standalone=True)
parts["[Content_Types].xml"] = E.tostring(types, xml_declaration=True, encoding="UTF-8", standalone=True)
with ZipFile(OUTPUT, "w") as target:
    original_names = {item.filename for item in entries}
    for item in entries:
        target.writestr(item, parts[item.filename])
    for name in sorted(set(parts) - original_names):
        target.writestr(name, parts[name])
changed = [name for name in baseline if baseline[name] != parts[name]]
if set(changed) != {"word/document.xml", rels_name, "[Content_Types].xml"}:
    raise ValueError(f"Unexpected package edits: {changed}")
if sha(SOURCE.read_bytes()) != EXPECTED:
    raise ValueError("Source changed during build")
report = {"reviewed_on": "2026-12-17", "source": str(SOURCE), "source_sha256": EXPECTED,
          "output": OUTPUT.name, "output_sha256": sha(OUTPUT.read_bytes()),
          "source_words": len(" ".join(E.fromstring(baseline["word/document.xml"]).xpath(".//w:t/text()", namespaces=NS)).split()),
          "output_words": len(" ".join(tree.xpath(".//w:t/text()", namespaces=NS)).split()),
          "changed_existing_parts": changed, "added_media": len(figure_anchors),
          "figures": figure_anchors, "paragraph_edits": edits,
          "removed_source_blocks": sorted(removed | {67,85}),
          "limits": "Pattern design only. No Terraform behavior changes, live deployment, DR-policy approval or recovery guarantee."}
audit_path.write_text(json.dumps(report, indent=2) + "\n")
print(json.dumps({k: report[k] for k in ("output", "source_words", "output_words", "added_media", "changed_existing_parts")}))
