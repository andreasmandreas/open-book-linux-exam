# Week 2 — Terminal, man pages, Bash, streams, environment, Vim

This week sets up the shell toolkit: reading manuals, filtering text through pipes, redirecting streams and controlling what child processes inherit.

## Man pages and pagers

- Man sections: 1 = user commands, 5 = file formats, 8 = admin commands. `man 1 passwd` is the command; `man 5 passwd` is the `/etc/passwd` file format. The same name can exist in several sections.
- `man -k keyword` (= `apropos`) searches page names and descriptions. `man -f name` lists pages with that exact name. `man -K "phrase"` searches full text. `man 8 intro` introduces a section.
- Pager keys (`less`, `man`): Space/PageDown forward, `/string` search, `n`/`N` next/previous match, `g`/`G` start/end, `d`/`u` half page, `q` quit.

## Terminal shortcuts (readline, bindings in `/etc/inputrc`)

| Keys | Action |
| --- | --- |
| Ctrl+A / Ctrl+E | Start / end of line |
| Ctrl+U / Ctrl+K | Clear to start / to end of line |
| Ctrl+W | Delete previous word |
| Ctrl+R | Reverse-search history |
| Ctrl+V | Insert next key literally (e.g. a Tab) |
| Tab | Completion |

## Text tools

- `ls -la`, `head`/`tail` (`tail -f` follows), `grep` (`-i` ignore case, `-v` invert, `-r` recursive, `-n` line numbers, `-E` extended regex).
- `cut -d: -f1`, `awk -F: '{print $1}'`, `sed 's/old/new/g'`, `tr`.
- `uniq` only removes adjacent duplicates, so use `sort | uniq` (or `sort -u`); `uniq -c` counts.
- `tee file` writes stdin both to stdout and to a file.

## Streams and redirection

- File descriptors: 0 = stdin, 1 = stdout, 2 = stderr.
- `>` overwrites with stdout, `>>` appends, `2>` redirects stderr, `2>&1` sends stderr where stdout goes, `&>` both, `< file` reads stdin from a file.
- A pipe `|` connects stdout of the left command to stdin of the right one. Stderr is not piped, which is why errors still appear "unfiltered" after `| grep`. Use `cmd 2>&1 | grep x` to filter both.

## Variables and environment

- `a=1` is a shell variable (current shell only). `export a=1` makes it an environment variable, copied to every child process until unset or the shell exits. `a=1 printenv a` sets it only for that one command.
- `export -n VAR` un-exports, `unset VAR` deletes. `env`/`printenv` list the environment. `printenv | grep a` is unreliable (matches any line with an "a"); use `printenv a` or `echo "$a"`.
- Key variables: `PATH` (directories searched for commands; `which cmd`), `HOME`, `USER`, `PS1` (prompt format, see PROMPTING in `man bash`), `HISTFILE` (`~/.bash_history`, written on clean exit), `HISTSIZE`/`HISTFILESIZE`, `SSH_CONNECTION`.
- `alias ll='ls -la'`, `unalias ll`; put persistent aliases in `~/.bashrc`.

## Startup files

- Login shell (console login, SSH, `su -`): reads `/etc/profile`, then `~/.bash_profile` or `~/.profile`.
- Interactive non-login shell (new terminal, `bash`, `su`): reads `~/.bashrc`. Usually `.bash_profile` sources `.bashrc`.

## Bash control flow

```bash
if [ "$x" -gt 5 ]; then echo big; elif [ -f file ]; then echo file; else echo no; fi
for f in *.log; do echo "$f"; done
while read -r line; do echo "$line"; done < file
```

## Vim

- Lineage: ed (1969) → ex → vi (1976) → vim (1991). Vi is in POSIX, so it is on every system.
- Modes: normal (Esc), insert (`i`, `a`, `o`), visual (`v`, `V`, Ctrl+V), command line (`:`).
- Keys: `:w`, `:wq`, `:q!`, `x`, `dd` (cut line), `yy` (copy line), `p` (paste), `u` (undo), `/pattern`, `q<reg>` records a macro. Deleting also puts text in the buffer. Config in `~/.vimrc`; learn with `vimtutor`.
