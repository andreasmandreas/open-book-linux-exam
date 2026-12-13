# Week 10 (extended): Name resolution, NAT, forwarding and firewalls

A packet arriving at a Linux host passes through the kernel's **netfilter** framework, where rules decide whether it's accepted, dropped, rejected or translated. On RHEL you write those rules through **firewalld**, which sorts traffic into **zones**. This week also covers how names are resolved locally and what NAT and IP forwarding do.

Short version: [week-by-week/Week 10](../week-by-week/Week%2010%20-%20Name%20resolution%20NAT%20forwarding%20and%20firewalls.md)

---

## 1. Name resolution in detail

Programs that use the system resolver (`getaddrinfo()`: ping, ssh, curl, browsers) follow `/etc/nsswitch.conf`:

```text
hosts: files mdns4_minimal [NOTFOUND=return] mymachines dns myhostname
```

| Source | Meaning |
| --- | --- |
| `files` | `/etc/hosts` |
| `mdns4_minimal` | multicast DNS for `*.local` names (UDP 5353, group 224.0.0.251 / ff02::fb); the "minimal" variant only handles `.local` |
| `[NOTFOUND=return]` | if mDNS says a `.local` name doesn't exist, stop: don't leak the query to DNS |
| `mymachines` | local containers/VMs registered with systemd-machined |
| `dns` | nameservers from `/etc/resolv.conf` |
| `myhostname` | always resolves the machine's own hostname and `localhost` |

- `getent hosts name` follows this chain exactly. `dig`/`host` ask DNS directly and can give a different answer (e.g. they don't see `/etc/hosts`).
- Name resolution proves nothing about **identity**: anyone on the LAN can answer an mDNS query, and DNS can be spoofed. Identity comes from TLS certificates or SSH host keys.

---

## 2. NAT and IP forwarding

### 2.1 NAT (Network Address Translation)

| Type | What it rewrites | Typical use |
| --- | --- | --- |
| **Source NAT / masquerading** | the **source** address of outgoing packets to the gateway's public IP | many private hosts share one public IP (home router) |
| **Destination NAT / port forwarding** | the **destination** address and/or port of incoming packets | public port 80 → internal web server 192.168.1.20:8080 |

Example masquerading: `192.168.1.10:51514 → example.com` leaves as `203.0.113.5:62001 → example.com`. The gateway's connection tracking remembers the mapping and translates replies back.

NAT changes addresses; it isn't a security policy. Firewall rules decide what's allowed.

### 2.2 IP forwarding

By default a Linux host only accepts packets addressed **to itself**. To act as a **router** (pass packets from one interface to another), enable forwarding:

```bash
sysctl net.ipv4.ip_forward                     # 0 = off
sudo sysctl -w net.ipv4.ip_forward=1           # on now (runtime)
echo 'net.ipv4.ip_forward = 1' | sudo tee /etc/sysctl.d/90-forward.conf
sudo sysctl -p /etc/sysctl.d/90-forward.conf   # load the file (persistent)
```

Forwarding is **not** needed to redirect one local port to another local port (e.g. 80 → 8080 on the same host): those packets are still addressed to this host and go through the **input** path.

Routing decisions: the kernel chooses the most specific route (longest prefix); `ip route get <ip>` shows the result.

---

## 3. The firewall stack

```
firewall-cmd / firewall-config / Cockpit / NetworkManager
              │  (D-Bus)
          firewalld  (zones, services, runtime vs permanent)
              │
          nftables   (tables, chains, rules: `nft list ruleset`)
              │
          netfilter  (kernel hooks + connection tracking)
```

### 3.1 netfilter (kernel)

Provides **hooks** where packets are inspected:

| Hook | Packets |
| --- | --- |
| prerouting | everything arriving, before the routing decision (DNAT happens here) |
| **input** | addressed to this host |
| **forward** | passing through (router) |
| **output** | created by this host |
| postrouting | everything leaving (SNAT/masquerade here) |

**Connection tracking (conntrack)** makes the firewall **stateful**: it remembers connections, so rules usually only examine the first (NEW) packet, and packets in state ESTABLISHED or RELATED (replies, FTP data, ICMP errors) are accepted automatically.

### 3.2 nftables

The rule framework on RHEL 9 (successor of iptables). **Tables** contain **chains**; a chain is an ordered list of rules, evaluated top to bottom until one gives a verdict (accept, drop, reject, jump…). A **base chain** is attached to a hook, with a **type** (filter, nat, route) and a **priority** (order among chains on the same hook). View with `sudo nft list ruleset`.

### 3.3 firewalld

The RHEL default and recommended interface. It adds:

- **zones**: named rule sets, assigned to interfaces and source addresses;
- **services**: named port/protocol sets (`ssh` = 22/tcp, `http` = 80/tcp; definitions in `/usr/lib/firewalld/services/*.xml`);
- **runtime vs permanent** configuration;
- changes without dropping existing connections.

Use **one** tool: firewalld *or* raw nftables rules, not both, or they overwrite each other. (Debian/Ubuntu's `ufw` is a simpler frontend that thinks in ordered allow/deny lists.)

---

## 4. Zones: how firewalld chooses one

Every incoming packet is handled by **exactly one** zone, chosen in this order:

1. its **source address** matches a source assigned to a zone (most specific match wins);
2. otherwise the zone of the **interface** it arrived on;
3. otherwise the **default zone**.

On RHEL 9 a packet matched by a source zone does **not** fall through to the interface's zone if the source zone doesn't allow it.

```bash
firewall-cmd --get-default-zone           # public
firewall-cmd --get-active-zones           # zones with interfaces/sources
firewall-cmd --get-zone-of-interface=eth0
firewall-cmd --get-zone-of-source=192.168.42.0/24
```

- The **default zone** is just one existing zone designated as the fallback (initially `public`). It isn't a separate zone.
- A zone is **active** when it has at least one interface or source.
- NetworkManager stores each connection's zone (`connection.zone`). Set it with `nmcli con mod NAME connection.zone internal`; a zone set only with `firewall-cmd --change-interface` can be reset when NetworkManager reactivates the connection.

### 4.1 Predefined zones

| Zone | Incoming allowed (besides replies to your own outgoing connections) | Target |
| --- | --- | --- |
| trusted | everything | ACCEPT |
| home, internal | ssh, mdns, ipp-client, samba-client, dhcpv6-client | default |
| work | ssh, ipp-client, dhcpv6-client | default |
| **public** (default) | ssh, dhcpv6-client (+ cockpit on Rocky/RHEL) | default |
| external | ssh; outgoing IPv4 is **masqueraded** | default |
| dmz | ssh | default |
| block | nothing; rejected with ICMP "prohibited" | %%REJECT%% |
| drop | nothing; silently dropped | DROP |

### 4.2 The zone target

The **target** is the verdict for traffic that reached the zone but matched **none** of its rules:

| Target | Effect |
| --- | --- |
| `default` | reject (but ICMP is allowed unless blocked) |
| `ACCEPT` | allow |
| `REJECT` | refuse with an ICMP error |
| `DROP` | discard silently |

The target doesn't override the zone's allowed services. A zone with target DROP that lists `ssh` still allows SSH. Don't confuse "default zone" (global fallback zone) with target `default` (a zone's fallback verdict).

---

## 5. Runtime vs permanent

| | Runtime | Permanent |
| --- | --- | --- |
| Command | `firewall-cmd --add-…` | `firewall-cmd --permanent --add-…` |
| Effective | immediately | after `--reload` or reboot |
| Survives reload/reboot | no | yes |
| Stored in | memory | `/etc/firewalld/` |

Workflows:

- **Permanent + reload** (most common): `--permanent --add-…`, then `--reload`.
- **Try first, then save**: runtime `--add-…`, test, then `--runtime-to-permanent`.
- **Safe test of a risky change**: `--add-service=ssh --timeout=10m` (runtime, auto-reverts).

Factory defaults live in `/usr/lib/firewalld/{zones,services}`; your changes in `/etc/firewalld/`. Commands without `--zone=` act on the **default** zone.

---

## 6. firewall-cmd step by step

### 6.1 Inspect

```bash
sudo firewall-cmd --state
sudo firewall-cmd --list-all                    # default zone: target, interfaces, sources, services, ports, rich rules…
sudo firewall-cmd --list-all --zone=internal
sudo firewall-cmd --list-all-zones
sudo firewall-cmd --get-services                # known service names
sudo firewall-cmd --info-service=http           # ports of a service
```

### 6.2 Open a service or port

```bash
sudo firewall-cmd --permanent --add-service=http
sudo firewall-cmd --permanent --add-port=8080/tcp
sudo firewall-cmd --permanent --remove-service=cockpit
sudo firewall-cmd --reload
sudo firewall-cmd --list-services; sudo firewall-cmd --list-ports
```

### 6.3 Assign sources and interfaces

```bash
sudo firewall-cmd --permanent --zone=internal --add-source=192.168.42.0/24
sudo firewall-cmd --permanent --zone=drop --add-source=172.25.250.13
sudo nmcli con mod "System eth1" connection.zone internal && sudo nmcli con up "System eth1"
sudo firewall-cmd --set-default-zone=internal       # (runtime + permanent)
```

### 6.4 Port forwarding and masquerading

```bash
sudo firewall-cmd --permanent --add-forward-port=port=80:proto=tcp:toport=8080          # local redirect
sudo firewall-cmd --permanent --add-forward-port=port=80:proto=tcp:toport=80:toaddr=192.168.1.20   # to another host (needs forwarding/masquerade)
sudo firewall-cmd --permanent --add-masquerade
sudo firewall-cmd --reload
```

### 6.5 Rich rules

For things zones and services can't express (one source + one port, logging, rate limits, explicit reject):

```bash
sudo firewall-cmd --permanent --add-rich-rule='rule family=ipv4 source address=192.168.42.0/24 service name=ssh accept'
sudo firewall-cmd --permanent --add-rich-rule='rule family=ipv4 source address=192.168.42.0/24 icmp-type name=echo-request reject'
sudo firewall-cmd --permanent --add-rich-rule='rule family=ipv4 source address=192.168.42.0/24 port port=4242 protocol=tcp reject'
sudo firewall-cmd --permanent --add-rich-rule='rule priority=-2 family=ipv4 source address=192.168.42.166 port port=4242 protocol=tcp drop'
sudo firewall-cmd --permanent --add-rich-rule='rule service name=ssh log prefix="ssh-new " level=notice limit value=3/m accept'
sudo firewall-cmd --reload
sudo firewall-cmd --list-rich-rules
```

- Rules with an address need `family=ipv4` or `ipv6`.
- Syntax reference: `man 5 firewalld.richlanguage` (has examples).
- Remove with `--remove-rich-rule='…'` using the exact same text.

### 6.6 IP sets

A named set of addresses, used as one source or in one rule: faster and easier to maintain than thousands of separate rules (e.g. a blocklist).

```bash
sudo firewall-cmd --permanent --new-ipset=badhosts --type=hash:ip    # hash:net for subnets
sudo firewall-cmd --permanent --ipset=badhosts --add-entry=203.0.113.5
sudo firewall-cmd --permanent --ipset=badhosts --add-entries-from-file=/root/blocklist.txt
sudo firewall-cmd --permanent --zone=drop --add-source=ipset:badhosts
sudo firewall-cmd --reload
sudo firewall-cmd --get-ipsets; sudo firewall-cmd --ipset=badhosts --get-entries
```

### 6.7 Panic mode

`firewall-cmd --panic-on` drops **all** traffic in and out, including your own SSH session. Only use it at the console. `--panic-off`, `--query-panic`.

---

## 7. Rule order inside a zone

After the zone is chosen, rules are checked in this order:

1. rich rules with **negative** priority (lowest number first)
2. port forwarding, masquerading
3. logging rules
4. **deny** rules (rich rules with reject/drop, ICMP blocks)
5. **allow** rules (services, ports, protocols, rich accept rules)
6. rich rules with positive priority
7. the zone's **target**

Consequences:

- A reject rich rule (priority 0) beats `--add-service` for the same traffic: deny comes before allow.
- To make one host's rule win over a broader subnet rule, give it a lower priority number:

```bash
# drop 192.168.42.166 completely on port 4242, reject the rest of its subnet
sudo firewall-cmd --permanent --add-rich-rule='rule priority=-2 family=ipv4 source address=192.168.42.166 port port=4242 protocol=tcp drop'
sudo firewall-cmd --permanent --add-rich-rule='rule priority=-1 family=ipv4 source address=192.168.42.0/24 port port=4242 protocol=tcp reject'
sudo firewall-cmd --reload
```

---

## 8. Drop vs reject

| | DROP | REJECT |
| --- | --- | --- |
| Reply | none | ICMP error / TCP RST |
| Client sees | timeout (slow) | immediate "refused/prohibited" |
| Pros | gives scanners less information, costs no reply packets | fast failure, easier debugging, friendlier to legitimate users |
| Cons | slow failures, harder to troubleshoot | confirms a host/firewall exists |

Common compromise: drop in internet-facing zones, reject internally, and allow rate-limited ICMP echo for monitoring.

---

## 9. Troubleshooting "the port is open but it doesn't work"

1. Is anything listening? `ss -tlnp | grep PORT`. Nothing → the service isn't running, or it failed to bind (check SELinux port labels).
2. Listening on `127.0.0.1` only? → not reachable remotely.
3. Which zone handles the client? `--get-zone-of-source` / `--get-active-zones`: a source assignment may override the interface zone.
4. Is the port open **in that zone**, and in the **runtime** config? (`--list-all --zone=…`; did you `--reload`?)
5. A higher-priority rich rule rejecting it?
6. SELinux: service may not bind to a non-standard port (`semanage port -l | grep …`).
7. Test: `nc -zv host port` → refused (nothing listening or REJECT) vs timeout (DROP or routing).

Why do established connections keep working after a new blocking rule? Conntrack accepts ESTABLISHED/RELATED packets before the rules for NEW connections are examined, so only new connections are affected.

---

## 10. Common mistakes

| Mistake | Fix |
| --- | --- |
| `--permanent` without `--reload` | change isn't live yet |
| runtime change only | lost on reload/reboot: `--runtime-to-permanent` |
| forgot `--zone=` | changed the default zone, not the intended one |
| expecting source rules to fall back to the interface zone | one zone per packet; source wins |
| a source in `block` "also blocks ping" | nothing is allowed in block |
| rich rule without `family=` when using addresses | add `family=ipv4` |
| non-standard port opened but service still fails | SELinux port label |
| `--panic-on` over SSH | you're locked out |
