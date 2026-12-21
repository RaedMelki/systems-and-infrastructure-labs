# Runbook: 2-node Proxmox VE cluster with NFS shared storage

**Status: Documented / Reconstructed.** Steps of the Proxmox lab (Proxmox VE 9.0.3 in
VMware Workstation, nodes `pve` and `pve2`), written as commands. Steps marked
**not reached in the lab** were attempted but not completed; see the project README.

## 0. Prerequisite: nested virtualization

Proxmox VE runs VMs with KVM. When Proxmox itself runs in a VM, the outer hypervisor
must pass hardware virtualization through:

- VMware Workstation: VM settings → Processors → **Virtualize Intel VT-x/EPT or AMD-V/RVI**.
  In the lab this produced *"Virtualized AMD-V/RVI is not supported on this platform"*
  (screenshot 05), so the VMs inside Proxmox could not start (screenshot 06).
- Check from the Proxmox node: `grep -cE 'vmx|svm' /proc/cpuinfo` must be greater than 0,
  and `ls /dev/kvm` must exist.

## 1. Create the cluster (on pve)

```bash
pvecm create lab-cluster
pvecm status
```

## 2. Join the second node (on pve2) — not shown completed in the lab

```bash
pvecm add <pve-ip>          # asks for pve's root password, or use --use_ssh
pvecm nodes                 # expected: 2 nodes
pvecm status                # expected: Quorate: Yes, Expected votes: 2
```

A 2-node cluster loses quorum when one node is down. For a lab, add a QDevice on a
third machine (`pvecm qdevice setup <ip>`) or accept it.

## 3. NFS export and Proxmox storage

```bash
# on the NFS server (in the lab: the pve node itself)
ALLOWED_CLIENTS="<pve-ip> <pve2-ip>" NO_ROOT_SQUASH=1 ./setup-nfs-export.sh
# on one Proxmox node
NFS_SERVER=<nfs-ip> ./add-nfs-storage.sh
pvesm status                # vsan-nfs: active, shared
```

## 4. Test VM and live migration — not reached in the lab

```bash
qm create 101 --name test-vm --memory 512 --cores 1 --net0 virtio,bridge=vmbr0 \
  --scsi0 vsan-nfs:4 --ostype l26
qm start 101                 # failed in the lab: KVM virtualisation not available
qm migrate 101 pve2 --online
qm status 101                # on pve2: running
```

## Rollback

```bash
qm stop 101 && qm destroy 101
pvesm remove vsan-nfs
# removing a node from a cluster: run on the remaining node
pvecm delnode pve2
```
