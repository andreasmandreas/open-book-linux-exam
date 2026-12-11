# Week 5 — Bash scripting, at, cron, anacron

A script is an executable text file of commands; scheduling runs commands once (`at`), on a clock (`cron`) or reliably despite downtime (`anacron`, systemd timers).

## Running scripts

- Shebang `#!/usr/bin/bash` (or `#!/usr/bin/env bash`, which uses the first bash in `PATH`) tells the kernel which interpreter to use.
- `chmod +x script.sh; ./script.sh` uses the shebang. `./` is needed because the current directory is not in `PATH` (so a planted `ls` in a directory cannot hijack you). `bash script.sh` ignores the shebang.
- `./script.sh` runs in a child process; `source script.sh` (or `. script.sh`) runs in the current shell, so its variables and `cd` persist.
- Bash processing order: read → tokenize → identify command → expansions (brace, variable, command substitution, word splitting, globbing) → quote removal → redirections → execute.

## Special parameters

| Param | Meaning |
| --- | --- |
| `$0` | script name |
| `$1`, `$2`… | positional arguments (inside a function: the function's arguments) |
| `$#` | number of arguments |
| `$@` / `$*` | all arguments (`"$@"` keeps each argument separate) |
| `$?` | exit status of the last command |
| `$$` | PID of the current shell |

## Quoting

- `"$var"`: expands variables but prevents word splitting and globbing (ShellCheck's advice). `'$var'`: nothing expands. Unquoted: expands and splits on spaces.
- `\` escapes one character (or the newline at line end). `$(cmd)` substitutes output. `${var}` expands a variable. `$((2+3))` arithmetic. `echo "err" >&2` writes to stderr.

## Logic

- Exit code 0 = success, anything else = failure. `test` / `[ ]` / `[[ ]]` return 0 when true. Compare numbers with `-eq -ne -lt -gt`, strings with `=` `!=`, files with `-f -d -e`.
- `a ; b` always runs b. `a && b` runs b only if a succeeded. `a || b` runs b if a failed.
- Loops: `for h in host{1..3}; do …; done`, `while`, `case "$1" in error) … ;; esac`.
- Functions: `name() { local x=$1; printf '%s\n' "$x"; return 0; }`.
- `grep -v '^[#;]' file | grep -v '^$'` shows a config file without comments and blank lines. grep: `-i -v -r -A N -B N -e -E`.

## Robust-script builtins

- `set -u` (unset variable = error), `set -x` (trace), `set -e` (exit on failure), `set -o pipefail` (pipeline fails if any part fails), `set -- a b c` (replace positional parameters).
- `trap cleanup EXIT`, `trap 'handler' INT TERM`, `trap 'report $LINENO' ERR`; `trap -p` lists traps, `trap -l` lists signals, `trap - INT` restores default.
- `getopts` parses options; `shopt -s nullglob` makes an unmatched glob expand to nothing. Check scripts with `shellcheck` and `bash -n`.
- tmux keeps sessions alive when SSH drops: `tmux new -s name`, `tmux attach -t name`, `tmux ls`, Ctrl+B then `d` detach, `%`/`"` split, `[` scroll, `c`/`n`/`p` windows.

## at (one-time jobs)

`echo "cmd" | at 10:00` or `at now + 5 minutes < script`; `atq` lists, `atrm N` removes. Append `&` to run a command in the background.

## cron (recurring jobs)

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

## anacron

- Runs jobs that were missed while the system was down; it keeps timestamps of the last run (in `/var/spool/anacron`). Uses `run-parts` for daily/weekly/monthly jobs.
- `/etc/anacrontab` fields: period in days (`1`, `7`, `@monthly`), delay in minutes after anacron starts, job identifier (unique name for logs and the timestamp file), command.

## systemd timers

A `.timer` unit triggers a matching `.service`. After creating it: `systemctl daemon-reload` and `systemctl enable --now name.timer`; `Persistent=true` gives anacron-style catch-up. Covered further in week 6.
