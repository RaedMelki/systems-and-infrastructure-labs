#!/usr/bin/env bash
# Start-up for the lab hosts: send traffic through the firewall instead of Docker's
# bridge gateway, optionally get the address by DHCP, then run the role's service.
#   LAB_IP   lab address with prefix, e.g. 10.20.20.10/24 (replaces the Docker address)
#   GATEWAY  firewall address in this zone (optional; ignored with DHCP=1)
#   DHCP=1   drop the static address and ask the firewall's DHCP server for one
#   ROLE     web | internet | client | admin
set -euo pipefail

# The single network interface of this host (internal Docker networks have no default route).
dev=$(ip -o link show | awk -F': ' '$2 != "lo" {print $2}' | cut -d@ -f1 | head -1)

if [[ "${DHCP:-0}" == "1" ]]; then
  ip -4 addr flush dev "$dev"
  ip route flush dev "$dev" || true
  dhclient -v -1 "$dev" 2>&1 | grep -E 'DHCPACK|bound to' || { echo "no DHCP lease" >&2; exit 1; }
else
  ip -4 addr flush dev "$dev"
  ip route flush dev "$dev" || true
  ip addr add "${LAB_IP:?LAB_IP not set}" dev "$dev"
  if [[ -n "${GATEWAY:-}" ]]; then ip route replace default via "$GATEWAY"; fi
fi

# The lab has no IPv6: keep nginx on IPv4 only.
sed -i '/listen \[::\]/d' /etc/nginx/sites-enabled/default
start_sshd() { mkdir -p /run/sshd && /usr/sbin/sshd -o PasswordAuthentication=no; }
case "${ROLE:-client}" in
  web)                                   # DMZ server: web site + SSH for administration
    echo "<h1>DMZ web server</h1><p>host: $(hostname)</p>" > /var/www/html/index.html
    nginx; start_sshd ;;
  internet) nginx ;;                     # a web server "on the internet", for LAN/DMZ egress tests
  client) start_sshd ;;                  # LAN workstation, reachable by SSH from management
  admin) ;;                              # management workstation
  *) echo "unknown ROLE ${ROLE}" >&2; exit 2 ;;
esac
echo "host ready: $(hostname) $(ip -4 -o addr show dev "$dev" | awk '{print $4}')"
exec sleep infinity
