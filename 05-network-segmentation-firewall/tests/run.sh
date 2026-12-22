#!/usr/bin/env bash
# "[[ test ]]; record $? ..." checks the test just run, on purpose (SC2319).
# shellcheck disable=SC2319
# Test runner for Project 5. Output is saved in tests/results/.
# Static: shellcheck, docker compose config, nft syntax check of the ruleset.
# Live:   starts the lab, checks DHCP, runs every flow in tests/policy.tsv, checks NAT,
#         the drop counters and that reloading the ruleset is idempotent, then stops it.
# Optional build settings: APT_HTTPS_PROXY, EXTRA_CA_FILE. KEEP=1 leaves the lab running.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
R=tests/results; mkdir -p "$R"
status=0
step() { echo; echo "===== $* ====="; }
record() { if [[ $1 -eq 0 ]]; then echo "RESULT: PASS ($2)"; else echo "RESULT: FAIL ($2)"; fi; }
dc() { docker compose "$@"; }
x() { local s=$1; shift; dc exec -T "$s" "$@" </dev/null; }

{
  step "static checks"
  shellcheck firewall/entrypoint.sh hosts/host-init.sh tests/run.sh; record $? shellcheck
  dc config --quiet; record $? "docker compose config"

  step "build image"
  : > image/extra-ca.crt; [[ -n "${EXTRA_CA_FILE:-}" ]] && cp "$EXTRA_CA_FILE" image/extra-ca.crt
  dc build --build-arg APT_HTTPS_PROXY="${APT_HTTPS_PROXY:-}" -q; record $? "image build"
  : > image/extra-ca.crt

  docker run --rm --cap-add NET_ADMIN -v "$PWD/firewall:/etc/lab:ro" lab-net:24.04 nft -c -f /etc/lab/nftables.nft
  record $? "nft -c (ruleset syntax and semantics)"

  step "start the lab"
  dc down -t 1 >/dev/null 2>&1
  dc up -d --wait --wait-timeout 90 >/dev/null 2>&1; record $? "all containers up"
  for _ in $(seq 1 30); do x lan-client true 2>/dev/null && dc logs lan-client | grep -q 'host ready' && break; sleep 2; done
  dc logs firewall | grep -E 'interface|ruleset|ready' | sed 's/^firewall-1 *| //'

  step "DHCP on the LAN"
  dc logs lan-client | grep -E 'DHCPACK|bound to' | sed 's/^lan-client-1 *| //'
  LAN_IP=$(x lan-client ip -4 -o addr show | awk '$2!="lo"{print $4}' | cut -d/ -f1)
  [[ "$LAN_IP" =~ ^10\.20\.10\.(1[0-4][0-9]|150)$ ]]; record $? "lan-client got $LAN_IP from the pool .100-.150"
  gw=$(x lan-client ip route show default | awk '{print $3}')
  [[ "$gw" == 10.20.10.1 ]]; record $? "default gateway from DHCP is the firewall ($gw)"

  step "policy matrix (tests/policy.tsv)"
  printf '%-3s %-14s %-16s %-7s %-6s %-6s %s\n' ID FROM TO CHECK EXPECT GOT RESULT
  while IFS=$'\t' read -r id from to check expect why; do
    [[ -z "$id" || "$id" == \#* ]] && continue
    [[ "$to" == @lan-client ]] && to=$LAN_IP
    case "$check" in
      tcp/*) x "$from" nc -z -w 3 "$to" "${check#tcp/}" >/dev/null 2>&1 ;;
      icmp)  x "$from" ping -c 1 -W 2 "$to" >/dev/null 2>&1 ;;
      dns)   [[ "$(x "$from" dig +short +time=2 +tries=1 @10.20.10.1 "$to")" == 10.20.20.10 ]] ;;
    esac
    rc=$?; got=$([[ $rc -eq 0 ]] && echo allow || echo deny)
    res=$([[ "$got" == "$expect" ]] && echo PASS || echo FAIL)
    [[ "$res" == FAIL ]] && status=1
    printf '%-3s %-14s %-16s %-7s %-6s %-6s %s  # %s\n' "$id" "$from" "$to" "$check" "$expect" "$got" "$res" "$why"
  done < tests/policy.tsv
  [[ $status -eq 0 ]]; record $? "every flow behaves as expected"

  step "NAT"
  body=$(x internet-host curl -s -m 3 http://203.0.113.2/)
  [[ "$body" == *"DMZ web server"* ]]; record $? "internet -> 203.0.113.2:80 reaches the DMZ web server: $(echo "$body" | sed 's/<[^>]*>/ /g' | xargs)"
  x lan-client curl -s -o /dev/null -m 3 http://203.0.113.10/
  src=$(x internet-host tail -1 /var/log/nginx/access.log | awk '{print $1}')
  [[ "$src" == 203.0.113.2 ]]; record $? "LAN traffic leaves with the firewall's address (internet host saw $src)"

  step "firewall counters"
  x firewall nft list counters | grep -A1 -E 'counter (dmz_to_lan_blocked|wan_to_dmz_web|drop_forward|drop_input)' | grep -vE '^--$' | paste - - | sed -E 's/\s+/ /g'
  blocked=$(x firewall nft list counter inet filter dmz_to_lan_blocked | grep -oE 'packets [0-9]+' | awk '{print $2}')
  [[ "${blocked:-0}" -gt 0 ]]; record $? "DMZ -> LAN attempts were counted ($blocked packets)"

  step "negative control: the denies come from the firewall policy"
  x firewall nft insert rule inet filter forward accept
  x dmz-web nc -z -w 3 "$LAN_IP" 22; rc=$?
  [[ $rc -eq 0 ]]; record $? "with an accept-all rule inserted, D1 (DMZ -> LAN SSH) connects"
  x firewall nft -f /etc/lab/nftables.nft
  x dmz-web nc -z -w 3 "$LAN_IP" 22; rc=$?
  [[ $rc -ne 0 ]]; record $? "after reloading the real ruleset, D1 is blocked again"

  step "ruleset reload is idempotent"
  h1=$(x firewall sh -c 'nft list ruleset | grep -v packets | sha256sum')
  x firewall nft -f /etc/lab/nftables.nft
  h2=$(x firewall sh -c 'nft list ruleset | grep -v packets | sha256sum')
  [[ "$h1" == "$h2" ]]; record $? "same ruleset after a second load"
  rules=$(x firewall nft -a list ruleset | grep -c 'handle')
  echo "objects in ruleset (tables, chains, rules, counters): $rules"

  if [[ "${KEEP:-0}" != "1" ]]; then dc down -t 1 >/dev/null 2>&1; record $? "lab stopped"; fi
} 2>&1 | tee "$R/test-run.log"
grep -q 'RESULT: FAIL\| FAIL ' "$R/test-run.log" && status=1
echo; echo "Overall: $([[ $status -eq 0 ]] && echo PASS || echo FAIL)"
exit $status
