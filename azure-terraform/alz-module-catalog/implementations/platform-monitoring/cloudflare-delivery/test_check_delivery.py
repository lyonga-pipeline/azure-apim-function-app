import unittest
from datetime import datetime, timezone
from check_delivery import validate


class DeliveryTests(unittest.TestCase):
    inventory = {"http": {"id": 42, "scope_type": "zones", "scope_id": "a" * 32, "enabled": True, "require_recent_delivery": True}}
    now = datetime(2026, 12, 1, 15, 0, tzinfo=timezone.utc)

    def test_recent_delivery(self):
        self.assertTrue(validate(self.inventory, lambda _: {"enabled": True, "last_complete": "2026-12-01T14:55:00Z"}, self.now)["passed"])

    def test_stale_delivery(self):
        self.assertFalse(validate(self.inventory, lambda _: {"enabled": True, "last_complete": "2026-12-01T13:00:00Z"}, self.now)["passed"])

    def test_disabled_does_not_pass(self):
        self.assertFalse(validate({"job": dict(self.inventory["http"], enabled=False)}, now=self.now)["passed"])

    def test_vendor_error_is_not_printed(self):
        result = validate(self.inventory, lambda _: {"enabled": True, "error_message": "SAS=SECRET"}, self.now)
        self.assertFalse(result["passed"])
        self.assertNotIn("SECRET", str(result))

    def test_invalid_scope(self):
        with self.assertRaises(ValueError):
            validate({"bad": dict(self.inventory["http"], scope_id="../../elsewhere")})


if __name__ == "__main__":
    unittest.main()
