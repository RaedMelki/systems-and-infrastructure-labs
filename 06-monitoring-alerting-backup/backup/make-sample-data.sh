#!/bin/sh
# Creates synthetic sample data to back up: no real or personal data is ever used.
set -eu
DEST="${1:-/data}"
mkdir -p "$DEST/documents" "$DEST/config" "$DEST/db-dumps"
for i in $(seq 1 20); do
  printf 'Synthetic document %s\nGenerated for the backup lab.\n' "$i" > "$DEST/documents/doc-$i.txt"
done
printf 'server_name lab.example\nlisten 443\n' > "$DEST/config/site.conf"
head -c 2097152 /dev/urandom > "$DEST/db-dumps/synthetic-dump.bin"     # 2 MiB of random bytes
echo "Sample data in $DEST: $(find "$DEST" -type f | wc -l) files"
