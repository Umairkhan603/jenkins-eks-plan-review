#!/usr/bin/env bash
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
export CHECKPOINT_DISABLE=1 AWS_EC2_METADATA_DISABLED=true TF_IN_AUTOMATION=true
tf() { terraform -chdir=receipt "$@"; }
digest() { sha256sum receipt/.private/review.tfplan | cut -d' ' -f1; }
case "$1" in
  init)
    terraform version
    terraform -chdir=infra init -backend=false -input=false -lockfile=readonly
    mkdir -m 700 receipt/.private
    tf init -input=false
    ;;
  check)
    terraform fmt -check -recursive
    terraform -chdir=infra validate
    tf validate
    python3 -m unittest discover -s ci -v
    ;;
  plan)
    terraform -chdir=infra test -verbose -json |
      python3 ci/review.py "$(git rev-parse HEAD)" > receipt/.private/inputs.tfvars.json
    tf plan -no-color -input=false -lock-timeout=30s \
      -var-file=.private/inputs.tfvars.json -out=.private/review.tfplan > /dev/null
    tf show -json .private/review.tfplan | python3 ci/inspect_plan.py
    ;;
  digest) digest ;;
  apply)
    if [[ ! ${APPROVED_SHA:-} =~ ^[0-9a-f]{64}$ || $(digest) != "$APPROVED_SHA" ]]; then
      echo 'BLOCKED plan digest mismatch' >&2
      exit 42
    fi
    echo 'APPLY local receipt'
    tf apply -input=false -no-color -lock-timeout=30s .private/review.tfplan
    ;;
  verify)
    tf output -json record | python3 -c '
import json, sys
with open("receipt/.private/inputs.tfvars.json") as src:
    if json.load(sys.stdin) != json.load(src)["review"]:
        sys.exit("stored receipt differs from review")
print("PASS receipt matches mock plan")'
    tf destroy -no-color -input=false -auto-approve -lock-timeout=30s \
      -var-file=.private/inputs.tfvars.json
    resources=$(tf state list)
    test -z "$resources"
    echo 'PASS local state empty'
    ;;
  *) exit 64 ;;
esac
