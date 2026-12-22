# Network segmentation and firewall

A four-zone network (internet, DMZ, LAN, management) behind a Linux firewall built with
**nftables**: default-deny policy, a DMZ web server published by destination NAT, LAN
access to the internet through source NAT, DHCP and DNS for the LAN with **dnsmasq**, and
SSH administration from the management network only. The whole network runs in Docker
on a laptop, and every rule is checked by an automated allow/deny test.

| | |
|---|---|
| **Source lab** | "Mettre en place et configuration d'un réseau" (17 Nov 2025): real router, switches, Wi-Fi access point, two subnets and a router "DMZ host". See [docs/physical-lab.md](docs/physical-lab.md) |
| **What is original** | Nothing to transcribe: that lab was configured in device web pages. Two sanitized screenshots are kept as evidence |
| **What is new** | Everything in this folder (Dec 2026). It rebuilds the classroom topology as a proper DMZ design and fixes what the router's "DMZ host" did not protect |
| **Tested** | Yes, on 22 Dec 2026: 17/17 policy tests, NAT, DHCP, DNS, counters, negative control, idempotent reload (see [Test results](#test-results)) |

## Architecture

```mermaid
flowchart LR
    inet["internet-host<br/>203.0.113.10<br/>(web server on the 'internet')"]
    subgraph fwbox["firewall (nftables, dnsmasq, sshd)"]
        fw{{"default deny<br/>DNAT :80 → DMZ<br/>masquerade → wan"}}
    end
    subgraph dmz["DMZ 10.20.20.0/24"]
        web["dmz-web 10.20.20.10<br/>nginx, sshd"]
    end
    subgraph lan["LAN 10.20.10.0/24"]
        client["lan-client<br/>DHCP .100 to .150<br/>sshd"]
    end
    subgraph mgmt["Management 10.20.99.0/24"]
        admin["mgmt-admin 10.20.99.10"]
    end
    inet -- "wan 203.0.113.2" --- fw
    fw -- "dmz .1" --- web
    fw -- "lan .1" --- client
    fw -- "mgmt .1" --- admin
```

| Zone | Subnet | Firewall address | Hosts | Purpose |
|---|---|---|---|---|
| wan | 203.0.113.0/24 (TEST-NET-3) | 203.0.113.2 | internet-host .10 | Stands in for the internet |
| dmz | 10.20.20.0/24 | 10.20.20.1 | dmz-web .10 | Public-facing server |
| lan | 10.20.10.0/24 | 10.20.10.1 | lan-client (DHCP) | Workstations |
| mgmt | 10.20.99.0/24 | 10.20.99.1 | mgmt-admin .10 | Administration only |

## Security policy

Default policy **drop** on the firewall's `input` and `forward` chains. Allowed flows,
from [`firewall/nftables.nft`](firewall/nftables.nft):

| From → To | Allowed | Why |
|---|---|---|
| LAN → internet | Everything, with source NAT | Users browse; inside addresses stay hidden |
| LAN → DMZ | TCP 80/443 to the web server only | Users reach the site, not the server's other services |
| Management → DMZ, LAN | SSH, ping | Administration path |
| Management → firewall | SSH | The firewall is managed from one network only |
| LAN → firewall | DHCP, DNS | Services the firewall gives the LAN |
| Internet → DMZ | TCP 80, after destination NAT on 203.0.113.2 | The one published service |
| DMZ → internet | TCP 80/443 | Updates |
| **DMZ → LAN, management** | **Nothing**: dropped, counted, logged | A compromised public server must not reach inside |
| Anything else | Dropped, counted, logged (rate-limited) | Default deny |

Replies to allowed connections pass through `ct state established,related`.

## Files

| File | Purpose |
|---|---|
| `compose.yaml` | Topology: 5 nodes, 4 networks |
| `firewall/nftables.nft` | The ruleset (filter + NAT), with named counters |
| `firewall/dnsmasq.conf` | DHCP pool and local DNS names for the LAN |
| `firewall/entrypoint.sh` | Names interfaces by zone, sets addresses, runs `nft -c` before loading, starts dnsmasq and sshd (management address only) |
| `hosts/host-init.sh` | Lab address or DHCP, default route through the firewall, role service (nginx, sshd) |
| `image/Dockerfile` | One Ubuntu 24.04 image for all nodes |
| `tests/policy.tsv` | The expected behaviour: 17 flows, each with a reason |
| `tests/run.sh` | Static checks, live tests, saved output in `tests/results/` |
| `docs/physical-lab.md` | The classroom lab this project comes from |

## Run it

Prerequisites: Docker with Compose v2 and a Linux kernel with nftables. The image is about 220 MB. Tested on Linux with Docker 29; not yet tested on Docker Desktop for Windows (WSL 2), which should work but is unverified.

```bash
docker compose up -d --build --wait
docker compose exec lan-client curl -s http://10.20.20.10/          # DMZ site from the LAN
docker compose exec internet-host curl -s http://203.0.113.2/       # published web site
docker compose exec dmz-web nc -z -w 3 10.20.99.1 22 || echo blocked  # DMZ cannot reach management
docker compose exec firewall nft list ruleset
docker compose down
```

Full test: `./tests/run.sh` (add `KEEP=1` to leave the lab running).

### Validation commands

| Check | Command | Expected |
|---|---|---|
| Ruleset loaded | `docker compose exec firewall nft list chain inet filter forward` | `policy drop` and the rules above |
| DHCP lease | `docker compose logs lan-client \| grep DHCPACK` | An address in .100 to .150 from 10.20.10.1 |
| DNS | `docker compose exec lan-client dig +short @10.20.10.1 web.dmz.lab` | `10.20.20.10` |
| Blocked attempts | `docker compose exec firewall nft list counters` | `dmz_to_lan_blocked` above 0 after a DMZ → LAN attempt |

## Test results

Run on 22 Dec 2026 with `./tests/run.sh` (Docker 29.9, Ubuntu 24.04 image: nftables,
dnsmasq). Output: [`tests/results/test-run.log`](tests/results/test-run.log).

| Check | Result |
|---|---|
| shellcheck, `docker compose config`, `nft -c` on the ruleset | PASS |
| All 5 containers up; firewall healthy | PASS |
| DHCP: lan-client got an address from the pool (.100 to .150) and the firewall as gateway | PASS |
| Policy matrix: 17 flows (LAN, management, internet, DMZ), allow and deny as specified | **17/17 PASS** |
| Destination NAT: `http://203.0.113.2/` from the internet host returns the DMZ page | PASS |
| Source NAT: the internet host sees LAN traffic from 203.0.113.2 | PASS |
| `dmz_to_lan_blocked` counter increases on DMZ → LAN attempts | PASS |
| Negative control: accept-all inserted → DMZ → LAN connects; real ruleset reloaded → blocked | PASS |
| Reloading the ruleset gives the same ruleset (idempotent) | PASS |

The deny tests use ports that have a listening service (sshd, nginx), so a "deny" means
the packet was dropped, not that nothing was listening.

## Design decisions

- **nftables rather than pfSense/OPNsense.** pfSense and OPNsense are FreeBSD appliances
  that need a full VM and a web UI; they cannot be rebuilt and tested automatically in
  a few seconds. nftables is the Linux kernel firewall used by current distributions and
  by many appliances. The concepts (zones, default deny, stateful rules, DNAT/SNAT) are
  the same, and the ruleset is plain text that can be reviewed and versioned.
- **Docker networks as cables only.** Docker filters routed traffic to the addresses it
  assigns and drops broadcasts on internal networks. Each node therefore replaces its
  Docker address with its lab address, so the lab firewall is the only filter between
  zones. Docker's transport subnets are 172.31.1-4.0/24.
- **Tests as the specification.** `tests/policy.tsv` lists what must be allowed and
  denied. A negative control proves that a "deny" is caused by the policy: with an
  accept-all rule inserted, the DMZ → LAN test connects; after reloading, it is blocked again.

## Troubleshooting

| Symptom | Check |
|---|---|
| `firewall` never healthy | `docker compose logs firewall`: a missing zone interface or an `nft -c` error stops start-up |
| No DHCP lease | `docker compose exec firewall tail /var/log/dnsmasq.log`; the `lan` network must not be `internal` |
| A flow is blocked unexpectedly | `docker compose exec firewall nft list counters`, then add a `log` rule; `conntrack -L` shows tracked connections |
| Port 80 on 203.0.113.2 does not answer | `nft list table ip nat` must show the DNAT rule; `dmz-web` must have the firewall as default route (`ip route`) |

## Limitations

- **No 802.1Q VLANs or real switches.** Zones are separate Docker bridges. On real
  equipment each zone would be a VLAN on a trunk to the firewall.
- **IPv4 only.** There is no IPv6 policy.
- **Firewall logs** go to the kernel log of the Docker host, which the tests do not read;
  the tests use the named counters instead.
- **No VPN and no IDS.** Remote access (WireGuard) and an IDS such as Suricata are listed as next steps.
- The classroom lab itself could not be re-run; it is documented from the report.

## Next steps

- WireGuard remote-access VPN into the management zone.
- Send the firewall logs to the monitoring stack of [Project 6](../06-monitoring-alerting-backup/).
- The same policy on OPNsense in a VM, compared with this one.
