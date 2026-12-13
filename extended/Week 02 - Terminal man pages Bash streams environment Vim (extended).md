# Week 2 (extended): Terminal, man pages, Bash, streams, environment, Vim

The shell is the program that reads your commands, expands them and starts other programs. This week is about using it efficiently: finding help, chaining tools with pipes, controlling where output goes, and understanding which variables a program can see.

Short version: [week-by-week/Week 02](../week-by-week/Week%2002%20-%20Terminal%20man%20pages%20Bash%20streams%20environment%20Vim.md)

---

## 1. Finding help

### 1.1 Man page sections

Manual pages are grouped into numbered sections. The same name can exist in several sections with different meanings:

| Section | Contains | Example |
| --- | --- | --- |
| 1 | user commands | `man 1 passwd`: the `passwd` command |
| 2 | system calls | `man 2 open` |
| 3 | library functions | `man 3 printf` (C function) |
| 5 | file formats and config files | `man 5 passwd`: the `/etc/passwd` file format |
| 7 | overviews, conventions | `man 7 signal`, `man 7 nmcli-examples` |
| 8 | administration commands | `man 8 useradd`, `man 8 semanage-fcontext` |

`man passwd` without a number shows the first match (section 1). To see what exists:

```bash
man -f passwd          # exact name, all sections   → passwd (1), passwd (5)
man -k password        # keyword in name/description (= apropos)
man -K "PermitRootLogin"   # full-text search of every page (slow)
man 8 intro            # introduction to a section
```

If `man -k` finds nothing on a fresh system, the index hasn't been built: run `sudo mandb`.

### 1.2 Reading a man page efficiently

Pages have a fixed structure: NAME, SYNOPSIS, DESCRIPTION, OPTIONS, **EXAMPLES**, FILES, SEE ALSO. In an exam you usually want the SYNOPSIS (argument order) and the EXAMPLES.

| Key | Action |
| --- | --- |
| Space / PageDown, b | page forward / back |
| `/word` then Enter | search forward |
| `n` / `N` | next / previous match |
| `g` / `G` | top / bottom (EXAMPLES is often near the bottom) |
| `q` | quit |

Other help sources: `command --help` (short option list), `help if` (Bash builtins have no man page of their own), `/usr/share/doc/<package>/`.

**Step by step: find out how to add a user to a group without removing the others**

1. `man -k group | grep -i user` → finds `usermod (8)`.
2. `man 8 usermod`, then `/-a` → "-a, --append: Add the user to the supplementary group(s). Use only with the -G option."
3. Answer: `usermod -aG group user`.

---

## 2. Working in the terminal

### 2.1 Readline shortcuts

Bash uses the *readline* library for line editing (bindings in `/etc/inputrc`, personal ones in `~/.inputrc`):

| Keys | Action |
| --- | --- |
| Ctrl+A / Ctrl+E | jump to start / end of line |
| Ctrl+U / Ctrl+K | delete to start / end of line |
| Ctrl+W | delete previous word |
| Alt+B / Alt+F | move one word back / forward |
| Ctrl+R | reverse-search history (press again for older matches) |
| Ctrl+L | clear screen |
| Ctrl+C | interrupt the running command (SIGINT) |
| Ctrl+D | end of input / log out of an empty shell |
| Ctrl+V then a key | insert that key literally (e.g. a real Tab) |
| Tab, Tab Tab | complete / list completions |

### 2.2 History

```bash
history | tail      # numbered list
!42                 # run entry 42
!!                  # repeat last command (sudo !! = last command with sudo)
!$                  # last argument of the previous command
```

History is kept in memory and written to `~/.bash_history` (`HISTFILE`) when the shell exits cleanly. `HISTSIZE` = lines kept in memory, `HISTFILESIZE` = lines kept in the file.

---

## 3. Text tools, one by one

Assume `/etc/passwd` lines look like `alice:x:1001:1001:Alice:/home/alice:/bin/bash` (7 fields separated by `:`).

| Tool | What it does | Example |
| --- | --- | --- |
| `head -n 5` / `tail -n 5` | first / last lines; `tail -f` follows a growing file | `tail -f /var/log/messages` |
| `grep PATTERN` | lines matching a pattern | `grep -i 'fail' /var/log/secure` |
| `cut -d: -f1,7` | pick fields by delimiter (or `-c` characters) | usernames and shells |
| `awk -F: '{print $1}'` | field processing, conditions, sums | `awk -F: '$3>=1000{print $1}' /etc/passwd` |
| `sort` | sort lines (`-n` numeric, `-r` reverse, `-t: -k3` by field) | |
| `uniq` | collapse **adjacent** duplicates (`-c` count) | always after `sort` |
| `tr` | translate/delete characters | `tr 'a-z' 'A-Z'`, `tr -d '\r'` |
| `sed` | stream editor: substitute, delete lines | `sed 's/old/new/g'` |
| `wc -l` | count lines (`-w` words, `-c` bytes) | |
| `tee FILE` | copy stdin to stdout **and** a file | `cmd \| tee out.txt` |

Useful `grep` options: `-i` ignore case, `-v` invert, `-r` recursive, `-n` line numbers, `-c` count, `-w` whole word, `-E` extended regex (`a|b`, `+`, `?`), `-o` print only the match, `-A N`/`-B N` context.

**Why `sort | uniq`?** `uniq` compares each line only with the line directly above it. In `a b a`, the two `a` lines aren't adjacent, so `uniq` keeps both. Sorting first puts duplicates next to each other.

**Worked example: which login shells are used, most common first**

```bash
cut -d: -f7 /etc/passwd | sort | uniq -c | sort -rn
#   20 /sbin/nologin
#    3 /bin/bash
#    1 /bin/sync
```

Step by step: `cut` extracts field 7 → `sort` groups identical shells → `uniq -c` prefixes each with its count → `sort -rn` sorts those counts numerically, largest first.

---

## 4. Streams and redirection

Every process starts with three open file descriptors:

| FD | Name | Default |
| --- | --- | --- |
| 0 | stdin | keyboard |
| 1 | stdout | terminal |
| 2 | stderr | terminal |

| Syntax | Meaning |
| --- | --- |
| `cmd > file` | stdout to file (overwrite) |
| `cmd >> file` | stdout appended |
| `cmd 2> file` | stderr to file |
| `cmd 2>/dev/null` | discard errors |
| `cmd > file 2>&1` | both into file (order matters: redirect stdout first, then point 2 at it) |
| `cmd &> file` | same, Bash shorthand |
| `cmd < file` | stdin from file |
| `cmd1 \| cmd2` | stdout of cmd1 → stdin of cmd2 |
| `echo msg >&2` | write to stderr |

**Key point: pipes carry only stdout.** That's why

```bash
find /etc -name '*.conf' | grep ssh
```

still shows "Permission denied" lines: those are on stderr and go straight to the terminal, bypassing `grep`. Fixes: `2>/dev/null` (hide them) or `2>&1 |` (filter them too).

**Order matters in `> file 2>&1`:** redirections are processed left to right. `2>&1 > file` first points stderr at the terminal (where stdout currently goes), *then* moves stdout to the file. Result: errors still on screen.

**Step by step: separate results and errors of a search**

```bash
mkdir -p ~/ex02
find /etc -name '*.conf' > ~/ex02/found.txt 2> ~/ex02/errors.txt
wc -l ~/ex02/found.txt ~/ex02/errors.txt     # verify both got lines
```

---

## 5. Variables and the environment

### 5.1 Shell variables vs environment variables

```bash
a=1                 # shell variable: only this shell sees it
export a            # now an environment variable: copied to every child process
export b=2          # define + export in one step
c=3 printenv c      # set ONLY for this one command
export -n a         # un-export (keep as shell variable)
unset a             # delete
```

A child process gets a **copy** of the parent's environment at start. Changes in the child never flow back to the parent. That's why running a script that does `cd /tmp` or `export X=1` doesn't change your shell, but `source script` does (it runs in your shell).

**Demonstration:**

```bash
x=hello
bash -c 'echo "[$x]"'    # []        → not exported
export x
bash -c 'echo "[$x]"'    # [hello]   → exported
```

Exceptions where unexported variables *are* visible: subshells `( … )` and `$( … )` (forks of the current shell), functions, and sourced scripts.

### 5.2 Inspecting

`env` / `printenv` list the environment; `printenv VAR` or `echo "$VAR"` shows one value; `set` lists all shell variables and functions; `declare -p VAR` shows a variable with its attributes. `printenv | grep a` is a bad test, because it matches any line containing an "a".

### 5.3 Important variables

| Variable | Meaning |
| --- | --- |
| `PATH` | colon-separated directories searched for commands, left to right; `which cmd` / `type cmd` shows what will run |
| `HOME`, `USER`, `SHELL` | your home dir, name, login shell |
| `PWD` / `OLDPWD` | current / previous directory (`cd -` goes back) |
| `PS1` | prompt format (`\u` user, `\h` host, `\w` dir; see PROMPTING in `man bash`) |
| `HISTFILE`, `HISTSIZE`, `HISTFILESIZE` | history settings |
| `SSH_CONNECTION` | set inside SSH sessions (client IP/port, server IP/port) |
| `EDITOR` | editor used by `crontab -e`, `visudo` … |

The current directory is **not** in `PATH` on purpose: otherwise a malicious file named `ls` in a shared directory would run instead of `/usr/bin/ls`. That's why you run local scripts as `./script.sh`.

### 5.4 Aliases

```bash
alias ll='ls -lah'
alias          # list
unalias ll
\ls            # bypass an alias once
type ls        # "ls is aliased to …"
```

Aliases exist only in interactive shells and are lost when the shell exits. Make them permanent in `~/.bashrc`.

---

## 6. Startup files: which file runs when

| Shell type | How you get it | Reads |
| --- | --- | --- |
| **login** shell | console login, SSH, `su -`, `bash -l` | `/etc/profile` → first of `~/.bash_profile`, `~/.bash_login`, `~/.profile` |
| **interactive non-login** | new terminal tab, typing `bash`, `su` without `-` | `~/.bashrc` (which sources `/etc/bashrc`) |
| non-interactive | scripts, cron | neither |

On RHEL `~/.bash_profile` sources `~/.bashrc`, so a login shell effectively reads both. Practical rule: **aliases, functions, prompt, umask → `~/.bashrc`**. RHEL's `.bashrc` also sources every file in `~/.bashrc.d/` (then `unset rc` removes the loop variable).

**Step by step: make an alias and a variable permanent and verify**

```bash
echo "alias ll='ls -lah'" >> ~/.bashrc       # >> appends; > would wipe the file
echo 'export COURSE=ICS0021' >> ~/.bashrc
bash -n ~/.bashrc                            # syntax check
source ~/.bashrc                             # apply to the current shell
bash -lc 'type ll; printenv COURSE'          # verify in a FRESH login shell
```

---

## 7. Bash control flow (preview of week 5)

```bash
if [ "$x" -gt 5 ]; then
    echo big
elif [ -f /etc/passwd ]; then
    echo "file exists"
else
    echo no
fi

for f in /var/log/*.log; do echo "$f"; done
while read -r line; do echo "$line"; done < file.txt
```

Spaces inside `[ ]` are required, and variables should be quoted. Details: [week 5 extended](Week%2005%20-%20Bash%20scripting%20at%20cron%20anacron%20%28extended%29.md) and the [Bash cheat sheet](../03%20-%20Bash%20Scripting%20Cheat%20Sheet.md).

---

## 8. Vim

### 8.1 Background

ed (1969) → ex → **vi** (1976) → **vim** (1991). vi is part of POSIX, so some vi exists on every Unix-like system, even minimal rescue environments. That's why admins need the basics. On RHEL, `vi` is the small vim and `vim` comes from `vim-enhanced`.

### 8.2 Modes

| Mode | Enter with | Used for |
| --- | --- | --- |
| Normal | Esc | moving, deleting, copying, commands |
| Insert | `i` (before cursor), `a` (after), `o` (new line below), `O` (above) | typing text |
| Visual | `v` (characters), `V` (lines), Ctrl+V (block) | selecting |
| Command-line | `:` | save, quit, search/replace |

### 8.3 Survival commands

| Command | Action |
| --- | --- |
| `:w` / `:q` / `:wq` / `:x` | write / quit / write+quit |
| `:q!` | quit without saving |
| `x` | delete character |
| `dd` / `5dd` | cut line / 5 lines |
| `yy` / `p` / `P` | copy line / paste below / paste above |
| `u` / Ctrl+R | undo / redo |
| `/text`, `n`, `N` | search, next, previous |
| `:%s/old/new/g` | replace in the whole file |
| `gg` / `G` / `:42` | top / bottom / line 42 |
| `:set number` | show line numbers |
| `q<letter>` … `q`, then `@<letter>` | record and replay a macro |

Deleting (`dd`, `x`) also copies to the buffer, so `dd` + `p` moves a line. Learn interactively with `vimtutor`; personal settings go in `~/.vimrc`.

**Step by step: fix a config value and save**

1. `sudo vim /etc/chrony.conf`
2. `/^pool` Enter (jump to the line), `cw` (change word) or `A` (append at line end), type the text.
3. Esc, `:wq` Enter.
4. If vim says the file is read-only, you forgot `sudo`: `:q!` and open it again with sudo.

---

## 9. Common mistakes

| Mistake | Effect | Fix |
| --- | --- | --- |
| `cmd > file` when you meant `>>` | file overwritten | use `>>` to append |
| `uniq` without `sort` | duplicates remain | `sort \| uniq` or `sort -u` |
| `grep` "doesn't filter" errors | they're on stderr | `2>/dev/null` or `2>&1 \|` |
| variable not visible in a script | not exported | `export VAR` |
| alias gone after logout | defined only in that shell | put it in `~/.bashrc` |
| `a = 1` | runs a command named `a` | no spaces around `=` |
| `sudo echo x > /etc/file` | permission denied (redirection runs as you) | `echo x \| sudo tee /etc/file` |

## 10. Review questions (from the course)

- What happens to stderr in a pipe? → It isn't piped; it goes straight to the terminal.
- `a=1; printenv a` prints nothing. Why? → `a` isn't exported.
- Which file do you edit to make an alias permanent? → `~/.bashrc`.
- What's the difference between `man 1 passwd` and `man 5 passwd`? → command vs file format.
