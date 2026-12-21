#!/usr/bin/env bash
# STATUS: Reconstructed. The lab report shows a Proxmox storage "vsan-nfs" (NFS, shared,
# content "Disk image, ISO image", path /mnt/pve/vsan-nfs). It was added in
# the web UI; this is the same with pvesm. Run as root on one cluster node.
# Usage: NFS_SERVER=192.168.56.103 ./add-nfs-storage.sh
set -euo pipefail
STORAGE_ID="${STORAGE_ID:-vsan-nfs}"
NFS_SERVER="${NFS_SERVER:?Set NFS_SERVER to the NFS server address}"
EXPORT="${EXPORT:-/mnt/vsan}"

command -v pvesm >/dev/null || { echo "pvesm not found: run this on a Proxmox VE node" >&2; exit 1; }
showmount -e "$NFS_SERVER" | grep -q "^${EXPORT} " || { echo "$EXPORT is not exported by $NFS_SERVER" >&2; exit 1; }

if pvesm status | awk 'NR>1 {print $1}' | grep -qx "$STORAGE_ID"; then
  echo "Storage $STORAGE_ID already exists"
else
  pvesm add nfs "$STORAGE_ID" --server "$NFS_SERVER" --export "$EXPORT" \
    --content images,iso --options vers=4.2
fi
pvesm status
