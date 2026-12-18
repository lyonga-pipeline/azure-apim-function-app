import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
import urllib.parse
import xml.etree.ElementTree as ET
from zipfile import ZipFile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


class ReviewPublicationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.evidence = json.loads((HERE / "evidence.json").read_text())
        cls.validation = json.loads((HERE / "validation.json").read_text())
        cls.file = ROOT / cls.evidence["file"]
        cls.pages = ET.parse(cls.file).getroot().findall("diagram")
        for page in cls.pages:
            for obj in page.findall(".//object"):
                cell = obj.find("mxCell")
                cell.set("id", obj.get("id"))
                cell.set("value", obj.get("label", ""))
                cell.set("link", obj.get("link", ""))
        cls.catalog = json.loads((ROOT / "resiliency/catalog.json").read_text())

    def cells(self, n):
        return {c.get("id"): c for c in self.pages[n-1].findall(".//mxCell")}

    def text(self, n):
        return " ".join(" ".join(c.get("value", "").split()) for c in self.cells(n).values())

    def test_ten_native_pages_not_flattened_slides(self):
        self.assertEqual(len(self.pages), 10)
        for i, p in enumerate(self.pages, 1):
            self.assertTrue(p.get("name").startswith(f"{i:02d} "))
            cells = p.findall(".//mxCell")
            self.assertEqual(len(cells), len({c.get("id") for c in cells}))
            self.assertGreater(len([c for c in cells if c.get("value")]), 20)
            model = p.find("mxGraphModel")
            self.assertEqual((model.get("pageWidth"), model.get("pageHeight")), ("2000", "1125"))

    def test_inputs_and_code_sources_unchanged(self):
        for source, sha in {**self.evidence["protected_inputs"], **self.evidence["code_sources"]}.items():
            with self.subTest(source=source):
                if source in {"Compeer-Module-2.0-Architecture-Comparison (1).drawio", "Compeer-Module-2.0-Resiliency-Visuals-v3.drawio"} and not (ROOT / source).exists():
                    continue
                self.assertEqual(digest(ROOT / source), sha)

    def test_native_proofs_match_current_artifact(self):
        sha = digest(self.file)
        self.assertEqual(self.evidence["sha256"], sha)
        self.assertEqual(self.validation["diagram_sha256"], sha)
        self.assertEqual(len(self.validation["pages"]), 10)
        self.assertEqual(self.validation["page_errors"], [])
        for n, report in enumerate(self.validation["pages"], 1):
            self.assertTrue(report["rendered_svg"])
            self.assertEqual(report["unbound_edges"], 0)
            for key in ("label_overflows", "connector_move_failures", "image_failures", "body_padding_failures", "edge_label_collisions"):
                self.assertEqual(report[key], [])
            self.assertEqual(report["edges"], len([c for c in self.cells(n).values() if c.get("edge") == "1"]))

    def test_icons_are_embedded_unmodified_service_assets(self):
        originals = {p.read_text() for p in (HERE / "icons").glob("*.svg")}
        count = 0
        for p in self.pages:
            for c in p.findall(".//mxCell"):
                parts = dict(s.split("=", 1) for s in c.get("style", "").split(";") if "=" in s)
                if "image" not in parts:
                    continue
                count += 1
                self.assertTrue(parts["image"].startswith("data:image/svg+xml,"))
                decoded = urllib.parse.unquote(parts["image"].split(",", 1)[1])
                self.assertIn(decoded, originals)
                ET.fromstring(decoded)
        self.assertGreaterEqual(count, 50)

    def test_overview_has_broader_synthesis_without_old_clutter(self):
        text = self.text(1)
        for phrase in ("Publish", "Compose", "Deliver", "lifecycle", "Zone / host", "Regional outage", "ransomware", "One writer", "13 questions", "Live qualification remains open"):
            self.assertIn(phrase.lower(), text.lower())
        for n in range(1, 11):
            self.assertNotIn("brand", self.cells(n))
            self.assertNotIn("footer", self.cells(n))
        self.assertLess(self.file.stat().st_size, 600_000)

    def test_all_eleven_patterns_and_six_dimensions(self):
        cells = self.cells(4)
        for i, row in enumerate(self.catalog["capability_matrix"]):
            self.assertEqual(cells[f"pattern-{i}"].get("value"), row["pattern"])
            for j, key in ((0, "zone"), (1, "region"), (2, "pitr"), (4, "authority"), (5, "endpoint")):
                self.assertEqual(cells[f"cell-text-{i}-{j}"].get("value")[0], row[key][0])
                style = cells[f"cell-text-{i}-{j}"].get("style")
                self.assertIn("fontSize=21;", style)
            self.assertTrue(row["immutable"].startswith("N"))
        for phrase in ("N for all 11 patterns", "Basic <=7", "Geo backup on", "30d default", "Detailed record"):
            self.assertIn(phrase, self.text(4))

    def test_private_network_and_telemetry_boundaries(self):
        cells = self.cells(3)
        self.assertEqual(cells["host"].get("parent"), "1")
        self.assertEqual(cells["host-pe"].get("parent"), "pe-subnet")
        self.assertEqual(cells["integration"].get("parent"), "vnet")
        self.assertGreaterEqual(float(cells["client"].find("mxGeometry").get("height")), 150)
        for phrase in ("outside the VNet", "Azure creates", "one writer", "optional", "LAW / AMPLS"):
            self.assertIn(phrase, self.text(3))
        self.assertNotIn("screenshot", self.text(3).lower())

    def test_regional_example_keeps_single_account_and_gated_design(self):
        for phrase in ("ONE multi-region account", "ONE Terraform owner", "There is no single DR option", "consumers initially off", "recover Durable/trigger state", "Measured RTO", "Central US", "East US 2", "architecture review"):
            self.assertIn(phrase, self.text(5))
        for phrase in ("max(component RPO)", "seed", "metadata Geo-DR does not", "independently isolated immutable backup"):
            self.assertIn(phrase, self.text(6))

    def test_recovery_and_lifecycle_controls_retained(self):
        for phrase in ("HCP Terraform", "Azure DevOps", "600-second grace", "PT30M", "LRS", "deadline", "reconcile IaC", "FAILBACK:", "OUTAGE ONSET TO BUSINESS ACCEPTANCE"):
            self.assertIn(phrase, self.text(7))
        self.assertIn("failback-loop", self.cells(7))
        for phrase in ("destroy = false", "Import", "moved block", "optional", "one owner"):
            self.assertIn(phrase.lower(), self.text(8).lower())

    def test_dedicated_resiliency_page_and_framework_classification(self):
        text = self.text(9)
        for question in self.catalog["questions"]:
            self.assertIn(question["id"], text)
        for phrase in ("Tier 0 = shared platform", "apps use Tiers 1-3", "Host / zone failure", "Regional outage", "Corruption / ransomware", "Legacy tool tiers are illustrative", "Exit 0 is not", "signed profile govern"):
            self.assertIn(phrase, text)
        self.assertEqual(self.pages[8].get("name"), "09 Resiliency design")
        self.assertNotIn("tier-0-body", self.cells(9))
        self.assertNotIn("15 minutes", text)

    def test_cost_strategies_and_readiness_caveats(self):
        for phrase in ("baseline > 0", "no universal 2x", "Security findings remain open", "No live deployment", "backup + restore", "Cold or warm standby", "Full-capacity warm standby or active-active", "signed profile", "proposed", "Detailed record"):
            self.assertIn(phrase, self.text(10))
        self.assertTrue(all(not p["live_recovery_verified"] for p in self.catalog["patterns"]))

    def test_review_omissions_are_restored_without_claiming_features(self):
        for phrase in ("App/operators own dead-letter", "safe replay", "Event Grid", "outside the 2.0 catalog", "not durable cross-region", "Resource Guard", "multi-user authorization", "where Azure Backup supports", "Additional design"):
            self.assertIn(phrase, self.text(6))
        for phrase in ("ignore_changes", "prevent_destroy", "Globally unique", "create_before_destroy", "Security approves irreversible locks", "dead-letter backlog"):
            self.assertIn(phrase, self.text(8))
        with ZipFile(ROOT / "Compeer-Module-2.0-Resiliency-Design-refined.docx") as doc:
            word = " ".join(ET.fromstring(doc.read("word/document.xml")).itertext())
        for phrase in ("Event Grid", "dead-letter", "Resource Guard", "ignore_changes", "prevent_destroy"):
            self.assertIn(phrase, word)

    def test_all_body_labels_have_bottom_padding(self):
        for n in range(1, 11):
            cells = self.cells(n)
            for id_, c in cells.items():
                if not id_.endswith("-body"):
                    continue
                parent = cells[c.get("parent")].find("mxGeometry")
                child = c.find("mxGeometry")
                padding = float(parent.get("height")) - float(child.get("y")) - float(child.get("height"))
                self.assertGreaterEqual(padding, 8, f"{n}/{id_}")

    def test_reference_links_survive_native_decoding(self):
        expected = {
            "https://learn.microsoft.com/en-us/azure/service-bus-messaging/service-bus-dead-letter-queues",
            "https://learn.microsoft.com/en-us/azure/backup/multi-user-authorization",
            "https://learn.microsoft.com/en-us/azure/well-architected/service-guides/azure-event-grid",
            "https://developer.hashicorp.com/terraform/language/meta-arguments/lifecycle",
            "https://developer.hashicorp.com/terraform/language/modules/develop/composition",
            "https://learn.microsoft.com/en-us/azure/well-architected/reliability/disaster-recovery",
        }
        actual = {link["url"] for p in self.validation["pages"] for link in p["links"]}
        self.assertEqual(actual, expected)

    @unittest.skipUnless(os.environ.get("NODE_BINARY") and os.environ.get("RUNTIME_NODE_MODULES"), "Set NODE_BINARY and RUNTIME_NODE_MODULES for build safety test")
    def test_rebuild_refuses_to_overwrite_manual_diagram_edits(self):
        with tempfile.TemporaryDirectory(prefix="compeer-review-build-guard-") as tmp:
            root = Path(tmp)
            here = root / "visual-sources" / "review-presentation"
            here.mkdir(parents=True)
            shutil.copy2(HERE / "build_review.mjs", here)
            shutil.copy2(HERE / "evidence.json", here)
            target = root / self.file.name
            target.write_text("<mxfile>user-edited diagram fixture</mxfile>")
            before = target.read_bytes()
            run = subprocess.run([os.environ["NODE_BINARY"], str(here / "build_review.mjs")], capture_output=True, text=True, check=False)
            self.assertNotEqual(run.returncode, 0)
            self.assertIn("edits outside this generator", run.stderr)
            self.assertEqual(target.read_bytes(), before)

    @unittest.skipUnless(os.environ.get("NODE_BINARY") and os.environ.get("RUNTIME_NODE_MODULES"), "Set NODE_BINARY and RUNTIME_NODE_MODULES for build safety test")
    def test_missing_manifest_cannot_bypass_manual_edit_protection(self):
        with tempfile.TemporaryDirectory(prefix="compeer-review-no-manifest-") as tmp:
            root = Path(tmp)
            here = root / "visual-sources" / "review-presentation"
            here.mkdir(parents=True)
            shutil.copy2(HERE / "build_review.mjs", here)
            target = root / self.file.name
            target.write_text("<mxfile>unmanaged diagram fixture</mxfile>")
            before = target.read_bytes()
            run = subprocess.run([os.environ["NODE_BINARY"], str(here / "build_review.mjs")], capture_output=True, text=True, check=False)
            self.assertNotEqual(run.returncode, 0)
            self.assertIn("No verified build evidence", run.stderr)
            self.assertEqual(target.read_bytes(), before)

    def test_publication_sources_are_cache_free(self):
        unwanted = {"__pycache__", ".DS_Store", "node_modules", ".terraform", ".pytest_cache"}
        self.assertFalse([p for p in HERE.rglob("*") if p.name in unwanted or p.name.startswith("~$")])


if __name__ == "__main__":
    unittest.main()
