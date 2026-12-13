# Week 8 (extended): Networking basics

The kernel holds the **live** network state: interfaces, addresses, routes, sockets. **NetworkManager** stores persistent configuration as connection profiles and applies them to the kernel. Applications use **sockets** to listen and connect. Most network troubleshooting means checking these layers one by one.

Short version: [week-by-week/Week 08](../week-by-week/Week%2008%20-%20Networking%20basics.md)

---

## 1. Who does what

| Layer | Responsibility | Examples / tools |
| --- | --- | --- |
| Hardware | send and receive signals and frames | Ethernet/Wi-Fi adapter, MAC address; `ethtool` |
| Kernel + drivers | interfaces, IP addresses, routing, TCP/UDP, packet filtering | `ip`, `ss`, netfilter |
| Userspace services | configure the network, resolve names | NetworkManager (`nmcli`), resolver, systemd-resolved |
| Applications | speak application protocols | `sshd`, web server, `curl`, `ssh` |

- The **MAC address** belongs to the network interface (NIC), not the computer. A machine with two NICs has two MACs.
- One interface can carry **several IP addresses**.

---

## 2. Interface names

RHEL uses **predictable** names derived from the hardware location, so names don't swap between boots (old `eth0`/`eth1` were assigned in detection order).

| Part | Meaning | Example |
| --- | --- | --- |
| `en` / `wl` / `ww` | Ethernet / WLAN / WWAN | |
| `oN` | on-board device index N | `eno1` |
| `sN` | PCI hot-plug slot N | `ens3` |
| `pBsS` | PCI bus B, slot S | `enp0s3`, `wlp4s0` |
| `fN` | function N on a multi-port card | `enp0s1f1` |

Cloud and virtual machines often still show `eth0`. `lo` is the loopback interface (`127.0.0.1`, `::1`).

---

## 3. Inspecting the live state with `ip`

```bash
ip a                     # addresses of all interfaces (ip addr show)
ip -br a                 # brief: one line per interface
ip l                     # links: state (UP/DOWN), MAC, MTU
ip -s link show eth0     # packet/error counters (watch -n 1 to see them change)
ethtool eth0             # layer 2: speed, duplex, "Link detected: yes"
ip r                     # routing table
ip r get 8.8.8.8         # which route/interface/source address a packet would use
```

### Reading `ip a`

```text
2: eth0: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc fq_codel state UP
    link/ether 52:54:00:12:34:56 brd ff:ff:ff:ff:ff:ff
    inet 172.25.250.11/24 brd 172.25.250.255 scope global noprefixroute eth0
    inet6 fe80::5054:ff:fe12:3456/64 scope link
```

- `UP` = administratively up; `LOWER_UP` = physical link detected. An interface can be up without a cable/link and without an IP address.
- `inet 172.25.250.11/24`: IPv4 address with prefix length. `/24` means the first 24 bits are the **network** part (`172.25.250.0`) and the rest the host part.
- `dynamic` on the line = obtained via DHCP; missing = static.

### Prefix length and netmask

| Prefix | Netmask | Addresses |
| --- | --- | --- |
| /8 | 255.0.0.0 | 16 777 216 |
| /16 | 255.255.0.0 | 65 536 |
| /24 | 255.255.255.0 | 256 |
| /25 | 255.255.255.128 | 128 |
| /26 | 255.255.255.192 | 64 |
| /32 | 255.255.255.255 | 1 (single host) |

A **wrong prefix** breaks communication subtly: with `/32` the host thinks nothing else is local, so it can't even reach its gateway; with a too-large prefix it thinks remote hosts are local and tries to reach them directly (ARP) instead of via the gateway.

### Routing

```text
default via 172.25.250.254 dev eth0 proto static metric 100
172.25.250.0/24 dev eth0 proto kernel scope link src 172.25.250.11 metric 100
```

- The kernel picks the **most specific** matching route (longest prefix). Among equal ones, the lowest **metric** wins.
- The **default route** (`0.0.0.0/0`, "default via GATEWAY") catches everything without a more specific route. A host that only talks to its own subnet doesn't need one.
- Temporary changes: `sudo ip r add 10.0.0.0/24 via 172.25.250.1`, `sudo ip r del …`.

**Important:** `ip addr add` / `ip route add` change only the running kernel. They're lost on reboot or when NetworkManager reapplies the profile. Persistent configuration goes through NetworkManager.

### Connectivity tests

```bash
ping -c 3 172.25.250.254     # ICMP echo (may be blocked by firewalls)
tracepath example.com        # path and MTU, no root needed
ss -tulpn                    # what listens locally
```

---

## 4. NetworkManager and `nmcli`

### 4.1 Devices and connection profiles

- A **device** is an interface (`eth0`).
- A **connection (profile)** is a saved set of settings: addresses or DHCP, gateway, DNS, firewall zone, autoconnect… Each profile has a unique name (often the interface name, or "System eth0", "Wired connection 1").
- A device can have **several** profiles (office-static, home-dhcp), but **one active** at a time.
- Profiles are stored in `/etc/NetworkManager/system-connections/NAME.nmconnection` (keyfile format). After editing a file by hand: `nmcli con reload`.
- NetworkManager also writes `/etc/resolv.conf` and assigns interfaces to firewalld zones.

### 4.2 Commands

| Command | Purpose |
| --- | --- |
| `nmcli dev status` | devices, type, state, active profile |
| `nmcli dev show eth0` | device details incl. current IP, gateway, DNS |
| `nmcli con show` | all profiles (`--active` = only active) |
| `nmcli con show NAME` | all settings of a profile; lowercase = configured, `IP4.*` uppercase = live values |
| `nmcli con add …` | new profile |
| `nmcli con mod NAME setting value` | change a setting (`+setting` adds, `-setting` removes a value) |
| `nmcli con up NAME` | activate (or re-activate to apply changes) |
| `nmcli con down NAME` / `nmcli dev dis eth0` | deactivate / disconnect device |
| `nmcli con del NAME` | delete profile and its file |
| `nmcli con reload` | re-read profile files |
| `nmcli dev reapply eth0` | apply changed settings without a full down/up |
| `nmcli gen permissions` | what this user may change (less over SSH without sudo) |

Tab completion works for nmcli options and values, which is very useful in an exam.

### 4.3 Step by step: create a static profile

Task: on the available Ethernet interface, create and activate a profile `static` with 172.25.250.111, netmask 255.255.255.0, gateway and DNS 172.25.250.254.

```bash
nmcli dev status                       # find the interface: eth0, and its current profile
sudo nmcli con add con-name static type ethernet ifname eth0 \
     ipv4.method manual \
     ipv4.addresses 172.25.250.111/24 \
     ipv4.gateway 172.25.250.254 \
     ipv4.dns 172.25.250.254
sudo nmcli con up static               # activates static, deactivates the old profile on eth0
nmcli con show --active                # static on eth0
ip -br a show eth0                     # 172.25.250.111/24
ip r                                   # default via 172.25.250.254
cat /etc/resolv.conf                   # nameserver 172.25.250.254
```

- `type ethernet` for a wired interface (check the TYPE column of `nmcli dev status`).
- `ipv4.method manual` = static (disables DHCP); `auto` = DHCP.
- Netmask 255.255.255.0 = `/24`.
- If you're connected over SSH through that interface and the address changes, `con up` disconnects you. Reconnect to the new address or use the console.
- To make sure the old DHCP profile doesn't come back at boot: `sudo nmcli con mod "OLD" connection.autoconnect no`.

### 4.4 Step by step: add a second address without removing the first

```bash
sudo nmcli con mod static +ipv4.addresses 172.25.250.211/24
sudo nmcli con up static             # con mod only changes the saved profile; this applies it
ip -br a show eth0                   # both addresses
```

`nmcli con mod` on an **active** profile doesn't change the live interface until you run `con up` (or `dev reapply`). You don't need `con down` first; over SSH that would cut your session before you could run `up`.

### 4.5 Other useful settings

```bash
sudo nmcli con mod static ipv4.method auto ipv4.addresses '' ipv4.gateway ''   # back to DHCP
sudo nmcli con mod static connection.autoconnect yes
sudo nmcli con mod static connection.zone internal      # firewalld zone (week 10)
sudo nmcli con mod static ipv6.method disabled
```

---

## 5. Ports, sockets and connections

- A **port** is a 16-bit number (0–65535) identifying a service on an IP address. Ports < 1024 are privileged (binding needs root or a capability). `/etc/services` maps well-known ports to names (22 ssh, 80 http, 443 https…).
- A **socket** is a kernel endpoint: protocol + IP + port. A **connection** (TCP) is a pair of sockets: client IP:port ↔ server IP:port.
- **UNIX domain sockets** are local-only IPC endpoints that appear as files (`/run/…/*.sock`), shown as `u_str` in `ss`.

### Server and client side

| Server | Client |
| --- | --- |
| `bind()` to an address and port | `connect()` to server IP:port |
| `listen()` | the kernel picks the source IP (by routing) and a random **ephemeral** port |
| `accept()` → a new socket per client; the listener stays | |

### Bind addresses

| Bound to | Reachable from |
| --- | --- |
| `127.0.0.1:5555` | only this machine (loopback) |
| `172.25.250.11:5555` | only via that address |
| `0.0.0.0:5555` or `*:5555` (IPv6: `[::]`) | all local IPv4 (IPv6) addresses |

Two programs can't both listen on the same address **and** port, but can use the same port on different addresses. Listening doesn't mean reachable: the firewall can still block it.

### `ss`

```bash
ss -tulpn        # -t TCP, -u UDP, -l listening, -p process (needs root for others' processes), -n numeric
ss -tan          # all TCP sockets incl. established
ss -tn state established '( dport = :22 or sport = :22 )'
```

Columns: `State` (LISTEN, ESTAB, TIME-WAIT…), `Local Address:Port`, `Peer Address:Port`, `Process`. `ss` replaces the old `netstat`.

### Test with netcat (`nc`, package `nmap-ncat`)

```bash
nc -l 5555                      # listen on all addresses, port 5555
nc -l 127.0.0.1 5556            # listen only on loopback
nc -zv serverb 5555             # from another host: just test the port
nc serverb 5555                 # connect and type; text appears on the other side
```

### Interpreting connection results

| Result | Meaning |
| --- | --- |
| connected | host reached and a program accepted |
| **Connection refused** | host reached, but nothing listens on that port (TCP RST), or a firewall REJECT rule |
| **timeout** / no answer | packets dropped: firewall DROP, wrong route, host down, wrong IP |
| No route to host | no route, or the host isn't answering ARP, or ICMP host-prohibited reject |

---

## 6. Hostname and name resolution

### Hostname

```bash
hostnamectl                                    # static hostname, OS, kernel…
sudo hostnamectl hostname server1.lab.example.com   # persistent (/etc/hostname) + running
hostname -f                                    # fully qualified name
```

`hostname newname` alone changes only the running name (lost on reboot).

### Resolution order

1. `/etc/nsswitch.conf` line `hosts: files dns myhostname` sets the order.
2. `files` = `/etc/hosts`: static entries, `IP  canonical-name  aliases…`.
3. `dns` = nameservers from `/etc/resolv.conf`, tried top to bottom (NetworkManager generates this file from the profile's `ipv4.dns`).

```text
# /etc/hosts
172.25.250.10   servera.lab.example.com   servera   client-review4
```

The first name after the IP is the **canonical** hostname; the rest are **aliases**. All of them resolve to that IP on this machine.

### Tools

| Tool | Uses | Note |
| --- | --- | --- |
| `getent hosts name` | nsswitch order (files, then DNS) | resolves like real programs do |
| `host name`, `host IP` | DNS only | quick forward/reverse lookup |
| `dig name` / `dig +short name` | DNS only | detailed; package `bind-utils` |
| `ping name` | system resolver | resolves and tests reachability |

`dig` and `host` ignore `/etc/hosts`, so an alias that works with `ping` won't show up there. A server listed in `resolv.conf` may also refuse queries from your network.

---

## 7. Troubleshooting checklist (bottom-up)

1. **Link:** `ip l` (UP, LOWER_UP?), `ethtool eth0` (Link detected?).
2. **Address:** `ip -br a`. Right IP and prefix? DHCP gave one?
3. **Local subnet:** `ping` the gateway.
4. **Routing:** `ip r`. Default route? `ip r get <target>`.
5. **Name resolution:** `getent hosts name`, `cat /etc/resolv.conf`, `dig name`.
6. **Remote service:** `nc -zv host port`: refused vs timeout.
7. **Local service:** `ss -tulpn`. Listening, and on which address?
8. **Firewall / SELinux:** week 10 and week 12.
9. **Persistence:** is it in the NM profile (`nmcli con show NAME`), not just `ip`?

---

## 8. Common mistakes

| Mistake | Fix |
| --- | --- |
| using `ip addr add` for a persistent address | `nmcli con mod … +ipv4.addresses …` + `con up` |
| `con mod` but no change visible | `nmcli con up NAME` |
| `con down` over SSH | just `con up` the profile |
| `/32` for netmask 255.255.255.0 | `/24` |
| leading `#` copied into a command | it's a comment, nothing runs |
| expecting `dig` to find `/etc/hosts` entries | use `getent hosts` |
| service listens on 127.0.0.1 only | change its bind address |
