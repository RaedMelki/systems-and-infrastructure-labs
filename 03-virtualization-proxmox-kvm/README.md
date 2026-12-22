# Virtualization: KVM with Vagrant, Proxmox VE and NFS

Two virtualization labs. First, three Ubuntu VMs defined in a Vagrantfile (two KVM
nodes and a storage node) with KVM installed and SSH key trust between the nodes.
Second, Proxmox VE 9.0.3 in VMware Workstation with an NFS share added as shared
storage, a cluster, and a planned VM migration test.

**This project documents a partly failed lab, honestly.** The VMs inside Proxmox never
started because nested AMD-V was not available, so the migration could not be tested.
See [What did not work](#what-did-not-work-in-the-lab).

| | |
|---|---|
| **Source labs** | "Mise en place d'un cluster KVM avec Vagrant" report; Proxmox VE lab report (Oct 2025) |
| **What is original** | `vagrant/Vagrantfile` is the **original file** from my lab folder, copied byte for byte (CRLF line endings kept; SHA-256 `7a104cd3…7c42c45`, checked by the tests). `proxmox/original/nfs-commands.sh` is **transcribed** from a report screenshot |
| **What is reconstructed** | `vagrant/Vagrantfile.provisioned`, `provision/*.sh`, `proxmox/*.sh`: the lab ran these steps by hand; the scripts are new code written in Dec 2026 |
| **Tested** | Static checks, `vagrant validate`, and the provisioning scripts run in Ubuntu 20.04 containers on 21 Dec 2026. No VM was booted (see [Test results](#test-results)) |

## Architecture

```mermaid
flowchart TB
    subgraph laptop["Laptop (Windows)"]
        subgraph vbox["VirtualBox via Vagrant, 192.168.56.0/24"]
            n1["node1 .101<br/>Ubuntu 20.04, 4 GB, 2 vCPU<br/>KVM + libvirt"]
            n2["node2 .102<br/>Ubuntu 20.04, 4 GB, 2 vCPU<br/>KVM + libvirt"]
            st["storage .103<br/>Ubuntu 20.04, 2 GB, 1 vCPU"]
        end
        subgraph vmw["VMware Workstation"]
            pve["pve<br/>Proxmox VE 9.0.3<br/>NFS server /mnt/vsan"]
            pve2["pve2<br/>Proxmox VE 9.0.3"]
        end
    end
    n1 -- "SSH key, no password" --> n2
    pve2 -. "NFS storage vsan-nfs<br/>(pve is the NFS server)" .-> pve
    pve -. "cluster join and migration<br/>(not completed)" .- pve2
```

## What the lab showed (evidence)

| Step in the report | Screenshot |
|---|---|
| `vagrant up` and `vagrant status`: node1, node2 and storage running (VirtualBox, box `ubuntu/focal64` 20240821.0.1) | [01](evidence/01-vagrant-status.png) |
| `ping` from node2 to node1 (192.168.56.101): 3 sent, 3 received | [02](evidence/02-node-ping.png) |
| NFS on `pve`: `/mnt/vsan` created, exported, `exportfs -v` shows the options | [03](evidence/03-nfs-exports.png) |
| Proxmox storage list: `vsan-nfs`, type NFS, shared, Disk image + ISO image | [04](evidence/04-proxmox-storage.png) |
| VMware: "Virtualized AMD-V/RVI is not supported on this platform" | [05](evidence/05-nested-virtualization-warning.png) |
| Proxmox: VM 101 (test.vm) on node `pve`, every start fails with "KVM virtualisation con…" | [06](evidence/06-vm-start-error.png) |

Screenshots are sanitized copies: the Windows user name, the Proxmox network addresses and
host names are masked. The 192.168.56.0/24 range is the default VirtualBox host-only range.

## What did not work in the lab

- **No VM ever ran inside Proxmox.** VMware Workstation reported that virtualized AMD-V/RVI
  is not supported on the host used for the lab, so KVM was not available inside the
  Proxmox VMs. Every start of VM 101 failed (screenshot 06). The message names AMD-V, so
  that host had an AMD CPU. My current laptop has an Intel Core i7-13620H, where the
  VMware option is "Virtualize Intel VT-x/EPT"; on Windows 11 it usually fails while
  Hyper-V or Virtualization-Based Security is on. This has not been retried yet.
- **The cluster join is not shown completed.** The report has "creation of the cluster
  (test)", "creation of the 2nd node" and "connection between the 2 nodes", but the
  Proxmox tree in screenshot 06 shows only node `pve` under "Datacenter (test)".
- **The live migration was not done**, because the test VM could not start.
- **KVM on node1/node2:** the report has the install commands and `kvm-ok`, but the
  result of `kvm-ok` inside the VirtualBox VMs is not in the evidence. Without nested
  virtualization (not set in the original Vagrantfile), KVM would not be usable there either.
- The report text mentions two VMs in the Vagrantfile (node1, node2); the original file
  and screenshot 01 show three (node1, node2, storage). The file in the repo is the
  three-VM version from my lab folder (last modified 31 Jan 2026).

## Files

| File | Status | Purpose |
|---|---|---|
| `vagrant/Vagrantfile` | **Original** | 3 VMs, `ubuntu/focal64`, private network .101 to .103, VirtualBox sizes |
| `vagrant/Vagrantfile.provisioned` | Reconstructed | Same 3 VMs + nested virtualization + provisioning |
| `provision/install-kvm.sh` | Reconstructed | KVM, libvirt, virtinst, `kvm-ok`; clear message and exit code when KVM is not usable |
| `provision/setup-ssh-trust.sh` | Reconstructed | node1 Ed25519 key authorized on node2 (lab: RSA key pasted with nano) |
| `proxmox/original/nfs-commands.sh` | Transcribed | NFS commands typed on `pve` |
| `proxmox/setup-nfs-export.sh` | Reconstructed, hardened | Export to named hosts only, root_squash by default, directory 0750, idempotent |
| `proxmox/add-nfs-storage.sh` | Reconstructed | `pvesm add nfs vsan-nfs`, content images + ISO |
| `proxmox/RUNBOOK.md` | Documented | Cluster, storage, test VM, migration and rollback commands; nested-virtualization prerequisite |
| `tests/run.sh`, `tests/Dockerfile` | New | Test harness; output in `tests/results/` |

### Differences from the lab, on purpose

| In the lab | Reconstructed | Why |
|---|---|---|
| `chmod 777 /mnt/vsan`, owner nobody:nogroup | `0750 root:root` | Nobody else on the server can read or write VM disks |
| Export to a whole /24 with `no_root_squash` | Export to the listed node addresses; `root_squash` unless `NO_ROOT_SQUASH=1` (needed by Proxmox, then limited to the nodes) | Least privilege |
| `echo ... >> /etc/exports` | The line for the directory is replaced, not appended | Running twice does not duplicate the export |
| RSA key copied by hand | Ed25519 key through the Vagrant shared folder; only the public key is shared | Repeatable, modern key type |

## Run it

```bash
cd vagrant
vagrant up                                                   # original file: 3 plain VMs
VAGRANT_VAGRANTFILE=Vagrantfile.provisioned vagrant up       # with KVM, SSH trust and NFS
vagrant ssh node1 -c 'kvm-ok; virsh list --all; ssh node2 hostname'
```

Needs VirtualBox with nested virtualization support on the host CPU, and about 10 GB of RAM.
For Proxmox, follow [proxmox/RUNBOOK.md](proxmox/RUNBOOK.md).

### Expected results

- `vagrant status`: node1, node2, storage `running (virtualbox)`.
- On node1: `kvm-ok` → "KVM acceleration can be used" (only if nested virtualization works), `virsh list --all` runs, `ssh node2 hostname` → `node2` without a password.
- On storage: `exportfs -v` → `/mnt/vsan` exported to .101 and .102 only.

## Test results

Run on 21 Dec 2026 with `DOCKER=1 ./tests/run.sh` (Vagrant 2.4.9, ShellCheck 0.9.0,
Ruby; Ubuntu 20.04 containers in place of the focal64 VMs). Full output: [`tests/results/`](tests/results/).

| Check | Result |
|---|---|
| shellcheck (all scripts) | PASS |
| Original Vagrantfile SHA-256 unchanged | PASS |
| `ruby -c` on both Vagrantfiles | PASS |
| `vagrant validate --ignore-provider` on both Vagrantfiles | PASS |
| `install-kvm.sh`: qemu-kvm 4.2, libvirt 6.0, virtinst 2.2.1, cpu-checker installed; vagrant user in `libvirt` and `kvm` | PASS |
| `install-kvm.sh` reports "KVM acceleration can NOT be used" (no /dev/kvm in the container); exit 0, or exit 3 with `REQUIRE_KVM=1` | PASS |
| `setup-ssh-trust.sh`: node1 key on node2, idempotent, only `node1.pub` shared, real `ssh node1 → node2` without password | PASS |
| `setup-nfs-export.sh`: a /24 is refused; export to 2 hosts with root_squash; 1 line after 2 runs; directory 750 root:root; `exportfs -v` parses it | PASS |

### Not verified

- **No VM was started**: VirtualBox and nested virtualization are not available in the
  test environment, so `vagrant up` was not run. `vagrant validate` checks the files only.
- **KVM was not used** to run a guest; only the installation and the detection were tested.
- **libvirtd was not started** (no systemd in the test containers), so `virsh list` was not checked.
- **NFS was not mounted from a client**: the containers have no kernel NFS server, so
  `exportfs -ra` cannot load the export; only the file and its parsing were tested.
- **`add-nfs-storage.sh` and the RUNBOOK were not run**: they need Proxmox VE.

## Next steps

- Repeat the Proxmox lab with working nested virtualization (on the Intel laptop with
  Hyper-V and VBS turned off, or on a bare-metal node), then record the cluster status,
  a running VM and a live migration.
- Replace the Vagrant shell provisioners with the Ansible roles of Project 2.
