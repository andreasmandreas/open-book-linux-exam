# Week 6 — Processes, signals, scheduling, daemons, systemd

A process is a running instance of a program; systemd (PID 1) starts and supervises daemons as units, and signals are how processes are told to stop, pause or reload.

## What a process has

- Address space (memory), security properties (owner UID/GID, privileges, SELinux context), one or more threads, a state.
- Environment: variables, current working directory, scheduling context, open file descriptors, sockets and ports.
- Created by fork (parent duplicates itself) then exec (swap in the new program). PID = own ID, PPID = parent's PID.
- `/proc/PID/` exposes it as files: `status`, `cmdline`, `environ`, `exe` (link to binary), `cwd` (link to working dir), `fd/` (open files), `limits` (resource limits). See `man proc`.

## Process states (`ps` STAT column)

| Flag | State | Notes |
| --- | --- | --- |
| R | Running / runnable | on a CPU or queued for one |
| S | Interruptible sleep | waiting for an event or signal |
| D | Uninterruptible sleep | usually I/O; ignores signals |
| K | Killable | like D but accepts kill; shown as D |
| I | Idle kernel thread | subset of D, not counted in load |
| T | Stopped / traced | after SIGSTOP/SIGTSTP or in a debugger |
| Z | Zombie | exited, resources freed, waiting for parent to reap |
| X | Dead | reaped; never visible |

## Scheduling and nice

- Time slicing: the scheduler (CFS, Completely Fair Scheduler) switches threads on each core. Normal processes have real-time priority 0, so real-time system processes always come first.
- Nice range −20 (highest priority) to 19 (lowest); default 0; children inherit the parent's nice. Only root can lower nice.
- Nice only matters on a saturated system (more runnable threads than cores). It does not directly change I/O speed.
- `nice -n 10 cmd`, `renice -n 15 -p PID`, or `r` in top/htop. `ps -o pid,ppid,ni,stat,cmd`.

## Listing and monitoring

- `ps aux` (BSD style), `ps -ef`, `ps lax` (shows nice), `ps --forest` / `pstree` (hierarchy), `pgrep name`.
- `top`/`htop`: live view. Load average = average runnable + waiting (D) processes over 1, 5, 15 min; compare it with the number of cores. `uptime` shows it too.

## Jobs

- `cmd &` starts in background (prints `[1] 1234` = job number and PID). `jobs` lists. Ctrl+Z suspends (SIGTSTP). `bg %1` continues in background, `fg %1` brings to foreground, Ctrl+C sends SIGINT.
- Jobs die with their shell; use tmux/screen to survive disconnects.

## Signals (`man 7 signal`; use names, numbers vary by architecture)

| # | Name | Effect | Catchable? |
| --- | --- | --- | --- |
| 1 | SIGHUP | terminal hang-up; daemons reload config | yes |
| 2 | SIGINT | interrupt (Ctrl+C) | yes |
| 3 | SIGQUIT | quit + core dump (Ctrl+\\) | yes |
| 9 | SIGKILL | immediate kill by kernel; open writes can corrupt | no |
| 15 | SIGTERM | polite "clean up and exit"; default of `kill` | yes |
| 18 | SIGCONT | resume a stopped process | always resumes |
| 19 | SIGSTOP | suspend | no |
| 20 | SIGTSTP | keyboard stop (Ctrl+Z) | yes |

- `kill PID` (TERM), `kill -9 PID`, `kill -STOP PID`, `kill -l` (list). `pkill -u alice sleep` (by attributes), `killall name` (all with that name). Use SIGKILL only as a last resort.

## Daemons and systemd

- A daemon is a background process without a controlling terminal that provides a service; names often end in `d` (`sshd`, `chronyd`). A background shell job is not a daemon.
- systemd is the init system (PID 1). Unit types (`man systemd.unit`): `.service`, `.socket`, `.timer`, `.target` (group of units / boot goal), `.mount`, `.path`, `.slice`, `.device`.
- Slices group processes for resource control and accounting (cgroups): `system.slice` holds system services, `user.slice` user sessions.
- Unit file precedence: `/etc/systemd/system` > `/run/systemd/system` > `/usr/lib/systemd/system`. Never edit the `/usr/lib` copy; use `systemctl edit UNIT` (drop-in override in `UNIT.d/override.conf`) or `systemctl edit --full UNIT`.
- Unit directives: `Wants=` (soft dependency), `Requires=` (hard dependency), `After=`/`Before=` (ordering only), `ExecStart=`, `Restart=`, `User=`, `StandardOutput=`/`StandardError=` (default journal), `[Install] WantedBy=multi-user.target`.

## systemctl

| Command | Effect |
| --- | --- |
| `status UNIT` | state, PID, recent log lines |
| `start` / `stop` / `restart` | run state now (restart = new PID) |
| `reload` / `reload-or-restart` | re-read config without stopping (often SIGHUP) |
| `enable` / `disable` (`--now`) | start at boot (symlinks in `*.wants/`) |
| `mask` / `unmask` | link unit to `/dev/null`: cannot start manually or as a dependency |
| `is-active` / `is-enabled` / `is-failed` | scriptable checks |
| `list-units --type=service --all`, `--failed` | inventory |
| `list-dependencies UNIT` | dependency tree |
| `cat UNIT` | show active unit file + drop-ins |
| `daemon-reload` | re-read unit files after editing (systemd does not watch them) |
| `--user ...` | per-user services, no root needed |

- Active = running now; enabled = starts at boot. They are independent (a service can be enabled but stopped).
- Mask rather than disable when it must never run: a disabled service can still be started by hand or pulled in as a dependency.

## Timers vs cron

```ini
[Timer]
OnBootSec=5min
OnUnitActiveSec=5min
Unit=example-report.service
[Install]
WantedBy=timers.target
```

Timers support calendar (`OnCalendar=`) and relative intervals, log to the journal, integrate with dependencies, and will not start a service that is already running. Cron is simpler for a one-line user job.

## Logs of one service

`journalctl -u sshd.service` and `journalctl -u sshd -p warning` (that level and more severe).
