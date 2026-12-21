# Systems and infrastructure labs

Hands-on labs from my Master's in systems and network administration (2025–2027),
rebuilt as tested, documented code: Windows Server and Active Directory, Linux
automation with Ansible, virtualization with KVM and Proxmox, and containers with
Docker and Kubernetes (K3s).

Every lab here comes from a lab report I wrote. The screenshots are from those reports.
Where the original commands or files exist, they are kept and marked **Original** or
**Transcribed**. Where the lab was done in a GUI or the files were lost, the code was
**rewritten in Dec 2026** and is marked **Reconstructed**. Each project says what was
tested, how, and what was not verified.

## Projects

| # | Project | What it covers | Tests run (21 Dec 2026) |
|---|---|---|---|
| 1 | [Windows Server infrastructure](01-windows-server-infrastructure/) | AD DS, DNS, DHCP, Hyper-V Replica, Windows Server Backup, storage share, scheduled backup copy, GPO, IIS HTTPS and backup | PSScriptAnalyzer 0 findings; 52/52 Pester unit tests (Windows cmdlets mocked, not run on Windows Server) |
| 2 | [Linux automation with Ansible](02-linux-automation-ansible/) | Original lab playbook, users and group permissions, Apache HTTPS, MySQL backup and restore | ansible-lint production profile passed; all playbooks run on 2 Ubuntu 24.04 test servers, second run `changed=0` |
| 3 | [Virtualization: KVM, Vagrant, Proxmox, NFS](03-virtualization-proxmox-kvm/) | Original Vagrantfile, KVM install, SSH trust, hardened NFS export, Proxmox storage and cluster runbook | `vagrant validate`; scripts run in Ubuntu 20.04 containers; real SSH login node1 → node2. **The Proxmox lab partly failed** (no nested virtualization); documented |
| 4 | [Containers: Docker and K3s](04-containers-docker-k3s/) | Docker and Tomcat, Docker Compose for a 3-tier app, K3s Deployment and NodePort Service | Live on a 3-node K3s v1.34.4 cluster: rollout, self-heal, node drain; Compose stack with the lab's Docker Hub images: API and database work |

## Labels used in this repository

| Label | Meaning |
|---|---|
| **Original** | The file I used in the lab, unchanged |
| **Transcribed** | Typed from a screenshot in a lab report; only secrets and host names replaced with placeholders |
| **Reconstructed** | New code (Dec 2026) that reaches the result shown in the lab report; not the code I ran at the time |
| **Documented** | A write-up or runbook of a lab step; no code to run |

## Skills shown

| Area | Where |
|---|---|
| Active Directory, DNS, DHCP, Group Policy | Project 1 |
| High availability and backup: Hyper-V Replica, Windows Server Backup, backup copy and scheduling | Project 1 |
| Web servers and TLS: IIS, Apache, HTTPS redirects, HSTS | Projects 1 and 2 |
| Configuration management: Ansible, idempotent playbooks, linting | Project 2 |
| Linux administration: users, groups, permissions, MySQL backup and restore | Project 2 |
| Virtualization: KVM/libvirt, Vagrant, Proxmox VE, NFS shared storage | Project 3 |
| Containers: Docker, Docker Compose, Docker Hub, Kubernetes (K3s) | Project 4 |
| Scripting and testing: PowerShell + Pester, Bash + ShellCheck, CI with GitHub Actions | All |
| Security hygiene: least privilege, no secrets in code, secret scanning, sanitized evidence | All, see [SECURITY.md](SECURITY.md) |

## How to run the checks

Each project has a `tests/run.sh` and a **Test results** section with the recorded output.
The [validate workflow](.github/workflows/validate.yml) runs the static checks and a
secret scan on every push.

## Evidence and privacy

Screenshots are sanitized copies; the original reports are not published. See
[docs/evidence-policy.md](docs/evidence-policy.md).

## Licence

Code: [MIT](LICENSE). Screenshots in `evidence/` folders: all rights reserved (see [LICENSE](LICENSE)).
