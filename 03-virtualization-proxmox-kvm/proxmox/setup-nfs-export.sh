#!/usr/bin/env bash
# STATUS: Reconstructed and hardened from proxmox/original/nfs-commands.sh.
# Differences from the lab, on purpose:
#   - the export is limited to the listed client addresses (the Proxmox nodes), not a /24;
#   - the directory is root:root 0750 instead of nobody:nogroup 0777;
#   - /etc/exports is edited idempotently (the lab's `echo >>` adds a line every run);
#   - root_squash is the default. Proxmox writes VM disks as root, so a Proxmox storage
#     export needs NO_ROOT_SQUASH=1; that is then limited to the listed node addresses.
# Variables: EXPORT_DIR (default /mnt/vsan), ALLOWED_CLIENTS (space-separated, required),
#            NO_ROOT_SQUASH (0|1, default 0), EXPORTS_FILE (default /etc/exports),
#            SKIP_SERVICE (1 = do not install packages or touch services; for tests).
set -euo pipefail

EXPORT_DIR="${EXPORT_DIR:-/mnt/vsan}"
ALLOWED_CLIENTS="${ALLOWED_CLIENTS:?Set ALLOWED_CLIENTS, e.g. \"192.168.56.11 192.168.56.12\"}"
NO_ROOT_SQUASH="${NO_ROOT_SQUASH:-0}"
EXPORTS_FILE="${EXPORTS_FILE:-/etc/exports}"
SKIP_SERVICE="${SKIP_SERVICE:-0}"

[[ "$EXPORT_DIR" == /* ]] || { echo "EXPORT_DIR must be an absolute path" >&2; exit 2; }
ip_re='^([0-9]{1,3}\.){3}[0-9]{1,3}$'
for c in $ALLOWED_CLIENTS; do
  [[ "$c" =~ $ip_re ]] || { echo "Not a single IPv4 address: $c (no subnets or wildcards)" >&2; exit 2; }
done

squash="root_squash"; [[ "$NO_ROOT_SQUASH" == "1" ]] && squash="no_root_squash"
opts="rw,sync,no_subtree_check,secure,${squash}"

if [[ "$SKIP_SERVICE" != "1" ]]; then
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -q && apt-get install -y -q nfs-kernel-server
fi

install -d -o root -g root -m 0750 "$EXPORT_DIR"

line="$EXPORT_DIR"
for c in $ALLOWED_CLIENTS; do line+=" ${c}(${opts})"; done

touch "$EXPORTS_FILE"
tmp=$(mktemp)
grep -v -E "^${EXPORT_DIR//\//\\/}[[:space:]]" "$EXPORTS_FILE" > "$tmp" || true
echo "$line" >> "$tmp"
cat "$tmp" > "$EXPORTS_FILE"; rm -f "$tmp"
echo "Export line: $line"

if [[ "$SKIP_SERVICE" != "1" ]]; then
  systemctl enable --now nfs-kernel-server
  exportfs -ra
  exportfs -v
fi
