import hashlib
import json
from pathlib import Path
import unittest
import xml.etree.ElementTree as ET

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


class ArchitecturePublicationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.evidence = json.loads((HERE / "evidence.json").read_text())
        cls.validation = json.loads((HERE / "validation.json").read_text())
        cls.file = ROOT / cls.evidence["file"]
        cls.pages = ET.parse(cls.file).getroot().findall("diagram")
        cls.catalog = json.loads((ROOT / "resiliency/catalog.json").read_text())

    def cells(self, page):
        return {cell.get("id"): cell for cell in self.pages[page - 1].findall(".//mxCell")}

    def text(self, page):
        return " ".join(" ".join(cell.get("value", "").split()) for cell in self.cells(page).values())

    def test_fifteen_native_editable_pages(self):
        self.assertEqual(len(self.pages), 15)
        self.assertEqual(len(self.evidence["pages"]), 15)
        self.assertEqual(len(self.validation["pages"]), 15)
        for index, page in enumerate(self.pages, 1):
            self.assertTrue(page.get("name").startswith(f"{index:02d} "))
            cells = page.findall(".//mxCell")
            self.assertEqual(len(cells), len({cell.get("id") for cell in cells}))
            self.assertFalse(any("shape=image" in cell.get("style", "") for cell in cells))

    def test_native_validation_matches_this_publication(self):
        actual = digest(self.file)
        self.assertEqual(actual, self.evidence["sha256"])
        self.assertEqual(actual, self.validation["diagram_sha256"])
        self.assertEqual(self.validation["page_errors"], [])
        for page, report in zip(self.pages, self.validation["pages"]):
            cells = {cell.get("id"): cell for cell in page.findall(".//mxCell")}
            edges = [cell for cell in cells.values() if cell.get("edge") == "1"]
            self.assertEqual(len(edges), report["edges"])
            self.assertTrue(report["rendered_svg"])
            for key in ("label_overflows", "connector_move_failures"):
                self.assertEqual(report[key], [])
            self.assertEqual(report["unbound_edges"], 0)
            for edge in edges:
                self.assertIn(edge.get("source"), cells)
                self.assertIn(edge.get("target"), cells)

    def test_source_hashes_are_current(self):
        for source in self.evidence["source_files"]:
            with self.subTest(path=source["path"]):
                self.assertEqual(digest(ROOT / source["path"]), source["sha256"])

    def test_overview_remains_concise(self):
        overview = self.text(1)
        self.assertLessEqual(len(overview.split()), 250)
        for phrase in ("PUBLISH", "COMPOSE", "PROVE", "Recovery detail 10-13", "Evolution 14-15"):
            self.assertIn(phrase, overview)

    def test_page_four_reader_facing_corrections_remain(self):
        cells = self.cells(4)
        height = float(cells["client"].find("mxGeometry").get("height"))
        self.assertGreaterEqual(height, 128)
        self.assertIn("Network and endpoint ownership", self.text(4))
        self.assertNotIn("screenshot", self.text(4).lower())

    def test_retained_qualification_details(self):
        for phrase in ("component RPO", "committed", "seed", "backup"):
            self.assertIn(phrase, self.text(10))
        for phrase in ("Authorize / fence", "Reprotect / fail back", "deadline", "LRS"):
            self.assertIn(phrase, self.text(11))
        for phrase in ("Incremental cost", "Multiplier", "FinOps", "Operators + EE"):
            self.assertIn(phrase, self.text(13))

    def test_tiers_match_catalog_and_stay_proposed(self):
        self.assertIn("proposals, not approved Compeer policy", self.text(12))
        cells = self.cells(12)
        for index, tier in enumerate(self.catalog["criticality_tiers"]):
            value = " ".join(cells[f"criticality-{index}-body"].get("value").split())
            self.assertIn(f"{len(tier['mandatory_question_ids'])} mandatory", value)
            for field in ("illustrative_rto_seconds", "illustrative_rpo_seconds"):
                seconds = tier[field]
                expected = "zero loss" if seconds == 0 else f"<={seconds // 60} min" if seconds < 3600 else f"<={seconds // 3600} hour"
                self.assertIn(expected, value)

    def test_roadmap_is_not_presented_as_implemented(self):
        future = self.text(14)
        self.assertIn("L4 Recovery compositions (future)", future)
        self.assertEqual(future.count("not implemented"), 2)
        self.assertIn("helper module, not a new catalog pattern", future)
        self.assertIn("optional, not a new default", self.text(15))
        self.assertIn("Do not duplicate", self.text(15))
        self.assertNotIn("9.3/10", " ".join(self.text(i) for i in range(1, 16)))


if __name__ == "__main__":
    unittest.main()
