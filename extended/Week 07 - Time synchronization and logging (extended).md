# Week 7 (extended): Time synchronization and logging

Logs are only useful if their timestamps are right and comparable across machines, so time synchronization comes first. On RHEL, `chronyd` keeps the clock correct over NTP; `systemd-journald` collects almost all log messages; `rsyslog` writes them to text files or forwards them; `logrotate` keeps files from filling the disk.

Short version: [week-by-week/Week 07](../week-by-week/Week%2007%20-%20Time%20synchronization%20and%20logging.md)

---

## 1. Why accurate time matters

- **Log correlation**: reconstructing an incident across a web server, database and firewall only works if their clocks agree.
- **Scheduling**: cron, timers, backups.
- **Security**: TLS certificates have validity windows; Kerberos/Active Directory reject logins if clocks differ by more than about 5 minutes; tokens and keys expire.
- **Distributed systems**: ordering events, leases, cluster membership.

Best practice: keep all servers in **UTC** (no time zones or daylight-saving jumps in logs) and synchronize them over NTP.

---

## 2. Clocks and time zones

| Clock | Where | Used |
| --- | --- | --- |
| system clock | kernel (software) | while the OS runs; corrected by chronyd |
| hardware clock (RTC) | battery-powered chip | keeps time while powered off; read at boot |

The RTC should store **UTC** (`RTC in local TZ: no`). Local time is just UTC plus the zone offset, applied when displayed.

```bash
timedatectl                                  # overview: local, UTC, RTC, zone, NTP state
timedatectl list-timezones | grep Tallinn
sudo timedatectl set-timezone Europe/Tallinn # IANA zone database names
sudo timedatectl set-ntp true                # enable NTP sync (starts chronyd)
sudo timedatectl set-time '2026-12-13 15:00' # only works with NTP off
tzselect                                     # interactive zone picker (prints the name)
```

`timedatectl` output explained:

| Line | Meaning |
| --- | --- |
| Local time / Universal time | same instant, local zone vs UTC |
| RTC time | hardware clock (should equal UTC) |
| Time zone | e.g. `Europe/Tallinn (EET, +0200)` |
| System clock synchronized: yes | chrony has locked onto a source |
| NTP service: active | chronyd is running |
| RTC in local TZ: no | RTC in UTC (correct) |

---

## 3. NTP and chrony

### 3.1 Stratum

NTP servers form a hierarchy. The **stratum** is the distance from a reference clock:

| Stratum | What |
| --- | --- |
| 0 | reference clock: atomic clock, GPS receiver (not on the network) |
| 1 | server directly attached to a stratum 0 device |
| 2 | syncs from stratum 1 (typical public pool servers) |
| … | each hop adds 1 |
| 16 | unsynchronized |

Lower is closer to the source, but a nearby stratum 3 server can be more accurate in practice than a distant stratum 1.

### 3.2 chronyd and chronyc

- `chronyd` (service `chronyd`): the daemon. It adjusts the system clock gradually (slewing) or steps it when far off at start, measures the local clock's drift and saves it in the `driftfile`, so it stays accurate while offline.
- `chronyc`: the command-line client.

`/etc/chrony.conf` (RHEL defaults plus common additions):

```text
# a pool name that resolves to several servers
pool 2.rhel.pool.ntp.org iburst
# a specific server
server classroom.example.com iburst
driftfile /var/lib/chrony/drift
# step the clock if it's off by more than 1 s, during the first 3 updates
makestep 1.0 3
# let the kernel copy system time to the RTC every ~11 minutes
rtcsync
# act as an NTP server for this network (UDP 123)
#allow 192.168.0.0/16
```

Comments go on their own lines (starting with `#`), as in every config file covered in this course.

`iburst` sends four quick requests at start-up, so the first synchronization takes seconds instead of minutes.

**Step by step: synchronize with a specific server**

```bash
sudo vim /etc/chrony.conf
#   comment out the "pool" line, add:
#   server classroom.example.com iburst
sudo systemctl restart chronyd
chronyc sources -v          # wait a few seconds; '^*' marks the selected source
chronyc tracking            # Reference ID, Stratum, System time offset
timedatectl                 # System clock synchronized: yes
```

`chronyc sources` symbols: `^` = server, `=` = peer; `*` = current best source, `+` = acceptable, `-` = not used, `?` = unreachable, `x` = false ticker.

To serve time to other hosts: `allow <subnet>` in chrony.conf, restart, open the firewall: `firewall-cmd --permanent --add-service=ntp && firewall-cmd --reload`.

---

## 4. The logging architecture on RHEL

```
kernel (printk) ─┐
early boot ──────┤
service stdout/stderr ─┼──► systemd-journald ──► /run/log/journal or /var/log/journal (binary, indexed)
syslog() / logger ─────┘            │
                                    └──► rsyslog (imjournal) ──► /var/log/messages, secure, cron, maillog …
                                                             └──► remote log server (omfwd)
applications writing their own files (e.g. /var/log/httpd/*) ─► not in the journal
```

- **journald** collects messages with structured fields (unit, PID, UID, priority, executable…), stores them in an indexed binary journal, and forwards them.
- **rsyslog** reads from the journal and writes classic text files and/or sends them to a central server.
- Programs that write directly to their own log files bypass both (unless configured otherwise).

---

## 5. journald

### 5.1 Storage modes

Set `Storage=` in `/etc/systemd/journald.conf`, or better in a drop-in `/etc/systemd/journald.conf.d/*.conf`:

| `Storage=` | Where | Survives reboot? |
| --- | --- | --- |
| `volatile` | `/run/log/journal` (tmpfs, RAM) | no |
| `persistent` | `/var/log/journal` (created if missing) | yes |
| `auto` (default) | persistent **only if** `/var/log/journal` exists | depends |
| `none` | nothing kept (forwarding still works) | — |

**Step by step: make the journal persistent**

```bash
sudo mkdir -p /etc/systemd/journald.conf.d
printf '[Journal]\nStorage=persistent\n' | sudo tee /etc/systemd/journald.conf.d/persistent.conf
sudo systemctl restart systemd-journald
sudo journalctl --flush                  # move the current logs from /run to /var
ls -ld /var/log/journal                  # now exists
journalctl --disk-usage
# after the next reboot:
journalctl --list-boots                  # more than one boot listed
```

Alternative with `Storage=auto`: just `sudo mkdir /var/log/journal` and restart journald. Check effective settings with `systemd-analyze cat-config systemd/journald.conf`.

### 5.2 Size limits and flood protection

- Defaults: use at most **10%** of the filesystem and keep at least **15%** free (`SystemMaxUse=`, `SystemKeepFree=`; `Runtime…` for `/run`). Journal files are rotated roughly monthly.
- Manual cleanup: `journalctl --vacuum-size=200M`, `--vacuum-time=2weeks`.
- Rate limiting per service: `RateLimitIntervalSec=30s` + `RateLimitBurst=10000`. Messages beyond that are dropped (and a "suppressed" note is logged).

### 5.3 Forward Secure Sealing (FSS)

Makes tampering with stored logs **detectable**:

```bash
sudo journalctl --setup-keys --interval=10s   # prints a verification key: store it OFF the host
sudo journalctl --verify --verify-key=KEY     # later: check integrity
```

The sealing key stays on the host and evolves (old keys can't be recomputed), so an attacker can't re-seal modified old entries. It can't prevent deletion, and it needs persistent storage. Default sealing interval is 15 minutes.

### 5.4 Querying with journalctl

```bash
journalctl                          # everything, oldest first (pager)
journalctl -r                       # newest first
journalctl -n 20                    # last 20 lines
journalctl -f                       # follow live
journalctl -b / -b -1               # this boot / previous boot
journalctl --list-boots
journalctl -u sshd                  # one unit
journalctl -p err                   # priority err and more severe (also: -p 3, -p warning..emerg)
journalctl -t mytag                 # syslog identifier (tag from logger -t)
journalctl _COMM=sshd               # field match: process name
journalctl _UID=1001                # field match: user
journalctl --facility=authpriv      # syslog facility
journalctl --since "1 hour ago" --until "10 min ago"
journalctl --since "2026-12-13 09:00"
journalctl -o verbose -n 1          # all fields of an entry
journalctl -k                       # kernel messages (like dmesg)
```

Combine freely: `journalctl -u sshd -p warning --since today`. Lines with priority notice/warning are shown bold, err and worse in red.

---

## 6. Syslog priorities and facilities

### 6.1 Priorities (severity)

| Code | Name | Meaning |
| --- | --- | --- |
| 0 | emerg | system unusable |
| 1 | alert | action needed immediately |
| 2 | crit | critical condition |
| 3 | err | error |
| 4 | warning | warning |
| 5 | notice | normal but significant |
| 6 | info | informational |
| 7 | debug | debugging |

### 6.2 Facilities (source category)

| Facility | Code | Used by |
| --- | --- | --- |
| kern | 0 | kernel |
| user | 1 | user programs (default for `logger`) |
| mail | 2 | mail system |
| daemon | 3 | system daemons |
| auth / authpriv | 4 / 10 | authentication (authpriv = private, e.g. sudo, sshd) |
| cron | 9 | cron |
| local0 … local7 | 16–23 | free for your own applications |

A **selector** is `facility.priority` and means "this priority **and everything more severe**":

| Selector | Matches |
| --- | --- |
| `authpriv.info` | authpriv messages with priority info … emerg |
| `local0.*` | all local0 messages |
| `*.err` | errors and worse from every facility |
| `mail.none` | exclude mail (used in lists: `*.info;mail.none`) |
| `cron.=info` | exactly info |

### 6.3 Writing log messages: `logger`

```bash
logger "simple message"                          # user.notice, tag = your username
logger -p local0.err -t backup "disk full"       # facility.priority and tag
journalctl -t backup -n 1
```

---

## 7. rsyslog

Configuration: `/etc/rsyslog.conf` plus `/etc/rsyslog.d/*.conf` (the main file includes them). Man page: `man rsyslog.conf`.

### 7.1 Rules

```text
# default RHEL rules (excerpt)
*.info;mail.none;authpriv.none;cron.none    /var/log/messages
authpriv.*                                   /var/log/secure
mail.*                                       -/var/log/maillog
cron.*                                       /var/log/cron
*.emerg                                      :omusrmsg:*
local7.*                                     /var/log/boot.log
```

`-` before a path = don't sync after every write (faster). `:omusrmsg:*` = message to all logged-in users.

### 7.2 Actions (outputs)

| Legacy syntax | Modern syntax (`action(type=…)`) | Sends to |
| --- | --- | --- |
| `/var/log/x.log` | `action(type="omfile" file="/var/log/x.log")` | local file |
| `@host:514` | `action(type="omfwd" target="host" port="514" protocol="udp")` | remote, UDP |
| `@@host:601` | `action(type="omfwd" target="host" port="601" protocol="tcp")` | remote, TCP |
| `:omusrmsg:user` | `action(type="omusrmsg" users="user")` | user terminals |

Modules: `im*` = input (`imjournal` reads the journal, `imfile` reads text files, `imudp`/`imtcp` receive from the network), `om*` = output (`omfile`, `omfwd`, `omrelp` for reliable delivery).

### 7.3 Step by step: local3 messages to their own file

```bash
echo 'local3.*    /var/log/ex07.log' | sudo tee /etc/rsyslog.d/ex07.conf
sudo rsyslogd -N1                       # validate config (the program is rsyslogd)
sudo systemctl restart rsyslog          # the service is rsyslog
logger -p local3.warning -t ex07 "test message"
sleep 1; sudo tail -1 /var/log/ex07.log
```

- rsyslog creates the log file itself on the first matching message; you don't need to create it.
- The order is: edit → check → **restart** → test. Config changes are read only at (re)start.
- Keep custom logs under `/var/log` (SELinux type `var_log_t`); elsewhere rsyslog is denied unless you relabel the directory.

### 7.4 Step by step: forward auth logs to a central server

```bash
echo 'authpriv.info   @@ics0021-logs:601' | sudo tee /etc/rsyslog.d/forward.conf
sudo rsyslogd -N1 && sudo systemctl restart rsyslog
logger -p authpriv.warning -t test "forward test"
```

On the receiver: load `imtcp` with the port, open the firewall port, and for a non-standard port add an SELinux port label (`semanage port -a -t syslogd_port_t -p tcp 601`).

### 7.5 The main log files

| File | Contains |
| --- | --- |
| `/var/log/messages` | most system messages |
| `/var/log/secure` | authentication: SSH logins, sudo, su |
| `/var/log/cron` | cron and anacron runs |
| `/var/log/maillog` | mail |
| `/var/log/boot.log` | boot messages |
| `/var/log/audit/audit.log` | auditd (SELinux denials), not rsyslog |

Entry format: `Dec 13 10:01:12 serverb sshd[1234]: Accepted publickey for student from …` = timestamp, host, program[PID], message.

---

## 8. logrotate

Without rotation, log files grow until the disk is full. logrotate (run daily by a systemd timer or cron) renames the current file, optionally compresses old ones, and deletes the oldest.

```text
# /etc/logrotate.conf (RHEL defaults)
weekly
rotate 4
create
# name rotated files messages-20261213 instead of messages.1
dateext
include /etc/logrotate.d

# /etc/logrotate.d/myapp
/var/log/myapp/*.log {
    daily
    rotate 14
    compress
    missingok
    notifempty
    postrotate
        systemctl reload myapp >/dev/null 2>&1 || true
    endscript
}
```

**The open file descriptor problem:** a daemon keeps its log file open. After logrotate renames `app.log` to `app.log-20261213`, the daemon still writes to the renamed file through its old descriptor, and the new `app.log` stays empty. Solutions:

- `postrotate` sends SIGHUP or a reload so the daemon reopens its files (most common);
- `copytruncate`: copy the file, then truncate the original in place (simple, but may lose a few lines).

Test a config: `sudo logrotate -d /etc/logrotate.d/myapp` (dry run), force a rotation: `sudo logrotate -f /etc/logrotate.d/myapp`.

---

## 9. Troubleshooting with logs: a workflow

1. `systemctl --failed` → which unit?
2. `systemctl status UNIT` → exit code and last lines.
3. `journalctl -u UNIT -n 50` or `-p err -b` → the real error.
4. `systemctl cat UNIT` → check the unit file.
5. Fix (`systemctl edit --full UNIT` for unit problems, or the service's config file) → `daemon-reload` → restart → status.
6. Also check `/var/log/audit/audit.log` (`ausearch -m AVC -ts recent`) if the error says "Permission denied".

---

## 10. Common mistakes

| Mistake | Fix |
| --- | --- |
| `/var/log/journal` missing after "making it persistent" | set `Storage=persistent` (or create the dir with `auto`) **and restart journald** |
| `systemctl restart rsyslogd` | unit name is `rsyslog` |
| rule added but nothing logged | restart rsyslog after editing; wait a second before checking |
| `systemctl` without sudo: "pkttyagent … Access denied" | use `sudo` |
| `logger -p local3 …` | needs facility **and** priority: `local3.info` |
| chrony "not synchronizing" | wrong server name, UDP 123 blocked, or chronyd not restarted |
