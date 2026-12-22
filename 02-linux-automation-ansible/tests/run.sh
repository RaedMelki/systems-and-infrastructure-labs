#!/usr/bin/env bash
# Builds two Ubuntu 24.04 test targets in Docker, runs lint, syntax checks and
# every playbook twice (the second run must report changed=0), then checks the
# results from outside. Logs go to tests/results/.
#
# Requirements: Docker (privileged containers, for systemd), ansible-core,
# ansible-lint, ssh, curl.
# Optional environment: APT_HTTPS_PROXY and EXTRA_CA_FILE when apt inside the
# containers must go through a TLS-inspecting proxy.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
project="$(dirname "$here")"
work="$here/.work"            # git-ignored: throwaway SSH key and inventory
results="$here/results"
image="lab-ansible-target:24.04"
network="lab-ansible-net"
targets=(client1 client2)

mkdir -p "$work" "$results"
rm -f "$results"/lynis-*.log
if [[ -n "${EXTRA_CA_FILE:-}" ]]; then cp "$EXTRA_CA_FILE" "$here/extra-ca.crt"; else : > "$here/extra-ca.crt"; fi

cleanup() {
  if [[ -n "${KEEP_TARGETS:-}" ]]; then rm -f "$here/extra-ca.crt"; return; fi   # debugging: keep the containers
  for t in "${targets[@]}"; do docker rm -f "lab-$t" >/dev/null 2>&1 || true; done
  docker network rm "$network" >/dev/null 2>&1 || true
  rm -f "$here/extra-ca.crt"
}
trap cleanup EXIT

log() { printf '\n=== %s ===\n' "$*"; }

log "Build test image"
docker build -q --build-arg "APT_HTTPS_PROXY=${APT_HTTPS_PROXY:-}" -t "$image" "$here" >/dev/null

log "Throwaway SSH key for this run only"
rm -f "$work/id_ed25519" "$work/id_ed25519.pub"
ssh-keygen -q -t ed25519 -N '' -C 'ansible-lab-test' -f "$work/id_ed25519"

docker network create "$network" >/dev/null
: > "$work/test.ini"
echo "[clients]" >> "$work/test.ini"
port=2221
for t in "${targets[@]}"; do
  docker run -d --name "lab-$t" --hostname "$t" --privileged --cgroupns=host \
    -v /sys/fs/cgroup:/sys/fs/cgroup:rw --network "$network" \
    -p "127.0.0.1:$port:22" "$image" >/dev/null
  echo "$t ansible_host=127.0.0.1 ansible_port=$port ansible_user=labadmin" >> "$work/test.ini"
  port=$((port + 1))
done

log "Install the public key and wait for SSH"
for t in "${targets[@]}"; do
  for _ in $(seq 1 30); do docker exec "lab-$t" systemctl is-active -q ssh && break; sleep 1; done
  docker exec -i "lab-$t" bash -c 'cat > /home/labadmin/.ssh/authorized_keys && chown labadmin: /home/labadmin/.ssh/authorized_keys && chmod 600 /home/labadmin/.ssh/authorized_keys' < "$work/id_ed25519.pub"
done
rm -f "$work/known_hosts"
for p in 2221 2222; do ssh-keyscan -p "$p" 127.0.0.1 2>/dev/null >> "$work/known_hosts"; done

export ANSIBLE_CONFIG="$project/ansible.cfg"
export ANSIBLE_PRIVATE_KEY_FILE="$work/id_ed25519"
export ANSIBLE_SSH_ARGS="-o UserKnownHostsFile=$work/known_hosts -o ControlMaster=auto -o ControlPersist=60s"
inv=(-i "$work/test.ini")

cd "$project"
log "yamllint"
yamllint -s . 2>&1 | tee "$results/yamllint.log"
log "ansible-lint (production profile)"
ansible-lint --offline --profile production playbooks/ 2>&1 | tee "$results/ansible-lint.log"
log "ansible-lint on the original playbook (informational, not fixed on purpose)"
ansible-lint --offline playbooks/original/install_apache.yml > "$results/ansible-lint-original.log" 2>&1 || true
log "Syntax check"
ansible-playbook "${inv[@]}" --syntax-check playbooks/original/install_apache.yml playbooks/site.yml 2>&1 | tee "$results/syntax-check.log"
log "Connectivity (ansible clients -m ping), as in the lab"
ansible "${inv[@]}" clients -m ping 2>&1 | tee "$results/ping.log"

log "Original playbook, unchanged"
ansible-playbook "${inv[@]}" playbooks/original/install_apache.yml 2>&1 | tee "$results/run-original.log"
lynis_score() {  # $1 = target, $2 = label; report and its warnings/suggestions saved, index printed
  docker exec "lab-$1" lynis audit system --quick --no-colors 2>&1 | sed 's/\x1b\[[0-9;]*[A-Za-z]//g' > "$results/lynis-$2-$1.log" || true
  docker exec "lab-$1" grep -E '^(warning|suggestion)\[\]=' /var/log/lynis-report.dat > "$results/lynis-$2-$1-findings.txt" || true
  sed -n 's/.*Hardening index : \([0-9]*\).*/\1/p' "$results/lynis-$2-$1.log"
}
log "Lynis audit before hardening (Apache installed by the original playbook)"
for t in "${targets[@]}"; do
  docker exec "lab-$t" bash -c 'DEBIAN_FRONTEND=noninteractive apt-get install -y -qq lynis >/dev/null 2>&1'   # audit tool, test only
  echo "$t hardening index before: $(lynis_score "$t" before)" | tee -a "$results/lynis-summary.log"
done

log "All maintained playbooks, first run"
ansible-playbook "${inv[@]}" playbooks/site.yml 2>&1 | tee "$results/run-1.log"
log "Idempotency: second run of the configuration playbooks must change nothing"
ansible-playbook "${inv[@]}" playbooks/install_apache.yml playbooks/users_groups.yml playbooks/apache_https.yml playbooks/linux_hardening.yml 2>&1 | tee "$results/run-2-idempotency.log"
if grep -E 'changed=[1-9]' "$results/run-2-idempotency.log" >/dev/null; then
  echo "IDEMPOTENCY FAILED"; exit 1
fi

log "Checks from outside the playbooks"
{
  for t in "${targets[@]}"; do
    echo "--- $t"
    docker exec "lab-$t" systemctl is-active apache2 mysql
    docker exec "lab-$t" systemctl is-enabled apache2
    docker exec "lab-$t" id etudiant1; docker exec "lab-$t" id etudiant3
    docker exec "lab-$t" stat -c '%A %U:%G %n' /srv/reseau /srv/systeme /home/etudiant1
    echo "etudiant1 -> /srv/reseau (expect allowed):"
    docker exec "lab-$t" sudo -u etudiant1 touch /srv/reseau/ok && echo allowed
    echo "etudiant1 -> /srv/systeme (expect denied):"
    if docker exec "lab-$t" sudo -u etudiant1 ls /srv/systeme 2>/dev/null; then echo "UNEXPECTED: allowed"; exit 1; else echo denied; fi
    echo "HTTP on :80 redirects to HTTPS:"
    docker exec "lab-$t" curl -s -o /dev/null -w '%{http_code} -> %{redirect_url}\n' -H 'Host: myapp.lab' http://127.0.0.1/
    echo "HTTPS page (self-signed certificate pinned with --cacert):"
    docker exec "lab-$t" curl -s --cacert /etc/ssl/myapp/myapp.lab.crt --resolve myapp.lab:443:127.0.0.1 https://myapp.lab/ | grep -o '<h1>.*</h1>'
    docker exec "lab-$t" bash -c 'echo | openssl s_client -connect 127.0.0.1:443 -servername myapp.lab 2>/dev/null | grep -E "^(Protocol|    Protocol|New, )"' || true
    echo "MySQL rows after restore:"
    docker exec "lab-$t" mysql -N -B -e 'SELECT COUNT(*) FROM students_db.etudiants;'
  done
} 2>&1 | tee "$results/checks.log"

log "Hardening checks"
{
  for t in "${targets[@]}"; do
    echo "--- $t"
    echo "Effective SSH settings:"
    docker exec "lab-$t" sshd -T | grep -E '^(permitrootlogin|passwordauthentication|kbdinteractiveauthentication|maxauthtries|x11forwarding|allowtcpforwarding) '
    echo "Password login offered by the server (expect: publickey only):"
    out=$(ssh -p "$(grep "^$t " "$work/test.ini" | sed 's/.*ansible_port=\([0-9]*\).*/\1/')" -o UserKnownHostsFile="$work/known_hosts" \
      -o BatchMode=yes -o PreferredAuthentications=password,keyboard-interactive -o PubkeyAuthentication=no labadmin@127.0.0.1 true 2>&1 || true)
    echo "$out" | grep -o 'Permission denied ([a-z,-]*)'
    [[ "$out" == *"Permission denied (publickey)"* ]] || { echo "UNEXPECTED: password methods offered"; exit 1; }
    echo "Firewall and services:"
    docker exec "lab-$t" systemctl is-active nftables fail2ban
    docker exec "lab-$t" fail2ban-client status sshd | grep -E 'Status|Journal|Currently'
    docker exec "lab-$t" sysctl net.ipv4.conf.all.accept_redirects net.ipv4.conf.all.rp_filter net.ipv4.tcp_syncookies
  done
  ip1=$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' lab-client1)
  echo "--- firewall from the network: client2 -> client1 ($ip1)"
  docker exec -d lab-client1 python3 -m http.server 9999 --bind 0.0.0.0
  sleep 1
  echo -n "port 443 (allowed): "; docker exec lab-client2 curl -sk -o /dev/null -w '%{http_code}\n' --max-time 5 "https://$ip1/"
  echo -n "port 9999, service listening but not allowed (expect blocked): "
  if docker exec lab-client2 curl -s -o /dev/null --max-time 5 "http://$ip1:9999/"; then echo "UNEXPECTED: reachable"; exit 1; else echo "blocked"; fi
  docker exec lab-client1 curl -s -o /dev/null -w 'same port from localhost: %{http_code}\n' http://127.0.0.1:9999/
  docker exec lab-client1 pkill -f 'http.server 9999' || true

  echo "--- fail2ban: 6 logins with an unknown key from client2"
  docker exec lab-client2 bash -c "rm -f /tmp/k; ssh-keygen -q -t ed25519 -N '' -f /tmp/k
    for i in 1 2 3 4 5 6; do ssh -i /tmp/k -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
      -o ConnectTimeout=3 labadmin@$ip1 true 2>/dev/null; done; rm -f /tmp/k /tmp/k.pub" || true
  sleep 3
  ip2=$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' lab-client2)
  docker exec lab-client1 fail2ban-client status sshd | grep -E 'Total failed|Banned IP'
  docker exec lab-client1 fail2ban-client status sshd | grep -q "$ip2" || { echo "UNEXPECTED: $ip2 not banned"; exit 1; }
  echo -n "SSH from client2 after the ban (expect refused): "
  if docker exec lab-client2 bash -c "echo | timeout 5 bash -c '</dev/tcp/$ip1/22'" 2>/dev/null; then echo "UNEXPECTED: open"; exit 1; else echo "refused"; fi
  echo "Control node still reaches client1 (it is in ignoreip):"
  ansible "${inv[@]}" client1 -m ping -o
  docker exec lab-client1 grep '^ignoreip' /etc/fail2ban/jail.local
  docker exec lab-client1 fail2ban-client set sshd unbanip "$ip2" >/dev/null
} 2>&1 | tee "$results/hardening-checks.log"

log "Lynis audit after hardening"
for t in "${targets[@]}"; do
  echo "$t hardening index after: $(lynis_score "$t" after)" | tee -a "$results/lynis-summary.log"
done

log "All tests passed"
