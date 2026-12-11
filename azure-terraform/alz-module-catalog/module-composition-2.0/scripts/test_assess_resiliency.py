import copy
import unittest

from assess_resiliency import assess, load_catalog, template


class AssessmentTests(unittest.TestCase):
    def setUp(self):
        self.catalog = load_catalog()
        self.record = template(self.catalog)
        for field, value in self.record.items():
            if value == "":
                self.record[field] = "test evidence"
        self.record["approved_targets"] = {
            "rto_seconds": 600,
            "rpo_seconds": 60,
            "approved_by": "test approver",
            "approval_reference": "test approval",
        }
        component = self.record["components"][0]
        for field in ("owner", "sku", "primary_region", "pinned_module_reference"):
            component[field] = "test value"
        for answer in component["answers"].values():
            answer.update(
                status="answered",
                answer="test answer",
                evidence_reference="test evidence",
                owner="test owner",
            )
        self.record["recovery_tests"] = [
            {
                "scope": scope,
                "rto_seconds": 500,
                "rpo_seconds": 30,
                "report_reference": "test report",
                "tested_on": "2026-12-11",
                "failback_verified": True,
            }
            for scope in self.record["failure_scopes"]
        ]

    def test_catalog_and_template(self):
        self.assertEqual(len(self.catalog["questions"]), 13)
        self.assertEqual(
            assess(template(self.catalog), self.catalog)["record_status"], "incomplete"
        )

    def test_complete_is_not_live_certification(self):
        result = assess(self.record, self.catalog)
        self.assertEqual(result["issues"], [])
        self.assertFalse(result["live_verification_performed_by_tool"])
        self.assertEqual(result["record_status"], "complete_for_human_review")

    def test_every_question_required(self):
        for question in self.catalog["questions"]:
            with self.subTest(question=question["id"]):
                record = copy.deepcopy(self.record)
                del record["components"][0]["answers"][question["id"]]
                self.assertTrue(assess(record, self.catalog)["issues"])

    def test_not_applicable_needs_reason_and_evidence(self):
        answer = self.record["components"][0]["answers"]["P03"]
        answer.update(status="not_applicable", answer=" ")
        self.assertTrue(assess(self.record, self.catalog)["issues"])

    def test_target_breach(self):
        self.record["recovery_tests"][0]["rto_seconds"] = 601
        self.assertTrue(
            any("exceeds" in i for i in assess(self.record, self.catalog)["issues"])
        )

    def test_nonfinite_measurements_rejected(self):
        for value in (float("nan"), float("inf"), -1):
            self.record["recovery_tests"][0]["rpo_seconds"] = value
            self.assertTrue(assess(self.record, self.catalog)["issues"])

    def test_zero_rpo_allowed_but_boolean_not_numeric(self):
        self.record["approved_targets"]["rpo_seconds"] = 0
        for test in self.record["recovery_tests"]:
            test["rpo_seconds"] = 0
        self.assertFalse(assess(self.record, self.catalog)["issues"])
        self.record["approved_targets"]["rpo_seconds"] = False
        self.assertTrue(assess(self.record, self.catalog)["issues"])

    def test_missing_scope_drill(self):
        self.record["recovery_tests"].pop()
        self.assertTrue(assess(self.record, self.catalog)["issues"])

    def test_external_dependency_must_be_assessed(self):
        self.record["external_dependencies"] = [{"service": "Event Grid"}]
        self.assertTrue(assess(self.record, self.catalog)["issues"])

    def test_malformed_records(self):
        for record in (None, [], {"components": [None], "failure_scopes": [{}]}):
            self.assertTrue(assess(record, self.catalog)["issues"])

    def test_unknown_pattern(self):
        for value in ("event-grid", {}, []):
            self.record["components"][0]["pattern"] = value
            self.assertTrue(assess(self.record, self.catalog)["issues"])

    def test_drill_date_must_be_valid(self):
        self.record["recovery_tests"][0]["tested_on"] = "2026-02-31"
        self.assertTrue(assess(self.record, self.catalog)["issues"])

    def test_failback_required(self):
        self.record["recovery_tests"][0]["failback_verified"] = False
        self.assertTrue(assess(self.record, self.catalog)["issues"])


if __name__ == "__main__":
    unittest.main()
