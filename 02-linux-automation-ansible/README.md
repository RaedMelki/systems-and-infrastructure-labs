# Linux automation with Ansible

Agentless configuration of two Ubuntu web servers over SSH keys: Apache, users and
group permissions, HTTPS with a self-signed certificate, a MySQL backup and restore
drill, and a **hardening baseline** measured with a Lynis audit before and after
(hardening index **61 → 78**).

| | |
|---|---|
| **Source lab** | Ansible lab report, 30 Nov 2025 (Ansible 2.16.3, Ubuntu 24.04, 1 control node + 2 clients), plus the Linux users (20 Oct 2025), Apache SSL (12 Nov 2025) and MySQL (12 Nov 2025) lab reports |
| **What is original** | `playbooks/original/install_apache.yml` and the inventory layout, **transcribed** character for character from the report screenshots |
| **What is reconstructed** | `users_groups.yml`, `apache_https.yml`, `mysql_backup_restore.yml`: the lab did these steps by hand; these playbooks automate the same steps and are new code written in Dec 2026 |
| **What is new** | `linux_hardening.yml` (Dec 2026): not part of the lab. Added because hardening, firewalls and patching appear in Tunisian junior admin job ads |
| **Tested** | Yes, in Docker on 21 and 22 Dec 2026 (see [Test results](#test-results)) |

## Architecture

```mermaid
flowchart LR
    subgraph lab["Lab network (private)"]
        ctrl["Control node<br/>Ubuntu 24.04<br/>Ansible"]
        c1["client1<br/>Ubuntu 24.04<br/>Apache, MySQL"]
        c2["client2<br/>Ubuntu 24.04<br/>Apache, MySQL"]
    end
    ctrl -- "SSH, Ed25519 key<br/>no password" --> c1
    ctrl -- "SSH, Ed25519 key<br/>no password" --> c2
    user(("Browser")) -- "HTTP :80 → 301" --> c1
    user -- "HTTPS :443 TLS 1.2/1.3" --> c1
```

## What the lab showed (evidence)

| Step in the report | Screenshot |
|---|---|
| `ansible clients -m ping` returns `pong` from both clients | [01-ansible-ping.png](evidence/01-ansible-ping.png) |
| `ansible-playbook install_apache.yml`: `ok=4 changed=2` on both clients | [02-playbook-run.png](evidence/02-playbook-run.png) |
| `systemctl status apache2`: active (running) on a client | [03-apache-active-client.png](evidence/03-apache-active-client.png) |
| Linux lab: `id`, `groups`, `ls -ld /srv/*` show the 770 group directories | [04-linux-users-access-test.png](evidence/04-linux-users-access-test.png) |
| MySQL lab: rows present again after restore (classmates' names masked) | [05-mysql-restore-check.png](evidence/05-mysql-restore-check.png) |

Screenshots are sanitized copies: private IP addresses, host names and other people's names are masked.

## Files

| File | Status | Purpose |
|---|---|---|
| `playbooks/original/install_apache.yml` | Transcribed | The lab playbook, unchanged |
| `inventory/lab.ini.example` | Transcribed (addresses replaced) | Same `[clients]` group as `/etc/ansible/hosts` in the lab |
| `playbooks/install_apache.yml` | Maintained copy | Same 3 tasks, FQCN modules, apt cache window |
| `playbooks/users_groups.yml` | Reconstructed | `etudiant1`, `etudiant2` in `reseau`, `etudiant3` in `systeme`, homes 700, `/srv/reseau` and `/srv/systeme` 770 |
| `playbooks/apache_https.yml` | Reconstructed | Self-signed certificate, `myapp.lab` virtual host, HTTP→HTTPS redirect, TLS 1.2+ only, HSTS |
| `playbooks/mysql_backup_restore.yml` | Reconstructed | `mysqldump` → drop → restore → row count check (a drill: it drops the database on purpose) |
| `playbooks/linux_hardening.yml` | New | SSH policy, nftables host firewall, fail2ban, kernel network parameters, automatic security updates, password and umask defaults, banners, core dumps, cron permissions, unused kernel modules. Files in `playbooks/files/hardening/` and `playbooks/templates/hardening/` |
| `playbooks/site.yml` | New | Runs the four maintained playbooks |
| `tests/run.sh`, `tests/Dockerfile` | New | Test harness (two systemd containers standing in for the VMs) |

## Run it on your own VMs

Prerequisites: a control node with Ansible ≥ 2.16, two Ubuntu 24.04 hosts reachable over SSH with a sudo user.

```bash
# 1. Key-based SSH, as in the lab
ssh-keygen -t ed25519
ssh-copy-id labadmin@<client1-ip>
ssh-copy-id labadmin@<client2-ip>

# 2. Inventory
cp inventory/lab.ini.example inventory/lab.ini   # then edit the addresses

# 3. Check, then apply
ansible clients -m ping
ansible-playbook playbooks/site.yml --check      # dry run
ansible-playbook playbooks/site.yml
```

### Expected results

- `ansible clients -m ping` → `SUCCESS` and `"ping": "pong"` for both clients.
- First run of `site.yml` → `failed=0`. A second run of `install_apache.yml`, `users_groups.yml` and `apache_https.yml` → `changed=0`.
- `curl -I http://<client>/ -H 'Host: myapp.lab'` → `301` to `https://myapp.lab/`.
- `sudo -u etudiant1 ls /srv/systeme` → `Permission denied`; `sudo -u etudiant1 touch /srv/reseau/x` → works.
- The MySQL play ends with `Restore OK: 3 rows in students_db.etudiants`.

## Hardening baseline

`linux_hardening.yml` applies a baseline inspired by the CIS Ubuntu benchmark and by the
suggestions of a [Lynis](https://cisofy.com/lynis/) audit:

| Area | Setting |
|---|---|
| SSH | Keys only (password and keyboard-interactive off), no root login, `MaxAuthTries 3`, no X11/TCP/agent forwarding, verbose logging, modern key exchange, ciphers and MACs, login banner. Written as a drop-in in `sshd_config.d/` and checked with `sshd -t` before it is installed |
| Host firewall | nftables, input policy **drop**, only TCP 22, 80, 443 and limited ICMP; drops are logged with a rate limit. Uses its own table, so rules made by Docker or libvirt are not flushed. Checked with `nft -c` before it is installed |
| Brute force | fail2ban on the SSH journal, 5 failures in 10 min → 1 h ban. The Ansible control node is added to `ignoreip` automatically |
| Kernel | No ICMP redirects or source routing, reverse-path filter, SYN cookies, martian logging; `kptr_restrict`, `dmesg_restrict`, no setuid core dumps, protected links (applied on VMs, not inside containers, see below) |
| Updates | `unattended-upgrades` every day |
| Accounts | Password ageing 90 days, `pwquality` 12 characters and 3 classes, default umask 027, no core dumps |
| Files and modules | Cron files root-only, `dccp`/`sctp`/`rds`/`tipc`/USB storage modules disabled |

### Before and after

Lynis 3.0.9 (`lynis audit system --quick`) on both servers, first after the original
lab playbook (Apache installed, nothing hardened), then after `site.yml`:

| | Before | After |
|---|---|---|
| Hardening index | **61** | **78** |
| Suggestions | 51 | 32 |
| Warnings | 1 | 1 |

Reports: [before](tests/results/lynis-before-client1.log),
[after](tests/results/lynis-after-client1.log), and the
[remaining findings](tests/results/lynis-after-client1-findings.txt). The one warning in
both runs is PKGS-7392 (packages with pending security updates): the test image is not
upgraded on purpose, so each run starts from the same state. On a real server
`unattended-upgrades` clears it.

Remaining suggestions not handled, and why: separate partitions for `/home`, `/tmp`,
`/var` (decided at install time, not by Ansible); auditd and process accounting (do not
run inside a container; next step for the VM version); a file integrity tool and a
malware scanner (AIDE and ClamAV are the next step); `mod_security` and `mod_evasive`
for Apache; remote log shipping (done in [project 06](../06-monitoring-alerting-backup/)
with Loki).

### Problem found while testing

The first version used fail2ban's `aggressive` mode without `ignoreip`. The SSH host-key
scan that the test runs before Ansible counts as several failed pre-auth connections, so
fail2ban **banned the Ansible control node** and the play hung. The playbook now reads
the address Ansible connects from (`SSH_CLIENT`) and adds it to `ignoreip`; the test
proves both sides: client2 is banned after 6 bad logins, and the control node still
connects. Two other fixes came from the same runs: Ubuntu names the SSH unit
`ssh.service` (the default fail2ban journal match uses `sshd.service` and saw nothing),
and `sysctl -p` fails on hosts with IPv6 disabled unless `-e` is used.

## Test results

Last run on 22 Dec 2026 with `tests/run.sh`: Docker 29.9, two `ubuntu:24.04` containers with systemd and OpenSSH, ansible-core 2.22.1, ansible-lint 26.11.1. Full logs are in [`tests/results/`](tests/results/).

| Check | Result |
|---|---|
| `yamllint -s .` | 0 problems |
| `ansible-lint --profile production playbooks/` | Passed, 0 failures, 0 warnings |
| `ansible-lint` on the original playbook | 3 `fqcn` findings (informational; kept unchanged on purpose) |
| Syntax check | OK |
| `ansible clients -m ping` | `pong` from client1 and client2 |
| Original playbook, unchanged | `ok=4 changed=2 failed=0` on both clients (same numbers as the lab screenshot) |
| `site.yml`, first run (now with hardening) | `ok=55 changed=38 failed=0` on both clients |
| Second run (Apache, users, HTTPS, hardening) | `changed=0` on both clients: idempotent |
| Apache active + enabled, MySQL active | Yes on both |
| Group directory access | `etudiant1` allowed in `/srv/reseau`, denied in `/srv/systeme` |
| HTTP → HTTPS | `301 -> https://myapp.lab/` |
| HTTPS page with pinned certificate | Served, TLS 1.3 (`TLS_AES_256_GCM_SHA384`) |
| MySQL drill | `Restore OK: 3 rows` on both clients |
| Effective SSH settings (`sshd -T`) | `permitrootlogin no`, `passwordauthentication no`, `maxauthtries 3`, no forwarding |
| Password login attempt from outside | `Permission denied (publickey)`: the server offers no password method |
| Firewall, from client2 to client1 | HTTPS 443 → `200`; a service listening on port 9999 → **blocked** (still answers on localhost) |
| fail2ban | 6 logins with an unknown key from client2 → client2 **banned**, SSH refused; control node still connects |
| Lynis hardening index | 61 → 78 on both clients |

Run the tests yourself: `./tests/run.sh` (needs Docker that allows privileged containers, ansible-core, ansible-lint, yamllint, OpenSSH client). Behind a TLS-inspecting proxy, set `APT_HTTPS_PROXY` and `EXTRA_CA_FILE`.

**Not verified:** the playbooks were tested on containers, not on VMs with a real network. Ansible 2.16.3 (the lab version) was not re-tested; 2.22.1 was used.

## Security notes

- SSH keys only; the test image disables password login. The test key is generated per run and never committed.
- Lab users are created with locked passwords; set credentials through your own process.
- The self-signed certificate is for a lab. Use a CA-issued certificate in production.
- The MySQL dump goes to `/var/backups/mysql` with mode 700 (root only).
