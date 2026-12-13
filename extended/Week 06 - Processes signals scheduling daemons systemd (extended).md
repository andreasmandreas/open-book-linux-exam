# Week 6 (extended): Processes, signals, scheduling, daemons, systemd

A process is a running instance of a program. The kernel schedules processes on the CPUs, processes talk to each other with signals, and systemd (PID 1) starts and supervises the long-running background services (daemons) as **units**.

Short version: [week-by-week/Week 06](../week-by-week/Week%2006%20-%20Processes%20signals%20scheduling%20daemons%20systemd.md)

---

## 1. What a process is

Each process has:

- a **PID** (its ID) and **PPID** (its parent's PID)
- an **address space** (its memory), one or more **threads**, and a **state**
- **security properties**: owner UID/GID, groups, capabilities, SELinux context
- an **environment**: variables, current working directory, umask, resource limits, nice value, open file descriptors (files, sockets, pipes)

### 1.1 How processes are created: fork + exec

1. The parent (e.g. your Bash) calls **fork()**: the kernel makes a copy of it, the child, with a new PID.
2. The child calls **exec()**: its memory is replaced by the new program (e.g. `/usr/bin/ls`), keeping PID, environment, open files and cwd.
3. When the child exits, the parent collects its exit status with **wait()**.

That's why children inherit the environment and why every process has a parent. Ultimately all descend from PID 1 (systemd). If a parent dies first, its children are **adopted** by PID 1 (or a "subreaper").

### 1.2 `/proc/PID/`

The kernel exposes each process as a directory of files:

| File | Content |
| --- | --- |
| `status` | name, state, PIDs, UIDs, memory, threads |
| `cmdline` | full command line (NUL-separated) |
| `environ` | environment variables (owner/root only) |
| `exe` | symlink to the binary |
| `cwd` | symlink to its working directory |
| `fd/` | symlinks to every open file descriptor |
| `limits` | resource limits |

```bash
pid=$(pgrep -x sshd | head -1)
sudo ls -l /proc/$pid/exe /proc/$pid/cwd
sudo ls -l /proc/$pid/fd
tr '\0' ' ' < /proc/$pid/cmdline; echo
```

---

## 2. Process states

| `ps` STAT | State | Meaning |
| --- | --- | --- |
| R | running/runnable | on a CPU or waiting in the run queue |
| S | interruptible sleep | waiting for an event (input, timer, signal) — most processes |
| D | uninterruptible sleep | waiting for I/O (disk, NFS); can't be killed until it returns |
| K | killable | like D but accepts fatal signals (shown as D) |
| I | idle kernel thread | not counted in load |
| T / t | stopped / traced | after SIGSTOP/SIGTSTP (Ctrl+Z) or in a debugger |
| Z | zombie | exited; only the exit status remains until the parent calls wait() |
| X | dead | never visible |

Extra STAT letters: `<` high priority, `N` low priority (nice > 0), `s` session leader, `l` multithreaded, `+` foreground process group.

**Zombies** use no memory or CPU, only a process table slot. You can't kill a zombie (it's already dead); fix or kill its **parent**, and PID 1 then reaps it. Many D-state processes usually indicate a storage or NFS problem.

---

## 3. Viewing processes

```bash
ps aux                      # BSD style: all processes, user, %CPU, %MEM, STAT, command
ps -ef                      # System V style: UID, PID, PPID, start time
ps -eo pid,ppid,user,ni,stat,%cpu,cmd --sort=-%cpu | head    # custom columns, sorted
ps lax                      # long format incl. nice value (NI)
ps -eZ                      # SELinux contexts
ps --forest / pstree -p     # parent/child tree
pgrep -a sshd               # PIDs + command lines by name
pgrep -u alice              # by user
```

### top / htop

| Key in `top` | Action |
| --- | --- |
| `P` / `M` / `T` / `N` | sort by CPU / memory / time / PID |
| `R` | reverse order |
| `k` | kill (asks for PID and signal) |
| `r` | renice |
| `u` | filter by user |
| `1` | per-CPU view |
| `c` | full command lines |
| `q` | quit |

Non-interactive snapshot: `top -b -n 1 -o %CPU | head -15`.

### Load average

`uptime` / `top` show three numbers: the average number of processes that are **runnable (R) or in uninterruptible sleep (D)** over the last 1, 5 and 15 minutes. Compare with the number of CPUs (`nproc`): load 4.0 on a 4-core machine = fully used; 8.0 = processes are waiting. Rising 1-minute vs 15-minute values = getting busier.

---

## 4. CPU scheduling and nice

- The kernel scheduler (CFS, Completely Fair Scheduler) gives each runnable thread time slices on the CPUs.
- Real-time processes (priorities 1–99) always run before normal ones. Normal processes have real-time priority 0 and compete via their **nice** value.
- **Nice** ranges from **−20** (highest priority, "not nice") to **19** (lowest). Default 0; children inherit the parent's nice value.
- Only **root** can lower a nice value (raise priority). Users can only make their own processes nicer.
- Nice only matters when the CPU is **saturated** (more runnable threads than cores). On an idle machine a niced process runs at full speed. It doesn't directly affect disk I/O priority (that's `ionice`).

```bash
nice -n 10 tar czf /tmp/big.tgz /usr       # start with nice 10
renice -n 15 -p 1234                       # change a running process
sudo renice -n -5 -p 1234                  # lowering needs root
ps -o pid,ni,cmd -p 1234                   # check
```

---

## 5. Jobs in your shell

```bash
sleep 300 &          # start in background → [1] 4321  (job number, PID)
jobs -l              # list jobs with PIDs
Ctrl+Z               # suspend the foreground job (SIGTSTP) → state T
bg %1                # continue job 1 in the background
fg %1                # bring it to the foreground
kill %1              # signal by job number
```

Background jobs belong to your shell session and usually die when you log out (SIGHUP). To keep work running: `tmux`/`screen`, `nohup cmd &`, or make it a systemd service.

---

## 6. Signals

A signal is a small asynchronous message to a process. The process can handle (catch) most signals with its own code, ignore them, or take the default action (usually terminate).

| # | Name | Sent by | Default | Can be caught? |
| --- | --- | --- | --- | --- |
| 1 | SIGHUP | terminal closed / admin | terminate; **daemons often reload config** | yes |
| 2 | SIGINT | Ctrl+C | terminate | yes |
| 3 | SIGQUIT | Ctrl+\ | terminate + core dump | yes |
| 9 | SIGKILL | `kill -9` | **immediate termination by the kernel** | **no** |
| 15 | SIGTERM | `kill` default, shutdown | terminate (allows cleanup) | yes |
| 18 | SIGCONT | `kill -CONT`, `fg`/`bg` | continue if stopped | — |
| 19 | SIGSTOP | `kill -STOP` | stop (pause) | **no** |
| 20 | SIGTSTP | Ctrl+Z | stop | yes |

Numbers can differ between CPU architectures, so use the names. Full list: `kill -l`, `man 7 signal`.

```bash
kill 1234               # SIGTERM: ask nicely
kill -TERM 1234         # same
kill -9 1234            # SIGKILL: last resort
kill -STOP 1234; kill -CONT 1234
pkill -u alice sleep    # by attributes (user, name, terminal…)
killall httpd           # all processes with that exact name
pkill -HUP rsyslogd     # ask a daemon to reload
```

**Why SIGTERM before SIGKILL:** with SIGTERM the program can flush buffers, finish writes, remove lock files and close connections. SIGKILL stops it mid-operation, which can corrupt files or leave stale locks. Correct order: TERM → wait a few seconds → KILL only if it's still there. `systemctl stop` does exactly that for services.

---

## 7. Daemons and systemd

### 7.1 Daemons

A **daemon** is a background process without a controlling terminal that provides a service, often named with a trailing `d`: `sshd`, `chronyd`, `crond`, `httpd`. A shell job in the background is **not** a daemon: it still belongs to your terminal session.

### 7.2 systemd and units

systemd is the init system: the first userspace process (**PID 1**). It starts everything else at boot in parallel according to dependencies, supervises services (restarting them if configured), collects their logs (journald), and manages mounts, timers, sockets and devices. Everything it manages is a **unit**:

| Type | Manages | Example |
| --- | --- | --- |
| `.service` | a daemon or a one-off program | `sshd.service` |
| `.socket` | a listening socket; starts the service on the first connection | `sshd.socket` |
| `.timer` | time-based activation of a service | `logrotate.timer` |
| `.target` | a group of units / a system state | `multi-user.target` |
| `.mount` / `.automount` | mount points (fstab lines become these) | `home.mount` |
| `.device` | kernel devices | `dev-vdb.device` |
| `.path` | watch a path, trigger a unit | `cups.path` |
| `.slice` / `.scope` | resource-control groups (cgroups) | `system.slice`, `user.slice` |

**Slices** group processes for resource accounting and limits: `system.slice` holds system services, `user.slice` holds user sessions. See them with `systemd-cgls`, live usage with `systemd-cgtop`.

### 7.3 Where unit files live

| Directory | Priority | For |
| --- | --- | --- |
| `/etc/systemd/system/` | **highest** | your own units and overrides |
| `/run/systemd/system/` | middle | runtime-generated |
| `/usr/lib/systemd/system/` | lowest | shipped by packages: **never edit** |

systemd searches these automatically (`systemd-analyze unit-paths`). It doesn't notice new or changed files on its own: run `systemctl daemon-reload` after editing.

### 7.4 A unit file explained

```ini
[Unit]
# shown in status and logs
Description=Ticker demo
# ORDER only: start after network.target if both are being started
After=network.target
# soft dependency: also start it; don't fail if it fails
Wants=network-online.target
# hard dependency (if x fails or stops, this one does too):
# Requires=x.service

[Service]
# simple = ExecStart is the main process (default)
# oneshot = runs and exits (scripts, timers); forking = classic self-daemonising program
Type=simple
# absolute path required
ExecStart=/usr/local/bin/ticker.sh
# run as this user instead of root
User=appuser
# restart if it crashes (no / always / on-failure)
Restart=on-failure
RestartSec=5
# stdout/stderr go to the journal by default

[Install]
# what "systemctl enable" hooks it into
WantedBy=multi-user.target
```

`After=` without `Wants=`/`Requires=` only sets order; it doesn't pull the other unit in. `Requires=` without `After=` starts both at the same time. They're usually used together.

**Remember:** systemd allows comments only on their **own** line. `Type=simple   # comment` would make the comment part of the value.

---

## 8. systemctl in practice

| Command | Effect | Persistent? |
| --- | --- | --- |
| `systemctl status UNIT` | state, main PID, cgroup, last log lines | — |
| `start` / `stop` / `restart` | change the running state | no |
| `reload` | re-read config without stopping (if supported) | no |
| `reload-or-restart` | reload if possible, else restart | no |
| `enable` / `disable` | start at boot (creates/removes symlinks in `*.wants/`) | yes |
| `enable --now` / `disable --now` | both at once | yes |
| `mask` / `unmask` | link the unit to `/dev/null`: can't be started at all, not even as a dependency | yes |
| `is-active` / `is-enabled` / `is-failed` | one-word answers for scripts | — |
| `list-units --type=service [--all]` | loaded units | — |
| `list-unit-files` | all unit files and their enable state | — |
| `--failed` | failed units | — |
| `list-dependencies UNIT` | dependency tree | — |
| `cat UNIT` | the unit file + drop-ins actually used | — |
| `edit UNIT` | create a drop-in override `/etc/systemd/system/UNIT.d/override.conf` | yes |
| `edit --full UNIT` | full copy in `/etc/systemd/system/` | yes |
| `daemon-reload` | re-read unit files | — |
| `--user …` | per-user services, no root needed | — |

**Active vs enabled** are independent: active = running now; enabled = will start at boot. A task saying "running and starting at boot" needs both: `systemctl enable --now`. Verify with `is-active` and `is-enabled`.

**Mask vs disable:** a disabled service can still be started manually or pulled in by another unit. A masked one can't be started by anything until unmasked.

### 8.1 Step by step: create and run your own service

```bash
# 1. the program
sudo tee /usr/local/bin/ticker.sh >/dev/null <<'EOF'
#!/bin/bash
while true; do
    logger -t ticker "tick"
    sleep 10
done
EOF
sudo chmod 755 /usr/local/bin/ticker.sh

# 2. the unit
sudo tee /etc/systemd/system/ticker.service >/dev/null <<'EOF'
[Unit]
Description=Ticker demo

[Service]
ExecStart=/usr/local/bin/ticker.sh
Restart=on-failure

[Install]
WantedBy=multi-user.target
EOF

# 3. load, start, enable
sudo systemctl daemon-reload
sudo systemctl enable --now ticker

# 4. verify
systemctl is-active ticker; systemctl is-enabled ticker
journalctl -t ticker -n 3
sudo kill -9 $(systemctl show -p MainPID --value ticker)   # crash it...
sleep 1; systemctl status ticker | head -3                 # ...it was restarted
```

If it fails with a permission or exec error, check `journalctl -u ticker` and the SELinux label: `restorecon -v /usr/local/bin/ticker.sh`.

### 8.2 Step by step: change an existing service safely

```bash
sudo systemctl edit httpd        # opens an editor for a drop-in
#   [Service]
#   Restart=always
sudo systemctl daemon-reload     # (edit does this automatically)
sudo systemctl restart httpd
systemctl cat httpd              # shows the original file + your override
```

---

## 9. Timers vs cron

```ini
# /etc/systemd/system/example-report.timer
[Timer]
OnBootSec=5min
OnUnitActiveSec=5min
Unit=example-report.service
[Install]
WantedBy=timers.target
```

| | systemd timer | cron |
| --- | --- | --- |
| Schedule | calendar (`OnCalendar=`) and relative (`OnBootSec=`, `OnUnitActiveSec=`) | calendar only |
| Missed runs | `Persistent=true` catches up | skipped (use anacron) |
| Logs | journal per unit (`journalctl -u x.service`) | `/var/log/cron`, mail |
| Overlap | won't start the service again while it's still running | can start overlapping copies |
| Dependencies, resource limits | yes (it's a normal service) | no |
| Effort | two files | one line |

`systemctl list-timers` shows next and last run times. `AccuracySec=` (default 1 min) controls how precisely it fires.

---

## 10. Logs of a service

```bash
journalctl -u sshd                 # all logs of one unit
journalctl -u sshd -p warning      # warning and more severe
journalctl -u sshd --since today -f
```

---

## 11. Troubleshooting a failed service

1. `systemctl --failed`: what failed?
2. `systemctl status NAME`: exit code, last log lines.
3. `journalctl -u NAME -n 50`: the actual error message.
4. `systemctl cat NAME`: is the unit file correct (paths, user, type)?
5. Typical causes: wrong `ExecStart` path or missing `x` bit; config syntax error (many daemons have a test mode: `sshd -t`, `httpd -t`, `rsyslogd -N1`); port already in use (`ss -tlnp`); **SELinux denial** (`ausearch -m AVC -ts recent`); missing dependency.
6. Fix → `daemon-reload` (if unit changed) → `restart` → `status` again.

---

## 12. Common mistakes

| Mistake | Fix |
| --- | --- |
| only `start` when the task says "at boot" | `enable --now` |
| editing `/usr/lib/systemd/system/x.service` | `systemctl edit x` |
| new unit "not found" | `daemon-reload` |
| `kill -9` first | TERM first, KILL only if needed |
| `systemctl restart rsyslogd` | unit is `rsyslog`; daemon is `rsyslogd` |
| enabling the service instead of its timer | enable the `.timer` |
| end-of-line comments in unit files | comments on their own line |
