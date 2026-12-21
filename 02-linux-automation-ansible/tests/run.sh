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
if [[ -n "${EXTRA_CA_FILE:-}" ]]; then cp "$EXTRA_CA_FILE" "$here/extra-ca.crt"; else : > "$here/extra-ca.crt"; fi

cleanup() {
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
log "All maintained playbooks, first run"
ansible-playbook "${inv[@]}" playbooks/site.yml 2>&1 | tee "$results/run-1.log"
log "Idempotency: second run of the configuration playbooks must change nothing"
ansible-playbook "${inv[@]}" playbooks/install_apache.yml playbooks/users_groups.yml playbooks/apache_https.yml 2>&1 | tee "$results/run-2-idempotency.log"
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

log "All tests passed"
