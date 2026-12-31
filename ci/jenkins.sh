#!/usr/bin/env bash
# Run from a clean disposable Linux checkout, after Terraform init in infra.
set -euo pipefail
cd "$(dirname "$0")/.."
test -x "$(command -v terraform)"
test -d infra/.terraform/providers/registry.terraform.io
# Only the downloaded provider packages are shared with the container UID.
chmod -R a+rX infra/.terraform/providers
test "$(git rev-parse HEAD)" = "$(git rev-parse main)"
tmp=$(mktemp -d)
cleanup() {
  if [[ -n ${cid:-} ]]; then docker rm -fv "$cid" >/dev/null; fi
  rm -f "$tmp/review.bundle"
  rmdir "$tmp"
}
trap cleanup EXIT
git bundle create "$tmp/review.bundle" main
chmod 644 "$tmp/review.bundle"
docker build --tag review09-jenkins:local ci
cid=$(docker run -d --network none --cpus=2 --memory=5g \
  -v "$tmp/review.bundle:/opt/review.bundle:ro" \
  -v "$(realpath "$(command -v terraform)"):/usr/local/bin/terraform:ro" \
  -v "$PWD/infra/.terraform/providers:/mirror:ro" review09-jenkins:local)
docker exec "$cid" git clone --bare -b main /opt/review.bundle /tmp/source.git
if ! docker exec "$cid" python3 -u /opt/exercise.py "$(git rev-parse HEAD)"; then
  docker logs "$cid" 2>&1 | grep -E 'SEVERE|Exception|Caused by:|ERROR' | tail -15 || true
  exit 1
fi
