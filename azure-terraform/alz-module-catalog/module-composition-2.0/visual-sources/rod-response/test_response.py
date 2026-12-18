"""Verify question coverage, design boundaries and native Word structure."""

import hashlib
import json
from pathlib import Path
import unittest
from zipfile import ZipFile
import xml.etree.ElementTree as E

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
NS = {"w": "http://schemas.openxmlformats.org/wordprocessingml/2006/main",
      "r": "http://schemas.openxmlformats.org/officeDocument/2006/relationships"}


def digest(file):
    return hashlib.sha256(file.read_bytes()).hexdigest()


class ResponseTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.data = json.loads((HERE / "response.json").read_text())
        cls.audit = json.loads((HERE / "evidence.json").read_text())
        cls.output = ROOT / cls.audit["output"]
        with ZipFile(cls.output) as z:
            cls.tree = E.fromstring(z.read("word/document.xml"))
            cls.styles = E.fromstring(z.read("word/styles.xml"))
            cls.rels = E.fromstring(z.read("word/_rels/document.xml.rels"))
            assert z.testzip() is None
        cls.text = " ".join(n.text or "" for n in cls.tree.findall(".//w:t", NS))

    def test_package_source_and_output_hashes(self):
        self.assertEqual(digest(self.output), self.audit["output_sha256"])
        self.assertEqual(digest(HERE / "response.json"), self.audit["source_sha256"])
        self.assertLess(self.output.stat().st_size, 100_000)
        self.assertLess(self.audit["word_count"], 2000)

    def test_all_thirteen_questions_map_to_catalogue_ids(self):
        catalog = json.loads((ROOT / "resiliency/catalog.json").read_text())
        self.assertEqual({q["id"] for q in self.data["questions"]}, {q["id"] for q in catalog["questions"]})
        self.assertEqual([q["number"] for q in self.data["questions"]], list(range(1, 14)))
        for q in self.data["questions"]:
            self.assertIn(q["question"], self.text)
            self.assertIn(q["id"], self.text)

    def test_all_eleven_patterns_have_a_native_table_row(self):
        catalog = json.loads((ROOT / "resiliency/catalog.json").read_text())
        self.assertEqual(set(self.audit["patterns"]), {p["id"] for p in catalog["patterns"]})
        tables = self.tree.findall(".//w:tbl", NS)
        self.assertEqual(len(tables), 1)
        self.assertEqual(len(tables[0].findall("w:tr", NS)), 12)
        self.assertEqual([c.get("{http://schemas.openxmlformats.org/wordprocessingml/2006/main}w") for c in tables[0].findall("w:tblGrid/w:gridCol", NS)], ["2160", "7200"])

    def test_automation_proposal_and_override_precedence_are_explicit(self):
        for phrase in ("not implemented", "application composition layer", "RTO/RPO objective profiles",
                       "allowed explicit override", "versioned profile default", "secured module default",
                       "false or zero", "hard limits", "Reject unsupported targets", "live data replica",
                       "weakening changes", "reused services", "Qualify before rollout"):
            self.assertIn(phrase, self.text)

    def test_framework_context_does_not_claim_policy_approval(self):
        for phrase in ("Central US / East US 2", "Tier 0 shared platform", "apps Tiers 1-3", "signed workload profile",
                       "Appendix C decisions are not approvals", "VM/ASR", "not PaaS solutions", "architecture review",
                       "time-bound exceptions", "standby cost-automation", "traffic activation remain controlled"):
            self.assertIn(phrase, self.text)
        self.assertIn("Framework unchanged", self.text)

    def test_recovery_distinctions_and_limits_are_preserved(self):
        for phrase in ("not a universal zero-loss guarantee", "latest available replicated backup", "not warm replicas",
                       "not queued or dead-letter messages", "Event Grid separately", "Resource Guard/multi-user authorization",
                       "independently isolated immutable", "15-second", "600-second", "PT30M", "HCP Terraform", "Azure DevOps",
                       "baseline is positive", "not a module guarantee", "Continuous30Days"):
            self.assertIn(phrase, self.text)

    def test_reviewed_word_and_drawio_are_unchanged(self):
        for name, sha in self.audit["protected_deliverables"].items():
            self.assertEqual(digest(ROOT / name), sha, name)

    def test_native_links_are_valid_and_not_broken_markers(self):
        targets = {r.get("Id"): r.get("Target") for r in self.rels}
        links = self.tree.findall(".//w:hyperlink", NS)
        self.assertGreaterEqual(len(links), 13)
        for link in links:
            target = targets[link.get("{" + NS["r"] + "}id")]
            self.assertTrue(target.startswith(("https://learn.microsoft.com/", "https://developer.hashicorp.com/")))
            self.assertTrue("".join(t.text or "" for t in link.findall(".//w:t", NS)))
        self.assertNotIn(":codex-", self.text)

    def test_native_page_headings_not_blank_break_paragraphs(self):
        headings = self.tree.findall(".//w:pPr/w:pageBreakBefore", NS)
        self.assertEqual(len(headings), 4)
        self.assertFalse(self.tree.findall('.//w:br[@w:type="page"]', NS))
        self.assertIsNone(self.tree.find(".//w:drawing", NS))

    def test_source_folder_is_cache_free(self):
        names = {"__pycache__", "node_modules", ".terraform", ".DS_Store", ".pytest_cache"}
        self.assertFalse([p for p in HERE.rglob("*") if p.name in names or p.suffix in (".tmp", ".pyc", ".log")])


if __name__ == "__main__":
    unittest.main()
