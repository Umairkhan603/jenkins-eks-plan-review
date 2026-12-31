"""Turn a successful Terraform test stream into a small, non-secret receipt."""

import hashlib
import json
import re
import sys


def project(events, commit):
    if not re.fullmatch("[0-9a-f]{40}", commit):
        raise ValueError("expected a full Git revision")
    plan = None
    passed = False
    for event in events:
        if event["type"] == "test_plan" and plan is None:
            plan = event["test_plan"]["resource_changes"]
        if event["type"] == "test_summary":
            summary = event["test_summary"]
            passed = summary["status"] == "pass" and summary["passed"] >= 3
    if not passed or not plan:
        raise ValueError("mock plan or passing test summary is missing")

    resources = {item["address"]: item["change"] for item in plan}
    if len(resources) != len(plan) or any(
        change["actions"] != ["create"] for change in resources.values()
    ):
        raise ValueError("expected unique creates in an empty environment")
    cluster = resources["aws_eks_cluster.platform"]["after"]
    vpc = cluster["vpc_config"][0]
    nodes = resources["aws_eks_node_group.workers"]["after"]
    count = nodes["scaling_config"][0]["desired_size"]
    if (cluster["name"] != "stockroom-review-09" or
            nodes["cluster_name"] != cluster["name"] or count != 2 or
            vpc["endpoint_public_access"] is not False or
            vpc["endpoint_private_access"] is not True):
        raise ValueError("unexpected environment, capacity or API exposure")

    canonical = json.dumps(resources, sort_keys=True, separators=(",", ":")).encode()
    return {
        "commit": commit,
        "graph_sha256": hashlib.sha256(canonical).hexdigest(),
        "cluster": cluster["name"],
        "workers": count,
        "changes": len(resources),
    }


if __name__ == "__main__":
    review = project(map(json.loads, sys.stdin), sys.argv[1])
    print(json.dumps({"review": review}, sort_keys=True))
