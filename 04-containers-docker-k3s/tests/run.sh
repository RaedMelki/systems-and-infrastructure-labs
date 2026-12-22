#!/usr/bin/env bash
# "[[ test ]]; record $? ..." checks the test just run, on purpose (SC2319).
# shellcheck disable=SC2319
# Test runner for Project 4. Output is saved in tests/results/.
#   Static checks always run: yamllint, kubeconform, shellcheck, docker compose config.
#   Live tests run when their tools are available:
#     K3S=1     apply the manifests to a cluster and run k3s/scripts/verify.sh, a self-heal
#               test and a node-drain test. KUBECTL sets the kubectl command.
#     DOCKER=1  run docker/tomcat-lab.sh and start the compose stack, then call the API.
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

    step "Docker Compose: user-registration stack with the lab's Docker Hub images"
    rm -f docker/compose/secrets/db_password.txt
    ./docker/compose/init-secrets.sh
    dc() { docker compose -f docker/compose/docker-compose.yml "$@"; }
    dc up -d --quiet-pull; record $? "compose up"
    for _ in $(seq 1 60); do
      code=$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8080/api/users || true)
      [[ "$code" == "200" ]] && break; sleep 3
    done
    dc ps --format 'table {{.Service}}\t{{.Image}}\t{{.Status}}'
    [[ "$code" == "200" ]]; record $? "GET /api/users returns $code"
    body='{"name":"Test User","email":"test.user@example.com","password":"dummy-test-value"}'
    curl -s -o /dev/null -w 'POST %{http_code}\n' -H 'Content-Type: application/json' \
      -H 'Origin: http://localhost:4200' -d "$body" http://127.0.0.1:8080/api/users
    cnt=$(curl -s http://127.0.0.1:8080/api/users | grep -o '"email":"test.user@example.com"' | wc -l)
    [[ $cnt -ge 1 ]]; record $? "user saved in PostgreSQL and read back ($cnt)"
    cors=$(curl -s -o /dev/null -D - -X OPTIONS http://127.0.0.1:8080/api/users \
      -H 'Origin: http://localhost:4200' -H 'Access-Control-Request-Method: POST' | grep -i '^access-control-allow-origin' | tr -d '\r')
    [[ -n "$cors" ]]; record $? "CORS preflight from http://localhost:4200: ${cors:-none}"
    fe=$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:4200/)
    title=$(curl -s http://127.0.0.1:4200/ | grep -o '<title>[^<]*</title>')
    [[ "$fe" == "200" ]]; record $? "frontend http://127.0.0.1:4200/ returns $fe $title"
    pw_vars=$(dc exec -T spring-backend env | grep -ci password || true)
    [[ "$pw_vars" == "0" ]]; record $? "no variable with 'password' in the backend environment ($pw_vars found)"
    echo "Note: the database user appuser and its random password exist only in this stack's"
    echo "secret file, so a working database connection shows that the secret was used."
    dc logs spring-backend 2>&1 | grep -E 'Started .* in|HikariPool-1 - Start completed' | sed 's/^.*| //' | cut -c1-160
    dc down -v; record $? "compose down"
    rm -f docker/compose/secrets/db_password.txt
  } 2>&1 | tee "$R/docker-live.log"
  grep -q 'RESULT: FAIL' "$R/docker-live.log" && status=1
fi

echo; echo "Overall: $([[ $status -eq 0 ]] && echo PASS || echo FAIL)"
exit $status
