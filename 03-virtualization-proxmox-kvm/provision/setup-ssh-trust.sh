#!/usr/bin/env bash
# STATUS: Reconstructed. In the lab, node1 made an RSA key (ssh-keygen -t rsa) and its
# public key was pasted by hand into node2's ~/.ssh/authorized_keys with nano, then
# chmod 700 ~/.ssh and 600 authorized_keys. This script does the same through the
# Vagrant shared folder, with an Ed25519 key.
#   node1: creates the key pair and copies the PUBLIC key to /vagrant/.ssh-share/
#   node2: appends that public key to authorized_keys (once)
# Usage (as the vagrant user): setup-ssh-trust.sh node1|node2
set -euo pipefail
ROLE="${1:?usage: $0 node1|node2}"
SHARE="${SHARE_DIR:-/vagrant/.ssh-share}"
SSH_DIR="$HOME/.ssh"

mkdir -p "$SSH_DIR"; chmod 700 "$SSH_DIR"

case "$ROLE" in
  node1)
    [[ -f "$SSH_DIR/id_ed25519" ]] || ssh-keygen -q -t ed25519 -N '' -C "node1-to-node2" -f "$SSH_DIR/id_ed25519"
    mkdir -p "$SHARE"
    cp "$SSH_DIR/id_ed25519.pub" "$SHARE/node1.pub"
    echo "node1: public key shared (the private key stays in $SSH_DIR)"
    ;;
  node2)
    [[ -f "$SHARE/node1.pub" ]] || { echo "node2: $SHARE/node1.pub not found; provision node1 first" >&2; exit 1; }
    touch "$SSH_DIR/authorized_keys"; chmod 600 "$SSH_DIR/authorized_keys"
    if grep -qxF "$(cat "$SHARE/node1.pub")" "$SSH_DIR/authorized_keys"; then
      echo "node2: key already authorized"
    else
      cat "$SHARE/node1.pub" >> "$SSH_DIR/authorized_keys"
      echo "node2: node1 key authorized"
    fi
    ;;
  *) echo "unknown role: $ROLE" >&2; exit 2 ;;
esac
