import unittest
from validate_monitoring import validate


class ValidationTests(unittest.TestCase):
    def test_missing_telemetry_fails(self):
        inventory = {"workspace_id": "id", "agents": {"vm": {"virtual_machine_id": "/vm", "expected_tables": ["Heartbeat"]}}}
        result = validate(inventory, lambda _: [{"Records": 0}])
        self.assertFalse(result["passed"])

    def test_present_telemetry_passes(self):
        inventory = {"workspace_id": "id", "agents": {"vm": {"virtual_machine_id": "/vm", "expected_tables": ["Heartbeat", "Perf"]}}}
        self.assertTrue(validate(inventory, lambda _: [{"Records": 4}])["passed"])

    def test_errors_do_not_leak(self):
        def fail(_):
            raise RuntimeError("secret value")
        result = validate({"workspace_id": "id", "alert_queries": {"query": "Heartbeat"}}, fail)
        self.assertFalse(result["passed"])
        self.assertNotIn("secret value", str(result))

    def test_no_samples_is_not_healthy(self):
        result = validate({"workspace_id": "id", "connection_monitor_ids": {"path": "/monitor"}}, lambda _: {"value": []})
        self.assertFalse(result["passed"])

    def test_threshold_is_applied(self):
        metrics = {"value": [{"timeseries": [{"data": [{"average": 25}]}]}]}
        result = validate({"workspace_id": "id", "connection_monitor_ids": {"path": "/monitor"}}, lambda _: metrics)
        self.assertFalse(result["passed"])

    def test_flow_requires_vnet_and_analytics(self):
        result = validate({"workspace_id": "id", "flow_log_ids": {"flow": "/flow"}}, lambda _: {"properties": {"enabled": True, "targetResourceId": "/networkSecurityGroups/nsg"}})
        self.assertFalse(result["passed"])

    def test_reject_injected_table(self):
        with self.assertRaises(ValueError):
            validate({"workspace_id": "id", "expected_sources": {"bad": {"table": "Heartbeat | take 1"}}})


if __name__ == "__main__":
    unittest.main()
