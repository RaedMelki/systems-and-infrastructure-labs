#!/usr/bin/env bash
# STATUS: Reconstructed. The lab cluster ran K3s v1.34.4+k3s1 on Ubuntu 24.04.3 with one
# server (control plane) and two agents. The install commands are not in the evidence;
# this is the documented K3s install, pinned to the same version.
# Run on the server VM as root:  sudo ./install-server.sh
set -euo pipefail

K3S_VERSION="${K3S_VERSION:-v1.34.4+k3s1}"
SCRIPT=/tmp/k3s-install.sh

curl -sfL https://get.k3s.io -o "$SCRIPT"     # download first, read it, then run it
INSTALL_K3S_VERSION="$K3S_VERSION" sh "$SCRIPT" server \
  --write-kubeconfig-mode 0600

systemctl is-active --quiet k3s && echo "k3s server is running"
echo "Join token (give it to the agents through a file, never paste it in a chat or repo):"
echo "  /var/lib/rancher/k3s/server/node-token"
