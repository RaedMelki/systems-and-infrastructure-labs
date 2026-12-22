# Interview guide

One page per project: what to say in a minute, the questions to expect, and the problem
I found and fixed. Every number here comes from a recorded test run in this repository.

## 1. Windows Server infrastructure

**In a minute.** An AD domain with DNS and DHCP, Hyper-V Replica between two nested
hosts, Windows Server Backup and a copy to a storage server, a GPO and an IIS site over
HTTPS, from my Master's exam. I rewrote the GUI steps as PowerShell scripts, tested them
with 52 Pester unit tests, and five of them run for real on Windows Server 2025 in CI
(24/24 checks).

**Expect:** Kerberos vs certificate authentication for Hyper-V Replica; difference
between replica and backup; why the share has no Everyone; why the task runs as SYSTEM
or a gMSA and not a domain admin; how robocopy exit codes work (0 to 7 success).

**Found and fixed:** the lab share gave Everyone full control and the backup task ran as
a domain admin with a stored password; Windows PowerShell 5.1 turns native stderr into
errors under `Stop`.

## 2. Linux automation and hardening with Ansible

**In a minute.** The original lab playbook plus playbooks for users and permissions,
Apache over HTTPS, a MySQL restore drill and a hardening baseline. Tested on two Ubuntu
servers: idempotent second run, and a Lynis audit before and after (61 to 78).

**Expect:** what idempotence means and how to prove it; `become`; why validate
(`sshd -t`, `nft -c`) before installing a config; what fail2ban does and its limits;
which Lynis suggestions were not applied and why.

**Found and fixed:** fail2ban banned the Ansible server (host-key scans count as
failures), so the playbook now adds the control node to `ignoreip`; Ubuntu's SSH unit is
`ssh.service`, so the default fail2ban journal filter saw nothing.

## 3. Virtualization: KVM, Vagrant, Proxmox, NFS

**In a minute.** Three VMs from my original Vagrantfile with KVM and SSH trust, and a
Proxmox lab with NFS shared storage. The Proxmox part failed, and the README says so.

**Expect:** what nested virtualization is and why it failed; why NFS `no_root_squash` is
risky and when Proxmox needs it; Type 1 vs Type 2 hypervisors; live migration
prerequisites (shared storage, same CPU type, cluster quorum).

**Found and fixed:** the lab exported NFS to a whole /24 with `chmod 777`; the scripts
export to named hosts, `root_squash` by default, directory 750.

## 4. Containers: Docker and K3s

**In a minute.** Tomcat in Docker, a three-tier app (nginx, Python API, PostgreSQL) with
Compose, and a 3-node K3s cluster with self-healing and node-drain tests.

**Expect:** image vs container; volumes; Docker networks and `internal: true`;
Deployment vs Pod; NodePort vs Ingress; what `kubectl drain` does; how secrets reach a
container.

**Found and fixed:** the lab's backend image contained a database password, so it was
retired. The new stack builds from source, reads the password from a file, and the test
searches the images and the environment for the password value.

## 5. Network segmentation and firewall

**In a minute.** Four zones (internet, DMZ, LAN, management) behind an nftables
firewall with default deny, DNAT for the web server, SNAT for the LAN, DHCP and DNS.
17 allow/deny flows are tested, with a negative control.

**Expect:** stateful vs stateless filtering; why the DMZ must not reach the LAN; DNAT vs
SNAT; what a "DMZ host" on a home router really does; how VLANs would replace the Docker
bridges.

**Found and fixed:** Docker's own rules silently dropped routed traffic to container
addresses; the lab uses its own addresses on top of Docker "cables".

## 6. Monitoring, alerting and backup verification

**In a minute.** Prometheus, Alertmanager, Grafana, Loki and Alloy watch services and
logs; restic backs up to an append-only server and a restore test checks every file.
Three real failures are triggered in the test: no backup, SSH brute force, outage.

**Expect:** black-box vs white-box monitoring; why alert on the backup result and not
the job; what append-only protects against; the 3-2-1 rule; RPO vs RTO; how to avoid
alert fatigue (grouping, inhibition).

**Found and fixed:** restic prints a stack trace after a 403, so the first append-only
check reported a false failure; the check now counts the snapshots that remain.
