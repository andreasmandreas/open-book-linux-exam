# Week 5 (extended): Bash scripting, at, cron, anacron

A shell script is a text file of commands that Bash runs one after another, with variables, conditions and loops. Scheduling tools run commands later: once (`at`), on a fixed clock (`cron`), or reliably despite downtime (`anacron`, systemd timers).

Short version: [week-by-week/Week 05](../week-by-week/Week%2005%20-%20Bash%20scripting%20at%20cron%20anacron.md) · Syntax reference: [Bash cheat sheet](../03%20-%20Bash%20Scripting%20Cheat%20Sheet.md)

---

## 1. How a script runs

### 1.1 The shebang

The first line `#!/bin/bash` (or `#!/usr/bin/env bash`) tells the **kernel** which interpreter to start when the file is executed. `#!/usr/bin/env bash` uses the first `bash` found in `PATH`, which is more portable across systems.

### 1.2 Three ways to run a script

| Command | Needs `x` bit | Uses shebang | Runs in | Variables/`cd` survive afterwards |
| --- | --- | --- | --- | --- |
| `./script.sh` | yes | yes | new child process | no |
| `bash script.sh` | no | no (you chose bash) | new child process | no |
| `source script.sh` / `. script.sh` | no | no | **current shell** | yes |

```bash
vim hello.sh          # write it
chmod +x hello.sh     # make executable
./hello.sh            # run; "./" because the current directory isn't in PATH
```

`source` is how `~/.bashrc` is re-applied (`source ~/.bashrc`) and how scripts load shared settings. An `exit` in a sourced script closes **your** shell.

### 1.3 What Bash does with each line

1. read the line
2. split it into words and operators (tokens)
3. find the command (alias? function? builtin? program in PATH?)
4. **expansions**, in order: brace `{a,b}` → tilde `~` → parameter `$var` → command substitution `$(cmd)` → arithmetic `$(( ))` → **word splitting** (unquoted results split on spaces) → **globbing** (`*.log`)
5. quote removal
6. redirections (`>`, `<`, `2>`)
7. execute, set `$?`

Steps 4–5 are why quoting matters: `"$file"` is expanded but **not** split or globbed.

---

## 2. Script building blocks

### 2.1 Arguments and special parameters

| Param | Meaning |
| --- | --- |
| `$0` | script name |
| `$1` … `$9`, `${10}` | positional arguments |
| `$#` | number of arguments (like `argc - 1` in C) |
| `"$@"` | all arguments, each one separate (use in loops) |
| `$*` | all arguments as one string |
| `$?` | exit status of the last command |
| `$$` | PID of the current shell |

Inside a function, `$1`, `$#`, `$@` refer to the **function's** arguments.

### 2.2 Quoting (the ShellCheck rule)

```bash
dir="My Documents"
ls $dir        # WRONG: becomes ls My Documents (two arguments)
ls '$dir'      # WRONG: literally "$dir"
ls "$dir"      # RIGHT: one argument "My Documents"
```

Double quotes expand variables but prevent word splitting and globbing; single quotes prevent all expansion. Default to `"$var"`.

### 2.3 Exit status, tests and logic

Every command returns an exit status: **0 = success/true**, 1–255 = failure/false.

```bash
grep -q root /etc/passwd; echo $?     # 0
test -f /etc/passwd   ==   [ -f /etc/passwd ]
[[ $name == a* ]]                     # bash: patterns, regex (=~), && || inside
cmd1 ; cmd2     # always both
cmd1 && cmd2    # cmd2 only if cmd1 succeeded
cmd1 || cmd2    # cmd2 only if cmd1 failed
```

| Numbers | Strings | Files |
| --- | --- | --- |
| `-eq -ne -lt -le -gt -ge` | `=` `!=` `-z` (empty) `-n` (not empty) | `-e -f -d -L -r -w -x -s` |

### 2.4 Control structures

```bash
if [ $# -ne 1 ]; then
    echo "Usage: $0 DIR" >&2
    exit 1
elif [ ! -d "$1" ]; then
    echo "Not a directory: $1" >&2
    exit 2
fi

for f in "$1"/*.log; do
    [ -e "$f" ] || continue          # no matches → skip the literal "*.log"
    echo "$f: $(wc -l < "$f") lines"
done

for h in host{1..3}; do ping -c1 "$h"; done

while IFS= read -r line; do
    echo "> $line"
done < /etc/hosts

case "$1" in
    start) echo starting ;;
    stop|halt) echo stopping ;;
    *) echo "unknown" >&2; exit 1 ;;
esac
```

### 2.5 Functions

```bash
log() {
    local level="$1"; shift
    printf '%s [%s] %s\n' "$(date +%T)" "$level" "$*"
}
log INFO "backup started"
```

`return N` ends the function with a status; `exit N` ends the whole script. `return` outside a function is an error ("can only `return' from a function or sourced script").

### 2.6 Useful one-liners from the course

```bash
grep -v '^[#;]' /etc/ssh/sshd_config | grep -v '^$'    # config without comments/blank lines
grep -i -A 2 -B 1 error /var/log/messages              # matches with context
```

---

## 3. Making scripts robust

### 3.1 `set` options

| Option | Effect |
| --- | --- |
| `set -e` | exit when a command fails (not inside `if`, `&&`, `\|\|`) |
| `set -u` | using an unset variable is an error (catches typos like `$fiel`) |
| `set -o pipefail` | a pipeline fails if **any** part fails, not just the last |
| `set -x` | print each command before running it (debugging); `set +x` turns it off |
| `set -- a b c` | replace the positional parameters (`$1=a`, …) |

`set -euo pipefail` at the top is a common "strict mode".

### 3.2 `trap`: run code on signals or exit

```bash
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT                         # always clean up
trap 'echo "Interrupted" >&2; exit 130' INT TERM # Ctrl+C
trap 'echo "Error on line $LINENO" >&2' ERR      # any failing command
trap -p          # list installed traps
trap -l          # list signal names/numbers
trap - INT       # restore default behaviour
```

### 3.3 `getopts`: options like `-v -n 5`

```bash
verbose=0; count=10
while getopts ":vn:" opt; do            # "n:" = -n takes a value; leading ":" = silent errors
    case "$opt" in
        v) verbose=1 ;;
        n) count="$OPTARG" ;;
        :) echo "-$OPTARG needs a value" >&2; exit 1 ;;
        \?) echo "Unknown option -$OPTARG" >&2; exit 1 ;;
    esac
done
shift $(( OPTIND - 1 ))                  # remaining arguments are now $1, $2, …
```

### 3.4 Other tools

- `shopt -s nullglob`: a glob with no matches expands to nothing instead of the literal pattern.
- `bash -n script.sh`: syntax check without running. `bash -x script.sh`: trace.
- `shellcheck script.sh`: finds quoting bugs and common mistakes; the course recommends it for homework.

### 3.5 tmux: keep your work alive

SSH sessions die with the network; a tmux session keeps running on the server.

| Command / keys | Action |
| --- | --- |
| `tmux new -s work` | new named session |
| `tmux ls` / `tmux attach -t work` | list / reattach |
| Ctrl+B `d` | detach (session keeps running) |
| Ctrl+B `%` / `"` | split vertically / horizontally |
| Ctrl+B arrow | move between panes |
| Ctrl+B `c` / `n` / `p` | new / next / previous window |
| Ctrl+B `[` | scroll mode (q to leave) |
| Ctrl+B `?` | list all shortcuts |

---

## 4. Worked example: a complete script, step by step

Task: "Write `/usr/local/bin/logsize.sh DIR` that prints the size of each `.log` file in DIR and a total. Without a valid directory it prints usage to stderr and exits 1."

**Step 1: skeleton and argument check**

```bash
#!/bin/bash
if [ $# -ne 1 ] || [ ! -d "$1" ]; then
    echo "Usage: $0 DIRECTORY" >&2
    exit 1
fi
dir="$1"
```

**Step 2: loop and accumulate**

```bash
total=0
for f in "$dir"/*.log; do
    [ -f "$f" ] || continue
    size=$(stat -c %s "$f")
    printf '%10d  %s\n' "$size" "$(basename "$f")"
    total=$(( total + size ))
done
echo "Total: $total bytes"
exit 0
```

**Step 3: install and test, including error paths**

```bash
sudo install -m 755 logsize.sh /usr/local/bin/logsize.sh
logsize.sh /var/log; echo $?         # list + total, 0
logsize.sh; echo $?                  # usage on stderr, 1
logsize.sh /etc/passwd 2>/dev/null; echo $?   # no output, 1
```

For syntax details while writing, use the [Bash cheat sheet](../03%20-%20Bash%20Scripting%20Cheat%20Sheet.md).

---

## 5. One-time jobs: `at`

```bash
echo "tar czf /tmp/etc.tgz /etc" | at now + 5 minutes
at 23:30 < job.sh                 # run a script's commands at 23:30
at teatime tomorrow               # interactive: type commands, Ctrl+D
atq                               # list pending jobs (number, time, user)
at -c 3                           # show job 3's full content
atrm 3                            # remove job 3
```

Requires the `atd` service (`systemctl enable --now atd`). Output is mailed to the user if mail is configured, so redirect output to a file in the job. A trailing `&` (`cmd &`) runs a command in the background now; it's not scheduling.

---

## 6. Recurring jobs: cron

### 6.1 Crontab format

```text
┌───────── minute        0-59
│ ┌─────── hour          0-23
│ │ ┌───── day of month  1-31
│ │ │ ┌─── month         1-12 (or jan-dec)
│ │ │ │ ┌─ day of week   0-7  (0 and 7 = Sunday, or mon-sun)
│ │ │ │ │
* * * * *  command
```

| Syntax | Meaning |
| --- | --- |
| `*` | every value |
| `5` | exactly 5 |
| `1-5` | range |
| `1,15` | list |
| `*/15` | every 15th value **starting from the range start** (0, 15, 30, 45) |
| `9-17/2` | 9, 11, 13, 15, 17 |

If both day-of-month and day-of-week are restricted, the job runs when **either** matches.

### 6.2 The course's 15 exercises, solved

| # | Task | Line |
| --- | --- | --- |
| 1 | every day at 08:00 | `0 8 * * *` |
| 2 | every Monday 18:30 | `30 18 * * 1` |
| 3 | every 15 minutes | `*/15 * * * *` |
| 4 | minute 10 of every hour | `10 * * * *` |
| 5 | 1st of month, midnight | `0 0 1 * *` |
| 6 | Fri and Sat 23:45 | `45 23 * * 5,6` |
| 7 | weekdays 09:00 | `0 9 * * 1-5` |
| 8 | every 5 min, 09:00–17:00 inclusive | `*/5 9-17 * * *` (runs until 17:55) |
| 9 | noon in Jun–Aug | `0 12 * 6-8 *` |
| 10 | 1st and 15th at 07:30 | `30 7 1,15 * *` |
| 11 | every 20 min, 08–12, weekdays | `*/20 8-12 * * 1-5` |
| 12 | Sundays in Jan–Feb at 05:10 | `10 5 * 1,2 0` |
| 13 | every minute in the 03:00 hour | `* 3 * * *` |
| 14 | 00:05 every third day from day 1 | `5 0 */3 * *` (days 1, 4, 7, …) |
| 15 | every 7 min in hours 9, 13, 17 on Mon/Wed/Fri | `*/7 9,13,17 * * 1,3,5` |

Check expressions at crontab.guru or cron.help.

### 6.3 Where crontabs live

| Location | User field? | Edit with |
| --- | --- | --- |
| per-user crontab (`/var/spool/cron/USER`) | no, runs as that user | `crontab -e` (yourself), `sudo crontab -e -u USER` |
| `/etc/crontab`, `/etc/cron.d/NAME` | **yes**, between time and command | an editor, as root |
| `/etc/cron.{hourly,daily,weekly,monthly}/` | no, they're scripts | drop an executable script in |

```text
# /etc/cron.d/backup
0 2 * * *  root  /usr/local/bin/backup.sh >> /var/log/backup.log 2>&1
```

### 6.4 Step by step: schedule a script as `student`

Task: "As student, run `/home/student/backup-home.sh` hourly between 19:00 and 21:00, Monday to Friday."

```bash
chmod +x /home/student/backup-home.sh
crontab -e            # as student (NOT sudo crontab -e, which is root's)
#   0 19-21 * * 1-5 /home/student/backup-home.sh
crontab -l            # verify
```

Rules for reliable cron jobs:

- Use **full paths**: cron's `PATH` is minimal and it doesn't read `.bashrc` (no aliases).
- Redirect output: `>> /path/log 2>&1`; otherwise cron tries to mail it.
- `%` is special in crontab lines (it means newline); escape it as `\%`, e.g. in `date +\%F`.
- No reload needed: crond notices changes automatically. Check runs in `/var/log/cron` or `journalctl -u crond`.

Limitation: if the machine is off at the scheduled minute, cron **skips** that run.

---

## 7. anacron: jobs that must not be missed

anacron runs jobs **at least once per period** (in days), catching up after downtime. It records the last run of each job in `/var/spool/anacron/<job-id>`. On RHEL, cron starts anacron hourly (`/etc/cron.hourly/0anacron`), and anacron runs the `/etc/cron.daily|weekly|monthly` scripts via `run-parts`.

```text
# /etc/anacrontab
SHELL=/bin/sh
# only start jobs between 03:00 and 22:00
START_HOURS_RANGE=3-22
# up to 45 extra random minutes
RANDOM_DELAY=45
# period  delay  job-id           command
1         5      cron.daily       nice run-parts /etc/cron.daily
7         25     cron.weekly      nice run-parts /etc/cron.weekly
@monthly  45     cron.monthly     nice run-parts /etc/cron.monthly
3         10     backup.home      /usr/local/bin/backup-home.sh
```

| Field | Meaning |
| --- | --- |
| period | days between runs (`1`, `7`, `@monthly`) |
| delay | minutes to wait after anacron starts (spreads the load after boot) |
| job identifier | unique name for logs and the timestamp file |
| command | what to run (as root) |

| | cron | anacron |
| --- | --- | --- |
| Precision | exact minute | "once per N days", time not fixed |
| Machine off | run is skipped | run happens later |
| Users | per user | system-wide, root |

---

## 8. systemd timers (preview of week 6)

A `.timer` unit triggers the `.service` with the same name:

```ini
# /etc/systemd/system/report.service
[Unit]
Description=Generate report
[Service]
Type=oneshot
ExecStart=/usr/local/bin/report.sh

# /etc/systemd/system/report.timer
[Unit]
Description=Run report daily
[Timer]
OnCalendar=*-*-* 02:00:00
Persistent=true
[Install]
WantedBy=timers.target
```

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now report.timer
systemctl list-timers
```

`Persistent=true` gives anacron-style catch-up. Comments in unit files must be on their own lines.

---

## 9. Common mistakes

| Mistake | Fix |
| --- | --- |
| `Permission denied` running a script | `chmod +x` |
| `command not found` | run as `./script.sh` |
| `bad interpreter: /bin/bash^M` | Windows line endings: `sed -i 's/\r$//' script.sh` |
| `[$x -eq 1]` | spaces: `[ "$x" -eq 1 ]` |
| `x = 5` | no spaces around `=` |
| `return` at top level | `exit` |
| `* 19-21 * * *` for "hourly" | runs every minute; use `0 19-21 * * *` |
| cron job works by hand but not in cron | full paths, PATH, no aliases, `%` escaping, output redirected |
| `sudo crontab -e` for a user's job | `crontab -e` as that user or `sudo crontab -e -u user` |

## 10. Review questions (course)

- What does the shebang do? `bash script.sh` vs `./script.sh`? → interpreter choice; bash ignores the shebang and doesn't need `x`.
- `source` vs `./script`? → current shell vs child process.
- `$#`, `$1`, `$@`, `$?`? → count, first arg, all args, last exit status.
- Why `"$directory"`? → prevents word splitting and globbing.
- cron vs anacron? → exact time vs catch-up after downtime.
- Bonus: run the grader at midnight while you sleep → `at midnight` (or `echo cmd | at 00:00`), inside tmux if needed.
