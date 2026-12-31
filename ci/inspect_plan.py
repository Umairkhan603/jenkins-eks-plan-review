"""Print only fields a reviewer needs. Never print a Terraform plan wholesale."""

import json
import sys


def inspect(plan):
    if plan["terraform_version"] != "1.9.8" or len(plan["resource_changes"]) != 1:
        raise ValueError("unexpected version or plan length")
    item = plan["resource_changes"][0]
    change = item["change"]
    if (item["address"] != "terraform_data.review" or
            item["provider_name"] != "terraform.io/builtin/terraform" or
            change["actions"] != ["create"]):
        raise ValueError("only a new local receipt may be applied")
    data = change["after"]["input"]
    with open("receipt/.private/inputs.tfvars.json") as src:
        if data != json.load(src)["review"]:
            raise ValueError("plan does not match the mock summary")
    return data


if __name__ == "__main__":
    r = inspect(json.load(sys.stdin))
    print(f"REVIEW {r['cluster']} private API, {r['workers']} desired workers, "
          f"{r['changes']} mock creates")
    print(f"REVIEW commit={r['commit']} graph={r['graph_sha256']}")
    print("REVIEW only terraform_data.review will be created locally")
