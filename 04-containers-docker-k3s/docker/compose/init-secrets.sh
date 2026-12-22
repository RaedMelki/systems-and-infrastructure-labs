#!/usr/bin/env bash
# Creates a random database password in secrets/db_password.txt (git-ignored), once.
# The folder is private (700). The file itself is readable (644) because Compose mounts
# file secrets with the host's permissions and the API runs as an unprivileged user.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p secrets
chmod 700 secrets
if [[ ! -s secrets/db_password.txt ]]; then
  openssl rand -base64 24 | tr -d '\n' > secrets/db_password.txt
  echo "Created secrets/db_password.txt"
else
  echo "secrets/db_password.txt already exists, kept"
fi
chmod 644 secrets/db_password.txt
