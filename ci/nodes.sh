#!/usr/bin/env bash
# A separate local Kubernetes drill on a fresh runner. No AWS context.
set -euo pipefail
profile="review09-$(date +%s)-$$"
export KUBECONFIG="$RUNNER_TEMP/$profile.kubeconfig"
test ! -e "$KUBECONFIG" && test ! -e "$HOME/.minikube/profiles/$profile" || exit 1
cleanup() { minikube delete -p "$profile"; }
trap cleanup EXIT
minikube start -p "$profile" --driver=docker --nodes=2 --cpus=2 --memory=2400
k() { kubectl --context "$profile" "$@"; }
k wait node --all --for=condition=Ready --timeout=180s
k get nodes
test "$(k get nodes -o name | wc -l)" -eq 2
cleanup
trap - EXIT
test ! -e "$HOME/.minikube/profiles/$profile"
containers=$(docker ps -a --format '{{.Names}}')
if grep -Eq "^$profile(-m[0-9]+)?$" <<< "$containers"; then exit 1; fi
echo 'PASS two local nodes ready, profile and containers removed'
