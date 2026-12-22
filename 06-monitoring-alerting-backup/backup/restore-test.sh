#!/bin/sh
# Restore the latest snapshot into a temporary folder and compare it file by file with
# the source (SHA-256). Publishes backup_restore_test_success 1 or 0.
# A backup is only proven when a restore has been tested.
set -eu

export RESTIC_REPOSITORY="${RESTIC_REPOSITORY:-rest:http://backup-repo:8000/lab}"
export RESTIC_PASSWORD_FILE=/run/secrets/restic_password
RESTIC_REST_USERNAME=$(cat /run/secrets/rest_user)
RESTIC_REST_PASSWORD=$(cat /run/secrets/rest_password)
export RESTIC_REST_USERNAME RESTIC_REST_PASSWORD
TEXTFILE_DIR="${TEXTFILE_DIR:-/textfile}"
SOURCE="${SOURCE:-/data}"

target=$(mktemp -d)
trap 'rm -rf "$target"' EXIT

restic restore latest --host lab-backup --target "$target" >/dev/null
manifest() { (cd "$1" && find . -type f -exec sha256sum {} + | sort -k2); }
src_count=$(manifest "$SOURCE" | wc -l)

manifest "$SOURCE" > "$target.src"
manifest "$target$SOURCE" > "$target.restored"
if cmp -s "$target.src" "$target.restored"; then
  ok=1; echo "Restore test OK: $src_count files identical (SHA-256)"
else
  ok=0; echo "Restore test FAILED: restored files differ from the source" >&2
  diff "$target.src" "$target.restored" | head -5 >&2 || true
fi
rm -f "$target.src" "$target.restored"

tmp="$TEXTFILE_DIR/restore.prom.$$"
cat > "$tmp" <<METRICS
# HELP backup_restore_test_success 1 if the last restore test gave back identical files.
# TYPE backup_restore_test_success gauge
backup_restore_test_success $ok
# HELP backup_restore_test_timestamp_seconds Unix time of the last restore test.
# TYPE backup_restore_test_timestamp_seconds gauge
backup_restore_test_timestamp_seconds $(date +%s)
METRICS
mv "$tmp" "$TEXTFILE_DIR/restore.prom"
[ "$ok" -eq 1 ]
