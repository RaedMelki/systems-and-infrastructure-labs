# What Tunisian employers ask for (Dec 2026)

Why these six projects: a short study of internship (PFE) and junior job offers in
Tunisia for systems, networks, infrastructure security and cloud/DevOps profiles. The
projects were chosen to cover the skills that appear most often and that a laptop lab
can prove.

## Sources and method

| Source | What | Date read |
|---|---|---|
| PFE catalogues on pfebooks.com and company career pages | 55 confirmed internship subjects in infrastructure, network, security and cloud, collected in my own tracker | 20 to 22 Dec 2026 |
| Tanitjobs.com | Junior and PFE job ads for system/network administration and cybersecurity, Tunis area | 22 Dec 2026 |

Counting: each subject or ad counts once per skill family it names. Many PFE subjects
only give a title ("not detailed"), so every percentage below is a **lower bound**. This
is a small sample, not a market survey; it shows tendencies, not exact demand.

## Skills named in 55 PFE subjects

| Skill family | Share of subjects | Covered by |
|---|---|---|
| Cloud (AWS, Azure, private cloud) | 32% | Not yet: only AWS courses, no hands-on project (see gaps) |
| Monitoring and observability | 16% | [06](../06-monitoring-alerting-backup/) |
| Kubernetes | 16% | [04](../04-containers-docker-k3s/) |
| Infrastructure as code (Terraform, Ansible) | 14% | [02](../02-linux-automation-ansible/), [03](../03-virtualization-proxmox-kvm/) (Vagrant); Terraform not yet |
| CI/CD | 14% | GitHub Actions workflow of this repository |
| Docker | 9% | [04](../04-containers-docker-k3s/), [05](../05-network-segmentation-firewall/), [06](../06-monitoring-alerting-backup/) |
| Scripting (Python, Bash, PowerShell) | 9% | All projects |
| SIEM and log analysis | 7% | [06](../06-monitoring-alerting-backup/) (Loki log alerts); no SIEM product yet |
| Firewall and VPN | 5% | [05](../05-network-segmentation-firewall/) (firewall); VPN not yet |
| System hardening | 5% | [02](../02-linux-automation-ansible/) (hardening + Lynis), [01](../01-windows-server-infrastructure/) (share permissions) |
| Identity and access (IAM, AD) | 5% | [01](../01-windows-server-infrastructure/) |

## What junior job ads in Tunis ask for

Ads read on Tanitjobs on 22 Dec 2026 (some already expired or filled; they still show
what is expected):

| Ad | Level | Skills asked |
|---|---|---|
| System administrator, cooperative bank group, Tunis (CDI, closed 10 Dec 2026) | Junior | Windows Server and AD, TCP/IP, DNS, DHCP, VLAN, routing, Wi-Fi, backup, monitoring, cybersecurity, virtualization |
| System administrator, IT services company, Tunis (filled) | 1 to 3 years | Windows Server, Microsoft 365 and Entra ID, VPN, firewall, backup and **restore tests** |
| Junior network and IT administrator, automotive group subsidiary, Tunis (open to 6 Jan 2027) | 0 to 1 year | TCP/IP, DHCP, DNS, VLAN, VPN, Cisco/HP/Ubiquiti/Fortinet, AD, firewalls, segmentation, patching, ACLs, hardening, monitoring, documentation |
| PFE cybersecurity, technology park El Ghazala (closed 19 Dec 2026) | Intern | SIEM, logging and alerts, DevSecOps, Python/Bash, Docker, Nmap/Wireshark, ISO 27001/NIST |
| PFE system administrator, IT services company | Intern | Proxmox, VMware, Linux, Cisco |
| PFE cloud (backup and disaster recovery), cloud consultancy | Intern | Backup and DRP with restic and S3 storage, encryption, RTO tests |

## What this changed in the portfolio

1. The four lab projects already covered Windows Server/AD, Linux, Ansible,
   virtualization and containers.
2. **Network segmentation and firewall** came up in every junior admin ad but had no
   project, so [05](../05-network-segmentation-firewall/) was built.
3. **Monitoring, alerting, logs and tested backups** came up in both PFE subjects and
   job ads, so [06](../06-monitoring-alerting-backup/) was built, with restore tests
   because one ad names them explicitly.
4. **Hardening** was added to the Ansible project with a measured before/after audit.
5. The Windows scripts were only unit-tested; they now also run on a real Windows
   Server in CI.

## Gaps still open

| Gap | Why it matters | Plan |
|---|---|---|
| Hands-on cloud (AWS) | Most frequent family in PFE subjects (32%) | Small AWS lab with Terraform in the free tier: VPC, EC2, security groups, S3 backup target |
| Terraform | Named in IaC subjects | Same lab as above |
| SIEM product (Wazuh or Elastic) | Security PFE subjects | Send the logs of projects 05 and 06 to Wazuh, write detection rules |
| VPN (WireGuard or IPsec) | Junior admin ads | Add a site-to-site or remote-access VPN to project 05 |
| VLANs on real switching (802.1Q) and Cisco | Junior network ads | Packet Tracer or GNS3 lab exported as configs; the Cisco Academy courses give the basis |
