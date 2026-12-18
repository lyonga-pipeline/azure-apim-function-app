import hashlib
import json
from pathlib import Path
import unittest
from zipfile import ZipFile
from lxml import etree as E

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
NS = {"w": "http://schemas.openxmlformats.org/wordprocessingml/2006/main",
      "a": "http://schemas.openxmlformats.org/drawingml/2006/main",
      "r": "http://schemas.openxmlformats.org/officeDocument/2006/relationships",
      "wp": "http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing"}
REL = "{http://schemas.openxmlformats.org/package/2006/relationships}"


def sha(data):
    return hashlib.sha256(data).hexdigest()


def text(node):
    return "".join(node.xpath(".//w:t/text()", namespaces=NS))


class IllustratedDesignTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.audit = json.loads((HERE / "document-evidence.json").read_text())
        cls.manifest = json.loads((HERE / "figures.json").read_text())
        cls.validation = json.loads((HERE / "figure-validation.json").read_text())
        cls.file = ROOT / cls.audit["output"]
        with ZipFile(cls.file) as z:
            cls.parts = {n: z.read(n) for n in z.namelist()}
        cls.tree = E.fromstring(cls.parts["word/document.xml"])
        cls.body = cls.tree.find("w:body", NS)
        cls.text = " ".join(text(p) for p in cls.tree.findall(".//w:p", NS))
        cls.rels = E.fromstring(cls.parts["word/_rels/document.xml.rels"])
        cls.native = E.parse(HERE / cls.manifest["filename"])

    def test_current_source_preserved_and_output_hashes_match(self):
        self.assertEqual(sha(Path(self.audit["source"]).read_bytes()), self.audit["source_sha256"])
        self.assertEqual(sha(self.file.read_bytes()), self.audit["output_sha256"])
        self.assertEqual(sha((HERE / self.manifest["filename"]).read_bytes()), self.manifest["drawio_sha256"])
        self.assertEqual(self.validation["drawio_sha256"], self.manifest["drawio_sha256"])

    def test_existing_styles_headers_footers_and_relationships_preserved(self):
        editable = {"word/document.xml", "word/_rels/document.xml.rels", "[Content_Types].xml"}
        with ZipFile(self.audit["source"]) as original:
            for name in original.namelist():
                if name not in editable:
                    self.assertEqual(original.read(name), self.parts[name], name)
            old_doc = E.fromstring(original.read("word/document.xml"))
            self.assertEqual(E.tostring(old_doc.find("w:body/w:sectPr", NS)), E.tostring(self.body.find("w:sectPr", NS)))
            old_rels = E.fromstring(original.read("word/_rels/document.xml.rels"))
        new = {r.get("Id"): r.attrib for r in self.rels}
        for rel in old_rels:
            self.assertEqual(rel.attrib, new[rel.get("Id")])

    def test_all_eleven_patterns_have_one_inline_design(self):
        patterns = {r["pattern"] for r in json.loads((ROOT / "resiliency/catalog.json").read_text())["capability_matrix"]}
        profiles = [f["pattern"] for f in self.audit["figures"] if f["pattern"]]
        self.assertEqual(set(profiles), patterns)
        self.assertEqual(len(profiles), 11)
        for meta in self.audit["figures"]:
            paragraph = next(p for p in self.body.findall("w:p", NS)
                             if p.find(f'.//wp:docPr[@id="{100 + meta["figure"]}"]', NS) is not None)
            previous = paragraph.getprevious()
            if meta["pattern"]:
                self.assertTrue(text(previous).startswith("Recovery design:"), meta["pattern"])
            self.assertTrue(text(paragraph.getnext()).startswith(f'Figure {meta["figure"]}.'))

    def test_pngs_are_embedded_exactly_with_unique_accessible_image_ids(self):
        by_id = {r.get("Id"): r.get("Target") for r in self.rels}
        images = self.tree.findall(".//wp:inline", NS)
        self.assertEqual(len(images), 14)
        ids = []
        for i, inline in enumerate(images):
            info = inline.find("wp:docPr", NS)
            ids.append(info.get("id"))
            self.assertTrue(info.get("descr"))
            blip = inline.find(".//a:blip", NS)
            target = "word/" + by_id[blip.get("{" + NS["r"] + "}embed")]
            self.assertEqual(sha(self.parts[target]), self.validation["pages"][i]["sha256"])
            self.assertEqual(inline.find("wp:extent", NS).get("cx"), "5943600")
        self.assertEqual(len(ids), len(set(ids)))
        self.assertFalse(self.tree.findall(".//wp:anchor", NS))

    def test_scope_excludes_governance_runbook_and_historical_logs(self):
        for phrase in ("business_impact_analysis", "dr_tier", "criticality_tier", "Appendix C", "Checkov", "December 11 baseline", "Schema 1.1.0", "7.1 Cost model", "7.0 Adoption and acceptance", "Detect and declare.", "Latest decision time"):
            self.assertNotIn(phrase, self.text)
        self.assertLess(self.audit["output_words"], self.audit["source_words"] * .9)
        self.assertIn("7.0 Pattern qualification", self.text)

    def test_all_thirteen_design_questions_retained_and_cross_references_current(self):
        for question in json.loads((ROOT / "resiliency/catalog.json").read_text())["questions"]:
            self.assertIn(question["id"], self.text)
        self.assertNotIn("Section 7.1", self.text)
        for section in ("Section 6.1", "Section 6.2", "Section 5.2"):
            self.assertIn(section, self.text)

    def test_code_example_matches_implementation_not_invented_registry(self):
        self.assertNotIn("app.terraform.io/compeer", self.text)
        self.assertIn('source   = "../../patterns/web-app"', self.text)
        self.assertIn("module.services.identities[var.application.identity_key]", self.text)
        self.assertIn("Other required inputs omitted", self.text)
        self.assertIn("module.services.identities[var.application.identity_key]", (ROOT / "implementations/web-stack/main.tf").read_text())

    def test_diagrams_are_native_and_qualified_not_flattened_pages(self):
        pages = self.native.getroot().findall("diagram")
        self.assertEqual(len(pages), 14)
        self.assertEqual(self.validation["errors"], [])
        self.assertTrue(self.validation["offline"])
        for page, report in zip(pages, self.validation["pages"]):
            self.assertEqual(report["overflows"], [])
            self.assertEqual(report["moveFailures"], [])
            self.assertEqual(report["textCollisions"], [])
            self.assertEqual(report["edgeLabelCollisions"], [])
            self.assertGreaterEqual(len(page.findall(".//mxCell")), 15)
            for edge in page.findall('.//mxCell[@edge="1"]'):
                self.assertTrue(edge.get("source") and edge.get("target"))
        cosmos = " ".join(c.get("value", "") for c in pages[9].findall(".//mxCell"))
        self.assertIn("One account", cosmos)
        self.assertIn("single writer", cosmos)
        bus = " ".join(c.get("value", "") for c in pages[11].findall(".//mxCell"))
        self.assertIn("metadata", bus)
        self.assertIn("separate replay", bus)

    def test_infrastructure_and_previous_publications_unchanged(self):
        previous = json.loads((HERE.parent / "review-presentation/evidence.json").read_text())
        for name, expected in {**previous["protected_inputs"], **previous["code_sources"]}.items():
            file = ROOT / name
            if file.exists():
                self.assertEqual(sha(file.read_bytes()), expected, name)
        self.assertEqual(sha((ROOT / previous["file"]).read_bytes()), previous["sha256"])

    def test_storage_redundancy_is_one_account_and_host_storage_is_consumed(self):
        pages = self.native.getroot().findall("diagram")
        storage = pages[7]
        words = " ".join(c.get("value", "") for c in storage.findall(".//mxCell"))
        self.assertIn("One Storage account", words)
        self.assertIn("Same account", words)
        self.assertIn("asynchronous", words)
        self.assertIsNone(storage.find('.//mxCell[@id="geo-copy"]'))
        self.assertEqual(storage.find('.//mxCell[@id="geo"]').get("parent"), "storage-account")
        function = " ".join(c.get("value", "") for c in pages[2].findall(".//mxCell"))
        self.assertIn("Consumes supplied host", function)
        self.assertNotIn("Own host storage: ZRS", function)

    def test_geo_restore_and_application_behavior_are_not_misrepresented(self):
        pages = self.native.getroot().findall("diagram")
        for index in (8,10):
            words = " ".join(c.get("value", "") for c in pages[index].findall(".//mxCell"))
            self.assertIn("latest available", words)
        for i in range(4):
            cell = pages[13].find(f'.//mxCell[@id="tx-{i}"]')
            self.assertIn("fillColor=#F5F6F8", cell.get("style"))
        self.assertIn("not deployed by the patterns", self.text)
        self.assertIn("workload storage owner", self.text)

    def test_optional_configuration_and_secure_observability_contracts_covered(self):
        for phrase in ("Standard App Configuration", "owns keys and feature flags", "regional recovery contract", "Entra instrumentation readiness", "explicit exception inputs", "do not duplicate it across host and resource-services"):
            self.assertIn(phrase, self.text)
        configuration = (ROOT / "patterns/resource-services/optional-services.tf").read_text()
        self.assertIn('app_config_sku                        = "standard"', configuration)
        telemetry = (ROOT / "modules/application-observability/variables.tf").read_text()
        self.assertIn("entra_instrumentation_ready", telemetry)
        self.assertIn("approved_security_exception", telemetry)
        self.assertIn("Execution roots configure backends and providers", self.text)

    def test_source_directory_contains_no_caches_or_temporary_files(self):
        unwanted = {"__pycache__", "node_modules", ".terraform", ".DS_Store", ".pytest_cache"}
        self.assertFalse([p for p in HERE.rglob("*") if p.name in unwanted or p.suffix in (".tmp", ".log", ".pyc") or p.name.startswith("~$")])


if __name__ == "__main__":
    unittest.main()
