#!/usr/bin/env bash
# Checks the cluster and the nginx application. Runs the same commands as the lab
# report, then turns them into pass/fail checks.
#   KUBECTL   command to run kubectl (default "kubectl"; the lab used "sudo kubectl")
#   EXPECTED_NODES  number of nodes that must be Ready (default 3)
#   CURL_NODES      "true" to call the NodePort on every node IP (default true)
set -euo pipefail

KUBECTL="${KUBECTL:-kubectl}"
EXPECTED_NODES="${EXPECTED_NODES:-3}"
CURL_NODES="${CURL_NODES:-true}"
NODE_PORT="${NODE_PORT:-30080}"
fail=0
k() { $KUBECTL "$@"; }
check() { if eval "$2"; then echo "PASS  $1"; else echo "FAIL  $1"; fail=1; fi; }

echo "== Lab commands =="
k get nodes -o wide
k get pods -A
k get svc -A
k get deployments -A
echo

echo "== Checks =="
ready=$(k get nodes --no-headers | awk '$2 ~ /^Ready/' | wc -l)
cordoned=$(k get nodes --no-headers | awk '$2 ~ /SchedulingDisabled/' | wc -l)
[[ $cordoned -gt 0 ]] && echo "INFO  $cordoned node(s) cordoned (SchedulingDisabled)"
check "$ready of $EXPECTED_NODES nodes Ready" "[[ $ready -eq $EXPECTED_NODES ]]"

k rollout status deployment/nginx-deployment --timeout=120s >/dev/null 2>&1 || true
avail=$(k get deployment nginx-deployment -o jsonpath='{.status.availableReplicas}')
want=$(k get deployment nginx-deployment -o jsonpath='{.spec.replicas}')
check "nginx-deployment ${avail:-0}/${want} replicas available" "[[ '${avail:-0}' == '$want' ]]"

eps=$(k get endpointslices -l kubernetes.io/service-name=nginx-service \
  -o jsonpath='{range .items[*].endpoints[?(@.conditions.ready==true)]}{.addresses[0]}{"\n"}{end}' | grep -c . || true)
check "nginx-service has $eps ready endpoints (expected $want)" "[[ $eps -eq $want ]]"

spread=$(k get pods -l app=nginx -o jsonpath='{range .items[*]}{.spec.nodeName}{"\n"}{end}' | sort -u | grep -c . || true)
check "nginx pods spread over $spread node(s)" "[[ $spread -ge 2 || $want -lt 2 ]]"

if [[ "$CURL_NODES" == "true" ]]; then
  for ip in $(k get nodes -o jsonpath='{range .items[*]}{.status.addresses[?(@.type=="InternalIP")].address}{" "}{end}'); do
    code=$(curl -s -o /dev/null -m 5 -w '%{http_code}' "http://${ip}:${NODE_PORT}/" || true)
    check "NodePort ${NODE_PORT} on node ${ip} returns HTTP ${code}" "[[ '$code' == '200' ]]"
  done
fi

exit $fail
