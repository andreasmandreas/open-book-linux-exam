# Linux Administration (ICS0021): Exam Study Guide

Dec 9, 2026 · @Andreas

## Course overview

ICS0021 covers fourteen lecture weeks (2–15) of RHEL/Rocky-style system administration, and the exam is on Tuesday 15 December 2026. Each week below has the key concepts and the commands and files to know, with answers to that week's review questions built in. Week 14's homework says the VMs are reset before the exam, so expect hands-on tasks on a fresh VM as well as theory.

The guide merges three sources: your own lecture and practice notes, the course repo (`ics0021-for-students`: Lecture.md, Practice.md, Questions.md, Homework.md per week) and the lecture slides (Rainer Liis). Review questions come from the repo's Questions.md files and your "Oral exam prep questions" notes; a few wrong details in the notes are corrected here (e.g. SIGINT is signal 2).

| Week | Topic |
| --- | --- |
| 2 | Terminal, man pages, Bash basics, streams, environment, Vim |
| 3 | Users, groups, passwords, su/sudo, PAM |
| 4 | Files, permissions, special bits, umask, ACLs, find/locate |
| 5 | Bash scripting, cron, anacron, at |
| 6 | Processes, signals, nice, daemons, systemd |
| 7 | Time sync (chrony/NTP), logging, journald, rsyslog, logrotate |
| 8 | Networking basics: interfaces, IPs, routes, NetworkManager, sockets |
| 9 | Advanced SSH, keys, jump hosts, port forwarding, archiving, file transfer |
| 10 | Firewalls: netfilter, nftables, firewalld |
| 11 | Software installs: RPM, DNF, repositories, building RPMs |
| 12 | SELinux |
| 13 | Storage: partitions, filesystems, mounts, LVM, swap |
| 14 | Boot process and troubleshooting |
| 15 | Services and containers |

## Week 2 — Terminal, man pages, Bash, streams, environment, Vim

This week sets up the shell toolkit: reading manuals, filtering text through pipes, redirecting streams and controlling what child processes inherit.

### Man pages and pagers

- Man sections: 1 = user commands, 5 = file formats, 8 = admin commands. `man 1 passwd` is the command; `man 5 passwd` is the `/etc/passwd` file format. The same name can exist in several sections.
- `man -k keyword` (= `apropos`) searches page names and descriptions. `man -f name` lists pages with that exact name. `man -K "phrase"` searches full text. `man 8 intro` introduces a section.
- Pager keys (`less`, `man`): Space/PageDown forward, `/string` search, `n`/`N` next/previous match, `g`/`G` start/end, `d`/`u` half page, `q` quit.

### Terminal shortcuts (readline, bindings in `/etc/inputrc`)

| Keys | Action |
| --- | --- |
| Ctrl+A / Ctrl+E | Start / end of line |
| Ctrl+U / Ctrl+K | Clear to start / to end of line |
| Ctrl+W | Delete previous word |
| Ctrl+R | Reverse-search history |
| Ctrl+V | Insert next key literally (e.g. a Tab) |
| Tab | Completion |

### Text tools

- `ls -la`, `head`/`tail` (`tail -f` follows), `grep` (`-i` ignore case, `-v` invert, `-r` recursive, `-n` line numbers, `-E` extended regex).
- `cut -d: -f1`, `awk -F: '{print $1}'`, `sed 's/old/new/g'`, `tr`.
- `uniq` only removes adjacent duplicates, so use `sort | uniq` (or `sort -u`); `uniq -c` counts.
- `tee file` writes stdin both to stdout and to a file.

### Streams and redirection

- File descriptors: 0 = stdin, 1 = stdout, 2 = stderr.
- `>` overwrites with stdout, `>>` appends, `2>` redirects stderr, `2>&1` sends stderr where stdout goes, `&>` both, `< file` reads stdin from a file.
- A pipe `|` connects stdout of the left command to stdin of the right one. Stderr is not piped, which is why errors still appear "unfiltered" after `| grep`. Use `cmd 2>&1 | grep x` to filter both.

### Variables and environment

- `a=1` is a shell variable (current shell only). `export a=1` makes it an environment variable, copied to every child process until unset or the shell exits. `a=1 printenv a` sets it only for that one command.
- `export -n VAR` un-exports, `unset VAR` deletes. `env`/`printenv` list the environment. `printenv | grep a` is unreliable (matches any line with an "a"); use `printenv a` or `echo "$a"`.
- Key variables: `PATH` (directories searched for commands; `which cmd`), `HOME`, `USER`, `PS1` (prompt format, see PROMPTING in `man bash`), `HISTFILE` (`~/.bash_history`, written on clean exit), `HISTSIZE`/`HISTFILESIZE`, `SSH_CONNECTION`.
- `alias ll='ls -la'`, `unalias ll`; put persistent aliases in `~/.bashrc`.

### Startup files

- Login shell (console login, SSH, `su -`): reads `/etc/profile`, then `~/.bash_profile` or `~/.profile`.
- Interactive non-login shell (new terminal, `bash`, `su`): reads `~/.bashrc`. Usually `.bash_profile` sources `.bashrc`.

### Bash control flow

```bash
if [ "$x" -gt 5 ]; then echo big; elif [ -f file ]; then echo file; else echo no; fi
for f in *.log; do echo "$f"; done
while read -r line; do echo "$line"; done < file
```

### Vim

- Lineage: ed (1969) → ex → vi (1976) → vim (1991). Vi is in POSIX, so it is on every system.
- Modes: normal (Esc), insert (`i`, `a`, `o`), visual (`v`, `V`, Ctrl+V), command line (`:`).
- Keys: `:w`, `:wq`, `:q!`, `x`, `dd` (cut line), `yy` (copy line), `p` (paste), `u` (undo), `/pattern`, `q<reg>` records a macro. Deleting also puts text in the buffer. Config in `~/.vimrc`; learn with `vimtutor`.

## Week 3 — Users, groups, passwords, su/sudo, PAM

Every process and file belongs to a user (UID) and group (GID); the kernel only cares about the numbers, names are for humans.

### Users and UID ranges

| UID | Meaning |
| --- | --- |
| 0 | root, the superuser, full access |
| 1–200 | System accounts statically assigned to system processes |
| 201–999 | System accounts assigned dynamically to daemons that own no files |
| 1000+ | Regular users (`useradd` takes the first free UID ≥ 1000 unless `-u`) |

- Three account types: superuser, system (service) accounts, regular users. Services get their own unprivileged account for least privilege and privilege separation. Clues for a service account: UID < 1000, shell `/sbin/nologin`, home under `/var` or `/srv`.
- Best practice: log in as a normal user and escalate only when needed, so actions are attributable.

### Account files

| File | Contents | Readable by |
| --- | --- | --- |
| `/etc/passwd` | name:x:UID:GID:GECOS:home:shell | everyone |
| `/etc/shadow` | name:hash:last change:min:max:warn:inactive:expire | root only |
| `/etc/group` | group:x:GID:member list | everyone |

- Password hashes moved from `/etc/passwd` to `/etc/shadow` because passwd must be world-readable.
- Hash format `$6$salt$hash`: `6` = SHA-512 (RHEL 9 default), `5` = SHA-256, `1` = MD5. Login re-hashes salt + typed password and compares, so the plaintext is never stored.

### Groups

- Primary group: exactly one per user (stored in `/etc/passwd`), assigned to new files. Each user gets a private group by default.
- Supplementary groups: listed in `/etc/group`, give extra shared access (role-based). `newgrp grp` temporarily switches the primary group.
- Inspect with `id user`, `groups user`.

### Management commands

- `useradd`, `usermod -aG wheel alice` (append to supplementary group; without `-a` the list is replaced), `userdel` (removes passwd/shadow entries), `userdel -r` (also home dir and mail spool).
- `groupadd`, `groupmod`, `groupdel`. After `userdel`, check for leftover files elsewhere: `find / -user NAME` or `find / -nouser`.
- `passwd`, `chage -l user` (show aging), `chage -M 90 -W 7 -I 14 -E 2027-01-01 user`.
- Password expiry forces a change after max days; the inactive period then locks it. Account expiry (`-E`) disables the account on a date regardless of password. Modern guidance (NIST) advises against forced periodic changes. Better than local passwords: LDAP + Kerberos, SSH keys, MFA on SSO, HashiCorp Vault.
- Restricting access: lock (`usermod -L`, `passwd -l`), shell `/sbin/nologin`, `/etc/nologin` file (blocks all non-root logins).

### Sessions

- `whoami` (effective user), `who` (who is logged in), `w` (logged in + what they run + load), `last` (login history from `/var/log/wtmp`), `lastb` (failed logins, `/var/log/btmp`, needs root).

### Becoming another user

|  | `su` | `sudo` |
| --- | --- | --- |
| Password asked | target user's | your own |
| Scope | whole shell | single command (`sudo -i` for root shell) |
| Control | none per command | fine-grained policy in sudoers, logged |

- `su alice` = non-login shell, keeps the current environment. `su - alice` = login shell, fresh environment from alice's profile. `su -` = root login shell.

### sudoers

- Edit with `visudo`: it locks the file and syntax-checks before saving (a broken sudoers breaks all sudo). Drop-ins go in `/etc/sudoers.d/`, processed in lexical order.
- Syntax `%wheel ALL=(ALL:ALL) ALL`: `%` = group; hosts = (run-as users:run-as groups) commands.
- Rules accumulate privileges. With conflicting tags (`PASSWD`/`NOPASSWD`) the last matching rule wins, so ordering cannot remove a permission granted earlier.
- `NOPASSWD` only skips the sudo password; it does not affect SSH login authentication. `sudo -l` shows a user's effective rights.

### PAM (Pluggable Authentication Modules)

- Framework that separates authentication policy from applications; SSH, sudo and graphical login reuse the same modules.
- Lets admins combine checks (password + OTP), add methods (fingerprint, smart card), lock after failures, restrict login times and set up sessions without rewriting programs.

### Homework: investigating a suspicious account

Collect evidence before removing: lock it first, then check `id`, `/etc/passwd` entry (UID, home, shell), groups (e.g. wheel = sudo), `sudo -l -U name`, running processes (`ps -u name`), `last name`, home contents, files owned elsewhere. Remove with `userdel -r` and `groupdel`, then verify with `grep name /etc/passwd /etc/group` and `ls` on the home path.

## Week 4 — Files, permissions, special bits, umask, ACLs, find

Access to a file is decided by its owner, group and mode bits, optionally extended by an ACL; new files get their mode from 666/777 minus the umask.

### File types (first character of `ls -l`)

| Char | Type | Example |
| --- | --- | --- |
| `-` | Regular file | text, data, binary |
| `d` | Directory | `/etc` |
| `l` | Symbolic link | `/bin` → `usr/bin` |
| `b` | Block device | `/dev/sda` |
| `c` | Character device | `/dev/tty`, keyboard |
| `s` | Socket | `/run/systemd/journal/socket` |
| `p` | Named pipe (FIFO) | `mkfifo` output |

The extension does not decide the type; check with `file` and `stat`.

### Filesystem hierarchy (FHS)

- `/etc` config, `/home` users, `/root` root's home, `/usr` installed software (`/usr/bin`, `/usr/sbin`, `/usr/local`), `/var` persistent changing data (logs, caches, spools), `/tmp` and `/var/tmp` temp, `/run` runtime data since boot (tmpfs, wiped on reboot), `/dev` devices (`/dev/shm` is tmpfs), `/proc` and `/sys` virtual kernel interfaces, `/boot` boot files.
- On Rocky, `/bin` and `/sbin` are symlinks into `/usr`. Disks are mounted into the single tree; there are no drive letters.

### Inodes and links

- An inode stores all metadata except the name: type, mode, owner, size, timestamps, link count and pointers to data blocks. A directory is a list of name → inode entries.
- The inode count is fixed when the filesystem is made, so you can run out of inodes with free space left (`df -i`). Default block size is about 4 KiB.
- Hard link (`ln a b`): another name for the same inode; same filesystem only; data lives until the last link is removed.
- Symlink (`ln -s target link`): a small file holding a path; can cross filesystems and point at directories; breaks if the target is removed.
- `mv` within one filesystem only renames (inode unchanged, fast). Across filesystems it copies then deletes.

### Permissions

| Bit | Regular file | Directory |
| --- | --- | --- |
| `r` (4) | read contents | list names |
| `w` (2) | modify contents | create, delete, rename entries |
| `x` (1) | execute | traverse / `cd` into / access entries by name |

- The kernel checks in order and stops at the first match: owner (UID) → group (process in owning group) → other. Most specific wins, so an owner with `r--` cannot write even if "other" has `rw-`.
- `chmod u=rw,g=r,o= f` or `chmod 640 f`; `chmod -R`; `chown alice:research f`; `chgrp research f`; `chown --from=old new f`.
- Conversions: `rwxr-xr--` = 754, `755` = `rwxr-xr-x`, `640` = `rw-r-----`.

### Special bits

| Bit | Octal | Symbolic | On a file | On a directory | Shown as |
| --- | --- | --- | --- | --- | --- |
| setuid | 4 | `u+s` | runs with the file owner's identity (e.g. `passwd`, `sudo`) | no effect | `rws` in user part |
| setgid | 2 | `g+s` | runs with the file's group | new entries inherit the directory's group | `rws` in group part |
| sticky | 1 | `o+t` | no effect | only the file owner (or dir owner/root) can delete or rename | `rwt` in other part (`/tmp`) |

- Example: `chmod 2770 /srv/shared` = collaborative group directory. Capital `S`/`T` means the bit is set without `x`.
- Changing a directory's group alone does not make new files inherit it; new files get the creating process's primary group unless setgid is set.

### umask

- New files start from 666, directories from 777; umask bits are removed. `umask 022` → 644 / 755. `umask 027` → 640 / 750. `umask 007` → 660 / 770.
- The umask is per process and inherited by children. `umask 027` in a shell only lasts for that shell. To persist it, put it in `~/.bashrc` or `~/.bash_profile` and verify in a fresh login shell (`su - user`).

### ACLs

- Add named users and groups beyond owner/group/other: `setfacl -m u:grace:r file`, `setfacl -m g:reviewers:rx dir`, `setfacl -x u:grace file` (remove entry), `setfacl -b file` (remove all), `getfacl file`. A `+` after the mode in `ls -l` means an ACL is present.
- The mask (`setfacl -m m::rx`) caps the effective permissions of named users, named groups and the owning group (not the owner or other). `getfacl` shows `#effective:` when the mask cuts an entry.
- Default ACL (`setfacl -d -m u:alice:rx dir`) on a directory is inherited by new children; existing files are unchanged. The access ACL controls the directory itself.
- Evaluation order: owner → named user ACL → owning group / named group ACLs (union) → other.
- Use ACLs when owner/group/other cannot express the policy (one extra user). A group plus a setgid directory is usually simpler.

### find and locate

- `find PATH TESTS ACTIONS` walks the tree live: `-name`, `-iname`, `-type f|d|l`, `-user`, `-group`, `-nouser`, `-size +10M`, `-mtime -7`, `-maxdepth N`, `!`/`-not`, `-o`, `-a`; actions `-print`, `-delete`, `-exec cmd {} \;`.
- `-perm 0644` exact mode; `-perm -g=w` (or `-0020`) all listed bits set; `-perm /111` any of the bits set. `-perm -4100` = setuid and owner-execute. `-perm -1000` = sticky.
- Skip subtrees with `-prune`, then add `-print`: `find /var \( -path /var/log -o -path /var/cache \) -prune -o -type f -perm /111 -print`.
- `locate` queries a database built by `updatedb`, so it is fast but can be stale and ignores live permission checks.

## Week 5 — Bash scripting, at, cron, anacron

A script is an executable text file of commands; scheduling runs commands once (`at`), on a clock (`cron`) or reliably despite downtime (`anacron`, systemd timers).

### Running scripts

- Shebang `#!/usr/bin/bash` (or `#!/usr/bin/env bash`, which uses the first bash in `PATH`) tells the kernel which interpreter to use.
- `chmod +x script.sh; ./script.sh` uses the shebang. `./` is needed because the current directory is not in `PATH` (so a planted `ls` in a directory cannot hijack you). `bash script.sh` ignores the shebang.
- `./script.sh` runs in a child process; `source script.sh` (or `. script.sh`) runs in the current shell, so its variables and `cd` persist.
- Bash processing order: read → tokenize → identify command → expansions (brace, variable, command substitution, word splitting, globbing) → quote removal → redirections → execute.

### Special parameters

| Param | Meaning |
| --- | --- |
| `$0` | script name |
| `$1`, `$2`… | positional arguments (inside a function: the function's arguments) |
| `$#` | number of arguments |
| `$@` / `$*` | all arguments (`"$@"` keeps each argument separate) |
| `$?` | exit status of the last command |
| `$$` | PID of the current shell |

### Quoting

- `"$var"`: expands variables but prevents word splitting and globbing (ShellCheck's advice). `'$var'`: nothing expands. Unquoted: expands and splits on spaces.
- `\` escapes one character (or the newline at line end). `$(cmd)` substitutes output. `${var}` expands a variable. `$((2+3))` arithmetic. `echo "err" >&2` writes to stderr.

### Logic

- Exit code 0 = success, anything else = failure. `test` / `[ ]` / `[[ ]]` return 0 when true. Compare numbers with `-eq -ne -lt -gt`, strings with `=` `!=`, files with `-f -d -e`.
- `a ; b` always runs b. `a && b` runs b only if a succeeded. `a || b` runs b if a failed.
- Loops: `for h in host{1..3}; do …; done`, `while`, `case "$1" in error) … ;; esac`.
- Functions: `name() { local x=$1; printf '%s\n' "$x"; return 0; }`.
- `grep -v '^[#;]' file | grep -v '^$'` shows a config file without comments and blank lines. grep: `-i -v -r -A N -B N -e -E`.

### Robust-script builtins

- `set -u` (unset variable = error), `set -x` (trace), `set -e` (exit on failure), `set -o pipefail` (pipeline fails if any part fails), `set -- a b c` (replace positional parameters).
- `trap cleanup EXIT`, `trap 'handler' INT TERM`, `trap 'report $LINENO' ERR`; `trap -p` lists traps, `trap -l` lists signals, `trap - INT` restores default.
- `getopts` parses options; `shopt -s nullglob` makes an unmatched glob expand to nothing. Check scripts with `shellcheck` and `bash -n`.
- tmux keeps sessions alive when SSH drops: `tmux new -s name`, `tmux attach -t name`, `tmux ls`, Ctrl+B then `d` detach, `%`/`"` split, `[` scroll, `c`/`n`/`p` windows.

### at (one-time jobs)

`echo "cmd" | at 10:00` or `at now + 5 minutes < script`; `atq` lists, `atrm N` removes. Append `&` to run a command in the background.

### cron (recurring jobs)

```text
# min hour day-of-month month day-of-week  command
  0   8    *            *     *            daily at 08:00
  30  18   *            *     1            Mondays 18:30
  */15 *   *            *     *            every 15 minutes
  0   0    1            *     *            1st of month, midnight
  0   9    *            *     1-5          weekdays 09:00
  */5 9-17 *            *     *            every 5 min, 09:00-17:59
  0   12   *            6-8   *            noon in June-August
  30  7    1,15         *     *            1st and 15th at 07:30
```

- `crontab -e` / `-l` / `-r` edit, list, remove the user crontab (stored in `/var/spool/cron/USER`).
- System-wide: `/etc/crontab` and `/etc/cron.d/*` include a user field before the command. Also `/etc/cron.{hourly,daily,weekly,monthly}/`. Use crontab.guru or cron.help to check syntax.
- Limitation: if the machine is off at the scheduled time, cron skips the job.

### anacron

- Runs jobs that were missed while the system was down; it keeps timestamps of the last run (in `/var/spool/anacron`). Uses `run-parts` for daily/weekly/monthly jobs.
- `/etc/anacrontab` fields: period in days (`1`, `7`, `@monthly`), delay in minutes after anacron starts, job identifier (unique name for logs and the timestamp file), command.

### systemd timers

A `.timer` unit triggers a matching `.service`. After creating it: `systemctl daemon-reload` and `systemctl enable --now name.timer`; `Persistent=true` gives anacron-style catch-up. Covered further in week 6.

## Week 6 — Processes, signals, scheduling, daemons, systemd

A process is a running instance of a program; systemd (PID 1) starts and supervises daemons as units, and signals are how processes are told to stop, pause or reload.

### What a process has

- Address space (memory), security properties (owner UID/GID, privileges, SELinux context), one or more threads, a state.
- Environment: variables, current working directory, scheduling context, open file descriptors, sockets and ports.
- Created by fork (parent duplicates itself) then exec (swap in the new program). PID = own ID, PPID = parent's PID.
- `/proc/PID/` exposes it as files: `status`, `cmdline`, `environ`, `exe` (link to binary), `cwd` (link to working dir), `fd/` (open files), `limits` (resource limits). See `man proc`.

### Process states (`ps` STAT column)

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

### Scheduling and nice

- Time slicing: the scheduler (CFS, Completely Fair Scheduler) switches threads on each core. Normal processes have real-time priority 0, so real-time system processes always come first.
- Nice range −20 (highest priority) to 19 (lowest); default 0; children inherit the parent's nice. Only root can lower nice.
- Nice only matters on a saturated system (more runnable threads than cores). It does not directly change I/O speed.
- `nice -n 10 cmd`, `renice -n 15 -p PID`, or `r` in top/htop. `ps -o pid,ppid,ni,stat,cmd`.

### Listing and monitoring

- `ps aux` (BSD style), `ps -ef`, `ps lax` (shows nice), `ps --forest` / `pstree` (hierarchy), `pgrep name`.
- `top`/`htop`: live view. Load average = average runnable + waiting (D) processes over 1, 5, 15 min; compare it with the number of cores. `uptime` shows it too.

### Jobs

- `cmd &` starts in background (prints `[1] 1234` = job number and PID). `jobs` lists. Ctrl+Z suspends (SIGTSTP). `bg %1` continues in background, `fg %1` brings to foreground, Ctrl+C sends SIGINT.
- Jobs die with their shell; use tmux/screen to survive disconnects.

### Signals (`man 7 signal`; use names, numbers vary by architecture)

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

### Daemons and systemd

- A daemon is a background process without a controlling terminal that provides a service; names often end in `d` (`sshd`, `chronyd`). A background shell job is not a daemon.
- systemd is the init system (PID 1). Unit types (`man systemd.unit`): `.service`, `.socket`, `.timer`, `.target` (group of units / boot goal), `.mount`, `.path`, `.slice`, `.device`.
- Slices group processes for resource control and accounting (cgroups): `system.slice` holds system services, `user.slice` user sessions.
- Unit file precedence: `/etc/systemd/system` > `/run/systemd/system` > `/usr/lib/systemd/system`. Never edit the `/usr/lib` copy; use `systemctl edit UNIT` (drop-in override in `UNIT.d/override.conf`) or `systemctl edit --full UNIT`.
- Unit directives: `Wants=` (soft dependency), `Requires=` (hard dependency), `After=`/`Before=` (ordering only), `ExecStart=`, `Restart=`, `User=`, `StandardOutput=`/`StandardError=` (default journal), `[Install] WantedBy=multi-user.target`.

### systemctl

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

### Timers vs cron

```ini
[Timer]
OnBootSec=5min
OnUnitActiveSec=5min
Unit=example-report.service
[Install]
WantedBy=timers.target
```

Timers support calendar (`OnCalendar=`) and relative intervals, log to the journal, integrate with dependencies, and will not start a service that is already running. Cron is simpler for a one-line user job.

### Logs of one service

`journalctl -u sshd.service` and `journalctl -u sshd -p warning` (that level and more severe).

## Week 7 — Time synchronization and logging

Accurate clocks make logs from many hosts line up and keep certificates, schedulers and distributed systems correct; journald collects logs, rsyslog files and forwards them, logrotate keeps them small.

### Why time matters

- Log correlation across hosts; cron and timers firing at the right moment; TLS certificate validity windows and key rotation; Kerberos/Active Directory tolerate only small skew; distributed systems ordering events and leases.
- Use UTC across hosts: no time zones or daylight-saving jumps. `timedatectl` shows and sets time, zone (IANA database; `timedatectl list-timezones`, `set-timezone`, `tzselect`) and NTP status.

### NTP and chrony

- Stratum = hops from a reference clock. Stratum 0 = atomic clock or GPS (not on the network); stratum 1 = server attached to it; public pool servers ≈ stratum 2; 16 = unsynchronized. Lower is more accurate.
- `chronyd` is the daemon: syncs the clock to NTP servers (default: NTP Pool), records drift in the `driftfile` when offline. Config `/etc/chrony.conf` (`server x iburst`, `pool`; `iburst` takes 4 quick samples for fast initial sync; `allow` to serve clients; UDP 123).
- `chronyc` is the client: `chronyc sources -v` (`*` = currently synced source), `chronyc tracking` (offset, stratum).

### journald (systemd-journald)

- Collects kernel messages, early boot output, stdout/stderr of services and syslog messages into an indexed binary journal (structured fields). It does not collect logs that apps write directly to their own files.
- Storage (`/etc/systemd/journald.conf` or a drop-in in `journald.conf.d/`, `Storage=`):
  - `volatile`: `/run/log/journal` (RAM, tmpfs, lost on reboot, limited by RAM)
  - `persistent`: `/var/log/journal` (created if missing)
  - `auto` (default): persistent only if `/var/log/journal` exists
  - `none`: keep nothing (forwarding still works)
- Make it persistent: set `Storage=persistent` (or `mkdir /var/log/journal`), `systemctl restart systemd-journald`, `journalctl --flush`.
- Built-in limits: new file roughly monthly; by default at most 10% of the filesystem and keeps 15% free (`SystemMaxUse=` etc.). Flooding control: `RateLimitIntervalSec=` + `RateLimitBurst=`.
- Forward Secure Sealing (FSS): `journalctl --setup-keys [--interval=10s]` creates a sealing key (stays on host, evolves) and a verification key (store off the host); default seal every 15 min; `journalctl --verify --verify-key=KEY`. Makes tampering detectable, does not prevent deletion; needs persistent storage.

### journalctl filters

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

### Syslog priorities and facilities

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

### rsyslog

- Reads syslog messages from the journal and writes them to text files under `/var/log` or forwards them. Config `/etc/rsyslog.conf` + `/etc/rsyslog.d/*.conf` (`man 5 rsyslog.conf`). Validate with `rsyslogd -N1`, then `systemctl restart rsyslog`.
- Rules: `local0.*  /var/log/ics0021-week7.log`; forwarding `authpriv.info  @@server:601` (`@@` = TCP, `@` = UDP). Modules: `imfile` (read text files), `omfile` (write files), `imudp`/`imtcp` (receive), `omrelp` (reliable delivery), `omusrmsg` (to user terminals).
- Key files: `/var/log/messages` (most messages), `/var/log/secure` (auth, SSH, sudo), `/var/log/cron`, `/var/log/maillog`, `/var/log/boot.log`.
- Entry anatomy: timestamp, hostname, program\[PID\], message.

### logrotate

- Rotates, compresses and deletes old logs so files stay searchable and the disk does not fill. RHEL default: weekly, keep 4, dated names (`messages-20260320`).
- If the writer keeps the old file descriptor open after rotation, it keeps writing to the renamed (or deleted) file and the new file stays empty. Fix: `postrotate` sends SIGHUP / reload so the daemon reopens its files, or use `copytruncate`.

### Troubleshooting a failed service

`systemctl --failed` → `systemctl status UNIT` → `journalctl -u UNIT` → `systemctl cat UNIT` → fix with `systemctl edit --full UNIT` → `daemon-reload` → restart and verify.

## Week 8 — Networking basics

The kernel holds the live network state (addresses, routes, sockets); NetworkManager stores persistent profiles and applies them; applications bind, listen and connect through sockets.

### Who does what

| Layer | Responsibility | Examples |
| --- | --- | --- |
| Hardware | send/receive signals and frames | Ethernet or Wi-Fi adapter |
| Kernel + drivers | interfaces, IP, routing, TCP/UDP, packet filtering | addresses, routing table, connections, netfilter |
| Userspace services | configure networking, name resolution | NetworkManager, resolver, systemd-resolved |
| Applications | application protocols | sshd, web server, curl |

The MAC belongs to the interface (NIC), not the computer; one interface can hold several IPs.

### Interface naming (predictable names since RHEL 7)

- Prefix: `en` Ethernet, `wl` WLAN, `ww` WWAN. Suffix: `oN` on-board index N (`eno1`), `sN` PCI hotplug slot N (`ens3`), `pMsN` PCI bus M slot N (`wlp4s0`), plus `fN` function on multi-port cards (`enp0s1f1`).
- Old `eth0`, `eth1` were assigned in probe order and could swap between boots.

### Inspecting with `ip`

- `ip a` (addresses), `ip l` (links), `ip -s link show eth0` (statistics; wrap in `watch -n 1`), `ethtool eth0` (layer 2: speed, link detected).
- `ip r` (routing table; lower metric = preferred), `ip r get 8.8.8.8` (which route a packet would take), `sudo ip r add 10.0.0.0/24 dev eth1`, `ip r del ...`.
- `ping -c 3 host` (ICMP; may be blocked by a firewall), `tracepath host`.
- An interface can be administratively up without an IP, and up does not mean link is working. A `/24` prefix says the first 24 bits are the network part. A wrong mask makes the host think local neighbours are remote (or vice versa), so traffic goes to the wrong place. A default route (`0.0.0.0/0` via gateway) catches everything without a more specific route; a host only reaching its own subnet does not need one.
- `ip` changes only the running kernel state and is lost on reboot or reactivation.

### NetworkManager (`nmcli`)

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

### Ports, sockets, connections

- A port is a 16-bit number (0–65535) on an IP; `/etc/services` maps well-known ports to names. A socket is a kernel-managed endpoint (IP + port + protocol). A connection is a pair of sockets. UNIX domain sockets (`u_str`, `.sock` files) are local IPC only.
- Server: bind (choose local address + port) → listen → accept; each accepted client gets its own socket while the listener stays. Client: connect; the kernel picks the source address and an ephemeral port.
- Bind address: `127.0.0.1` = loopback only; one interface IP = only that address; `0.0.0.0` (or `*`, `[::]`) = all local IPv4 addresses.
- Two processes cannot normally listen on the same address + port, but can on the same port with different addresses. Listening does not mean the firewall lets traffic in.
- `ss -tulpn` / `ss -patun`: `-t` TCP, `-u` UDP, `-l` listening, `-a` all, `-p` process, `-n` numeric. Shows local/peer address:port, state (LISTEN, ESTAB, TIME-WAIT) and owning process. Replaces `netstat`.
- Test with `nc -l 5000` on one side and `nc host 5000` on the other.
- Results: success = reached and accepted; Connection refused = host reached but nothing listening or a reject rule (RST/ICMP); timeout = no answer (dropped by firewall, wrong route, host down).

### Hostname and DNS

- `hostnamectl hostname name` (stored in `/etc/hostname`), `hostnamectl status`.
- `/etc/hosts`: static local mappings. `/etc/nsswitch.conf` `hosts: files dns` sets the order. `/etc/resolv.conf`: nameservers tried top to bottom; let NM generate it (`nmcli con mod name ipv4.dns ...`).
- Tools: `getent hosts name` (uses nsswitch, like apps do), `host name` / `host IP`, `dig name` (DNS only, needs FQDN). A server listed as resolver may still refuse queries from your network.

## Week 9 — Advanced SSH, archiving and file transfer

SSH client config and the agent make multi-hop access convenient and safe; sshd hardening limits who can log in; tar and rsync move data efficiently.

### SSH client basics

- `ssh user@host` (default user = local username), `ssh host 'cmd | grep x'` runs one command and exits. `exit` or Ctrl+D to leave.
- Debug with `ssh -v` (up to `-vvv`); `ssh -G host` prints the effective config.
- Keys: `ssh-keygen -t ed25519 -C "comment"` (RSA needs ≥ 3072 bits; reusing the default name overwrites the old key). Install with `ssh-copy-id user@host` (appends to `~/.ssh/authorized_keys`).
- User public key: stored on the server in `authorized_keys`. User private key: stays on the client, proves ownership. Server host key (`/etc/ssh/ssh_host_*_key`): proves the server's identity; never commit or share it.

### known\_hosts and host key checking

- `~/.ssh/known_hosts` stores host keys seen before, so later connections detect impostors. A changed key is expected after reinstall or rebuild, otherwise it may be a man-in-the-middle. Remove an old entry with `ssh-keygen -R host`.
- `StrictHostKeyChecking`: `yes` = refuse unknown or changed keys; `ask` (default) = prompt for new, refuse changed; `no`/`accept-new` = add automatically (CI pipelines). `HashKnownHosts` hides hostnames but makes manual edits harder.

### ssh-agent and jump hosts

- The agent keeps decrypted private keys in memory so the passphrase is typed once. Start with `eval $(ssh-agent)` (exports `SSH_AUTH_SOCK` and `SSH_AGENT_PID`), add keys with `ssh-add [file]` (non-standard names must be added explicitly), list with `ssh-add -l`.
- Agent forwarding (`ssh -A`) lets the remote host ask your agent to sign; root on that host can use your agent while you are connected.
- Jump: `ssh -J user@gateway user@target` or `ProxyJump gateway` in config. The key stays local and the session to the target is end-to-end encrypted; the gateway only relays. ProxyJumps can chain.

### Client config (`~/.ssh/config` per user, `/etc/ssh/ssh_config` system-wide)

```text
Host jump
    HostName 10.13.76.67
    User andrmu

Host linuxadm
    HostName 192.168.42.126
    User andrmu
    Port 22
    IdentityFile ~/.ssh/id_ed25519      # private key to offer
    PreferredAuthentications publickey
    ProxyJump jump

Host old-router                          # legacy device only
    HostName 192.0.2.10
    HostKeyAlgorithms +ssh-rsa           # server authentication
    PubkeyAcceptedAlgorithms +ssh-rsa    # user authentication
    KexAlgorithms +diffie-hellman-group14-sha256  # key exchange
```

`+` appends to the defaults. Scope weak legacy algorithms to one `Host` so everything else keeps modern defaults. List supported values with `ssh -Q key`, `ssh -Q kex`.

### Port forwarding (`-N` = no shell)

| Option | Listener on | Example | Path |
| --- | --- | --- | --- |
| `-L` local | your machine | `ssh -N -L 15432:db.internal:5432 user@server` | you:15432 → server → db.internal:5432 |
| `-R` remote | SSH server | `ssh -N -R 8080:localhost:3000 user@server` | server:8080 → you → localhost:3000 |
| `-D` dynamic | your machine | `ssh -D 1080 server` | SOCKS proxy; each connection picks its destination |

Local forwarding reaches services the server can reach but you cannot (e.g. a database behind a bastion).

### sshd hardening (`/etc/ssh/sshd_config` + `/etc/ssh/sshd_config.d/*.conf`)

- `PermitRootLogin no` (bots target "root"; admins use sudo so actions stay attributable), `PermitEmptyPasswords no`, `PasswordAuthentication no` when keys are used, `AllowUsers alice rocky`, `AllowGroups sshusers`, `ClientAliveInterval`/`ClientAliveCountMax` (idle timeout), protocol 2 is the only one today. `Port 2222` needs firewall + SELinux changes too.
- `ListenAddress` is the server's own address, not a client filter; binding to a network address (e.g. `192.168.42.0`) stops sshd starting.
- `/sbin/nologin` as a user's shell blocks that one account. The file `/etc/nologin` blocks all non-root logins (shows its text), existing sessions stay.
- Extras: Fail2Ban (bans IPs after failed attempts), 2FA via PAM.
- Safe workflow: keep the current session open → `sudo sshd -t` (syntax) → `sudo systemctl reload sshd` → test from a second terminal → `sudo sshd -T` (effective config incl. drop-ins).

### Archiving and compression

- `tar -cvf a.tar dir` create, `-tf` list, `-xf` extract (`-p` keep permissions, `-C dir` target), `--xattrs --selinux` keep extended attributes/contexts. Compression: `-z` gzip (`.tar.gz`, fastest, everywhere), `-j` bzip2 (smaller), `-J` xz (best ratio), `-a` from suffix.
- tar strips the leading `/` so extraction cannot overwrite absolute paths. Do not write the archive inside the directory being archived.
- A `.tar` only bundles; compression shrinks. Bundling alone speeds transfers by removing per-file overhead (one continuous stream). Single files: `gzip`/`gunzip`, `bzip2`/`bunzip2`, `xz`/`unxz`. Beware zip bombs (10 MB → 10 GB of zeros).

### Copy vs move, links

- Copy creates a new inode. Move within one filesystem just relinks the name (same inode, fast). Across filesystems a move is copy + delete.
- Plain `cp` follows symlinks (copies target content) and breaks hard-link relationships. `cp -a` keeps symlinks as links, preserves hard links within one operation, plus mode, ownership, timestamps and SELinux context.

### Moving files between hosts (`[user@]host:/path`, relative paths start in `$HOME`)

- `sftp user@host` then `put` / `get`. `scp` works like `cp` but is discouraged (CVE-2020-15778).
- `rsync -av src/ host:/dst/`: `-n` dry run, `-a` archive (recursive, perms, times, links), `-H` hard links, `-A` ACLs, `-X` xattrs/SELinux, `-z` compression, `--delete` mirror. Trailing slash on the source copies its contents; without it the directory itself is created inside the destination. Tab completion adds the slash.
- Compression (`-z`) does little for already-compressed data and only costs CPU.

## Week 10 — Name resolution, NAT, forwarding and firewalls

The Linux firewall is layered: netfilter in the kernel does the filtering, nftables writes the rules, firewalld manages them through zones; every incoming packet lands in exactly one zone.

### Name resolution order

- Apps using the system resolver (`getaddrinfo()`) follow `/etc/nsswitch.conf`: `hosts: files mdns4_minimal [NOTFOUND=return] mymachines dns`. `files` = `/etc/hosts`; `mdns4_minimal` = `.local` names via multicast (UDP 5353, 224.0.0.251 / ff02::fb); `[NOTFOUND=return]` stops failed `.local` lookups leaking to DNS; `mymachines` = local containers.
- `dig` queries DNS directly, so it can disagree with `getent hosts`. mDNS names can be claimed by any peer: name resolution proves no identity, use TLS certs or SSH host keys.

### NAT and IP forwarding

- Source NAT / masquerading: private hosts share the gateway's public IP (192.168.1.10:51514 → 203.0.113.5:62001); the gateway tracks the mapping. Destination NAT / port forwarding: incoming port → another address or port. NAT translates addresses; firewall rules decide what is allowed.
- Routing chooses the most specific route (`ip route get 8.8.8.8`).
- IP forwarding lets the host pass packets between interfaces (act as router/NAT gateway): `sysctl net.ipv4.ip_forward`, `sudo sysctl -w net.ipv4.ip_forward=1`; persist in `/etc/sysctl.d/*.conf`, load with `sysctl -p`. Not needed to redirect one local port to another, because the packet is still delivered to this host (input path, not forward).

### netfilter → nftables → firewalld

- netfilter: kernel framework for filtering, NAT and port translation; provides hooks where packets are intercepted; conntrack makes it stateful.
- nftables (`nft`): the rule framework on RHEL 9, replaces iptables. Tables contain chains; a chain is an ordered list of rules evaluated until one gives a verdict. A base chain attaches to a hook: `input` (to this host), `output` (from this host), `forward` (through this host), plus prerouting/postrouting for NAT. Chain type = role (filter, nat), priority = order at that hook.
- firewalld: daemon and recommended frontend (`firewall-cmd`, D-Bus) with zones, services, runtime vs permanent config and dynamic updates without reload. Configure in one place only (firewalld or raw nftables, not both).
- ufw thinks in ordered allow/deny lists; firewalld in zones bound to sources and interfaces. Both are stateful.

### How firewalld picks a zone

1. Source address assigned to a zone → that zone (most specific; checked first).
2. Otherwise the zone of the incoming interface.
3. Otherwise the default zone (initially `public`; `lo` is in `trusted`).

The default zone is a designation of an existing zone, not a separate one. A zone is active when it has an interface or source. NetworkManager assigns interfaces to zones (`nmcli con mod NAME connection.zone internal`); setting it only via `firewall-cmd` can be overridden after reconnect/reboot.

### Zones and targets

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

### firewall-cmd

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

### Drop vs reject ICMP

- Drop: no reply, the host looks down; scanners and ping sweeps learn less; costs no reply packets.
- Reject: explicit ICMP error; clients fail fast, easier to debug, friendlier to legitimate users, but reveals a firewall. Common compromise: allow rate-limited echo requests for monitoring.

### Why things still work or still fail

- Established connections keep working after a "block new" rule because conntrack accepts packets in state ESTABLISHED/RELATED; rules usually match NEW only.
- A port allowed for a source can still fail if nothing listens, the service binds only to 127.0.0.1, the service is down, a higher-priority rich rule rejects it, the source is in another zone than expected, or SELinux blocks the port.

## Week 11 — Software installs: RPM, DNF, repositories, building RPMs

RPM installs and queries individual package files; DNF sits on top and resolves dependencies from repositories, keeps a reversible transaction history and handles modules and locks.

### Package formats

| Format | Distros | Tools |
| --- | --- | --- |
| RPM | RHEL, Rocky, Fedora, Alma | `rpm` + `dnf` (yum is a symlink) |
| DEB | Debian, Ubuntu | `dpkg` + `apt` |
| APK | Alpine | `apk` |
| pkg | Arch | `pacman` |

Flatpak, Snap and AppImage bundle their dependencies (portable, versioned, sandboxed for Flatpak/Snap) at the cost of duplication; classic package managers share one copy of each library.

### What an RPM contains

- Payload files (programs in `/usr`, config in `/etc`, docs in `/usr/share/doc`), metadata (name, version, release, arch, summary, license, dependencies, changelog), GPG signature and digests, and scriptlets (pre/post install/remove) that run as root.
- Name: `httpd-2.4.57-1.el9.x86_64.rpm` = name-version-release.distro.arch. Release is bumped by the packager; version by upstream.
- Target architecture: `x86_64`, `aarch64`, `i686`… `noarch` = architecture-independent (scripts, configs, docs), so the homework's Bash script package is noarch.
- Usually one version installed at a time; the kernel allows several so you can boot the old one if the new fails.
- Installing needs root (writes system paths, runs scriptlets as root); querying does not. User-level tools (pip `--user`, Flatpak user installs) write to the home directory.

### rpm queries

| Command | Shows |
| --- | --- |
| `rpm -qa` | all installed packages |
| `rpm -q httpd` | installed version |
| `rpm -qi httpd` / `-qip file.rpm` | metadata (`-p` = query a package file) |
| `rpm -ql httpd` / `-qpl file.rpm` | file list |
| `rpm -qf /usr/bin/bash` | which package owns a file |
| `rpm -q --requires` / `--provides` | dependencies / capabilities |
| `rpm -q --scripts` | scriptlets |
| `rpm -q --configfiles` / `--dump` | config files / per-file metadata |
| `rpm -K file.rpm` | signature and digest check |
| `rpm -V bash` | compare installed files with RPM database (size, digest, mode, owner, mtime); no output = no difference |

- `rpm -V` differences are not always corruption: edited config files are expected to differ.
- A valid signature proves which trusted key signed it and that it was not altered, not that the publisher is trustworthy. Import keys with `rpm --import /etc/pki/rpm-gpg/RPM-GPG-KEY-...`.
- Unpack without installing: `rpm2cpio pkg.rpm | cpio -idmv --no-absolute-filenames`. `readelf -d binary` shows ELF `NEEDED` shared libraries, which should match the package's `Requires` (e.g. a missing `libqrencode.so.4`).
- `rpm -i` (install), `rpm -Uvh` (upgrade/install), `rpm -e` (erase): rpm checks dependencies and refuses if they are missing, but never downloads them. `dnf install ./pkg.rpm` resolves and pulls them from repos.

### Dependency types

| Type | Example | RPM tag |
| --- | --- | --- |
| Build tools | gcc, make, pkg-config | BuildRequires |
| Compile-time | headers like `openssl/crypto.h` | BuildRequires |
| Link-time | `libcrypto.so` / `.a` | BuildRequires |
| Runtime | `libcrypto.so.3` | Requires |

Weak dependencies (Recommends/Suggests) add optional functionality.

### DNF

| Command | Effect |
| --- | --- |
| `dnf search all 'text'`, `dnf list 'http*'`, `dnf info pkg` | find software |
| `dnf provides '*/COMMAND'` (= `whatprovides`) | which package ships a file |
| `dnf install pkg` / `dnf remove pkg` | install with deps / remove pkg and everything that depends on it |
| `dnf upgrade` (`update` alias) | upgrade installed packages |
| `dnf makecache --refresh` | refresh metadata only (like `apt update`) |
| `dnf list --showduplicates httpd` | versions available |
| `dnf reinstall pkg` | restore packaged files (`%config(noreplace)` keeps edited configs) |
| `dnf autoremove`, `dnf check` | remove unused deps / check dependency consistency |
| `dnf group list`, `dnf group install "Development Tools"` | package groups |
| `dnf history`, `history info ID`, `history undo ID` | transactions; undo reverses package operations |

- `dnf history undo` is not a filesystem snapshot; it needs the old package versions still available. Logs: `/var/log/dnf.rpm.log`.
- With `keepcache=False` (default, `/etc/dnf/dnf.conf`) downloaded RPMs are deleted after install, so offline you normally cannot reinstall a removed package. Keep it with `keepcache=True` or `dnf download pkg` beforehand.
- `uname -r` shows the running kernel; a reboot is usually needed only for a new kernel.

### Repositories

- A repository is a collection of packages plus metadata (`repodata/`). Definitions in `/etc/yum.repos.d/*.repo`: `[id]`, `name`, `baseurl`/`mirrorlist`, `enabled=1`, `gpgcheck=1`, `gpgkey=`, `metadata_expire=`, `skip_if_unavailable=`.
- `dnf repolist --all`, `dnf config-manager --add-repo URL`, `--set-enabled crb`, `dnf install epel-release` (EPEL = Extra Packages for Enterprise Linux; CRB supplies its build deps). `dnf --enablerepo=epel install htop` enables a repo for one transaction only (e.g. pulling one tool without exposing every update to a third-party repo).
- Rocky 9 main repos: BaseOS (core OS) and AppStream (applications, modules).

### Modules, streams, profiles

- A module has streams (parallel versions, e.g. nodejs 18/20/22/24, updated independently). A profile is a package set for a use case (`common` = nodejs + npm, `minimal` = nodejs, `development`).
- `dnf module list nodejs`, `dnf module info --profile nodejs:22`, `dnf module enable nodejs:22` (select only), `dnf module install nodejs:22/common` (enable + install profile), `dnf module switch-to nodejs:24/common`.

### Version locks

`dnf install python3-dnf-plugin-versionlock`, then `dnf versionlock add|list|delete httpd` (entries in `/etc/dnf/plugins/versionlock.list`). Keeps a legacy app on a known version, but delays security fixes and can block dependency upgrades.

### Building an RPM (homework)

- Build as an unprivileged user: a buggy spec cannot damage the system and nothing is accidentally installed into real paths.
- `dnf install rpmdevtools rpm-build`, `rpmdev-setuptree` (creates `~/rpmbuild/{SOURCES,SPECS,BUILD,RPMS,SRPMS}`), put the tarball in `SOURCES`, write `SPECS/name.spec` (`rpmdev-newspec`), `rpmbuild -ba SPECS/name.spec`.
- Spec essentials: `Name`, `Version`, `Release`, `BuildArch: noarch`, `Requires:` (runtime), `BuildRequires:`, `%install` copying files into `%{buildroot}`, `%files` with `%attr(0755,root,root)` and `%config(noreplace) /etc/...` (keeps the user's edited config on upgrade), `%systemd_post`/`%systemd_preun` macros.
- Installing a unit file does not enable or start it: RHEL's preset policy decides; enabling services by default could expose network services the admin has not configured.

## Week 12 — SELinux

SELinux is a mandatory access control layer in the kernel that answers "Can this subject do this action on this object?" from a central whitelist policy, after normal Unix permissions have already allowed the access.

### DAC vs MAC

- DAC (discretionary): the owner sets permissions (`chmod`, ACLs). MAC (mandatory): permissions are set centrally by policy and enforced by the kernel; neither the owner nor root can override them.
- Both are checked: Unix DAC first, then SELinux. Access needs both to allow it. If SELinux allows but DAC denies, the access is denied.
- SELinux whitelists: anything not explicitly allowed is denied (a blacklist would need every bad case listed).
- SELinux was started by the NSA in the 1990s and is the main Linux Security Module (LSM) on RHEL; Debian/Ubuntu use AppArmor.
- Architecture: the process makes a system call → the kernel asks the LSM hook → SELinux checks the policy (recent decisions cached in the Access Vector Cache, AVC) → allow or deny + audit log.

### Why use it

- Fine-grained subject→object mapping, centrally managed (ACLs are per file and owner-controlled).
- Fine-grained actions beyond rwx: bind to a port, connect, transition domain, getattr, mmap\_zero.
- Controls ports (a firewall cannot restrict which process binds which port).
- Labels are stored per inode (xattr), not per path, so hard links cannot bypass them.
- Root and owners cannot bypass it; strong audit logs and troubleshooting tools; permissive mode for testing; MLS/MCS.

### Attacks it mitigates (examples from the lecture)

- DNS zone tampering when BIND's `allow-update` is open: boolean `named_write_master_zones=off` stops `named_t` writing `named_zone_t`.
- Web path traversal (`../`): `httpd_t` may read `httpd_sys_content_t` but not `user_home_t`, `admin_home_t` and so on.
- Kernel NULL-pointer bugs (CVE-2019-9213): `mmap_zero` permission is denied (boolean `mmap_low_allowed`).
- Takeaway: SELinux sets the baseline behaviour of services like a firewall does for the network; correct configuration and patching are still needed.

### Vocabulary

| Term | Meaning | Example |
| --- | --- | --- |
| Context (label) | user:role:type:level | `system_u:system_r:httpd_t:s0` |
| SELinux user (`_u`) | class of user; many Linux users map to one | `unconfined_u`, `user_u`, `sysadm_u`, `system_u` |
| Role (`_r`) | purpose of the subject | `system_r`, `object_r` (files), `webadm_r` |
| Type (`_t`) | category of a file, port, socket; decides most rules | `httpd_sys_content_t`, `user_home_t` |
| Domain | the type of a process | `httpd_t` |
| Level | MLS sensitivity + MCS categories | `s0`, `s0-s0:c0.c1023` |
| Policy | the whole active rule set (usually `targeted`) |  |
| Module | piece of policy that defines types, file-context rules and allow rules | `.pp` from `.te` + `.fc` |
| Boolean | on/off switch for rules prepared by policy authors | `httpd_can_network_connect`, `httpd_enable_homedirs` |

- File `system_u:object_r:httpd_sys_content_t:s0`: SELinux user `system_u`, role `object_r` (all files), type `httpd_sys_content_t` (web content Apache may read), level `s0`.
- A typical login shell is `unconfined_u:unconfined_r:unconfined_t:s0-s0:c0.c1023` (`id -Z`). Unconfined does not mean unrestricted: some rules (e.g. mmap\_zero, MCS) still apply, and programs you start can transition into confined domains.
- Only one policy is active (normally `targeted`: confines selected services, leaves users unconfined; `mls` is optional).

### MLS and MCS

- MLS (Multi-Level Security): sensitivities `s0`–`s15` like military classification; each file one sensitivity, each process a clearance range; Bell–LaPadula "no read up" plus write equality (write only at your level). Not enabled by default.
- MCS (Multi-Category Security): categories `c0`–`c1023` for compartments (c100 finance, c101 HR). `c100.c102` = range, `c100,c102` = list. Used for containers and VMs (sVirt).

### Modes

- Enforcing (deny + log), permissive (log only; useful because the app keeps running so you see every denial, not just the first), disabled (no enforcement, no labeling, no logs).
- `getenforce`, `sestatus`, `setenforce 0|1` (runtime). Persistent: `SELINUX=enforcing` in `/etc/selinux/config`. Boot params: `enforcing=0` (permissive for one boot), `selinux=0` (disabled). Permanently disable on RHEL 9 only via `grubby --update-kernel ALL --args selinux=0`; it cannot be disabled at runtime.
- Fix order instead of disabling: 1) switch a boolean, 2) fix labels, 3) extend the policy with a module, 4) make one domain permissive (`semanage permissive -a httpd_t`), 5) global permissive. Disabling is rarely justified.

### Inspecting contexts

- Files `ls -Z`, processes `ps -eZ` / `ps axZ`, ports `semanage port -l`, login mapping `semanage login -l`, roles `seinfo -r`, users `seinfo -u`, booleans `getsebool -a` / `semanage boolean -l`, rules `sesearch --allow -s httpd_t`.

### Labeling files

| Tool | Effect |
| --- | --- |
| `chcon -t httpd_sys_content_t file` | temporary: survives reboot, lost on `restorecon` or relabel |
| `matchpathcon /path` | show what the policy says the label should be |
| `restorecon -Rv /path` | reset labels to the policy (+ local rules) |
| `semanage fcontext -a -t httpd_sys_content_t '/srv/web(/.*)?'` then `restorecon -Rv /srv/web` | persistent local rule (`file_contexts.local`); list with `semanage fcontext -l -C` |
| `touch /.autorelabel` + reboot | relabel all filesystems (slow on big storage) |

- New files inherit labels from their parent directory or `.fc` rules. `mv` within a filesystem keeps the label (same inode); `cp` creates a new inode with the destination's label unless `cp --preserve=context` or `cp -a`.
- Ports: `semanage port -a -t http_port_t -p tcp 8080`.
- Booleans: `setsebool -P httpd_can_network_connect on` (`-P` = persistent).

### Troubleshooting denials

- Denials are AVC records in `/var/log/audit/audit.log` (auditd) and summarized in the journal by setroubleshoot.
- `ausearch -m AVC,USER_AVC -ts recent -c httpd` (cooked: time, syscall, exit, command, executable; `--raw` for tools). `sealert -l ID` gives readable analysis with plugin suggestions and confidence scores.
- `audit2allow -M mymod < raw-denials` writes `mymod.te` and `mymod.pp`, then `semodule -i mymod.pp`. It allows everything that was denied and never creates proper types, so review it first.
- Hidden `dontaudit` rules can suppress denials: `semodule -DB` disables them, `semodule -B` restores.

### Writing a policy module

```te
module my_httpd 1.0;
require {
    type httpd_t;
    type var_t;
    class file getattr;
}
allow httpd_t var_t:file getattr;
```

```te
# new file type (secret.te)
module secret 1.0;
require { attribute file_type; }
type secret_content_t;
typeattribute secret_content_t file_type;
```

```text
# secret.fc
/srv/week12-web/policy\.txt  --  system_u:object_r:secret_content_t:s0
```

```bash
checkmodule -M -m -o secret.mod secret.te
semodule_package -o secret.pp -m secret.mod -f secret.fc
sudo semodule -i secret.pp        # -X priority; semodule -l lists, -r removes
sudo restorecon -Rv /srv/week12-web   # installing does not relabel existing files
```

A new type with no allow rules is unreadable by `httpd_t` automatically (whitelist), so no deny rule is needed. Macros like `gen_require` need `make -f /usr/share/selinux/devel/Makefile`.

### Typical exam scenarios

- Apache `DocumentRoot /srv/my-dear-docs` gives 403: files are `var_t`/`default_t`. Fix with `semanage fcontext -a -t httpd_sys_content_t '/srv/my-dear-docs(/.*)?'` + `restorecon -Rv`.
- App works in staging (no SELinux) but not production: read AVCs with `ausearch`/`sealert`, then try a boolean, fix labels or the port type, or write a minimal module; never just disable SELinux.
- Making one domain permissive while tuning a custom config keeps the rest of the system enforced and shows all denials for that app.

## Week 13 — Storage management

Storage is a stack of block devices: disk → partition → optional LUKS → optional LVM → filesystem → mount point; each layer looks like a block device to the one above, and `lsblk --fs` shows the tree.

### The storage stack

- Kernel view, top to bottom: VFS API (`open`, `read` work the same on every filesystem) → filesystem → block layer (I/O schedulers, `struct bio` requests) → device mapper (optional virtual block devices: LUKS, LVM, multipath, snapshots) → drivers (device nodes such as `/dev/vda`, `/dev/sda`, `/dev/nvme0n1`) → hardware interfaces (SATA, SAS, SCSI, NVMe; multipath = several paths for redundancy and load balancing).
- Layers are optional and can be stacked in other orders (LVM on LUKS or LUKS on an LV).
- Reads and writes normally go through the page cache (4 KiB pages in RAM); direct I/O bypasses it. Pages can be moved to swap.
- Filesystem categories: block-based (ext4, xfs, btrfs), network (nfs, smb, ceph), pseudo (`proc`, `sysfs`: kernel info as files), special purpose (`tmpfs`, `devtmpfs` for `/dev`), raw flash (jffs2).

### Partitions and partition tables

- A partition is a contiguous section of a disk described in the partition table. Benefits: separate OS from user data (easier upgrades and reinstalls), dedicated swap, smaller area for diagnostics/fsck, smaller area to snapshot for backups, limit how much one area can fill.

|  | MBR (msdos) | GPT |
| --- | --- | --- |
| Max disk size | 2 TiB | practically unlimited |
| Partitions | 4 primary (more via extended) | 128 by default |
| Table copies | 1 | 2 (header at start + backup at end), CRC checks |
| Firmware | BIOS | UEFI (needs an ESP: FAT32 at `/boot/efi`) |

- Overwriting the label (`mklabel`) destroys the table, not the data; data stays on disk but is unreachable unless the exact table is recreated.
- Partition (GPT PARTUUID) vs filesystem UUID: different IDs. fstab normally uses the filesystem `UUID=` from `blkid`.
- Device names: disk + number (`/dev/vdb1`); a `p` is added when the disk name ends in a digit (`/dev/nvme0n1p1`). `vd*` virtio, `sd*` SCSI/SATA/USB, `nvme*` NVMe.

### parted

```bash
sudo parted /dev/vdb print
sudo parted /dev/vdb mklabel gpt                     # wipes the table
sudo parted /dev/vdb mkpart lvm-demo 1MiB 6145MiB   # start/end from disk start
sudo parted /dev/vdb mkpart swap linux-swap 6145MiB 100%
sudo udevadm settle
```

Changes are written immediately. The fs-type argument is only a hint; `mkfs` creates the filesystem. Start at 1MiB (2048 sectors of 512 B) for alignment.

### udev

- Userspace device manager (part of systemd): receives kernel uevents, creates `/dev` nodes and stable symlinks (`/dev/disk/by-uuid/`, `by-id/`, `by-path/`), runs rules, notifies daemons (e.g. NIC plugged → kernel → udevd → NetworkManager).
- `udevadm settle` (wait for event queue, use in scripts), `udevadm monitor` (KERNEL vs UDEV events; no KERNEL event = hardware/driver issue), `udevadm info --query=property --name=/dev/vdb1` (`ID_FS_UUID` = filesystem UUID, `ID_PART_TABLE_UUID` = table UUID).

### LUKS (Linux Unified Key Setup)

- Encrypts a block device. The data is encrypted with a master (volume) key; the LUKS header stores that key encrypted under each passphrase/key slot (passphrases, FIDO2, YubiKey). Default cipher AES-XTS.
- The OS uses it by unlocking: `cryptsetup open` creates `/dev/mapper/NAME`, a virtual block device that decrypts on the fly; you put a filesystem or LVM on it.
- Protects data at rest (stolen disk or laptop, discarded drives). Does not protect a running unlocked system: the key sits in RAM (cold-boot attacks), root can read it. Cons: CPU overhead, all data lost if every passphrase is lost.

```bash
sudo cryptsetup luksFormat /dev/vdb1      # type YES; destroys data
sudo cryptsetup open /dev/vdb1 cryptdata  # -> /dev/mapper/cryptdata
sudo mkfs.ext4 /dev/mapper/cryptdata
sudo cryptsetup luksDump /dev/vdb1        # header, key slots
sudo umount /mnt/x && sudo cryptsetup close cryptdata
```

`/etc/crypttab` (`name UUID=<luks-uuid> none luks`; `none` = prompt at boot) is processed before fstab.

### LVM (Logical Volume Manager)

- Physical volume (PV): a disk, partition or LUKS mapping initialized for LVM. Volume group (VG): pool made from one or more PVs, cut into physical extents (default 4 MiB). Logical volume (LV): a resizable "virtual partition" carved from a VG that holds a filesystem.
- Benefits: resize online, span disks, add disks later (`vgextend`), snapshots.

```bash
sudo pvcreate /dev/vdb1;  sudo pvs
sudo vgcreate week13vg /dev/vdb1;  sudo vgs
sudo lvcreate -L 5G -n data week13vg   # or -l 100%FREE
sudo lvs   # LV at /dev/week13vg/data = /dev/mapper/week13vg-data -> /dev/dm-N
```

Never put `dm-N` names in config; they change with creation order.

### Filesystems and mounting

- Linux filesystems: ext2/3/4, XFS (RHEL default), btrfs, FAT32/vfat, NTFS, ZFS. Goals: fast indexing, integrity, permissions/ACLs, journaling.
- Journaling: changes are first written to a journal, so after a crash the filesystem replays or discards them instead of being left inconsistent; `fsck` (`e2fsck`, `xfs_repair`) checks and repairs, and at boot replays the journal quickly.
- `mkfs.ext4 [-L label] dev`, `mkfs.xfs dev`, `blkid dev`, `mount dev /mnt/x`, `umount /mnt/x` (busy? `lsof`/`fuser -vm`), `findmnt [-T path]`, `df -hT`, `mount -o remount,ro /mnt/x`. Options: `ro`, `noatime`, `noexec`, `nofail`.
- `lost+found` is created by `mkfs.ext4` for fsck recoveries. A fresh filesystem's root is owned by root; `chown` after mounting.

### /etc/fstab

```text
# device         mount point        type  options                                  dump pass
UUID=1234-...    /mnt/ics0021-data  ext4  defaults                                 0    2
UUID=abcd-...    /mnt/optional      ext4  defaults,nofail,x-systemd.device-timeout=5s 0 2
UUID=5678-...    none               swap  defaults                                 0    0
```

- pass: 1 = root, 2 = others, 0 = no fsck. dump: legacy, 0.
- systemd turns each line into a `.mount` unit (`systemd-escape --path --suffix=mount /mnt/optional`). After editing: `systemctl daemon-reload`, then test with `mount -a` / `swapon -a` and `findmnt --verify` before rebooting. A broken entry can drop boot into emergency mode; `nofail` lets boot continue but apps may then write into the empty mount point.

### Resizing

- Grow: LV first, then filesystem (`lvextend -L +2G /dev/vg/data` + `resize2fs /dev/vg/data`, or `lvextend -r`). ext4 and XFS grow online; XFS uses `xfs_growfs /mountpoint`.
- Shrink (ext4 only, offline): `umount` → `e2fsck -f` → `resize2fs dev 1G` → `lvreduce -L 1G dev` → mount and verify. Shrinking the LV before the filesystem cuts off data. `lvreduce -r` does it in the right order.
- XFS cannot be shrunk; back up, recreate, restore.

### Swap

- Disk space used as overflow memory for rarely used pages (and hibernation). Trade-off: more capacity and fewer OOM kills vs much slower than RAM (thrashing). SSD wear is a minor concern today.
- Partition/LV or swap file (as fast today). Has no filesystem and is never mounted.
- `mkswap dev` → `swapon dev` → fstab `UUID=... none swap defaults 0 0` (`pri=` for priority) → `swapon -a`. Check with `swapon --show`, `free -h`. Swap file: `fallocate -l 1G /swapfile; chmod 600 /swapfile; mkswap; swapon`.
- `vm.swappiness` (0–100) tunes how eagerly the kernel swaps.
- Confidentiality risk: memory pages (passwords, keys) can land on disk in plain text and survive; encrypt swap.

### Inspection cheat sheet

`lsblk -f` (tree, FSTYPE `crypto_LUKS`, `LVM2_member`, `swap`), `lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS`, `blkid`, `pvs/vgs/lvs` (`*display` for detail), `findmnt`, `df -h`, `lspci | grep -i storage`, `cat /etc/fstab /etc/crypttab`.

## Week 14 — Boot process and troubleshooting

Booting is a chain of stages, each loading the next into memory and jumping to its first instruction: firmware → shim → GRUB → kernel + initramfs → systemd in the initramfs → real root → real systemd → `default.target`.

### UEFI boot on RHEL, step by step

1. Power on: the CPU starts at the reset vector (`0xFFFFFFF0` on x86), mapped to the firmware flash chip.
2. CPU jumps into the firmware (UEFI; BIOS is the older, more limited predecessor).
3. POST (Power-On Self Test): probes CPU, RAM and other hardware; fails with beep codes or LEDs.
4. Firmware enumerates boot options (ESP entries, network boot PXE/HTTP, UEFI shell, removable media via `\EFI\BOOT\BOOTX64.EFI`) stored in NVRAM (`Boot0001`, `BootOrder`) and picks the highest priority.
5. Firmware reads the ESP (EFI System Partition: FAT32, mounted at `/boot/efi`).
6. Firmware verifies and runs the first-stage bootloader `/boot/efi/EFI/redhat/shimx64.efi`.
7. shim verifies and starts the second-stage bootloader `grubx64.efi` (GRUB2).
8. GRUB reads `/boot/efi/EFI/redhat/grub.cfg`, a stub pointing to `/boot/grub2/grub.cfg`; entries live in `/boot/loader/entries/` (BLS).
9. GRUB selects an entry (user choice or default at timeout), loads the kernel (`vmlinuz`) and `initramfs` into memory and hands control to the kernel with its command line.
10. The kernel initializes, unpacks the initramfs into a tmpfs as temporary `/` and runs `/init` (systemd).
11. systemd in the initramfs works towards `initrd.target`: loads drivers, unlocks LUKS, activates LVM, and `sysroot.mount` mounts the real root (from `root=`) at `/sysroot`.
12. `initrd-switch-root.service` runs `switch_root`: `/sysroot` becomes `/` and the initramfs contents are freed.
13. The temporary systemd re-executes itself as the real `/sbin/init` (`execve`, keeping PID 1).
14. Real systemd starts `default.target` (e.g. `multi-user.target`); `getty.target` gives login prompts.

Legacy BIOS (as on the course VMs, SeaBIOS) instead loads GRUB from the MBR boot code. `ls /sys/firmware/efi` exists only after a UEFI boot, so the system does know its boot mode.

### Key components

- POST: verifies hardware is present and working before anything boots.
- ESP: FAT32 partition holding `.efi` programs (bootloaders, firmware tools); GPT + UEFI needs it, mounted at `/boot/efi`.
- GRUB2: shows the menu, lets you edit entries, loads kernel + initramfs with the kernel command line and passes control to the kernel. Firmware (via shim) hands control to GRUB; GRUB hands it to the kernel.
- `vmlinuz`: the compressed kernel (bzImage: decompressor + kernel; with EFI stub it is a signed PE file). `initramfs`: compressed cpio archive of a small root filesystem unpacked into RAM. `initrd`: older variant, a filesystem image mounted as a RAM disk.
- Why the initramfs: to load drivers not built into the kernel (storage controllers, out-of-tree modules) and run userspace tools needed to mount root (cryptsetup for LUKS, lvm, RAID, NFS/iSCSI). Without these needs a system could boot without it.
- `/sysroot`: where the real root is mounted inside the initramfs before switching.
- PID 1 (`/sbin/init` → `/usr/lib/systemd/systemd`): first userspace process; starts and supervises all others, is the ancestor of every process and adopts orphans.
- Kernel arguments: `root=` = which device holds the root filesystem; `console=` = where kernel/console output goes (e.g. `ttyS0` serial, `tty0`). Others: `ro`, `quiet`, `rd.*` for dracut (`rd.break`, `rd.lvm.lv=`, `rd.luks.uuid=`), `systemd.unit=`, `selinux=0`, `enforcing=0`, `ipv6.disable=1`. See `cat /proc/cmdline`.

### Secure Boot

- Every stage verifies the signature of the next before running it; the anchor of trust is the firmware and its key database (`db` allowed, `dbx` revoked).
- Chain: firmware checks shim (signed by Microsoft UEFI CA) → shim checks GRUB (Red Hat key built into shim, plus MOK owner keys) → GRUB checks the kernel → the kernel checks modules (unsigned modules refused).
- Guarantee: only signed, untampered boot code runs, blocking bootkits. It does not protect a running system or encrypt data.
- Own modules: sign them and enroll your key with `mokutil --import key.der`. `mokutil --sb-state` shows status.

### systemd targets

| Target | State |
| --- | --- |
| `graphical.target` | multi-user + display manager |
| `multi-user.target` | full system without GUI (servers) |
| `rescue.target` | single-user root shell, local filesystems, basic services |
| `emergency.target` | minimal root shell, root mounted read-only, nothing else |
| `initrd.target` | goal inside the initramfs |

- `default.target` is a symlink (`/etc/systemd/system/default.target`) to the target reached at boot: `systemctl get-default`, `systemctl set-default multi-user.target`. One boot only: `systemd.unit=rescue.target` on the kernel line.
- `systemctl start` a target adds its dependencies; `systemctl isolate` also stops everything not needed. `systemctl list-dependencies default.target`.

### Boot entries and kernel arguments

- Temporary (one boot): in GRUB press `e`, edit the `linux` line, boot with Ctrl+X or F10.
- Persistent: `grubby --info=ALL`, `grubby --default-kernel`, `grubby --update-kernel=ALL --args="ipv6.disable=1"`, `--remove-args=`. Applies at next boot. Defaults in `/etc/default/grub` + `grub2-mkconfig -o /boot/grub2/grub.cfg`; never hand-edit generated `grub.cfg`.
- UEFI entries: `efibootmgr -v` (UEFI boots only).

### initramfs tools

- Rebuild when adding storage drivers or changing LUKS/LVM/root setup (`/etc/crypttab`, root fstab entry): `dracut -f` (RHEL), `update-initramfs -u` (Debian). Package managers rebuild it on kernel updates.
- dracut builds from the current system state (a broken config gets packed in); keep a backup copy. `--hostonly` (default, only this machine's drivers) vs `--no-hostonly` (generic). `dracut --print-cmdline` shows needed `rd.*` args.
- Inspect: `lsinitrd` (dracut modules + file list; a dracut module is a feature bundle, not a kernel module), `ls -lh /boot/initramfs-*`. Unpack: `lsinitrd --unpack` in a target dir or `/usr/lib/dracut/skipcpio` + `cpio -idm` (image can contain several archives, e.g. early microcode).

### Recovery techniques

- Emergency target: add `systemd.unit=emergency.target` → root password → `mount -o remount,rw /` → fix (e.g. `/etc/fstab`) → `exit` continues boot.
- `rd.break`: stops inside the initramfs before switch-root, real root read-only at `/sysroot`. `mount -o remount,rw /sysroot` → `chroot /sysroot` (so commands use the real system's binaries and `/etc`) → fix → `touch /.autorelabel` (SELinux policy is not loaded, so edited files like `/etc/shadow` lose labels) → `exit`, `exit`.
- Reset a forgotten root password: `rd.break` → remount rw → `chroot /sysroot` → `passwd root` → `touch /.autorelabel` → exit twice.
- GRUB loads but root is not found: firmware, bootloader and kernel worked; the failure is in the initramfs stage. Check `root=` / `rd.*` args, missing storage/LUKS/LVM modules in the initramfs (rebuild with dracut), changed UUIDs, fstab/crypttab.

### Post-boot analysis

- `journalctl -b` (this boot), `-b -1` (previous; needs persistent journal), `--list-boots`, `-p err`.
- `systemctl --failed`, `systemctl status UNIT`, `findmnt --verify` (check fstab; `echo $?` = 0 is fine).
- `systemd-analyze time` (kernel/initrd/userspace durations), `blame` (slowest units), `critical-chain` (what boot waited on; `@` activation time, `+` duration), `security` (service exposure scores).

### Installing RHEL

- Images: DVD ISO (full, offline install), minimal ISO (small working system, add packages later), boot ISO (installer only, packages from the network), cloud images (with cloud-init), live images, WSL. Verify with `sha256sum`.
- Anaconda is the installer; Kickstart files automate it (boot option `inst.ks=URL`, often via PXE). A kickstart can define packages/modules, users, install source, partitions and filesystems, network, firewall, SELinux, timezone/locale, logging server and `%pre`/`%post` scripts. Template saved at `/root/anaconda-ks.cfg`.

## Week 15 — Services and containers

A service serves something to clients (web, DNS, DHCP, SSH, databases); containers package an application with its dependencies and isolate it using kernel namespaces and cgroups, sharing the host kernel.

### Web servers (Apache httpd, NGINX)

- Apache: classic LAMP stack (Linux, Apache, MySQL, PHP) server. NGINX: newer, very common as reverse proxy and load balancer.
- What they do:
  - Accept HTTP requests on an IP and port (80 HTTP, 443 HTTPS) and return responses.
  - Serve static files (URL → file, e.g. `/about.html` → `/var/www/site/about.html`) and directory listings when there is no index file.
  - Run server-side code: hand the request to an application (PHP, Python) that builds the page from a database.
  - Present TLS certificates and prove possession of the private key (NGINX `ssl_certificate`/`ssl_certificate_key`; Apache `SSLCertificateFile`/`SSLCertificateKeyFile`).
  - Reverse proxy: browser → web server → backend; e.g. static pages served directly and `/api/` forwarded to an internal app (NGINX `proxy_pass`, Apache `ProxyPass`). Lets many apps share one public IP.
  - Load balancing: spread requests across several instances of the same app (NGINX `upstream`, Apache `mod_proxy_balancer` + `BalancerMember`); apps must handle shared state and database access.

| Vulnerability | Example | Mitigation |
| --- | --- | --- |
| Path traversal | `../` in a download feature exposes a config file | traversal-safe server, serve only public files, SELinux types |
| SSRF | link-preview feature makes the server call a private internal service | validate and restrict outbound requests |
| Denial of service | flood of expensive report requests exhausts capacity | rate limiting, load balancing, queues |
| Remote code execution | app evaluates untrusted input as code | never eval input, least privilege, patching |

### Databases

- Keep data (with its description/schema) available across requests and restarts.

|  | SQL | NoSQL |
| --- | --- | --- |
| Data model | tables with fixed columns, relations | documents, key-value, graphs |
| Queries | SQL: filter, join, aggregate | depends on engine and model |
| Examples | MySQL, PostgreSQL | MongoDB (documents), Redis (key-value), Neo4j (graph) |

Bookstore example: in PostgreSQL an order and its line items sit in separate tables joined by order ID; in MongoDB the whole order is one document with embedded items, read in one go.

- CRUD: Create = `INSERT`, Read = `SELECT`, Update = `UPDATE`, Delete = `DELETE`.
- AAA: Authentication (verify the login/role), Authorization (`GRANT SELECT ON orders TO reporting`), Accounting (audit logging of who changed what).

| Risk | Example | Mitigation |
| --- | --- | --- |
| SQL injection | search box text pasted into SQL changes the query | parameterized queries |
| Stolen credentials | password committed to a shared repo | secret storage, rotate exposed passwords |
| Excessive privileges | reporting account can delete orders | least privilege grants |
| Network exposure | DB port reachable from the internet | firewall to approved hosts/private network |
| Exposed backups | public backup with customer data | encrypt backups, restrict access |

### Containers vs VMs

|  | Linux container | Virtual machine |
| --- | --- | --- |
| Isolation | kernel isolates processes | hypervisor provides virtual hardware |
| Kernel | shares the host kernel | each VM boots its own guest kernel |
| Runs | one main process (or a few) | full guest OS + apps |

- Namespaces = what a process can see (separate PID, network, mount, user, hostname views). cgroups = how much it can use (CPU, memory accounting and limits).
- Why: reproducible environment (code + runtime + libraries + tools, e.g. Python 3.12 + exact libs) runs the same on a laptop and a server. Still needs a compatible kernel and CPU architecture; external services (DB) are configured separately.
- Tools: Docker (first popular; daemon runs as root by default, rootless mode exists), Podman (RHEL default, daemonless, rootless by default).

### Images, containers, volumes

- Dockerfile → build image → create/start container. An image is a read-only package of app files + start instructions (built locally or pulled from a registry). A container is a running instance with its own config and a writable layer; one image can start many independent containers.
- Data that must survive container replacement (e.g. PostgreSQL data) goes in a volume.
- Containers are not updated in place: build a new image and replace the container.

### Networking and Compose

- Containers on the same Compose network reach each other by service name (API connects to `db:5432`). Each container's `localhost` is itself.
- Publishing a port maps host port → container port (publish NGINX's 80/443, keep PostgreSQL unpublished and internal).
- `compose.yaml` describes services (images or build instructions), networks, volumes and published ports; `docker compose up` starts them together on one host (e.g. `web`, `api`, `db`).

### Orchestration

- An orchestrator places workloads on cluster nodes and keeps them matching the declared config: replaces failed instances, scales, rolls out versions.
- Kubernetes: Pods; a Deployment keeps N replicas; a Service gives a stable endpoint. Powerful but complex to run (often bought as a managed service). Docker Swarm: simpler, services and tasks across Docker hosts.
- Apps must be designed for it (stateless services, microservices), and over-splitting adds network traffic and complexity.

### Container security

- Container escape: a kernel or runtime flaw can break out to the host because the kernel is shared; VMs have a separate kernel and hypervisor boundary.
- Excessive privileges weaken isolation: `--privileged` containers, writable mounts of sensitive host paths, access to the rootful Docker socket.
- Rootless mode: root inside the container maps to an unprivileged UID on the host (user namespaces). Separately, run the app as a non-root user inside the image (`USER` in the Dockerfile).

## Exam quick reference

The files and commands below come up across several weeks and are the fastest things to rehearse the night before.

### Key files

| File | Purpose | Week |
| --- | --- | --- |
| `/etc/passwd`, `/etc/shadow`, `/etc/group` | accounts, password hashes, groups | 3 |
| `/etc/sudoers`, `/etc/sudoers.d/` | sudo policy (edit with `visudo`) | 3 |
| `~/.bashrc`, `~/.bash_profile`, `/etc/profile` | shell startup | 2 |
| `/etc/crontab`, `/etc/cron.d/`, `/var/spool/cron/`, `/etc/anacrontab` | scheduled jobs | 5 |
| `/etc/systemd/system/`, `/usr/lib/systemd/system/` | unit files (override vs package) | 6 |
| `/proc/PID/`, `/proc/cmdline` | process info, kernel args | 6, 14 |
| `/etc/chrony.conf` | NTP sources | 7 |
| `/etc/systemd/journald.conf(.d/)`, `/var/log/journal`, `/run/log/journal` | journal config and storage | 7 |
| `/etc/rsyslog.conf`, `/etc/rsyslog.d/`, `/var/log/messages`, `/var/log/secure` | syslog rules and text logs | 7 |
| `/etc/NetworkManager/system-connections/` | NM profiles | 8 |
| `/etc/hosts`, `/etc/resolv.conf`, `/etc/nsswitch.conf`, `/etc/hostname` | name resolution | 8, 10 |
| `~/.ssh/config`, `/etc/ssh/ssh_config`, `/etc/ssh/sshd_config(.d/)`, `~/.ssh/known_hosts`, `~/.ssh/authorized_keys` | SSH | 9 |
| `/etc/nologin`, `/sbin/nologin` | block logins (all / one user) | 3, 9 |
| `/etc/firewalld/`, `/usr/lib/firewalld/{zones,services}` | firewalld config | 10 |
| `/etc/sysctl.d/` | kernel params (ip\_forward) | 10 |
| `/etc/yum.repos.d/`, `/etc/dnf/dnf.conf`, `/var/log/dnf.rpm.log` | repos, DNF config, history log | 11 |
| `/etc/selinux/config`, `/var/log/audit/audit.log` | SELinux mode, AVC denials | 12 |
| `/etc/fstab`, `/etc/crypttab` | mounts and swap, LUKS unlock at boot | 13 |
| `/boot/efi`, `/boot/grub2/grub.cfg`, `/boot/loader/entries/`, `/etc/default/grub` | boot files | 14 |

### Commands by task

| Task | Commands |
| --- | --- |
| Read docs | `man N name`, `man -k`, `--help` |
| Who am I / who is on | `id`, `whoami`, `who`, `w`, `last`, `lastb` |
| Users and groups | `useradd`, `usermod -aG`, `userdel -r`, `groupadd`, `passwd`, `chage -l` |
| Permissions | `chmod`, `chown`, `chgrp`, `umask`, `getfacl`, `setfacl -m/-x/-b/-d` |
| Find files | `find PATH -type -name -perm -user ... -exec`, `locate` + `updatedb` |
| Processes | `ps aux`, `ps -eZ`, `pgrep`, `top`, `htop`, `kill -TERM/-KILL`, `pkill`, `nice`, `renice`, `jobs`, `bg`, `fg` |
| Services | `systemctl status/start/stop/restart/reload/enable/disable/mask/cat/edit/daemon-reload`, `systemctl --failed` |
| Logs | `journalctl -u -p -t -b -f --since`, `logger -p fac.pri -t tag`, `ausearch`, `sealert` |
| Time | `timedatectl`, `chronyc sources -v`, `chronyc tracking` |
| Network state | `ip a`, `ip r`, `ip r get`, `ss -tulpn`, `ping`, `tracepath`, `nc`, `getent hosts`, `dig` |
| Network config | `nmcli con show/add/mod/up/down/del`, `nmcli dev status`, `hostnamectl` |
| SSH | `ssh -J -L -R -D -v -G`, `ssh-keygen`, `ssh-copy-id`, `ssh-agent`, `ssh-add`, `sshd -t`, `sshd -T` |
| Transfer | `tar -czf/-xzf/-tf`, `rsync -avn`, `sftp`, `scp` |
| Firewall | `firewall-cmd --get-active-zones --list-all --add-service/port/source/rich-rule --permanent --reload --timeout --panic-on` |
| Packages | `rpm -qa -qi -ql -qf -qp -V -K`, `dnf install/remove/upgrade/provides/history/module/versionlock`, `dnf repolist --all` |
| SELinux | `getenforce`, `setenforce`, `sestatus`, `ls -Z`, `chcon`, `restorecon`, `semanage fcontext/port/boolean/permissive`, `setsebool -P`, `audit2allow`, `semodule -i` |
| Storage | `lsblk -f`, `blkid`, `parted`, `mkfs.*`, `mount`, `umount`, `findmnt --verify`, `df -h`, `pvcreate/vgcreate/lvcreate/lvextend -r`, `resize2fs`, `xfs_growfs`, `cryptsetup`, `mkswap`, `swapon` |
| Boot | `grubby --info=ALL --update-kernel --args`, `dracut -f`, `lsinitrd`, `systemctl get-default/set-default/isolate`, `systemd-analyze blame/critical-chain`, `efibootmgr -v`, `mokutil --sb-state` |

### Common "why" answers

- Pipes carry stdout only, so stderr still shows after `| grep` (use `2>&1`).
- `uniq` needs `sort` first because it only removes adjacent duplicates.
- Setgid on a shared directory makes new files inherit the group; sticky stops users deleting others' files.
- Mask a unit (link to `/dev/null`) when even dependencies must not start it.
- `daemon-reload` is needed because systemd does not watch unit files.
- A rotated log stays empty if the writer keeps the old file descriptor; send SIGHUP/reload.
- Established connections survive a new block rule because conntrack accepts ESTABLISHED/RELATED.
- `chcon` is temporary; `semanage fcontext` + `restorecon` is persistent.
- Shrink filesystem before LV; grow LV before filesystem; XFS never shrinks.
- `rd.break` + `chroot /sysroot` + `touch /.autorelabel` resets a root password safely with SELinux on.
