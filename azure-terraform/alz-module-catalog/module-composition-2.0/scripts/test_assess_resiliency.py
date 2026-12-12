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
        self.record["business_tier"] = "tier-2"
        for field in self.record["tier_selection"]:
            self.record["tier_selection"][field] = "test approval"
        for field in self.record["recovery_control_plane"]:
            self.record["recovery_control_plane"][field] = "test control-plane evidence"
        transaction = self.record["transaction_recovery"]
        transaction.update(
            business_transaction="Order accepted, stored and queued", component_ids=["component-1"],
            external_dependency_services=[], commit_and_reconciliation_reference="test commit/outbox audit",
            evidence_reference="test transaction report", owner="test application owner",
        )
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
                "transaction_evidence_reference": "test transaction reconciliation",
                "tested_on": "2026-12-11",
                "failback_verified": True,
                "post_failover_protection": {
                    "actual_redundancy": "test configured protection verified",
                    "backup_and_retention_state": "test backup health verified",
                    "reprotection_status": "restored", "reprotection_reference": "test reprotection report",
                    "owner": "test operator",
                },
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

    def test_legacy_record_requires_explicit_migration(self):
        self.record["schema_version"] = "1.0.0"
        self.assertTrue(any("migrate" in issue for issue in assess(self.record, self.catalog)["issues"]))

    def test_unknown_or_malformed_tier_rejected(self):
        for tier in ("gold", {}, None):
            self.record["business_tier"] = tier
            self.assertTrue(assess(self.record, self.catalog)["issues"])

    def test_every_tier_can_be_reviewed_without_enforcing_example_bands(self):
        for tier in self.catalog["criticality_tiers"]:
            self.record["business_tier"] = tier["id"]
            self.assertFalse(assess(self.record, self.catalog)["issues"])

    def test_tier_mandatory_and_conditional_na_have_different_evidence(self):
        answer = self.record["components"][0]["answers"]["R01"]
        answer.update(status="not_applicable", answer="Stateless scratch workload; no replication selected")
        self.record["business_tier"] = "tier-3"
        self.assertFalse(assess(self.record, self.catalog)["issues"])
        self.record["business_tier"] = "tier-0"
        self.assertTrue(any("N/A needs" in issue for issue in assess(self.record, self.catalog)["issues"]))
        answer["not_applicable_approval_reference"] = "test approved applicability decision"
        self.assertFalse(assess(self.record, self.catalog)["issues"])

    def test_tier_selection_requires_rationale_and_approval(self):
        self.record["tier_selection"] = {}
        self.assertTrue(assess(self.record, self.catalog)["issues"])

    def test_transaction_path_cannot_omit_component_or_add_unknown_component(self):
        for ids in ([], ["unknown"], ["component-1", "component-1"], [{}]):
            self.record["transaction_recovery"]["component_ids"] = ids
            self.assertTrue(assess(self.record, self.catalog)["issues"])

    def test_duplicate_component_ids_rejected(self):
        self.record["components"].append(copy.deepcopy(self.record["components"][0]))
        self.assertTrue(assess(self.record, self.catalog)["issues"])

    def test_external_dependency_must_be_in_transaction_inventory(self):
        self.record["external_dependencies"] = [{"service": "Event Grid", "owner": "test owner", "assessment_reference": "test assessment"}]
        self.assertTrue(assess(self.record, self.catalog)["issues"])
        self.record["transaction_recovery"]["external_dependency_services"] = ["Event Grid"]
        self.assertFalse(assess(self.record, self.catalog)["issues"])

    def test_transaction_drill_evidence_required(self):
        del self.record["recovery_tests"][0]["transaction_evidence_reference"]
        self.assertTrue(assess(self.record, self.catalog)["issues"])

    def test_each_control_plane_dependency_must_have_evidence(self):
        for field in self.record["recovery_control_plane"]:
            record = copy.deepcopy(self.record)
            del record["recovery_control_plane"][field]
            self.assertTrue(assess(record, self.catalog)["issues"])

    def test_missing_post_failover_protection_rejected(self):
        del self.record["recovery_tests"][0]["post_failover_protection"]
        self.assertTrue(assess(self.record, self.catalog)["issues"])

    def test_degraded_protection_requires_time_bound_risk_acceptance(self):
        protection = self.record["recovery_tests"][0]["post_failover_protection"]
        protection["reprotection_status"] = "accepted_degraded"
        self.assertTrue(assess(self.record, self.catalog)["issues"])
        protection.update(risk_acceptance_reference="test risk decision", reprotection_due_on="2026-12-20")
        self.assertFalse(assess(self.record, self.catalog)["issues"])
        protection["reprotection_due_on"] = "2026-12-01"
        self.assertTrue(assess(self.record, self.catalog)["issues"])

    def test_malformed_new_sections_do_not_crash(self):
        for field in ("tier_selection", "transaction_recovery", "recovery_control_plane"):
            for value in (None, [], "bad"):
                record = copy.deepcopy(self.record)
                record[field] = value
                self.assertTrue(assess(record, self.catalog)["issues"])

    def test_matrix_accounts_for_every_pattern(self):
        self.assertEqual({p["id"] for p in self.catalog["patterns"]}, {r["pattern"] for r in self.catalog["capability_matrix"]})


if __name__ == "__main__":
    unittest.main()
