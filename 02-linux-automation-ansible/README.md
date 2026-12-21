# Linux automation with Ansible

Agentless configuration of two Ubuntu web servers over SSH keys: Apache, users and
group permissions, HTTPS with a self-signed certificate, and a MySQL backup and
restore drill.

| | |
|---|---|
| **Source lab** | Ansible lab report, 30 Nov 2025 (Ansible 2.16.3, Ubuntu 24.04, 1 control node + 2 clients), plus the Linux users (20 Oct 2025), Apache SSL (12 Nov 2025) and MySQL (12 Nov 2025) lab reports |
| **What is original** | `playbooks/original/install_apache.yml` and the inventory layout, **transcribed** character for character from the report screenshots |
| **What is reconstructed** | `users_groups.yml`, `apache_https.yml`, `mysql_backup_restore.yml`: the lab did these steps by hand; these playbooks automate the same steps and are new code written in Dec 2026 |
| **Tested** | Yes, in Docker on 21 Dec 2026 (see [Test results](#test-results)) |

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

## Test results

Run on 21 Dec 2026 with `tests/run.sh`: Docker 29.9, two `ubuntu:24.04` containers with systemd and OpenSSH, ansible-core 2.22.1, ansible-lint 26.11.1. Full logs are in [`tests/results/`](tests/results/).

| Check | Result |
|---|---|
| `yamllint -s .` | 0 problems |
| `ansible-lint --profile production playbooks/` | Passed, 0 failures, 0 warnings |
| `ansible-lint` on the original playbook | 3 `fqcn` findings (informational; kept unchanged on purpose) |
| Syntax check | OK |
| `ansible clients -m ping` | `pong` from client1 and client2 |
| Original playbook, unchanged | `ok=4 changed=2 failed=0` on both clients (same numbers as the lab screenshot) |
| `site.yml`, first run | `ok=31 changed=19 failed=0` on both clients |
| Second run (Apache, users, HTTPS) | `changed=0` on both clients: idempotent |
| Apache active + enabled, MySQL active | Yes on both |
| Group directory access | `etudiant1` allowed in `/srv/reseau`, denied in `/srv/systeme` |
| HTTP → HTTPS | `301 -> https://myapp.lab/` |
| HTTPS page with pinned certificate | Served, TLS 1.3 (`TLS_AES_256_GCM_SHA384`) |
| MySQL drill | `Restore OK: 3 rows` on both clients |

Run the tests yourself: `./tests/run.sh` (needs Docker that allows privileged containers, ansible-core, ansible-lint, yamllint, OpenSSH client). Behind a TLS-inspecting proxy, set `APT_HTTPS_PROXY` and `EXTRA_CA_FILE`.

**Not verified:** the playbooks were tested on containers, not on VMs with a real network. Ansible 2.16.3 (the lab version) was not re-tested; 2.22.1 was used.

## Security notes

- SSH keys only; the test image disables password login. The test key is generated per run and never committed.
- Lab users are created with locked passwords; set credentials through your own process.
- The self-signed certificate is for a lab. Use a CA-issued certificate in production.
- The MySQL dump goes to `/var/backups/mysql` with mode 700 (root only).
