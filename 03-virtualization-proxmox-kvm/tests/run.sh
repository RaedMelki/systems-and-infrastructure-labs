#!/usr/bin/env bash
# "[[ test ]]; record $? ..." checks the test just run, on purpose (SC2319).
# shellcheck disable=SC2319
# Test runner for Project 3. Output is saved in tests/results/.
# Static: shellcheck, Ruby syntax and `vagrant validate` for both Vagrantfiles, and a
#         checksum that proves the original Vagrantfile is unchanged.
# Live (DOCKER=1): runs the provisioning scripts in Ubuntu 20.04 containers that stand in
#         for the focal64 VMs: KVM install, SSH trust node1 -> node2 with a real SSH
#         login, and the hardened NFS export script.
# Optional build settings: APT_HTTPS_PROXY, EXTRA_CA_FILE.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
R=tests/results; mkdir -p "$R"
ORIGINAL_SHA256=7a104cd32446095ccc178055546f3d882826dfe8a4173c8ed8f08eb287c42c45
status=0
step() { echo; echo "===== $* ====="; }
record() { if [[ $1 -eq 0 ]]; then echo "RESULT: PASS ($2)"; else echo "RESULT: FAIL ($2)"; fi; }

{
  step "shellcheck"
  shellcheck provision/*.sh proxmox/*.sh tests/run.sh; record $? shellcheck
  step "original Vagrantfile unchanged (sha256)"
  echo "$ORIGINAL_SHA256  vagrant/Vagrantfile" | sha256sum -c -; record $? "checksum"
  step "ruby -c"
  for f in vagrant/Vagrantfile vagrant/Vagrantfile.provisioned; do ruby -c "$f"; record $? "ruby -c $f"; done
  step "vagrant validate"
  vagrant --version
  (cd vagrant && vagrant validate --ignore-provider); record $? "vagrant validate Vagrantfile"
  (cd vagrant && VAGRANT_VAGRANTFILE=Vagrantfile.provisioned vagrant validate --ignore-provider); record $? "vagrant validate Vagrantfile.provisioned"
} 2>&1 | tee "$R/static.log"
grep -q 'RESULT: FAIL' "$R/static.log" && status=1

if [[ "${DOCKER:-0}" == "1" ]]; then
  {
    IMG=lab-focal-test
    : > tests/extra-ca.crt; [[ -n "${EXTRA_CA_FILE:-}" ]] && cp "$EXTRA_CA_FILE" tests/extra-ca.crt
    step "build test image (ubuntu:20.04 + vagrant user)"
    docker build -q -t "$IMG" --build-arg APT_HTTPS_PROXY="${APT_HTTPS_PROXY:-}" tests >/dev/null; record $? "image build"
    net=lab3net; docker network create "$net" >/dev/null 2>&1 || true
    share=$(mktemp -d); chmod 777 "$share"
    run() { docker run -d --name "$1" --hostname "$1" --network "$net" -v "$PWD:/lab:ro" -v "$share:/vagrant" "$IMG" >/dev/null; }
    for n in t-node1 t-node2 t-storage; do docker rm -f "$n" >/dev/null 2>&1; run "$n"; done

    step "install-kvm.sh on node1 (Ubuntu 20.04 container, no /dev/kvm)"
    docker exec t-node1 bash /lab/provision/install-kvm.sh > "$R/.kvm.out" 2>&1; rc=$?
    grep -E 'kvm-ok|KVM|INFO|WARNING|libvirtd|Id +Name' "$R/.kvm.out"; rm -f "$R/.kvm.out"
    [[ $rc -eq 0 ]]; record $? "install-kvm.sh exit $rc with REQUIRE_KVM=0"
    docker exec t-node1 bash -c 'dpkg -l qemu-kvm libvirt-daemon-system libvirt-clients virtinst cpu-checker | awk "/^ii/ {print \$2, \$3}"'
    docker exec t-node1 bash -c 'id -nG vagrant | tr " " "\n" | grep -E "^(libvirt|kvm)$" | wc -l' | grep -qx 2; record $? "vagrant user in libvirt and kvm groups"
    docker exec -e REQUIRE_KVM=1 t-node1 bash /lab/provision/install-kvm.sh >/dev/null 2>&1; rc=$?
    [[ $rc -eq 3 ]]; record $? "REQUIRE_KVM=1 fails with exit 3 when KVM is not available (got $rc)"

    step "setup-ssh-trust.sh: node1 key -> node2, then a real SSH login"
    docker exec -u vagrant -e SHARE_DIR=/vagrant/.ssh-share t-node1 bash /lab/provision/setup-ssh-trust.sh node1; record $? "node1 role"
    docker exec -u vagrant -e SHARE_DIR=/vagrant/.ssh-share t-node2 bash /lab/provision/setup-ssh-trust.sh node2; record $? "node2 role"
    docker exec -u vagrant -e SHARE_DIR=/vagrant/.ssh-share t-node2 bash /lab/provision/setup-ssh-trust.sh node2 | grep -q 'already'; record $? "node2 role is idempotent"
    docker exec t-node2 bash -c 'stat -c "%a %n" /home/vagrant/.ssh /home/vagrant/.ssh/authorized_keys'
    files=$(find "$share/.ssh-share" -type f -printf '%f ')
    [[ "$files" == "node1.pub " ]]; record $? "only the public key is in the shared folder: $files"
    docker exec t-node2 /usr/sbin/sshd
    out=$(docker exec -u vagrant t-node1 ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new t-node2 'hostname' 2>&1); rc=$?
    echo "ssh node1 -> node2: $out"
    [[ $rc -eq 0 && "$out" == *t-node2* ]]; record $? "passwordless SSH node1 -> node2"

    step "setup-nfs-export.sh on storage"
    docker exec t-storage bash -c 'ALLOWED_CLIENTS="192.168.56.0/24" bash /lab/proxmox/setup-nfs-export.sh' >/dev/null 2>&1; rc=$?
    [[ $rc -eq 2 ]]; record $? "a subnet is refused (exit $rc)"
    docker exec t-storage bash -c 'ALLOWED_CLIENTS="192.168.56.101 192.168.56.102" bash /lab/proxmox/setup-nfs-export.sh' > "$R/.nfs.out" 2>&1; rc=$?
    grep -E 'Export line|exportfs|nfs' "$R/.nfs.out" | tail -5; rm -f "$R/.nfs.out"
    echo "INFO: full run exit code $rc (127 = systemctl is not available in a plain container)"
    docker exec t-storage bash -c 'dpkg -l nfs-kernel-server | awk "/^ii/ {print \$2, \$3}"'
    docker exec t-storage bash -c 'ALLOWED_CLIENTS="192.168.56.101 192.168.56.102" SKIP_SERVICE=1 bash /lab/proxmox/setup-nfs-export.sh'; record $? "export configured"
    docker exec t-storage bash -c 'ALLOWED_CLIENTS="192.168.56.101 192.168.56.102" SKIP_SERVICE=1 bash /lab/proxmox/setup-nfs-export.sh' >/dev/null
    docker exec t-storage cat /etc/exports | grep -v '^#'
    n=$(docker exec t-storage grep -c '^/mnt/vsan ' /etc/exports); [[ $n -eq 1 ]]; record $? "idempotent: $n line for /mnt/vsan after 2 runs"
    perm=$(docker exec t-storage stat -c '%a %U:%G' /mnt/vsan); [[ "$perm" == "750 root:root" ]]; record $? "directory is $perm (lab: 777 nobody:nogroup)"
    docker exec t-storage grep -q 'root_squash' /etc/exports && ! docker exec t-storage grep -q 'no_root_squash' /etc/exports; record $? "root_squash by default"
    docker exec t-storage exportfs -ra 2>&1 | head -3
    echo "INFO: exportfs -ra cannot load the export into the kernel here (no NFS server in a"
    echo "      container without the nfsd module), so the share was not mounted from a client."
    docker exec t-storage exportfs -v 2>&1 | tee "$R/.exp.out"
    n=$(grep -c 'root_squash' "$R/.exp.out"); rm -f "$R/.exp.out"
    [[ $n -eq 2 ]]; record $? "exportfs parses the file: 2 client entries with root_squash"

    for n in t-node1 t-node2 t-storage; do docker rm -f "$n" >/dev/null; done
    docker network rm "$net" >/dev/null
    rm -rf "$share"; : > tests/extra-ca.crt
  } 2>&1 | tee "$R/docker-live.log"
  grep -q 'RESULT: FAIL' "$R/docker-live.log" && status=1
fi

echo; echo "Overall: $([[ $status -eq 0 ]] && echo PASS || echo FAIL)"
exit $status
