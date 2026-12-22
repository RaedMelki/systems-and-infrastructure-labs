#!/bin/sh
# Back up /data to the restic REST server, then publish the result as Prometheus metrics
# (node_exporter textfile collector). Runs in the official restic image (BusyBox sh).
# A failed backup leaves the previous success timestamp unchanged, so BackupTooOld fires.
set -eu

export RESTIC_REPOSITORY="${RESTIC_REPOSITORY:-rest:http://backup-repo:8000/lab}"
export RESTIC_PASSWORD_FILE=/run/secrets/restic_password
RESTIC_REST_USERNAME=$(cat /run/secrets/rest_user)
RESTIC_REST_PASSWORD=$(cat /run/secrets/rest_password)
export RESTIC_REST_USERNAME RESTIC_REST_PASSWORD
TEXTFILE_DIR="${TEXTFILE_DIR:-/textfile}"
SOURCE="${SOURCE:-/data}"

if ! restic cat config >/dev/null 2>&1; then
  echo "Initialising repository $RESTIC_REPOSITORY"
  restic init
fi

start=$(date +%s)
summary=$(restic backup "$SOURCE" --tag lab --host lab-backup --json | grep '"message_type":"summary"')
end=$(date +%s)

num() { echo "$summary" | sed -n "s/.*\"$1\":\([0-9]*\).*/\1/p"; }
files=$(num total_files_processed)
added=$(num data_added)
snapshot=$(echo "$summary" | sed -n 's/.*"snapshot_id":"\([0-9a-f]*\)".*/\1/p' | cut -c1-8)

tmp="$TEXTFILE_DIR/backup.prom.$$"
cat > "$tmp" <<METRICS
# HELP backup_last_success_timestamp_seconds Unix time of the last successful backup.
# TYPE backup_last_success_timestamp_seconds gauge
backup_last_success_timestamp_seconds $end
# HELP backup_last_duration_seconds Duration of the last successful backup.
# TYPE backup_last_duration_seconds gauge
backup_last_duration_seconds $((end - start))
# HELP backup_last_files Files processed by the last successful backup.
# TYPE backup_last_files gauge
backup_last_files ${files:-0}
# HELP backup_last_size_bytes New data added to the repository by the last backup.
# TYPE backup_last_size_bytes gauge
backup_last_size_bytes ${added:-0}
METRICS
mv "$tmp" "$TEXTFILE_DIR/backup.prom"     # atomic: node_exporter never reads half a file
echo "Backup OK: snapshot $snapshot, ${files:-0} files, ${added:-0} bytes added, $((end - start)) s"
