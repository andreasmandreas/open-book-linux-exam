# Week 7 — Time synchronization and logging

Accurate clocks make logs from many hosts line up and keep certificates, schedulers and distributed systems correct; journald collects logs, rsyslog files and forwards them, logrotate keeps them small.

## Why time matters

- Log correlation across hosts; cron and timers firing at the right moment; TLS certificate validity windows and key rotation; Kerberos/Active Directory tolerate only small skew; distributed systems ordering events and leases.
- Use UTC across hosts: no time zones or daylight-saving jumps. `timedatectl` shows and sets time, zone (IANA database; `timedatectl list-timezones`, `set-timezone`, `tzselect`) and NTP status.

## NTP and chrony

- Stratum = hops from a reference clock. Stratum 0 = atomic clock or GPS (not on the network); stratum 1 = server attached to it; public pool servers ≈ stratum 2; 16 = unsynchronized. Lower is more accurate.
- `chronyd` is the daemon: syncs the clock to NTP servers (default: NTP Pool), records drift in the `driftfile` when offline. Config `/etc/chrony.conf` (`server x iburst`, `pool`; `iburst` takes 4 quick samples for fast initial sync; `allow` to serve clients; UDP 123).
- `chronyc` is the client: `chronyc sources -v` (`*` = currently synced source), `chronyc tracking` (offset, stratum).

## journald (systemd-journald)

- Collects kernel messages, early boot output, stdout/stderr of services and syslog messages into an indexed binary journal (structured fields). It does not collect logs that apps write directly to their own files.
- Storage (`/etc/systemd/journald.conf` or a drop-in in `journald.conf.d/`, `Storage=`):
  - `volatile`: `/run/log/journal` (RAM, tmpfs, lost on reboot, limited by RAM)
  - `persistent`: `/var/log/journal` (created if missing)
  - `auto` (default): persistent only if `/var/log/journal` exists
  - `none`: keep nothing (forwarding still works)
- Make it persistent: set `Storage=persistent` (or `mkdir /var/log/journal`), `systemctl restart systemd-journald`, `journalctl --flush`.
- Built-in limits: new file roughly monthly; by default at most 10% of the filesystem and keeps 15% free (`SystemMaxUse=` etc.). Flooding control: `RateLimitIntervalSec=` + `RateLimitBurst=`.
- Forward Secure Sealing (FSS): `journalctl --setup-keys [--interval=10s]` creates a sealing key (stays on host, evolves) and a verification key (store off the host); default seal every 15 min; `journalctl --verify --verify-key=KEY`. Makes tampering detectable, does not prevent deletion; needs persistent storage.

## journalctl filters

```bash
journalctl -f                    # follow
journalctl -u chronyd            # one unit
journalctl -p err                # priority err and more severe (-p 4 = warning..emerg)
journalctl -t mytag              # syslog tag
journalctl _COMM=logger          # by process name field
journalctl --facility=authpriv   # by facility
journalctl --since "5 minutes ago" --until "2026-12-01 12:00"
journalctl --list-boots; journalctl -b; journalctl -b -1  # boots
```

In output, notice/warning lines are bold and err or worse red.

## Syslog priorities and facilities

| Code | Priority | Meaning |
| --- | --- | --- |
| 0 | emerg | system unusable |
| 1 | alert | act immediately |
| 2 | crit | critical condition |
| 3 | err | error |
| 4 | warning | warning |
| 5 | notice | normal but significant |
| 6 | info | informational |
| 7 | debug | debugging |

Facilities: 0 kern, 1 user, 2 mail, 3 daemon, 4 auth, 9 cron, 10 authpriv, 16–23 local0–local7 (free for applications). A selector is `facility.priority`, e.g. `authpriv.info` means info and everything more severe.

- `logger -p local0.err -t mytag "message"` writes to syslog/journal from scripts (default tag = username).

## rsyslog

- Reads syslog messages from the journal and writes them to text files under `/var/log` or forwards them. Config `/etc/rsyslog.conf` + `/etc/rsyslog.d/*.conf` (`man 5 rsyslog.conf`). Validate with `rsyslogd -N1`, then `systemctl restart rsyslog`.
- Rules: `local0.*  /var/log/ics0021-week7.log`; forwarding `authpriv.info  @@server:601` (`@@` = TCP, `@` = UDP). Modules: `imfile` (read text files), `omfile` (write files), `imudp`/`imtcp` (receive), `omrelp` (reliable delivery), `omusrmsg` (to user terminals).
- Key files: `/var/log/messages` (most messages), `/var/log/secure` (auth, SSH, sudo), `/var/log/cron`, `/var/log/maillog`, `/var/log/boot.log`.
- Entry anatomy: timestamp, hostname, program\[PID\], message.

## logrotate

- Rotates, compresses and deletes old logs so files stay searchable and the disk does not fill. RHEL default: weekly, keep 4, dated names (`messages-20260320`).
- If the writer keeps the old file descriptor open after rotation, it keeps writing to the renamed (or deleted) file and the new file stays empty. Fix: `postrotate` sends SIGHUP / reload so the daemon reopens its files, or use `copytruncate`.

## Troubleshooting a failed service

`systemctl --failed` → `systemctl status UNIT` → `journalctl -u UNIT` → `systemctl cat UNIT` → fix with `systemctl edit --full UNIT` → `daemon-reload` → restart and verify.
