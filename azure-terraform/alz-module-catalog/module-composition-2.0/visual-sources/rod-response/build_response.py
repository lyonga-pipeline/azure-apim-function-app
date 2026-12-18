"""Build Rod's concise response as native, editable Word paragraphs and tables."""

import hashlib
import json
import os
from pathlib import Path
import re
from zipfile import ZipFile

from docx import Document
from docx.enum.table import WD_TABLE_ALIGNMENT, WD_CELL_VERTICAL_ALIGNMENT
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Inches, Pt, RGBColor

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
OUTPUT = ROOT / "Compeer-Response-to-Rod-Resiliency-Questions.docx"
EVIDENCE = HERE / "evidence.json"


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


if OUTPUT.exists() and (not EVIDENCE.exists() or digest(OUTPUT) != json.loads(EVIDENCE.read_text())["output_sha256"]):
    raise ValueError("Response contains unmanaged edits; merge them before rebuilding.")

data = json.loads((HERE / "response.json").read_text())
word_audit = json.loads((ROOT / "visual-sources/illustrated-design/document-evidence.json").read_text())
diagram_audit = json.loads((ROOT / "visual-sources/pattern-architecture/evidence.json").read_text())
protected = {word_audit["output"]: word_audit["output_sha256"], diagram_audit["filename"]: diagram_audit["sha256"]}
for name, expected in protected.items():
    if digest(ROOT / name) != expected:
        raise ValueError(f"Reviewed source changed; reconcile before rebuilding: {name}")

inputs = {
    "rod_request": {"file": "Rod's supplied questions", "sha256": "69069d229c9804434fe68ecb97ab1cd4af4890febf42fc05aff95563a8ff29b0"},
    "dr_framework": {"file": "Compeer Azure DR Framework and Runbook.docx", "sha256": "630543d2a2cc1b9a61e65526b824a433402238656a8863d76c307f90ffd9f3b2"}
}
for key, env in (("rod_request", "ROD_REQUEST_FILE"), ("dr_framework", "DR_FRAMEWORK_FILE")):
    if os.environ.get(env) and digest(Path(os.environ[env])) != inputs[key]["sha256"]:
        raise ValueError(f"Supplied {key} changed; review it before rebuilding.")

doc = Document()
section = doc.sections[0]
section.page_width, section.page_height = Inches(8.5), Inches(11)
section.top_margin = section.bottom_margin = section.left_margin = section.right_margin = Inches(1)
section.header_distance = section.footer_distance = Inches(.45)
for name, size in (("Normal", 12), ("Title", 19), ("Heading 1", 15), ("Heading 2", 12), ("Caption", 10), ("Footer", 10)):
    style = doc.styles[name]
    style.font.name, style.font.size, style.font.color.rgb = "Times New Roman", Pt(size), RGBColor(0, 0, 0)
    fonts = style.element.get_or_add_rPr().get_or_add_rFonts()
    for attr in ("asciiTheme", "hAnsiTheme", "eastAsiaTheme", "cstheme"):
        fonts.attrib.pop(qn("w:" + attr), None)
    for attr in ("ascii", "hAnsi", "eastAsia", "cs"):
        fonts.set(qn("w:" + attr), "Times New Roman")
    fmt = style.paragraph_format
    fmt.line_spacing, fmt.space_before, fmt.space_after = 1.1, Pt(0), Pt(6)
    fmt.widow_control = True
for name in ("Title", "Heading 1", "Heading 2"):
    doc.styles[name].paragraph_format.keep_with_next = True
    doc.styles[name].font.bold = True
for name in ("Normal", "Caption", "Footer"):
    doc.styles[name].font.bold = False
doc.styles["Caption"].font.italic = False
for name in ("Heading 1", "Heading 2"):
    doc.styles[name].paragraph_format.space_before = Pt(10)
for border in doc.styles["Title"].element.xpath("./w:pPr/w:pBdr/w:bottom"):
    border.set(qn("w:val"), "nil")

footer = section.footer.paragraphs[0]
footer.alignment = WD_ALIGN_PARAGRAPH.CENTER
field = OxmlElement("w:fldSimple")
field.set(qn("w:instr"), "PAGE")
footer._p.append(field)


def paragraph(value, lead=None, style=None):
    p = doc.add_paragraph(style=style)
    if lead:
        p.add_run(lead + " ").bold = True
    p.add_run(value)
    p.paragraph_format.keep_together = True
    return p


def refs(keys):
    if not keys:
        return
    p = doc.add_paragraph()
    p.paragraph_format.space_after = Pt(4)
    p.paragraph_format.line_spacing = 1.0
    for index, key in enumerate(keys):
        label, url = data["sources"][key]
        if index:
            p.add_run("; ").font.size = Pt(10)
        rel = p.part.relate_to(url, "http://schemas.openxmlformats.org/officeDocument/2006/relationships/hyperlink", is_external=True)
        link = OxmlElement("w:hyperlink")
        link.set(qn("r:id"), rel)
        run = OxmlElement("w:r")
        props = OxmlElement("w:rPr")
        for tag, value in (("w:rFonts", None), ("w:color", "0563C1"), ("w:sz", "20")):
            item = OxmlElement(tag)
            if value:
                item.set(qn("w:val"), value)
            else:
                item.set(qn("w:ascii"), "Times New Roman")
                item.set(qn("w:hAnsi"), "Times New Roman")
            props.append(item)
        run.append(props)
        text = OxmlElement("w:t")
        text.text = label
        run.append(text)
        link.append(run)
        p._p.append(link)


def page(title):
    heading = doc.add_heading(title, level=1)
    heading.paragraph_format.page_break_before = True


doc.add_heading(data["title"], level=0)
paragraph(data["subtitle"] + ". " + data["date"], style="Caption")
paragraph(data["summary"])
paragraph(data["coverage"])
doc.add_heading(data["profile_heading"], level=1)
paragraph(data["profile_intro"])
for lead, body in data["profile_points"]:
    paragraph(body, lead + ".")
refs(["composition"])

titles = {2: "Replication and failover", 3: "Restoration and data protection", 4: "Messaging, cost and dependencies"}
for n in (2, 3, 4):
    page(titles[n])
    page_refs = []
    for item in data["questions"]:
        if item["page"] != n:
            continue
        heading = doc.add_heading(f'{item["number"]}. {item["question"]} ({item["id"]})', level=2)
        heading.paragraph_format.space_before = Pt(8)
        heading.paragraph_format.space_after = Pt(3)
        paragraph(item["answer"]).paragraph_format.space_after = Pt(4)
        page_refs.extend(item["links"])
    refs(list(dict.fromkeys(page_refs)))

page(data["baseline_heading"])
paragraph(data["baseline_intro"])
table = doc.add_table(rows=1, cols=2)
table.alignment, table.autofit = WD_TABLE_ALIGNMENT.CENTER, False
widths = [Inches(1.5), Inches(5)]
for column, width in zip(table.columns, widths):
    column.width = width
for cell, value, width in zip(table.rows[0].cells, ("Pattern", "Current configuration and boundary"), widths):
    cell.width, cell.text = width, value
for values in data["baselines"]:
    row = table.add_row()
    for cell, value, width in zip(row.cells, values, widths):
        cell.width, cell.text = width, value
for i, row in enumerate(table.rows):
    trpr = row._tr.get_or_add_trPr()
    trpr.append(OxmlElement("w:cantSplit"))
    if i == 0:
        trpr.append(OxmlElement("w:tblHeader"))
    for cell in row.cells:
        cell.vertical_alignment = WD_CELL_VERTICAL_ALIGNMENT.TOP
        tcpr = cell._tc.get_or_add_tcPr()
        margins = OxmlElement("w:tcMar")
        for edge in ("top", "bottom", "left", "right"):
            item = OxmlElement("w:" + edge)
            item.set(qn("w:w"), "65")
            item.set(qn("w:type"), "dxa")
            margins.append(item)
        tcpr.append(margins)
        if i == 0:
            shade = OxmlElement("w:shd")
            shade.set(qn("w:fill"), "E7E6E6")
            tcpr.append(shade)
        borders = OxmlElement("w:tcBorders")
        for edge in ("top", "bottom", "left", "right"):
            item = OxmlElement("w:" + edge)
            for key, value in (("val", "single"), ("sz", "4"), ("color", "D9D9D9")):
                item.set(qn("w:" + key), value)
            borders.append(item)
        tcpr.append(borders)
        for p in cell.paragraphs:
            p.paragraph_format.space_after = Pt(2)
            p.paragraph_format.line_spacing = 1.05
            for run in p.runs:
                run.font.name, run.font.size, run.bold = "Times New Roman", Pt(10.5), i == 0
doc.add_heading(data["framework_heading"], level=1)
for value in data["framework_points"]:
    paragraph(value)
paragraph(data["source_note"], style="Caption")
doc.core_properties.title = data["title"]
doc.core_properties.subject = "Responses to Rod's 13 questions; current pattern scope and proposed profile resolution"
doc.core_properties.author = "Cloud Enablement"
doc.core_properties.keywords = "Terraform, composition, resiliency, RPO, RTO, DR"
doc.save(OUTPUT)
with ZipFile(OUTPUT) as package:
    if package.testzip():
        raise ValueError("DOCX package integrity failed")
for name, expected in protected.items():
    if digest(ROOT / name) != expected:
        raise ValueError(f"Protected deliverable changed: {name}")
words = sum(len(re.findall(r"\S+", p.text)) for p in doc.paragraphs)
words += sum(len(re.findall(r"\S+", c.text)) for t in doc.tables for row in t.rows for c in row.cells)
EVIDENCE.write_text(json.dumps({"reviewed_on": "2026-12-17", "output": OUTPUT.name, "output_sha256": digest(OUTPUT),
    "source_sha256": digest(HERE / "response.json"), "input_sources": inputs, "protected_deliverables": protected,
    "questions": [q["id"] for q in data["questions"]], "patterns": [r[0] for r in data["baselines"]],
    "word_count": words, "size_bytes": OUTPUT.stat().st_size,
    "limits": "Question responses and proposed design only. No automatic profile resolver implementation, live deployment, workload drill or DR-policy approval."}, indent=2) + "\n")
print(json.dumps({"output": str(OUTPUT), "words": words, "bytes": OUTPUT.stat().st_size}))
