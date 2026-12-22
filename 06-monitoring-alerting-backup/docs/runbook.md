# Alert runbook

Every alert in this lab links here through its `runbook` annotation. Each entry says what
the alert means, how to check it, and what to do. Commands assume the lab folder as the
working directory and the stack started with `docker compose up -d --wait`.

Quick checks used by most entries:

```bash
docker compose ps                                   # container state and health
curl -s localhost:9090/api/v1/targets | jq '.data.activeTargets[] | {job: .labels.job, health}'
curl -s localhost:9093/api/v2/alerts | jq '.[].labels.alertname'
```

## TargetDown

**Meaning.** Prometheus could not scrape a target for 30 seconds (`up == 0`).
**Severity.** Critical.

1. Find the target: `instance` and `job` labels in the alert.
2. Check the container: `docker compose ps <service>` and `docker compose logs --tail 50 <service>`.
3. If it stopped, start it again: `docker compose up -d <service>`.
4. If it runs but does not answer, check the port in `prometheus/prometheus.yml` and the
   service's own `/metrics` page from another container.
5. The alert resolves on the next good scrape. ServiceProbeFailed for the same instance
   is inhibited while TargetDown fires, so only one page arrives.

## ServiceProbeFailed

**Meaning.** The black-box probe (HTTP 2xx for the web service, SSH banner for the SSH
server) failed for 30 seconds. The service is down from a user's point of view even if
the container is still running.
**Severity.** Critical.

1. Read `probe_success`, `probe_http_status_code` and `probe_duration_seconds` for the
   instance in Prometheus.
2. Test by hand from inside the network:
   `docker compose exec ssh-server curl -sv http://web:8080/` or
   `docker compose exec web sh -c 'echo | nc -w2 ssh-server 22'`.
3. Restart the service or fix its configuration, then confirm the alert resolves.

## DiskSpaceLow

**Meaning.** Less than 10% free on a real filesystem for 5 minutes.
**Severity.** Warning.

1. Find the mount point in the alert's `mountpoint` label.
2. Look for growth: Prometheus TSDB and Loki chunks (`docker system df -v`), backup
   repository size, logs.
3. Free space or lower retention (`--storage.tsdb.retention.time`, Loki
   `retention_period`). Never delete backup data from the client side: the repository
   is append-only on purpose (see below).

## MemoryPressure

**Meaning.** Less than 10% of memory available for 5 minutes.
**Severity.** Warning.

1. `docker stats --no-stream` to find the largest consumer.
2. On a 16 GB laptop, stopping other heavy workloads (VMs, browsers) is usually enough.
3. If one service grows without limit, add a memory limit to it in `compose.yaml`.

## BackupNeverSucceeded

**Meaning.** The metric `backup_last_success_timestamp_seconds` does not exist: no
backup has ever completed since the metrics volume was created.
**Severity.** Critical.

1. Run a backup by hand and read its output:
   `docker compose run --rm backup /backup/backup.sh`.
2. Typical causes: secrets missing (run `./init-secrets.sh`), REST server down
   (TargetDown on `backup-repo:8000`), wrong repository password.
3. The script only writes the metric after restic exits with success, so the alert
   resolves within one scrape after the first good backup.

## BackupTooOld

**Meaning.** The last successful backup is older than 26 hours. The 2-hour margin over
the daily schedule avoids paging for a run that is only a little late.
**Severity.** Critical.

1. Check the scheduler (cron, systemd timer or CI job) that runs `backup.sh`.
2. Run the backup by hand as above and read the error.
3. After a fix, run `restore-test.sh` as well: a backup that cannot be restored is not
   a backup.

## RestoreTestFailed

**Meaning.** The last restore test restored the latest snapshot to a temporary folder
and found files whose SHA-256 differs from the source, or the restore itself failed.
**Severity.** Critical.

1. Run the test by hand: `docker compose run --rm backup /backup/restore-test.sh`.
   The output names the files that differ.
2. If the source changed after the backup, run a new backup and test again.
3. If the same snapshot fails twice, run `restic check --read-data` on the repository and
   treat the repository as damaged until it passes.

## SSHBruteForce

**Meaning.** Loki counted more than 5 `Failed password` or `Invalid user` lines in
2 minutes for one source address in the SSH server's log.
**Severity.** Critical.

1. Look at the lines in Grafana Explore (Loki):
   `{job="sshd"} |~ "Failed password|Invalid user"`.
2. Check whether any login from that address succeeded:
   `{job="sshd"} |= "Accepted" |= "<source_ip>"`.
3. Block the address at the firewall (see project 05) or with fail2ban, and make sure
   password logins are off on real servers (this lab enables them only so it can be
   attacked).
4. If a login succeeded, treat it as an incident: lock the account, rotate its
   credentials and keep the logs.

## SSHRootLoginAttempt

**Meaning.** Someone tried to log in as `root` over SSH.
**Severity.** Warning.

1. The server has `PermitRootLogin no`, so the attempt cannot succeed; confirm with
   `docker compose exec ssh-server sshd -T | grep -i permitrootlogin`.
2. Check whether the same address also triggered SSHBruteForce and handle it there.
