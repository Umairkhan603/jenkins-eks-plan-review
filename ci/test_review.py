import unittest

from inspect_plan import inspect
from review import project


class ReviewTests(unittest.TestCase):
    def setUp(self):
        self.api = {"endpoint_public_access": False, "endpoint_private_access": True}
        name = "stockroom-review-09"
        self.cluster = {"name": name, "vpc_config": [self.api]}
        self.nodes = {"cluster_name": name, "scaling_config": [{"desired_size": 2}]}
        self.changes = [
            {"address": address, "change": {"after": after, "actions": ["create"]}}
            for address, after in [("aws_eks_cluster.platform", self.cluster),
                                   ("aws_eks_node_group.workers", self.nodes)]
        ]
        self.events = [
            {"type": "test_plan", "test_plan": {"resource_changes": self.changes}},
            {"type": "test_summary", "test_summary": {"status": "pass", "passed": 3}},
        ]

    def result(self):
        return project(self.events, "a" * 40)

    def test_canonical_and_redacted(self):
        first = self.result()
        self.changes.reverse()
        self.assertEqual(first, self.result())
        self.cluster["extra"] = "private-value"
        self.assertNotEqual(first, self.result())
        self.assertNotIn("private-value", str(self.result()))

    def test_public_api(self):
        self.api["endpoint_public_access"] = True
        self.assertRaises(ValueError, self.result)

    def test_partial_test_stream(self):
        self.events.pop()
        self.assertRaises(ValueError, self.result)

    def test_wrong_environment(self):
        self.cluster["name"] = "stockroom-platform"
        self.assertRaises(ValueError, self.result)

    def test_destructive_change(self):
        self.changes[0]["change"]["actions"] = ["delete", "create"]
        self.assertRaises(ValueError, self.result)

    def test_cloud_apply(self):
        self.assertRaises(ValueError, inspect, {
            "terraform_version": "1.9.8", "resource_changes": self.changes[:1],
        })
