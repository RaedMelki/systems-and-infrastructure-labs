#!/usr/bin/env bash
# STATUS: Reconstructed. Joins a VM to the K3s server as an agent (worker).
# The token is read from a file (K3S_TOKEN_FILE) so it never appears in the shell
# history or in the process list.
# Usage:  sudo SERVER_URL=https://<server-ip>:6443 TOKEN_FILE=/root/k3s-token ./install-agent.sh
set -euo pipefail

K3S_VERSION="${K3S_VERSION:-v1.34.4+k3s1}"
: "${SERVER_URL:?Set SERVER_URL, e.g. https://192.168.56.30:6443}"
: "${TOKEN_FILE:?Set TOKEN_FILE to a file that holds the server node-token}"
[[ -r "$TOKEN_FILE" ]] || { echo "Cannot read $TOKEN_FILE" >&2; exit 1; }
SCRIPT=/tmp/k3s-install.sh

curl -sfL https://get.k3s.io -o "$SCRIPT"
INSTALL_K3S_VERSION="$K3S_VERSION" K3S_URL="$SERVER_URL" K3S_TOKEN_FILE="$TOKEN_FILE" sh "$SCRIPT" agent

systemctl is-active --quiet k3s-agent && echo "k3s agent is running"
