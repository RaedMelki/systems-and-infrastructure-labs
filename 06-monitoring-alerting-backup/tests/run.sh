#!/usr/bin/env bash
# Test runner for Project 6. Output is saved in tests/results/.
# Static: promtool (config, rules, rule unit tests), amtool, Loki config check, Alloy
#         syntax, dashboard JSON, shellcheck, docker compose config.
# Live:   starts the stack, checks every scrape target, runs a backup and a restore test,
#         simulates an SSH brute force (synthetic, inside the lab network), stops a service
#         to trigger a probe alert, checks delivery to the webhook, takes a Grafana screenshot.
# Optional build settings: APT_HTTPS_PROXY, EXTRA_CA_FILE. KEEP=1 leaves the stack running.
# Conditions are passed to wait_for as strings and evaluated later, and some single-quoted
# strings are scripts for containers, and "[[ test ]]; record $?" is intended: SC2016,
# SC2317/SC2329 (indirect calls) and SC2319 do not apply.
# shellcheck disable=SC2016,SC2317,SC2319,SC2329
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
R=tests/results; mkdir -p "$R"
status=0
step() { echo; echo "===== $* ====="; }
record() { if [[ $1 -eq 0 ]]; then echo "RESULT: PASS ($2)"; else echo "RESULT: FAIL ($2)"; fi; }
dc() { docker compose "$@"; }
QFROM=web
q() { dc exec -T "$QFROM" curl -s "$@" </dev/null; }     # HTTP from inside the lab network
prom() { q "http://prometheus:9090/api/v1/query" --data-urlencode "query=$1" -G; }
alerts() { q http://alertmanager:9093/api/v2/alerts | python3 -c 'import json,sys; print("\n".join(sorted(a["labels"]["alertname"]+" "+a["status"]["state"] for a in json.load(sys.stdin))))'; }
wait_for() { local what=$1 cmd=$2 n=$3; for _ in $(seq 1 "$n"); do eval "$cmd" >/dev/null 2>&1 && return 0; sleep 5; done; echo "timeout waiting for $what"; return 1; }

{
  step "static checks"
  docker run --rm -v "$PWD:/w:ro" -w /w --entrypoint promtool prom/prometheus:v3.17.0 check config prometheus/prometheus.yml 2>&1 | grep -vi 'checking' | sed 's/^/  /'
  docker run --rm -v "$PWD/prometheus:/etc/prometheus:ro" --entrypoint promtool prom/prometheus:v3.17.0 check config /etc/prometheus/prometheus.yml >/dev/null 2>&1; record $? "promtool check config"
  docker run --rm -v "$PWD:/w:ro" -w /w --entrypoint promtool prom/prometheus:v3.17.0 check rules prometheus/rules/alerts.yml; record $? "promtool check rules"
  docker run --rm -v "$PWD:/w:ro" -w /w/prometheus/tests --entrypoint promtool prom/prometheus:v3.17.0 test rules alerts.test.yml; record $? "promtool test rules (alert unit tests)"
  docker run --rm -v "$PWD:/w:ro" -w /w --entrypoint amtool prom/alertmanager:v0.35.1 check-config alertmanager/alertmanager.yml >/dev/null; record $? "amtool check-config"
  docker run --rm -v "$PWD/loki:/etc/loki:ro" grafana/loki:3.6.24 -config.file=/etc/loki/loki.yml -verify-config >/dev/null 2>&1; record $? "loki -verify-config"
  docker run --rm -v "$PWD/alloy:/a:ro" grafana/alloy:v1.23.0 fmt /a/config.alloy >/dev/null; record $? "alloy fmt (syntax)"
  python3 -m json.tool grafana/dashboards/infrastructure.json >/dev/null; record $? "dashboard JSON"
  shellcheck init-secrets.sh tests/run.sh && shellcheck -s sh backup/*.sh; record $? shellcheck
  [[ -s secrets/restic_password ]] || ./init-secrets.sh
  dc config --quiet; record $? "docker compose config"

  step "start the stack"
  : > image/extra-ca.crt; [[ -n "${EXTRA_CA_FILE:-}" ]] && cp "$EXTRA_CA_FILE" image/extra-ca.crt
  dc build -q --build-arg APT_HTTPS_PROXY="${APT_HTTPS_PROXY:-}"; : > image/extra-ca.crt
  dc down -v -t 1 >/dev/null 2>&1
  dc up -d --wait --wait-timeout 180 >/dev/null 2>&1; record $? "containers up"
  wait_for "Loki ready" 'q http://loki:3100/ready | grep -q "^ready"' 24; record $? "Loki ready"
  wait_for "all targets up" '[[ $(prom "count(up == 1)" | grep -o "\"[0-9]*\"\]" | tr -dc 0-9) -ge 8 ]]' 24
  q 'http://prometheus:9090/api/v1/targets?state=active' | python3 -c 'import json,sys;[print("  %-14s %-22s %s" % (t["labels"]["job"],t["labels"]["instance"],t["health"])) for t in json.load(sys.stdin)["data"]["activeTargets"]]'
  down=$(prom 'count(up == 0) or vector(0)' | grep -o '"[0-9]*"\]' | tr -dc 0-9)
  [[ "$down" == 0 ]]; record $? "8 scrape targets up, $down down"

  step "backup alert before any backup"
  wait_for "BackupNeverSucceeded" 'alerts | grep -q "BackupNeverSucceeded active"' 24; record $? "BackupNeverSucceeded fires while no backup exists"

  step "backup and restore test (synthetic data)"
  dc run --rm -T backup /backup/make-sample-data.sh /data </dev/null 2>/dev/null | tail -1
  dc run --rm -T backup /backup/backup.sh </dev/null 2>/dev/null | tail -1; record "${PIPESTATUS[0]}" "restic backup to the append-only REST server"
  dc run --rm -T backup /backup/backup.sh </dev/null 2>/dev/null | tail -1
  dc run --rm -T backup /backup/restore-test.sh </dev/null 2>/dev/null | tail -1; record "${PIPESTATUS[0]}" "restore test: files identical"
  wait_for "restore metric" '[[ $(prom "backup_restore_test_success" | grep -o "\"[01]\"\]" | tr -dc 01) == 1 ]]' 12; record $? "backup_restore_test_success = 1 in Prometheus"
  wait_for "BackupNeverSucceeded resolved" '! alerts | grep -q "BackupNeverSucceeded active"' 24; record $? "BackupNeverSucceeded resolved after the backup"
  restic_cmd='export RESTIC_REPOSITORY=rest:http://backup-repo:8000/lab RESTIC_PASSWORD_FILE=/run/secrets/restic_password RESTIC_REST_USERNAME=$(cat /run/secrets/rest_user) RESTIC_REST_PASSWORD=$(cat /run/secrets/rest_password);'
  forget=$(dc run --rm -T backup -c "$restic_cmd restic forget --keep-last 1 2>&1" </dev/null 2>/dev/null | grep -E 'Forbidden|removed|failed to remove' | head -2)
  echo "  restic forget --keep-last 1 from the client: $forget"
  snaps=$(dc run --rm -T backup -c "$restic_cmd restic snapshots --json" </dev/null 2>/dev/null | grep -o '"short_id"' | wc -l)
  [[ "$forget" == *"403 Forbidden"* && "$snaps" -eq 2 ]]; record $? "append-only: delete refused (403), still $snaps snapshots"

  step "SSH brute force detection (logs -> Loki -> alert)"
  dc run --rm -T attacker sh -c 'for i in 1 2 3 4 5 6 7 8; do sshpass -p "wrong-$i" ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=3 -o PubkeyAuthentication=no labuser@ssh-server true 2>/dev/null; done; sshpass -p wrong ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o PubkeyAuthentication=no root@ssh-server true 2>/dev/null; true' </dev/null >/dev/null 2>&1
  echo "  sshd log lines with failed passwords: $(dc exec -T ssh-server grep -c 'Failed password' /var/log/lab/sshd.log </dev/null)"
  wait_for "SSHBruteForce" 'alerts | grep -q "SSHBruteForce active"' 24; record $? "SSHBruteForce fires"
  wait_for "SSHRootLoginAttempt" 'alerts | grep -q "SSHRootLoginAttempt active"' 12; record $? "SSHRootLoginAttempt fires"
  wait_for "webhook delivery" 'dc logs alert-sink | grep -q "\"firing\", \"alertname\": \"SSHBruteForce\""' 12; record $? "SSHBruteForce delivered to the webhook receiver"

  step "service outage detection"
  dc stop -t 1 web >/dev/null 2>&1
  QFROM=ssh-server                       # web is stopped: query from another container
  wait_for "ServiceProbeFailed" 'alerts | grep -q "ServiceProbeFailed active"' 24; record $? "ServiceProbeFailed fires when the web service stops"
  dc start web >/dev/null 2>&1
  wait_for "probe recovered" '! alerts | grep -q "ServiceProbeFailed active"' 24; record $? "ServiceProbeFailed resolves after restart"
  wait_for "resolved notification" 'dc logs alert-sink | grep -q "\"resolved\", \"alertname\": \"ServiceProbeFailed\""' 12; record $? "resolved notification delivered"
  QFROM=web

  step "notifications received by the webhook"
  dc logs --no-log-prefix alert-sink | grep '^{' | sed 's/^/  /'

  step "Grafana dashboard screenshot"
  sleep 20
  net=$(docker inspect opslab-grafana-1 --format '{{range $k,$v := .NetworkSettings.Networks}}{{$k}}{{end}}')
  shot=$(mktemp -d); chmod 777 "$shot"            # the browser runs as an unprivileged user
  docker run --rm --network "$net" -v "$shot:/out" zenika/alpine-chrome:124 \
    --no-sandbox --hide-scrollbars --window-size=1600,1250 --virtual-time-budget=25000 \
    --screenshot=/out/grafana-dashboard.png "http://grafana:3000/d/lab-infra/lab-infrastructure-overview?orgId=1&kiosk&from=now-15m&to=now" >/dev/null 2>&1
  [[ -s "$shot/grafana-dashboard.png" ]] && cp "$shot/grafana-dashboard.png" evidence/grafana-dashboard.png; rm -rf "$shot"
  [[ -s evidence/grafana-dashboard.png ]]; record $? "screenshot saved to evidence/grafana-dashboard.png"

  if [[ "${KEEP:-0}" != "1" ]]; then dc down -v -t 1 >/dev/null 2>&1; record $? "stack stopped, volumes removed"; fi
} 2>&1 | tee "$R/test-run.log"
grep -q 'RESULT: FAIL' "$R/test-run.log" && status=1
echo; echo "Overall: $([[ $status -eq 0 ]] && echo PASS || echo FAIL)"
exit $status
