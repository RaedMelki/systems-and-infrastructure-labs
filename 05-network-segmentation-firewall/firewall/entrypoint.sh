#!/usr/bin/env bash
# Firewall start-up: name interfaces by zone, set the lab addresses, check and load the
# ruleset, start DHCP/DNS and SSH (management only). Docker gives interfaces in no fixed
# order, so each one is identified by its Docker transport subnet (see compose.yaml).
set -euo pipefail

declare -A ZONE_BY_PREFIX=( ["172.31.1."]=wan ["172.31.2."]=dmz ["172.31.3."]=lan ["172.31.4."]=mgmt )
declare -A LAB_IP=( [wan]=203.0.113.2/24 [dmz]=10.20.20.1/24 [lan]=10.20.10.1/24 [mgmt]=10.20.99.1/24 )

for path in /sys/class/net/*; do
  dev=${path##*/}
  [[ "$dev" == lo ]] && continue
  addr=$(ip -4 -o addr show dev "$dev" | awk '{print $4}' | cut -d/ -f1)
  for prefix in "${!ZONE_BY_PREFIX[@]}"; do
    if [[ "$addr" == "$prefix"* ]]; then
      zone=${ZONE_BY_PREFIX[$prefix]}
      if [[ "$dev" != "$zone" ]]; then
        ip link set dev "$dev" down
        ip link set dev "$dev" name "$zone"
        ip link set dev "$zone" up
      fi
      ip -4 addr flush dev "$zone"
      ip addr add "${LAB_IP[$zone]}" dev "$zone"
      echo "interface $dev -> $zone ${LAB_IP[$zone]}"
    fi
  done
done

for zone in wan dmz lan mgmt; do
  [[ -e /sys/class/net/$zone ]] || { echo "missing interface for zone $zone" >&2; exit 1; }
done

[[ "$(cat /proc/sys/net/ipv4/ip_forward)" == 1 ]] || { echo "ip_forward is off" >&2; exit 1; }

nft -c -f /etc/lab/nftables.nft            # syntax and semantic check first
nft -f /etc/lab/nftables.nft
echo "ruleset loaded: $(nft list ruleset | grep -c '') lines"

dnsmasq --conf-file=/etc/lab/dnsmasq.conf
mkdir -p /run/sshd && /usr/sbin/sshd -o ListenAddress=10.20.99.1 -o PasswordAuthentication=no

echo "firewall ready"
exec sleep infinity
