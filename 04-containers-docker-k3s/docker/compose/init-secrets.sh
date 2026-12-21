#!/usr/bin/env bash
# Creates a random database password in secrets/db_password.txt (git-ignored), once.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p secrets
chmod 700 secrets
if [[ ! -s secrets/db_password.txt ]]; then
  (umask 077; openssl rand -base64 24 | tr -d '\n' > secrets/db_password.txt)
  echo "Created secrets/db_password.txt"
else
  echo "secrets/db_password.txt already exists, kept"
fi
