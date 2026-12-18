"""Review-poster alignment, native structure and safe-regeneration checks."""

import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import unittest
from urllib.parse import unquote
import xml.etree.ElementTree as E

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent


def digest(file):
    return hashlib.sha256(file.read_bytes()).hexdigest()


def page_text(page):
    return re.sub(r"\s+", " ", " ".join(c.get("value", c.get("label", "")) for c in page.iter()))


class ArchitectureTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.evidence = json.loads((HERE / "evidence.json").read_text())
        cls.validation = json.loads((HERE / "validation.json").read_text())
        cls.file = ROOT / cls.evidence["filename"]
        cls.pages = E.parse(cls.file).getroot().findall("diagram")
        cls.text = " ".join(page_text(p) for p in cls.pages)
        cls.catalog = json.loads((ROOT / "resiliency/catalog.json").read_text())

    def test_six_native_large_pages_with_editable_labels(self):
        self.assertEqual(len(self.pages), 6)
        self.assertEqual(self.evidence["page_size"], [2560, 1680])
        for page in self.pages:
            model = page.find("mxGraphModel")
            self.assertEqual(model.get("pageWidth"), "2560")
            self.assertGreater(len(page.findall(".//mxCell")), 60)
            self.assertGreater(len(page.findall('.//mxCell[@value]')), 30)
            self.assertIsNotNone(page.find('.//mxCell[@id="legend-text-0"]'))

    def test_current_render_evidence_matches_artifact_and_word(self):
        self.assertEqual(digest(self.file), self.evidence["sha256"])
        self.assertEqual(self.validation["diagram_sha256"], digest(self.file))
        word = self.evidence["aligned_word"]
        self.assertEqual(digest(ROOT / word["file"]), word["sha256"])
        self.assertEqual(self.validation["word_sha256"], word["sha256"])
        self.assertEqual(self.validation["errors"], [])
        self.assertEqual(len(self.validation["pages"]), 6)
        for report in self.validation["pages"]:
            for key in ("moveFailures", "overflows", "paddingFailures", "textCollisions",
                        "edgeTextCollisions", "imageFailures", "missingText"):
                self.assertEqual(report[key], [], (report["name"], key))

    def test_word_previous_publications_and_code_are_unchanged(self):
        for name, expected in {**self.evidence["protected_inputs"], **self.evidence["code_sources"]}.items():
            self.assertEqual(digest(ROOT / name), expected, name)
        audit = json.loads((ROOT / "visual-sources/illustrated-design/document-evidence.json").read_text())
        self.assertEqual(digest(Path(audit["source"])), audit["source_sha256"])
        self.assertEqual(audit["output_sha256"], self.evidence["aligned_word"]["sha256"])

    def test_all_eleven_patterns_and_thirteen_questions_survive(self):
        page = self.pages[5]
        expected = {p["id"] for p in self.catalog["patterns"]}
        names = {page.find(f'.//mxCell[@id="pattern-name-{n}"]').get("value") for n in range(11)}
        self.assertEqual(names, expected)
        for q in self.catalog["questions"]:
            self.assertIsNotNone(page.find(f'.//mxCell[@id="question-{q["id"]}"]'))

    def test_overview_summarizes_the_complete_scope(self):
        text = page_text(self.pages[0])
        for phrase in ("Base modules", "2.0 patterns", "Root owns providers and backend", "Platform / existing",
                       "Host / zone loss", "Regional outage", "Corruption / ransomware", "One writer",
                       "lifecycle", "all 13 questions", "end-to-end RPO/RTO", "reprotection", "deployment path"):
            self.assertIn(phrase, text)

    def test_private_ingress_egress_dns_and_monitoring_boundaries(self):
        page = self.pages[1]
        self.assertEqual(page.find('.//mxCell[@id="app"]').get("parent"), "1")
        self.assertEqual(page.find('.//mxCell[@id="app-pe"]').get("parent"), "endpoint-subnet")
        self.assertEqual(page.find('.//mxCell[@id="integration"]').get("parent"), "vnet")
        for edge, source, target in (("ingress-client", "client", "app-pe"), ("ingress-pe", "app-pe", "app"),
                                     ("app-egress", "app", "integration"), ("dns-association", "app-pe", "dns")):
            cell = page.find(f'.//mxCell[@id="{edge}"]')
            self.assertEqual((cell.get("source"), cell.get("target")), (source, target))
        text = page_text(page)
        for phrase in ("Azure creates PE NICs", "NSG per PE", "Entra instrumentation", "host OR resource-services",
                       "explicit exception inputs", "LAW / AMPLS", "successful apply does not prove readiness"):
            self.assertIn(phrase, text)

    def test_lifecycle_state_and_transfer_guardrails(self):
        text = page_text(self.pages[2])
        for phrase in ("providers/backends", "independently scoped", "Same HCP project does not mean one identity",
                       "blast radius", "contract versions", "moved blocks alone", "Freeze both writers",
                       "Release without destroy", "Import and verify", "ignore_changes", "create_before_destroy",
                       "globally unique names", "prevent_destroy", "Standard App Configuration", "named storage owner"):
            self.assertIn(phrase, text)

    def test_regional_example_keeps_one_shared_account_owner(self):
        page = self.pages[3]
        for name in ("cosmos-a", "cosmos-b"):
            self.assertEqual(page.find(f'.//mxCell[@id="{name}"]').get("parent"), "cosmos-account")
        text = page_text(page)
        for phrase in ("Consumes supplied host storage", "Separate host accounts", "same owner",
                       "not automatic copies", "one Terraform writer", "Strong or Bounded Staleness",
                       "Test SDK retries", "Premium v2 equivalence", "not a routine Terraform apply"):
            self.assertIn(phrase, text)
        self.assertIn("dashed=1", page.find('.//mxCell[@id="bus-b"]').get("style"))

    def test_storage_and_geo_restore_do_not_imply_two_accounts_or_arbitrary_pitr(self):
        page = self.pages[4]
        for name in ("storage-zrs", "storage-geo"):
            self.assertEqual(page.find(f'.//mxCell[@id="{name}"]').get("parent"), "storage-account")
        self.assertEqual(page.find('.//mxCell[@id="storage-account"]').get("parent"), "1")
        text = page_text(page)
        for phrase in ("Same account", "Latest available replicated backup", "not arbitrary regional PITR",
                       "New DB", "New server", "On by default; select at creation", "block-blob-only",
                       "PITR < soft-delete days", "Basic <=7 days", "No cross-region replica", "optional LTR"):
            self.assertIn(phrase, text)

    def test_messaging_cyber_recovery_reprotection_and_control_plane(self):
        page = self.pages[4]
        text = page_text(page)
        for phrase in ("neither is configured", "Do not combine options", "metadata only", "Messages need a separate replay",
                       "Recover DLQs", "Event Grid separately", "Resource Guard/multi-user authorization",
                       "Patterns do not provision this isolation", "HCP Terraform", "Azure DevOps", "recovery runners",
                       "re-enabled", "Re-seed", "before routine applies resume", "not the largest component RPO"):
            self.assertIn(phrase, text)
        for n in range(4):
            self.assertIn("fillColor=#F5F6F8", page.find(f'.//mxCell[@id="tx-{n}"]').get("style"))

    def test_important_defaults_are_grounded_in_current_code(self):
        web = (ROOT / "patterns/web-app/variables.tf").read_text()
        self.assertIn('sku_name                     = optional(string, "P1v3")', web)
        self.assertIn("worker_count                 = optional(number, 2)", web)
        self.assertIn("zone_balancing_enabled       = optional(bool, false)", web)
        self.assertIn("system_node_count       = optional(number, 3)", (ROOT / "patterns/aks/variables.tf").read_text())
        self.assertIn("min_replicas          = optional(number, 2)", (ROOT / "patterns/container-apps/variables.tf").read_text())
        self.assertIn("geo_redundant_backup_enabled = optional(bool, true)", (ROOT / "patterns/postgresql/variables.tf").read_text())
        self.assertIn('gracePeriod = "PT30M"', (ROOT / "patterns/vmss-application/main.tf").read_text())
        for phrase in ("Web P1v3 / 2 workers", "3+ system nodes", "2+ replicas", "600s", "PT30M"):
            self.assertIn(phrase, self.text)

    def test_all_arrows_are_bound_and_icons_are_embedded_unmodified(self):
        edges, icons = 0, 0
        allowed = set(self.evidence["icon_sources"].values())
        for page in self.pages:
            for cell in page.findall(".//mxCell"):
                if cell.get("edge") == "1":
                    edges += 1
                    self.assertTrue(cell.get("source") and cell.get("target"))
                    for key in ("exitX", "exitY", "entryX", "entryY"):
                        value = float(re.search(rf"{key}=([^;]+)", cell.get("style")).group(1))
                        self.assertGreaterEqual(value, 0)
                        self.assertLessEqual(value, 1)
                style = cell.get("style", "")
                if "shape=image;" in style:
                    icons += 1
                    self.assertIn("image=data:image/svg+xml,", style)
                    svg = unquote(style.split("image=data:image/svg+xml,", 1)[1].rstrip(";"))
                    self.assertIn(hashlib.sha256(svg.encode()).hexdigest(), allowed)
        self.assertEqual((edges, icons), (37, 61))

    def test_references_and_scope_limits_are_clear(self):
        links = [o.get("link") for o in self.pages[5].findall(".//object")]
        self.assertIn(self.evidence["aligned_word"]["file"], links)
        self.assertTrue((ROOT / links[0]).exists())
        self.assertIn("https://developer.hashicorp.com/terraform/language/modules/develop/composition", links)
        self.assertIn("N for all 11 patterns", self.text)
        self.assertIn("not guaranteed Azure outcomes", self.text)
        for phrase in ("business_impact_analysis", "bronze", "gold", "Checkov", "2.5x", "five-minute RPO", "Preserve the screenshot"):
            self.assertNotIn(phrase, self.text)

    def test_sources_are_lightweight_and_cache_free(self):
        unwanted = {"__pycache__", "node_modules", ".terraform", ".DS_Store", ".pytest_cache"}
        self.assertFalse([p for p in HERE.rglob("*") if p.name in unwanted or p.suffix in (".tmp", ".log", ".pyc") or p.name.startswith("~$")])
        self.assertLess(self.file.stat().st_size, 600_000)
        self.assertLess(sum(p.stat().st_size for p in HERE.rglob("*") if p.is_file()), 200_000)

    @unittest.skipUnless(os.environ.get("NODE_BINARY") and os.environ.get("RUNTIME_NODE_MODULES"), "Set bundled Node paths for regeneration guards")
    def test_rebuild_refuses_unmanaged_manual_edits(self):
        self.check_guard(True, "Manual Draw.io edits detected")

    @unittest.skipUnless(os.environ.get("NODE_BINARY") and os.environ.get("RUNTIME_NODE_MODULES"), "Set bundled Node paths for regeneration guards")
    def test_missing_manifest_does_not_allow_overwriting(self):
        self.check_guard(False, "no verified manifest")

    def check_guard(self, with_manifest, message):
        with tempfile.TemporaryDirectory(prefix="compeer-architecture-guard-") as directory:
            root = Path(directory)
            here = root / "visual-sources/pattern-architecture"
            here.mkdir(parents=True)
            script = here / "build_architecture.mjs"
            script.write_bytes((HERE / script.name).read_bytes())
            output = root / self.evidence["filename"]
            output.write_bytes(b"user-edited-native-diagram")
            if with_manifest:
                (here / "evidence.json").write_text(json.dumps({"sha256": "different"}))
            before = output.read_bytes()
            run = subprocess.run([os.environ["NODE_BINARY"], str(script)], capture_output=True, text=True, timeout=20)
            self.assertNotEqual(run.returncode, 0)
            self.assertIn(message, run.stderr)
            self.assertEqual(output.read_bytes(), before)


if __name__ == "__main__":
    unittest.main()
