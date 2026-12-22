# Monitoring, alerting and backup verification

A small operations stack that watches services, collects logs, raises alerts and proves
that backups can be restored. **Prometheus** scrapes metrics and black-box probes,
**Loki** and **Grafana Alloy** collect SSH logs, **Alertmanager** routes alerts to a
webhook, **Grafana** shows one dashboard, and **restic** backs up data to an
append-only REST server and runs an automated restore test. Every alert has a
[runbook](docs/runbook.md) entry, and an automated test triggers the real failures:
no backup, an SSH brute-force attack and a service outage.

| | |
|---|---|
| **Source labs** | Backup and restore work in project 01 (Windows Server Backup, IIS backup script) and log/service checks in the Linux labs. No monitoring lab existed in the coursework |
| **What is new** | Everything in this folder (Dec 2026). Built to cover the monitoring, logging, alerting and backup/restore-test skills that Tunisian junior sysadmin and PFE offers ask for |
| **Tested** | Yes, on 22 Dec 2026: 26/26 checks, including 5 alert unit tests and 3 real failure scenarios (see [Test results](#test-results)) |
| **Data** | Synthetic only: generated text files, a config file and 2 MiB of random bytes. Secrets are generated locally by `init-secrets.sh` and never committed |

![Grafana dashboard after a test run](evidence/grafana-dashboard.png)

*The dashboard right after a test run: 8 targets up, a backup 2 minutes old, restore
test OK, the web outage in the probe panel, and the brute-force burst in the failed SSH
logins panel (read from logs by Loki).*

## Architecture

```mermaid
flowchart LR
    subgraph monitored["Monitored services"]
        web["web<br/>HTTP :8080"]
        ssh["ssh-server<br/>sshd, log file"]
        node["node-exporter<br/>+ textfile metrics"]
    end
    subgraph backup["Backup"]
        job["backup job<br/>restic"]
        repo[("backup-repo<br/>rest-server<br/>append-only")]
    end
    bb["blackbox-exporter<br/>HTTP 2xx, SSH banner"]
    alloy["Grafana Alloy"]
    loki["Loki<br/>+ ruler (LogQL alerts)"]
    prom["Prometheus<br/>+ alert rules"]
    am["Alertmanager"]
    sink["alert-sink<br/>webhook receiver"]
    graf["Grafana"]

    bb -- probe --> web
    bb -- probe --> ssh
    ssh -- log file --> alloy --> loki
    job -- "backup, restore test" --> repo
    job -- "backup.prom" --> node
    prom -- scrape --> node & bb & repo & loki & am
    prom -- alerts --> am
    loki -- alerts --> am
    am -- webhook --> sink
    graf --> prom & loki
```

| Component | Image (pinned) | Role |
|---|---|---|
| Prometheus | `prom/prometheus:v3.17.0` | Scrapes metrics every 15 s, evaluates 7 alert rules |
| Alertmanager | `prom/alertmanager:v0.35.1` | Groups, routes and inhibits alerts, sends them to the webhook with resolve messages |
| node-exporter | `prom/node-exporter:v1.13.1` | Host metrics, plus backup metrics through the textfile collector |
| blackbox-exporter | `prom/blackbox-exporter:v0.30.0` | Tests services from outside: HTTP 2xx and SSH banner |
| Loki | `grafana/loki:3.6.24` | Stores logs; its ruler evaluates 2 LogQL alert rules |
| Grafana Alloy | `grafana/alloy:v1.23.0` | Ships the SSH log file to Loki (Promtail is end-of-life) |
| Grafana | `grafana/grafana:13.3.3` | Provisioned data sources and dashboard, nothing configured by hand |
| restic | `restic/restic:0.20.0` | Encrypted, deduplicated backups and restore test |
| rest-server | `restic/rest-server:0.15.0` | Backup repository over HTTP with bcrypt auth, `--append-only` and its own metrics |
| lab tools | built from `image/` (Ubuntu 24.04) | SSH server, web server, attacker client, webhook receiver |

## Alerts

| Alert | Source | Condition | Severity |
|---|---|---|---|
| TargetDown | Prometheus | `up == 0` for 30 s | critical |
| ServiceProbeFailed | Prometheus | `probe_success == 0` for 30 s (inhibited while TargetDown fires for the same instance) | critical |
| DiskSpaceLow | Prometheus | less than 10% free for 5 min | warning |
| MemoryPressure | Prometheus | less than 10% memory available for 5 min | warning |
| BackupNeverSucceeded | Prometheus | no backup success metric for 1 min | critical |
| BackupTooOld | Prometheus | last good backup older than 26 h | critical |
| RestoreTestFailed | Prometheus | last restore test found differences | critical |
| SSHBruteForce | Loki | more than 5 failed SSH logins in 2 min from one address | critical |
| SSHRootLoginAttempt | Loki | any SSH login attempt as `root` | warning |

The backup metrics are the key idea: `backup.sh` writes
`backup_last_success_timestamp_seconds` only after restic succeeds, and
`restore-test.sh` writes `backup_restore_test_success` after comparing SHA-256 sums of
every restored file with the source. A silent backup failure therefore becomes an alert
instead of a surprise on the day a restore is needed.

## Run it

Needs Docker with Compose v2. Tested on Linux with Docker 29; Docker Desktop for Windows is expected to work but has not been tested. About 4 GB of images on disk (Grafana alone is about 2 GB).

```bash
./init-secrets.sh                      # random passwords + bcrypt htpasswd in secrets/ (git-ignored)
docker compose up -d --build --wait    # start the stack
docker compose run --rm backup /backup/make-sample-data.sh /data
docker compose run --rm backup /backup/backup.sh
docker compose run --rm backup /backup/restore-test.sh
```

Then open Grafana at <http://127.0.0.1:3000> (dashboard "Lab infrastructure overview"),
Prometheus at <http://127.0.0.1:9090> and Alertmanager at <http://127.0.0.1:9093>. The
ports are bound to 127.0.0.1 only. Notifications appear in `docker compose logs alert-sink`.

Stop and delete everything with `docker compose --profile jobs down -v`.

## Tests

`tests/run.sh` runs everything and saves its output to
[tests/results/test-run.log](tests/results/test-run.log).

**Static checks:** `promtool check config`, `promtool check rules`, `promtool test rules`
(unit tests for 5 alerts with fake time series, [alerts.test.yml](prometheus/tests/alerts.test.yml)),
`amtool check-config`, `loki -verify-config`, `alloy fmt`, dashboard JSON, shellcheck,
`docker compose config`.

**Live scenarios:**

1. Start the stack and wait until all 8 scrape targets are up.
2. Before any backup: BackupNeverSucceeded must fire and reach the webhook.
3. Create synthetic data, back it up, run the restore test, check the metrics in
   Prometheus, and check that BackupNeverSucceeded resolves.
4. Try to delete snapshots from the client: the append-only server must refuse.
5. Run 8 failed SSH password logins and 1 root attempt from an attacker container:
   SSHBruteForce and SSHRootLoginAttempt must fire from Loki and reach the webhook.
6. Stop the web service: ServiceProbeFailed must fire, then resolve after restart, with a
   resolve notification.
7. Take a screenshot of the Grafana dashboard with headless Chrome, then remove the stack.

## Test results

Run on 22 Dec 2026 in a Linux container with Docker 29 (full log in
[tests/results/test-run.log](tests/results/test-run.log)):

| Check | Result |
|---|---|
| Static checks (9) | 9 pass, including 5 alert unit tests |
| Scrape targets | 8 up, 0 down |
| BackupNeverSucceeded before the first backup | fired, then resolved after the backup |
| Backup of 22 synthetic files (2.0 MiB) | snapshot created; second run added 0 bytes (deduplication) |
| Restore test | 22 of 22 files identical (SHA-256) |
| Delete from client (`restic forget`) | refused: `403 Forbidden`, both snapshots kept |
| 8 failed SSH logins + 1 root attempt | SSHBruteForce and SSHRootLoginAttempt fired and were delivered |
| Web service stopped | ServiceProbeFailed fired, resolved after restart, resolve message delivered |
| **Total** | **26 of 26 checks pass** |

Notifications received by the webhook during that run:

```text
{"status": "firing",   "alertname": "BackupNeverSucceeded", "severity": "critical", "summary": "No successful backup has been recorded"}
{"status": "resolved", "alertname": "BackupNeverSucceeded", "severity": "critical", "summary": "No successful backup has been recorded"}
{"status": "firing",   "alertname": "SSHBruteForce",        "severity": "critical", "summary": "More than 5 failed SSH logins in 2 minutes on ssh-server from 172.18.0.13"}
{"status": "firing",   "alertname": "SSHRootLoginAttempt",  "severity": "warning",  "summary": "Someone tried to log in as root over SSH on ssh-server"}
{"status": "firing",   "alertname": "ServiceProbeFailed",   "severity": "critical", "summary": "Black-box probe to http://web:8080/ fails"}
{"status": "resolved", "alertname": "ServiceProbeFailed",   "severity": "critical", "summary": "Black-box probe to http://web:8080/ fails"}
```

## Design decisions

- **Black-box and white-box monitoring together.** `up` only says that the exporter
  answers. The blackbox probes test what a user sees (HTTP 200, SSH banner), and the
  inhibit rule stops a double page when a target is simply down.
- **Alert on backup results, not on the backup job.** The metric is written only on
  success, and the restore test checks content, not just the exit code.
- **Append-only backup repository.** The client can add snapshots but cannot delete
  them, so ransomware or a mistake on the client cannot erase the history. Pruning is
  an administrator task done with separate credentials on the server side.
- **restic REST server instead of MinIO.** It is the backup server restic was built for,
  supports append-only mode and exposes its own metrics. MinIO would add an S3 layer
  that this lab does not need.
- **Log-based alerts in Loki.** SSH brute force is visible only in logs, so the rule is
  LogQL evaluated by the Loki ruler and sent to the same Alertmanager.
- **Secrets as Docker secrets files.** Passwords are generated by `init-secrets.sh`, read
  from `/run/secrets`, never passed as plain environment variables, and git-ignored.

## Problems met and fixed

| Problem | Cause | Fix |
|---|---|---|
| MinIO image could not be pulled | The `minio/minio` Docker Hub repository returned no tags | Switched to `restic/rest-server`, which fits the design better anyway |
| Loki health check always failed | The Loki image has no shell or `wget` | Removed the health check; the test waits on `/ready` from another container |
| Restore test failed under BusyBox `sh` | Process substitution `<(...)` is a Bash feature | Write both SHA-256 manifests to temporary files and compare with `cmp` |
| Append-only check reported a failure although deletion was refused | restic prints a Go stack trace after the 403, so the expected text was not on the first line | Match `403 Forbidden` anywhere and also count that both snapshots still exist |
| Screenshot file was missing | Chrome runs as a non-root user and could not write to the mounted folder | Write to a temporary folder with open permissions, then copy |

## Limitations

- Single host, no high availability: one Prometheus, one Alertmanager, one Loki.
- Notifications go to a local webhook, not to e-mail, Slack or a pager. Adding a real
  receiver is a configuration change in `alertmanager/alertmanager.yml`.
- Backups go to a repository on the same machine. A real setup keeps a copy off-site
  (3-2-1 rule) and runs the backup and restore test on a schedule.
- The SSH server allows password logins only so it can be attacked in the test.
- Grafana allows anonymous read-only access for the lab; a real setup uses accounts.
- No TLS between components inside the lab network.

## Next steps

- Send alerts to e-mail or a chat channel and add a silence/maintenance procedure.
- Schedule backup and restore test with a systemd timer, and add an off-site copy.
- Feed the firewall logs of [project 05](../05-network-segmentation-firewall/) into Loki.
- Try the same rules on a SIEM such as Wazuh.
