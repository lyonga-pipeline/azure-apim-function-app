"""Checks for the concise, format-preserving Word / DR-framework alignment."""

import hashlib
import json
from pathlib import Path
import unittest
import xml.etree.ElementTree as ET
from zipfile import ZipFile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
NS = {"w": "http://schemas.openxmlformats.org/wordprocessingml/2006/main"}


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


class DocumentAlignmentTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.audit = json.loads((HERE / "document-alignment.json").read_text())
        cls.output = ROOT / cls.audit["output"]
        with ZipFile(cls.output) as doc:
            cls.parts = {n: doc.read(n) for n in doc.namelist()}
        cls.tree = ET.fromstring(cls.parts["word/document.xml"])
        cls.text = " ".join("".join(n.text or "" for n in p.findall(".//w:t", NS)) for p in cls.tree.findall(".//w:p", NS))

    def test_supplied_documents_are_preserved(self):
        for key in ("source", "framework"):
            source = Path(self.audit[key])
            self.assertTrue(source.exists())
            self.assertEqual(digest(source), self.audit[f"{key}_sha256"])
        self.assertEqual(digest(self.output), self.audit["output_sha256"])

    def test_formatting_and_package_assets_are_preserved(self):
        with ZipFile(self.audit["source"]) as original:
            self.assertEqual(set(self.parts), set(original.namelist()))
            changed = {n for n, data in self.parts.items() if original.read(n) != data}
            self.assertEqual(changed, {"word/document.xml", "word/_rels/document.xml.rels"})
            old_rels = ET.fromstring(original.read("word/_rels/document.xml.rels"))
        new_rels = ET.fromstring(self.parts["word/_rels/document.xml.rels"])
        new_by_id = {r.get("Id"): r.attrib for r in new_rels}
        for rel in old_rels:
            self.assertEqual(rel.attrib, new_by_id[rel.get("Id")])
        self.assertIn("https://learn.microsoft.com/en-us/azure/storage/blobs/object-replication-overview", {r.get("Target") for r in new_rels})

    def test_concision_without_dropping_questions_or_patterns(self):
        self.assertLess(self.audit["output_words"], self.audit["source_words"] * .9)
        catalog = json.loads((ROOT / "resiliency/catalog.json").read_text())
        for q in catalog["questions"]:
            self.assertIn(q["id"], self.text)
        for row in catalog["capability_matrix"]:
            self.assertIn(row["pattern"], self.text)
        self.assertNotIn("At a glance", self.text)
        self.assertIn("Immutable backup is N for all 11 patterns", self.text)

    def test_framework_scope_and_limits_are_explicit(self):
        for phrase in ("Tier 0 is shared platform", "application workloads use Tiers 1-3", "Central US to East US 2", "Appendix C decisions are not approvals", "Tier 1/2 PaaS", "architecture review", "tags do not configure", "signed workload profile", "standby cost-automation"):
            self.assertIn(phrase, self.text)
        self.assertIn("not enterprise DR-policy validation", self.text)
        self.assertIn("before automating framework compliance", self.text)

    def test_module_example_uses_existing_contract(self):
        for phrase in ('source     = "../../patterns/resource-services"', 'source   = "../../patterns/web-app"', "identity = module.services.identities[var.application.identity_key]", "plan     = var.application.plan", "Other required inputs omitted", "not a deployable configuration"):
            self.assertIn(phrase, self.text)
        self.assertNotIn("app.terraform.io/compeer/", self.text)
        implementation = (ROOT / "implementations/web-stack/main.tf").read_text()
        self.assertIn("module.services.identities[var.application.identity_key]", implementation)
        self.assertIn("../../patterns/web-app", implementation)

    def test_service_distinctions_and_recovery_measurements(self):
        for phrase in ("block-blob object replication does not protect queues, tables or files", "separate recovery-region workload vault", "not a customer-triggered RTO guarantee", "SQL Server-on-VM/Always On", "Continuous30Days is the default", "one Terraform owner", "outage onset to business acceptance", "RTO minus tested declaration-to-acceptance", "largest component RPO is not the workload RPO", "Reprotect, then plan failback", "HCP Terraform", "Resource Guard", "dead-letter", "positive baseline"):
            self.assertIn(phrase, self.text)

    def test_diagram_evidence_is_bound_to_aligned_word(self):
        evidence = json.loads((HERE / "evidence.json").read_text())
        self.assertEqual(evidence["aligned_word"], {"file": self.output.name, "sha256": digest(self.output)})
        self.assertEqual(evidence["framework_source"]["sha256"], self.audit["framework_sha256"])


if __name__ == "__main__":
    unittest.main()
