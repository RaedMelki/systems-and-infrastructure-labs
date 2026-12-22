# Systems and infrastructure labs

Six tested infrastructure projects by **Raed Melki**, Master's student in systems and
network administration (2025–2027), looking for a PFE internship in Tunis in
systems, networks and infrastructure security.

Four projects rebuild my Master's labs as tested code: Windows Server and Active
Directory, Linux automation and hardening with Ansible, virtualization with KVM and
Proxmox, and containers with Docker and K3s. Two projects were built in Dec 2026 to
cover what Tunisian employers ask for most and my labs did not show: network
segmentation with a firewall, and monitoring, alerting and tested backups
([why these projects](docs/market-research.md)).

Every project says what is **original lab work** and what is **reconstructed or new**,
how it was tested, and what was not verified. A short [interview guide](docs/interview-guide.md)
summarises each project, the questions to expect and the problems found on the way.

## Projects

| # | Project | What it shows | How it was tested |
|---|---|---|---|
| 1 | [Windows Server infrastructure](01-windows-server-infrastructure/) | AD DS, DNS, DHCP, GPO, Hyper-V Replica, Windows Server Backup, least-privilege SMB share, scheduled backup copy, IIS over HTTPS and its backup | 52/52 Pester unit tests (mocked); **24/24 checks on a real Windows Server 2025** in CI: IIS over TLS 1.3, share permissions, backups, scheduled task |
| 2 | [Linux automation and hardening with Ansible](02-linux-automation-ansible/) | Original lab playbook, users and permissions, Apache HTTPS, MySQL backup/restore drill, **hardening baseline** (SSH, nftables, fail2ban, sysctl, updates) | 2 Ubuntu 24.04 servers: idempotent second run, attack checks, **Lynis hardening index 61 → 78** |
| 3 | [Virtualization: KVM, Vagrant, Proxmox, NFS](03-virtualization-proxmox-kvm/) | Original Vagrantfile, KVM, SSH trust, hardened NFS export, Proxmox storage and cluster runbook | `vagrant validate`, scripts run in Ubuntu 20.04 containers. **The Proxmox lab partly failed** (no nested virtualization); documented |
| 4 | [Containers: Docker and K3s](04-containers-docker-k3s/) | Docker, a 3-tier app built from source with Compose (nginx, Python API, PostgreSQL) on an internal network, K3s Deployment and Service | 3-node K3s cluster: rollout, self-healing, node drain; Compose stack: 22/22 checks in CI, including secret-leak checks of the images |
| 5 | [Network segmentation and firewall](05-network-segmentation-firewall/) | 4 zones (internet, DMZ, LAN, management), nftables default deny, DNAT/SNAT, DHCP and DNS, admin access from management only | 17/17 allow/deny flows, NAT, DHCP, counters, negative control |
| 6 | [Monitoring, alerting and backup verification](06-monitoring-alerting-backup/) | Prometheus, Alertmanager, Grafana, Loki and Alloy, black-box probes, restic to an append-only server, automated restore test, runbook | 26/26 checks: backup and restore, SSH brute-force alert from logs, outage alert and recovery |

![Monitoring dashboard from project 6](06-monitoring-alerting-backup/evidence/grafana-dashboard.png)

## Skills matrix

What each project proves, mapped to the skills named in Tunisian junior and PFE offers
([sources and dates](docs/market-research.md)).

| Skill asked by employers | 1 Win | 2 Ansible | 3 Virt | 4 K3s | 5 Firewall | 6 Monitoring |
|---|:-:|:-:|:-:|:-:|:-:|:-:|
| Windows Server, AD DS, GPO | ● | | | | | |
| DNS and DHCP | ● | | | | ● | |
| TCP/IP, routing, NAT, segmentation | | | | | ● | |
| Firewall rules, least privilege | ● | ● | ● | | ● | |
| Linux administration and hardening | | ● | ● | | ● | ● |
| Backup and **restore tests** | ● | ● | | | | ● |
| Monitoring, logs and alerting | | | | | ○ | ● |
| Virtualization (KVM, Proxmox, Hyper-V) | ● | | ● | | | |
| Containers and Kubernetes | | | | ● | ● | ● |
| Automation and IaC (Ansible, Vagrant, PowerShell, Bash) | ● | ● | ● | ● | ● | ● |
| CI/CD and testing | ● | ● | ● | ● | ● | ● |
| Documentation and runbooks | ● | ● | ● | ● | ● | ● |

● shown and tested · ○ partly (firewall counters and logs, not yet collected)

Not shown yet, and planned: hands-on cloud (AWS) with Terraform, a SIEM such as Wazuh,
a VPN, and 802.1Q VLANs on switches. See [gaps](docs/market-research.md#gaps-still-open).

## Labels used in this repository

| Label | Meaning |
|---|---|
| **Original** | The file I used in the lab, unchanged |
| **Transcribed** | Typed from a screenshot in a lab report; only secrets and host names replaced with placeholders |
| **Reconstructed** | New code (Dec 2026) that reaches the result shown in the lab report; not the code I ran at the time |
| **Documented** | A write-up or runbook of a lab step; no code to run |

## How to run the checks

Each project has a `tests/run.sh` and a **Test results** section with the recorded output
and its date. The [validate workflow](.github/workflows/validate.yml) runs on every push:
a secret scan of the full Git history, lint and unit tests for all projects, and real
integration runs of projects 1 (on Windows Server), 4, 5 and 6 (in Docker).

The recorded test runs were made in a Linux environment with Docker 29. The labs are
sized for a 16 GB laptop with Docker Desktop or VMware Workstation. On my laptop, I have
run the unit tests of project 1 and the Compose stack of project 4 (22 Dec 2026); the other
projects have not been run there yet.

## Evidence and privacy

Screenshots are sanitized copies; the original reports are not published. See
[docs/evidence-policy.md](docs/evidence-policy.md).

## Licence

Code: [MIT](LICENSE). Screenshots in `evidence/` folders: all rights reserved (see [LICENSE](LICENSE)).
