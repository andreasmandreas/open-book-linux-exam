# systemd Service and Timer Guide

How to run a script on a schedule with a `.service` + `.timer` pair (the systemd replacement for cron), which fields you need, which you don't, and how to check that it works.

Week 6 background: [extended/Week 06](extended/Week%2006%20-%20Processes%20signals%20scheduling%20daemons%20systemd%20%28extended%29.md)

---

## 1. Manual pages

| Man page | Covers |
| --- | --- |
| `man systemd.service` | the `[Service]` section: `Type=`, `ExecStart=`, `Restart=` … |
| `man systemd.timer` | the `[Timer]` section: `OnCalendar=`, `Persistent=`, `Unit=` … |
| `man systemd.unit` | `[Unit]` and `[Install]` sections (common to all unit types), unit file locations |
| `man systemd.exec` | how the process runs: `User=`, `Group=`, `WorkingDirectory=`, `Environment=` |
| `man systemd.time` | **time and calendar syntax** for `OnCalendar=` and time spans (`5min`, `1h`) |
| `man systemd.special` | standard targets: `timers.target`, `multi-user.target`, `network-online.target` |
| `man systemctl` | `enable`, `start`, `status`, `list-timers`, `daemon-reload` |
| `man journalctl` | reading the output: `journalctl -u NAME.service` |
| `man systemd-analyze` | `calendar` (test `OnCalendar=`), `verify` (check unit files) |
| `man systemd.directives` | index: which man page documents a given option |

Search tip: inside a man page press `/OnCalendar` and `n` for the next match.

---

## 2. How the two units work together

```
report.timer  ──(at the scheduled time)──▶  starts report.service  ──▶  runs /usr/local/bin/report.sh
   enabled                                     NOT enabled
```

- The **timer** decides **when**. It's the unit you **enable**.
- The **service** decides **what** runs. The timer starts it; you don't enable it.
- By default a timer starts the service **with the same name** (`report.timer` → `report.service`).

---

## 3. Step by step

### 3.1 The script

```bash
sudo tee /usr/local/bin/report.sh > /dev/null <<'EOF'
#!/bin/bash
echo "$(date '+%F %T') report ran" >> /var/log/report.log
EOF
sudo chmod 755 /usr/local/bin/report.sh
sudo /usr/local/bin/report.sh && tail -1 /var/log/report.log     # test it by hand first
```

### 3.2 The service: `/etc/systemd/system/report.service`

```ini
[Unit]
Description=Write a report line

[Service]
Type=oneshot
ExecStart=/usr/local/bin/report.sh
```

### 3.3 The timer: `/etc/systemd/system/report.timer`

```ini
[Unit]
Description=Run report daily at 02:30

[Timer]
OnCalendar=*-*-* 02:30:00
Persistent=true

[Install]
WantedBy=timers.target
```

### 3.4 Activate and check

```bash
sudo systemd-analyze verify /etc/systemd/system/report.service /etc/systemd/system/report.timer
sudo systemctl daemon-reload
sudo systemctl enable --now report.timer

systemctl list-timers report.timer        # NEXT and LAST run times
sudo systemctl start report.service       # run the job once now, as a test
systemctl status report.service           # result of the last run
journalctl -u report.service              # output and errors of the job
```

`systemd-analyze verify` prints nothing if the files are fine; otherwise it names the problem (e.g. an unknown option or a missing executable).

---

## 4. Fields in the `.service`

### Needed

| Section | Field | Why |
| --- | --- | --- |
| `[Service]` | `ExecStart=` | the command to run. **Absolute path**, no shell features: no `~`, no `\|`, `>` or `&&` (wrap those in a script, or use `/bin/bash -c '…'`) |
| `[Service]` | `Type=oneshot` | strictly optional (the default is `simple`), but correct for jobs that run and exit: the service counts as "finished" only after the script ends, and `systemctl start` waits for it |

### Recommended

| Section | Field | Why |
| --- | --- | --- |
| `[Unit]` | `Description=` | shown in `systemctl status`, `list-timers` and the journal |

### Optional, only when needed

| Section | Field | Use it when |
| --- | --- | --- |
| `[Service]` | `User=` / `Group=` | the job shouldn't run as root (default: root for system units) |
| `[Service]` | `WorkingDirectory=` | the script uses relative paths |
| `[Service]` | `Environment=VAR=value` / `EnvironmentFile=` | the script needs variables (systemd starts with a minimal environment) |
| `[Unit]` | `Wants=network-online.target` **and** `After=network-online.target` | the job needs a working network (rsync to a server, downloads) |
| `[Unit]` | `Documentation=man:…` | links to docs, shown in `status` |

### Not needed / don't use for timer jobs

| Field | Why not |
| --- | --- |
| `[Install]` / `WantedBy=` in the **service** | the timer starts the service, so the service isn't enabled. Without `[Install]`, `systemctl enable report.service` just says the unit has no installation config (harmless) |
| `RemainAfterExit=yes` | the service would stay "active" after the script ends, so the timer **can't start it again**: the job runs only once |
| `Restart=always` | meant for long-running daemons, not for jobs that are supposed to exit |
| `Type=simple` / `forking` | `simple` is for daemons that keep running; `forking` for old-style daemons that background themselves |

---

## 5. Fields in the `.timer`

### Needed

| Section | Field | Why |
| --- | --- | --- |
| `[Timer]` | **at least one trigger**: `OnCalendar=` or `OnBootSec=` / `OnUnitActiveSec=` / … | when to run; a timer without one does nothing |
| `[Install]` | `WantedBy=timers.target` | without it, `systemctl enable` can't hook the timer in, so it won't start at boot |

### Recommended

| Section | Field | Why |
| --- | --- | --- |
| `[Unit]` | `Description=` | readable status and `list-timers` output |
| `[Timer]` | `Persistent=true` (with `OnCalendar=`) | if the machine was off at the scheduled time, run once soon after the next boot (like anacron) |

### Optional

| Section | Field | Use it when |
| --- | --- | --- |
| `[Timer]` | `Unit=other.service` | the service has a **different name** from the timer |
| `[Timer]` | `RandomizedDelaySec=10min` | many machines shouldn't all start at the same second |
| `[Timer]` | `AccuracySec=1s` | the default accuracy is **1 minute**; set this if the exact second matters |

### Not needed

| Field | Why not |
| --- | --- |
| `Unit=` when the names match | that's the default |
| `ExecStart=` or other `[Service]` options | a timer runs nothing itself; it only starts the service |
| `Persistent=` with only `OnBootSec=`/`OnUnitActiveSec=` | it only affects `OnCalendar=` |

---

## 6. Trigger types

| Field | Runs | Example |
| --- | --- | --- |
| `OnCalendar=` | at clock times (like cron) | `OnCalendar=Mon..Fri *-*-* 18:00:00` |
| `OnBootSec=` | this long after boot | `OnBootSec=5min` |
| `OnUnitActiveSec=` | this long after the service last **started** | `OnUnitActiveSec=1h` |
| `OnUnitInactiveSec=` | this long after the service last **finished** | `OnUnitInactiveSec=30min` |
| `OnActiveSec=` | this long after the timer itself was started | `OnActiveSec=10min` |

Combine them, e.g. "5 minutes after boot, then every hour": `OnBootSec=5min` + `OnUnitActiveSec=1h`. Multiple `OnCalendar=` lines are allowed too (the timer fires at each).

### `OnCalendar=` format (`man systemd.time`)

```
DayOfWeek Year-Month-Day Hour:Minute:Second
```

`*` = any, `a..b` = range, `a,b` = list, `x/n` = every n starting at x.

| Schedule | `OnCalendar=` |
| --- | --- |
| daily at 02:30 | `*-*-* 02:30:00` |
| every hour | `hourly` |
| every 15 minutes | `*:0/15` |
| Mondays at 08:00 | `Mon *-*-* 08:00:00` |
| weekdays at 18:00 | `Mon..Fri *-*-* 18:00:00` |
| 1st of each month, midnight | `*-*-01 00:00:00` or `monthly` |
| every day at 06:00 and 18:00 | `*-*-* 06,18:00:00` |

Test before using:

```bash
systemd-analyze calendar 'Mon..Fri *-*-* 18:00:00'
systemd-analyze calendar --iterations=3 '*:0/15'      # next 3 trigger times
```

---

## 7. Rules for writing unit files

- **Comments on their own line** (`#` or `;` at the start). A `#` after a value becomes part of the value:

  ```ini
  # run at 02:30
  OnCalendar=*-*-* 02:30:00
  ```

- One `Key=value` per line, no spaces around `=` needed.
- Section names (`[Unit]`, `[Service]`, `[Timer]`, `[Install]`) and keys are case-sensitive.
- After **every** edit: `sudo systemctl daemon-reload`, then restart the timer (`sudo systemctl restart report.timer`).

---

## 8. Where the files go

| Path | Use |
| --- | --- |
| `/etc/systemd/system/` | **your** system units (run as root unless `User=` is set) |
| `/usr/lib/systemd/system/` | units from packages: don't edit, override with `systemctl edit NAME` |
| `~/.config/systemd/user/` | a user's own units, managed with `systemctl --user` |

### User timers (no root needed)

```bash
mkdir -p ~/.config/systemd/user
# put report.service and report.timer there; use /home/USER/... paths, not ~
systemctl --user daemon-reload
systemctl --user enable --now report.timer
systemctl --user list-timers
journalctl --user -u report.service
loginctl enable-linger            # run even when the user isn't logged in
```

Log in directly as that user (SSH), not with `su`; otherwise `systemctl --user` fails with "Failed to connect to bus".

---

## 9. Checking and troubleshooting

| Command | Shows |
| --- | --- |
| `systemctl list-timers --all` | all timers with NEXT / LEFT / LAST / PASSED |
| `systemctl status report.timer` | is the timer active and enabled, next trigger |
| `systemctl status report.service` | result of the last run (exit code) |
| `journalctl -u report.service` | everything the script printed, plus errors |
| `systemctl cat report.service` | the file systemd actually uses (+ drop-ins) |
| `systemd-analyze verify FILE` | syntax and reference errors |

| Symptom | Likely cause |
| --- | --- |
| `list-timers` doesn't show it | timer not enabled/started, or no `daemon-reload` |
| NEXT is `n/a` | no valid trigger (typo in `OnCalendar=`): test with `systemd-analyze calendar` |
| runs once, never again | `RemainAfterExit=yes` in the service |
| service fails with status 203/EXEC | `ExecStart=` path wrong, not absolute, or script not executable / missing shebang |
| works by hand, fails from the timer | relative paths, missing environment variables or `~` in the script: use absolute paths, `WorkingDirectory=`, `Environment=` |
| config change ignored | forgot `daemon-reload` |
| enabled the service instead of the timer | `systemctl enable --now report.timer` |

---

## 10. Quick template

```ini
# /etc/systemd/system/NAME.service
[Unit]
Description=WHAT IT DOES

[Service]
Type=oneshot
ExecStart=/ABSOLUTE/PATH/script.sh
```

```ini
# /etc/systemd/system/NAME.timer
[Unit]
Description=WHEN IT RUNS

[Timer]
OnCalendar=*-*-* 02:30:00
Persistent=true

[Install]
WantedBy=timers.target
```

```bash
sudo systemctl daemon-reload && sudo systemctl enable --now NAME.timer && systemctl list-timers NAME.timer
```
