# The original classroom lab (Documented)

**Status: Documented.** Summary of my report "Mettre en place et configuration d'un
réseau" (17 Nov 2025), a hands-on lab on real equipment. No configuration files exist
for it: the devices were configured in their web interfaces.

## What was built

| Item | Value in the report |
|---|---|
| Equipment | Belkin router/modem, two switches, a TP-Link Wi-Fi access point, lab PCs (Ubuntu) |
| "Outside" network | 172.20.0.0/24: router WAN 172.20.0.254 (static, gateway 172.20.0.2), access point 172.20.0.1, a PC at 172.20.0.4, DHCP pool .100 to .199 |
| Inside network | 192.168.2.0/24: router LAN 192.168.2.1, DHCP pool .2 to .100 |
| "DMZ" | Router's *DMZ host* feature pointed to 192.168.2.101 |
| Tests | Pings between the two networks, the Apache default page opened on the DMZ host from the outside network |

Screenshots (sanitized copies from the report):
[router DMZ host setting](../evidence/01-router-dmz-host-setting.jpg),
[ping from the LAN to the DMZ host](../evidence/02-ping-lan-to-dmz-host.jpg).

## What this lab taught, and what the reconstruction adds

The router's own page warns: *"The computer in the DMZ is not protected from hacker
attacks."* A consumer router's "DMZ host" forwards **every** port from the internet to
one inside machine, and that machine stays **on the same network as the LAN**. In the
report, the LAN PC pings the DMZ host directly (screenshot 02): nothing separates them.
If that host is compromised, the attacker is already inside the LAN.

A real DMZ is a separate network behind a firewall, with explicit rules:

| | Classroom "DMZ host" | This project |
|---|---|---|
| DMZ placement | Same subnet as the LAN | Own subnet and interface (10.20.20.0/24) |
| Internet → DMZ | All ports forwarded | Only TCP 80, by destination NAT |
| DMZ → LAN | Open | Blocked and counted (tests D1 to D3) |
| Administration | From anywhere on the LAN | SSH only from the management network |
| Proof | Pings | 17 automated allow/deny tests + a negative control |
