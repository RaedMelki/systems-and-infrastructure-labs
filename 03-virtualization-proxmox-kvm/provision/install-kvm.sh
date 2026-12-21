#!/usr/bin/env bash
# STATUS: Reconstructed from the KVM/Vagrant lab report, which ran these steps by hand:
#   sudo apt update
#   sudo apt install -y qemu-kvm libvirt-daemon-system libvirt-clients virtinst virt-manager
#   kvm-ok ; virsh list --all
# Changes: no virt-manager (a desktop GUI, not needed on a server), cpu-checker added
# (it provides kvm-ok), the vagrant user is added to the libvirt group, and the script
# reports clearly whether hardware virtualization is available.
# Exit codes: 0 = installed and KVM usable, 0 with a warning when REQUIRE_KVM=0 and KVM
# is not usable, 3 = KVM not usable and REQUIRE_KVM=1.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
REQUIRE_KVM="${REQUIRE_KVM:-0}"
KVM_USER="${KVM_USER:-vagrant}"

apt-get update -q
apt-get install -y -q --no-install-recommends \
  qemu-kvm libvirt-daemon-system libvirt-clients virtinst cpu-checker

if id "$KVM_USER" >/dev/null 2>&1; then
  usermod -aG libvirt,kvm "$KVM_USER"
fi

if command -v systemctl >/dev/null && [[ -d /run/systemd/system ]]; then
  systemctl enable --now libvirtd
  systemctl is-active --quiet libvirtd && echo "libvirtd: active"
fi

virsh --connect qemu:///system list --all || true

if kvm-ok; then
  echo "KVM acceleration: available"
else
  echo "WARNING: KVM acceleration is NOT available in this machine."
  echo "         Enable nested virtualization on the hypervisor (VirtualBox: --nested-hw-virt on;"
  echo "         VMware: 'Virtualize Intel VT-x/EPT or AMD-V/RVI')."
  if [[ "$REQUIRE_KVM" == "1" ]]; then exit 3; fi
fi
exit 0
