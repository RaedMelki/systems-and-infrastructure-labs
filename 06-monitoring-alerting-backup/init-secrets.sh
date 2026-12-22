#!/usr/bin/env bash
# Creates the lab's secrets once, in secrets/ (git-ignored, mode 600). Random values only:
# nothing is typed by hand or stored in the repository.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p secrets && chmod 700 secrets
umask 077
rand() { openssl rand -base64 "$1" | tr -d '\n/+=' ; }
new() { [[ -s "secrets/$1" ]] && { echo "kept    secrets/$1"; return 1; }; echo "created secrets/$1"; }

new restic_password       && rand 32 > secrets/restic_password
new rest_user             && printf 'labbackup' > secrets/rest_user
new rest_password         && rand 24 > secrets/rest_password
new grafana_admin_password && rand 24 > secrets/grafana_admin_password
if [[ ! -s secrets/rest_htpasswd ]] || [[ secrets/rest_password -nt secrets/rest_htpasswd ]]; then
  docker run --rm --entrypoint htpasswd restic/rest-server:0.15.0 -B -n -b \
    "$(cat secrets/rest_user)" "$(cat secrets/rest_password)" | tr -d '\r' | sed '/^$/d' > secrets/rest_htpasswd
  echo "created secrets/rest_htpasswd (bcrypt)"
fi
# The containers run as non-root users: let them read the files, not change them.
chmod 644 secrets/*
