# Week 10 — Name resolution, NAT, forwarding and firewalls

The Linux firewall is layered: netfilter in the kernel does the filtering, nftables writes the rules, firewalld manages them through zones; every incoming packet lands in exactly one zone.

## Name resolution order

- Apps using the system resolver (`getaddrinfo()`) follow `/etc/nsswitch.conf`: `hosts: files mdns4_minimal [NOTFOUND=return] mymachines dns`. `files` = `/etc/hosts`; `mdns4_minimal` = `.local` names via multicast (UDP 5353, 224.0.0.251 / ff02::fb); `[NOTFOUND=return]` stops failed `.local` lookups leaking to DNS; `mymachines` = local containers.
- `dig` queries DNS directly, so it can disagree with `getent hosts`. mDNS names can be claimed by any peer: name resolution proves no identity, use TLS certs or SSH host keys.

## NAT and IP forwarding

- Source NAT / masquerading: private hosts share the gateway's public IP (192.168.1.10:51514 → 203.0.113.5:62001); the gateway tracks the mapping. Destination NAT / port forwarding: incoming port → another address or port. NAT translates addresses; firewall rules decide what is allowed.
- Routing chooses the most specific route (`ip route get 8.8.8.8`).
- IP forwarding lets the host pass packets between interfaces (act as router/NAT gateway): `sysctl net.ipv4.ip_forward`, `sudo sysctl -w net.ipv4.ip_forward=1`; persist in `/etc/sysctl.d/*.conf`, load with `sysctl -p`. Not needed to redirect one local port to another, because the packet is still delivered to this host (input path, not forward).

## netfilter → nftables → firewalld

- netfilter: kernel framework for filtering, NAT and port translation; provides hooks where packets are intercepted; conntrack makes it stateful.
- nftables (`nft`): the rule framework on RHEL 9, replaces iptables. Tables contain chains; a chain is an ordered list of rules evaluated until one gives a verdict. A base chain attaches to a hook: `input` (to this host), `output` (from this host), `forward` (through this host), plus prerouting/postrouting for NAT. Chain type = role (filter, nat), priority = order at that hook.
- firewalld: daemon and recommended frontend (`firewall-cmd`, D-Bus) with zones, services, runtime vs permanent config and dynamic updates without reload. Configure in one place only (firewalld or raw nftables, not both).
- ufw thinks in ordered allow/deny lists; firewalld in zones bound to sources and interfaces. Both are stateful.

## How firewalld picks a zone

1. Source address assigned to a zone → that zone (most specific; checked first).
2. Otherwise the zone of the incoming interface.
3. Otherwise the default zone (initially `public`; `lo` is in `trusted`).

The default zone is a designation of an existing zone, not a separate one. A zone is active when it has an interface or source. NetworkManager assigns interfaces to zones (`nmcli con mod NAME connection.zone internal`); setting it only via `firewall-cmd` can be overridden after reconnect/reboot.

## Zones and targets

- Zone = set of rules (services, ports, protocols, rich rules, forward ports, masquerade) applied to traffic from its sources/interfaces.
- Target = fallback verdict for traffic no rule in the zone decided: `default` (reject, but ICMP allowed unless blocked), `ACCEPT`, `REJECT`, `DROP`. The target does not affect the services/ports listed; they are still accepted.
- "Default zone" (global setting: where unassigned traffic goes) is unrelated to a zone whose target is `default`.

| Zone | Incoming traffic allowed (besides replies to outgoing) |
| --- | --- |
| trusted | everything |
| home / internal | ssh, mdns, ipp-client, samba-client, dhcpv6-client |
| work | ssh, ipp-client, dhcpv6-client |
| public (default) | ssh, dhcpv6-client (+ cockpit on Rocky) |
| external | ssh; outgoing IPv4 is masqueraded |
| dmz | ssh |
| block | nothing; rejects with ICMP prohibited |
| drop | nothing; silently dropped |

Putting a source in `block` rejects SSH and ping alike, because the source match wins over the interface zone and nothing in `block` is allowed.

## firewall-cmd

```bash
firewall-cmd --get-default-zone | --set-default-zone=ZONE
firewall-cmd --get-zones | --get-active-zones | --list-all [--zone=Z] | --list-all-zones
firewall-cmd --get-zone-of-interface=eth0 | --get-zone-of-source=IP
firewall-cmd --zone=public --add-service=http      # runtime only
firewall-cmd --permanent --zone=public --add-port=8080/tcp && firewall-cmd --reload
firewall-cmd --add-source=192.168.42.0/24 --zone=internal
firewall-cmd --change-interface=eth1 --zone=internal
firewall-cmd --add-forward-port=port=80:proto=tcp:toport=8080
firewall-cmd --add-masquerade
firewall-cmd --add-service=ssh --timeout=15m       # auto-reverts; runtime only
firewall-cmd --runtime-to-permanent
firewall-cmd --panic-on | --panic-off | --query-panic
firewall-cmd --get-services                        # XML in /usr/lib/firewalld/services
```

- Runtime config is live until reload/reboot (safe for testing). Permanent config (`--permanent`) is stored in `/etc/firewalld` and applied on `--reload` or boot. Defaults live in `/usr/lib/firewalld/{zones,services}`. Omitting `--zone` changes the default zone.
- Rich rules (`man 5 firewalld.richlanguage`) for fine control, need `family`: `firewall-cmd --add-rich-rule='rule family=ipv4 source address=192.168.42.0/24 icmp-type name=echo-request reject'`. `priority=` orders them (lower first); deny rules can override allowed services.
- IP sets: named groups of addresses (`hash:ip`, `hash:net`), e.g. a blocklist of thousands of IPs used as one zone source or one rule. Easier to maintain (add/remove members) and faster than one rule per IP. `firewall-cmd --permanent --new-ipset=bad --type=hash:net`, `--ipset=bad --add-entry=...`, `--get-ipsets`.
- Panic mode drops all traffic, including your own SSH session.

## Drop vs reject ICMP

- Drop: no reply, the host looks down; scanners and ping sweeps learn less; costs no reply packets.
- Reject: explicit ICMP error; clients fail fast, easier to debug, friendlier to legitimate users, but reveals a firewall. Common compromise: allow rate-limited echo requests for monitoring.

## Why things still work or still fail

- Established connections keep working after a "block new" rule because conntrack accepts packets in state ESTABLISHED/RELATED; rules usually match NEW only.
- A port allowed for a source can still fail if nothing listens, the service binds only to 127.0.0.1, the service is down, a higher-priority rich rule rejects it, the source is in another zone than expected, or SELinux blocks the port.
