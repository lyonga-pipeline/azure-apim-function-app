import unittest
from check_workspace import validate


class CanaryTests(unittest.TestCase):
    def test_recent_records(self):
        self.assertTrue(validate("workspace", lambda _: [{"Recent": 3}])["passed"])

    def test_no_ingestion(self):
        self.assertFalse(validate("workspace", lambda _: [{"Recent": 0}])["passed"])

    def test_query_failure(self):
        def fail(_):
            raise RuntimeError("sensitive error")
        result = validate("workspace", fail)
        self.assertFalse(result["passed"])
        self.assertNotIn("sensitive", str(result))


if __name__ == "__main__":
    unittest.main()
