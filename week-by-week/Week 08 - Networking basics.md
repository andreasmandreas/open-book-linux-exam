# Week 8 — Networking basics

The kernel holds the live network state (addresses, routes, sockets); NetworkManager stores persistent profiles and applies them; applications bind, listen and connect through sockets.

## Who does what

| Layer | Responsibility | Examples |
| --- | --- | --- |
| Hardware | send/receive signals and frames | Ethernet or Wi-Fi adapter |
| Kernel + drivers | interfaces, IP, routing, TCP/UDP, packet filtering | addresses, routing table, connections, netfilter |
| Userspace services | configure networking, name resolution | NetworkManager, resolver, systemd-resolved |
| Applications | application protocols | sshd, web server, curl |

The MAC belongs to the interface (NIC), not the computer; one interface can hold several IPs.

## Interface naming (predictable names since RHEL 7)

- Prefix: `en` Ethernet, `wl` WLAN, `ww` WWAN. Suffix: `oN` on-board index N (`eno1`), `sN` PCI hotplug slot N (`ens3`), `pMsN` PCI bus M slot N (`wlp4s0`), plus `fN` function on multi-port cards (`enp0s1f1`).
- Old `eth0`, `eth1` were assigned in probe order and could swap between boots.

## Inspecting with `ip`

- `ip a` (addresses), `ip l` (links), `ip -s link show eth0` (statistics; wrap in `watch -n 1`), `ethtool eth0` (layer 2: speed, link detected).
- `ip r` (routing table; lower metric = preferred), `ip r get 8.8.8.8` (which route a packet would take), `sudo ip r add 10.0.0.0/24 dev eth1`, `ip r del ...`.
- `ping -c 3 host` (ICMP; may be blocked by a firewall), `tracepath host`.
- An interface can be administratively up without an IP, and up does not mean link is working. A `/24` prefix says the first 24 bits are the network part. A wrong mask makes the host think local neighbours are remote (or vice versa), so traffic goes to the wrong place. A default route (`0.0.0.0/0` via gateway) catches everything without a more specific route; a host only reaching its own subnet does not need one.
- `ip` changes only the running kernel state and is lost on reboot or reactivation.

## NetworkManager (`nmcli`)

- Device = physical/virtual interface. Connection = profile of settings for one device (unique name, often the interface name). Many profiles per device, only one active.
- Profiles live in `/etc/NetworkManager/system-connections/*.nmconnection` (key `method=manual` ↔ CLI `ipv4.method manual`). After hand-editing: `nmcli con reload`.
- NM also sets per-interface DNS and assigns interfaces to firewalld zones.

| Command | Purpose |
| --- | --- |
| `nmcli dev status` / `nmcli dev show` | device states / details |
| `nmcli con show [--active] [name]` | list profiles / one profile's settings |
| `nmcli con add con-name eth1 type ethernet ifname eth1 ipv4.method manual ipv4.addresses 192.0.2.10/24 ipv4.gateway 192.0.2.1` | new static profile |
| `nmcli con mod name ipv4.dns 1.1.1.1` (`+ipv4.dns` add, `-` remove) | change settings (re-activate to apply) |
| `nmcli con up name` / `nmcli dev dis eth1` | activate / disconnect |
| `nmcli con del name` | delete profile and file |
| `nmcli gen permissions` | what this user may change (fewer rights over SSH) |

## Ports, sockets, connections

- A port is a 16-bit number (0–65535) on an IP; `/etc/services` maps well-known ports to names. A socket is a kernel-managed endpoint (IP + port + protocol). A connection is a pair of sockets. UNIX domain sockets (`u_str`, `.sock` files) are local IPC only.
- Server: bind (choose local address + port) → listen → accept; each accepted client gets its own socket while the listener stays. Client: connect; the kernel picks the source address and an ephemeral port.
- Bind address: `127.0.0.1` = loopback only; one interface IP = only that address; `0.0.0.0` (or `*`, `[::]`) = all local IPv4 addresses.
- Two processes cannot normally listen on the same address + port, but can on the same port with different addresses. Listening does not mean the firewall lets traffic in.
- `ss -tulpn` / `ss -patun`: `-t` TCP, `-u` UDP, `-l` listening, `-a` all, `-p` process, `-n` numeric. Shows local/peer address:port, state (LISTEN, ESTAB, TIME-WAIT) and owning process. Replaces `netstat`.
- Test with `nc -l 5000` on one side and `nc host 5000` on the other.
- Results: success = reached and accepted; Connection refused = host reached but nothing listening or a reject rule (RST/ICMP); timeout = no answer (dropped by firewall, wrong route, host down).

## Hostname and DNS

- `hostnamectl hostname name` (stored in `/etc/hostname`), `hostnamectl status`.
- `/etc/hosts`: static local mappings. `/etc/nsswitch.conf` `hosts: files dns` sets the order. `/etc/resolv.conf`: nameservers tried top to bottom; let NM generate it (`nmcli con mod name ipv4.dns ...`).
- Tools: `getent hosts name` (uses nsswitch, like apps do), `host name` / `host IP`, `dig name` (DNS only, needs FQDN). A server listed as resolver may still refuse queries from your network.
