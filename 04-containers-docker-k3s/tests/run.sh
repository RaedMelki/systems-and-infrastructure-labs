#!/usr/bin/env bash
# "[[ test ]]; record $? ..." checks the test just run, on purpose (SC2319).
# shellcheck disable=SC2319
# Test runner for Project 4. Output is saved in tests/results/.
#   Static checks always run: yamllint, kubeconform, shellcheck, docker compose config.
#   Live tests run when their tools are available:
#     K3S=1     apply the manifests to a cluster and run k3s/scripts/verify.sh, a self-heal
#               test and a node-drain test. KUBECTL sets the kubectl command.
#     DOCKER=1  run docker/tomcat-lab.sh, then build and test the registration stack (app/).
#               Optional: APT_HTTPS_PROXY and EXTRA_CA_FILE for builds behind a TLS proxy.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
R=tests/results; mkdir -p "$R"
KUBECTL="${KUBECTL:-kubectl}"
k() { $KUBECTL "$@"; }
status=0
step() { echo; echo "===== $* ====="; }
record() { if [[ $1 -eq 0 ]]; then echo "RESULT: PASS ($2)"; else echo "RESULT: FAIL ($2)"; status=1; fi; }

{
  step "yamllint"
  yamllint -s k3s/manifests docker/compose/docker-compose.yml; record $? yamllint
  step "kubeconform (strict, Kubernetes 1.34.0 schemas)"
  kubeconform -strict -summary -kubernetes-version 1.34.0 k3s/manifests; record $? kubeconform
  step "shellcheck"
  shellcheck k3s/scripts/*.sh docker/*.sh docker/compose/*.sh tests/run.sh; record $? shellcheck
  step "Python API (syntax)"
  python3 -m py_compile app/api/app.py; record $? "py_compile app/api/app.py"
  step "docker compose config"
  mkdir -p docker/compose/secrets && [[ -s docker/compose/secrets/db_password.txt ]] || \
    printf 'placeholder-for-config-check' > docker/compose/secrets/db_password.txt
  docker compose -f docker/compose/docker-compose.yml config --quiet; record $? "compose config"
} 2>&1 | tee "$R/static.log"
grep -q 'RESULT: FAIL' "$R/static.log" && status=1

if [[ "${K3S:-0}" == "1" ]]; then
  {
    step "K3s: cluster version"
    k version 2>/dev/null | sed -n '1,3p'
    step "K3s: apply manifests"
    for f in k3s/manifests/*.yaml; do k apply -f - < "$f"; done
    k rollout status deployment/nginx-deployment --timeout=180s; record $? "rollout"
    step "K3s: verify.sh"
    KUBECTL="$KUBECTL" ./k3s/scripts/verify.sh; record $? "verify.sh"

    step "K3s: self-heal (delete one pod)"
    victim=$(k get pods -l app=nginx -o jsonpath='{.items[0].metadata.name}')
    k delete pod "$victim" --wait=false
    sleep 3
    k rollout status deployment/nginx-deployment --timeout=120s
    k get pods -l app=nginx -o wide
    n=$(k get pods -l app=nginx --no-headers | grep -c Running)
    [[ $n -eq 2 ]] && ! k get pods -l app=nginx --no-headers | grep -q "$victim"; record $? "pod $victim replaced, $n Running"

    step "K3s: drain one agent node, service must stay up"
    node=$(k get pods -l app=nginx -o jsonpath='{.items[0].spec.nodeName}')
    if [[ "$node" == *server* ]]; then node=$(k get pods -l app=nginx -o jsonpath='{.items[1].spec.nodeName}'); fi
    k drain "$node" --ignore-daemonsets --delete-emptydir-data --timeout=120s
    k rollout status deployment/nginx-deployment --timeout=120s
    k get pods -l app=nginx -o wide
    KUBECTL="$KUBECTL" EXPECTED_NODES=3 ./k3s/scripts/verify.sh | grep -E 'PASS|FAIL'
    av=$(k get deployment nginx-deployment -o jsonpath='{.status.availableReplicas}')
    ! k get pods -l app=nginx -o wide --no-headers | grep -q " $node "; r1=$?
    [[ "$av" == "2" && $r1 -eq 0 ]]; record $? "after draining $node: $av/2 available, none on $node"
    k uncordon "$node"
  } 2>&1 | tee "$R/k3s-live.log"
  grep -q 'RESULT: FAIL' "$R/k3s-live.log" && status=1
fi

if [[ "${DOCKER:-0}" == "1" ]]; then
  {
    step "Docker: tomcat-lab.sh"
    ./docker/tomcat-lab.sh; record $? "tomcat-lab.sh"

    step "Docker Compose: registration stack built from source (app/)"
    rm -f docker/compose/secrets/db_password.txt
    ./docker/compose/init-secrets.sh
    dc() { docker compose -f docker/compose/docker-compose.yml "$@"; }
    : > app/api/extra-ca.crt; [[ -n "${EXTRA_CA_FILE:-}" ]] && cp "$EXTRA_CA_FILE" app/api/extra-ca.crt
    proxy_args=(); [[ -n "${APT_HTTPS_PROXY:-}" ]] && proxy_args=(--build-arg "HTTPS_PROXY=$APT_HTTPS_PROXY")
    dc build -q "${proxy_args[@]}"; record $? "images built locally from app/api and app/web"
    rm -f app/api/extra-ca.crt
    dc up -d --wait --quiet-pull; record $? "compose up, all services healthy"
    dc ps --format 'table {{.Service}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}'
    W=http://127.0.0.1:8080
    code=$(curl -s -o /dev/null -w '%{http_code}' "$W/api/health")
    [[ "$code" == "200" ]]; record $? "GET /api/health through the web tier returns $code"
    title=$(curl -s "$W/" | grep -o '<title>[^<]*</title>')
    [[ -n "$title" ]]; record $? "web page served: $title"
    post() { curl -s -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' -d "$1" "$W/api/users"; }
    c1=$(post '{"name":"Test User","email":"test.user@example.com"}')
    [[ "$c1" == "201" ]]; record $? "POST a synthetic user returns $c1"
    c2=$(post '{"name":"Test User","email":"test.user@example.com"}')
    [[ "$c2" == "409" ]]; record $? "same e-mail again is refused with $c2"
    c3=$(post '{"name":"Test User 2","email":"test.user2@example.com","password":"x"}')
    [[ "$c3" == "400" ]]; record $? "a password field is refused with $c3 (the app stores no passwords)"
    c4=$(post '{"name":"Bad","email":"not-an-email"}')
    [[ "$c4" == "400" ]]; record $? "invalid e-mail refused with $c4"
    cnt=$(curl -s "$W/api/users" | grep -o '"email": "test.user@example.com"' | wc -l)
    [[ $cnt -eq 1 ]]; record $? "user stored in PostgreSQL and read back ($cnt)"

    step "Docker Compose: isolation and secrets"
    pb=$(docker inspect -f '{{json .HostConfig.PortBindings}}' "$(dc ps -q api)")
    [[ "$pb" == "{}" || "$pb" == "null" ]]; record $? "API has no published port ($pb)"
    ! dc exec -T api python -c "import urllib.request; urllib.request.urlopen('https://pypi.org', timeout=5)" >/dev/null 2>&1
    record $? "API container has no route out (internal network)"
    ! dc exec -T api sh -c 'touch /app/write-test' >/dev/null 2>&1; record $? "API root filesystem is read-only"
    secret=$(cat docker/compose/secrets/db_password.txt)
    envhits=$(dc exec -T api env | grep -cF -- "$secret" || true)
    [[ "$envhits" == "0" ]]; record $? "password value not in the API environment ($envhits found)"
    imghits=$( { docker save lab-registration-api:local; docker save lab-registration-web:local; } | grep -caF -- "$secret" || true)
    [[ "$imghits" == "0" ]]; record $? "password value not in either image ($imghits found)"
    unset secret
    dc logs api 2>&1 | grep -v 'GET\|POST' | sed 's/^.*| //' | head -3

    step "Docker Compose: data survives an API restart (schema never dropped)"
    dc restart api >/dev/null && dc up -d --wait >/dev/null
    cnt=$(curl -s "$W/api/users" | grep -o '"email": "test.user@example.com"' | wc -l)
    [[ $cnt -eq 1 ]]; record $? "after restart, the user is still there ($cnt)"
    dc down -v; record $? "compose down"
    rm -f docker/compose/secrets/db_password.txt
  } 2>&1 | tee "$R/docker-live.log"
  grep -q 'RESULT: FAIL' "$R/docker-live.log" && status=1
fi

echo; echo "Overall: $([[ $status -eq 0 ]] && echo PASS || echo FAIL)"
exit $status
