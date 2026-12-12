"""Verify the lightweight visual package without initializing Terraform."""

import hashlib
import json
from pathlib import Path
import xml.etree.ElementTree as ET
from zipfile import ZipFile

from PIL import Image, ImageStat


ROOT = Path(__file__).resolve().parent.parent
SVG = {"s": "http://www.w3.org/2000/svg"}


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def main():
    evidence = json.loads((ROOT / "visual-sources/evidence.json").read_text())
    require(len(evidence["diagrams"]) == 6, "Expected six publication diagrams")
    for source in evidence["source_files"]:
        actual = hashlib.sha256((ROOT / source["path"]).read_bytes()).hexdigest()
        require(actual == source["sha256"], f"Source changed; review visuals: {source['path']}")

    native = ET.parse(ROOT / "Compeer-Module-2.0-Resiliency-Visuals.drawio").getroot()
    pages = native.findall("diagram")
    require(len(pages) == 6, "Editable source must contain six native pages")
    image_bytes = 0
    for index, diagram in enumerate(evidence["diagrams"]):
        png = ROOT / diagram["png"]
        vector = ET.parse(ROOT / diagram["svg"]).getroot()
        require(vector.get("viewBox") == "0 0 1800 1360", "Unexpected SVG canvas")
        require(not vector.findall(".//s:image", SVG), "SVG must not flatten editable content")
        svg_text = {
            element.get("id"): "\n".join(t.text or "" for t in element.findall("s:tspan", SVG))
            for element in vector.findall("s:text", SVG)
        }
        cells = pages[index].findall(".//mxCell")
        ids = [cell.get("id") for cell in cells]
        require(len(ids) == len(set(ids)), "Duplicate editable cell ID")
        editable_text = {
            cell.get("id"): cell.get("value", "")
            for cell in cells if cell.get("style", "").startswith("text;")
        }
        require(svg_text == editable_text, f"Drawio/SVG text differs: {diagram['number']}")
        require(any(cell.get("edge") == "1" for cell in cells), "Missing native connectors")
        require(len(svg_text) > 20, "Missing editable diagram labels")
        with Image.open(png) as image:
            image.load()
            require(image.format == "PNG", "Publication file is not PNG")
            require(image.size == (2700, 2040), "Unexpected publication dimensions")
            rgb = image.convert("RGB")
            require(min(ImageStat.Stat(rgb).stddev) > 25, "Blank or low-content PNG")
        image_bytes += png.stat().st_size
        print(f"PASS {diagram['number']}: PNG pixels, editable text parity and native connectors")

    catalogue = json.loads((ROOT / "resiliency/catalog.json").read_text())
    require(len(catalogue["patterns"]) == 11, "Review changed pattern inventory")
    for pattern in catalogue["patterns"]:
        require(pattern["live_recovery_verified"] is False, "Review changed qualification claim")
        require(pattern["rpo_guarantee_seconds"] is None, "Review changed RPO claim")
        require(pattern["rto_guarantee_seconds"] is None, "Review changed RTO claim")
    doc = ROOT / "Compeer-Module-2.0-Resiliency-Design-refined.docx"
    with ZipFile(doc) as package:
        require(package.testzip() is None, "Refined document ZIP integrity failed")
    require(evidence["document_edit_scope"] == "Enterprise corrections, tiers, capability matrix, transaction RPO, reprotection and control-plane evidence; supplied format preserved.", "Unexpected document-edit scope")
    require([len(t["mandatory_question_ids"]) for t in catalogue["criticality_tiers"]] == [13, 13, 9, 6], "Tier evidence mapping changed")
    require({r["pattern"] for r in catalogue["capability_matrix"]} == {p["id"] for p in catalogue["patterns"]}, "Incomplete capability matrix")
    with ZipFile(doc) as package:
        document = ET.fromstring(package.read("word/document.xml"))
        text = " ".join(document.itertext())
        for phrase in ("1.1 Criticality", "5.0.1 One-page", "6.1 Post-failover", "6.2 Deployment", "7.2 Review evidence", "600-second", "PT30M", "on by default", "HCP Terraform"):
            require(phrase in text, f"Missing Word review correction: {phrase}")
    require(image_bytes < 6_000_000, "Publication PNGs exceed the lightweight budget")
    print(f"PASS source hashes ({len(evidence['source_files'])}), 11-pattern scope, documented proofreading scope")
    print(f"PASS six PNGs total {image_bytes:,} bytes; no runtime dependencies bundled")


if __name__ == "__main__":
    main()
