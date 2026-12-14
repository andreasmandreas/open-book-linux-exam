# Bash Scripting Cheat Sheet (ICS0021)

Man pages: `man bash` (search `/CONDITIONAL EXPRESSIONS`, `/Special Parameters`, `/Parameter Expansion`, `/Arrays`), `help if`, `help test`, `help for`, `help read`, `help getopts`, `help mapfile`.

---

## 1. Script skeleton

```bash
#!/bin/bash
# purpose: one line describing the script

set -euo pipefail          # optional: stop on errors / unset vars / failed pipes

usage() {
    echo "Usage: $0 <directory> [count]" >&2
    exit 1
}

[ $# -ge 1 ] || usage       # at least one argument
dir="$1"
count="${2:-10}"            # default 10 if $2 not given

if [ ! -d "$dir" ]; then
    echo "Error: '$dir' is not a directory" >&2
    exit 2
fi

# ... work ...

exit 0
```

```bash
chmod +x script.sh      # make executable
./script.sh args        # run (uses shebang, child process)
bash script.sh args     # run without x permission (ignores shebang)
source script.sh        # run in CURRENT shell (variables/cd persist)
bash -n script.sh       # syntax check only
bash -x script.sh       # trace every command
shellcheck script.sh    # lint (if installed)
```

Common errors: `Permission denied` (no `chmod +x`), `command not found` (forgot `./`), `bad interpreter: /bin/bash^M` (Windows line endings: `sed -i 's/\r$//' script.sh`).

---

## 2. Special parameters

| Param | Meaning |
| --- | --- |
| `$0` | script name |
| `$1`..`$9`, `${10}` | positional arguments |
| `$#` | number of arguments (like `argc - 1` in C) |
| `"$@"` | all arguments, each kept separate (use this in loops) |
| `"$*"` | all arguments as one string |
| `$?` | exit code of the last command (0 = success) |
| `$$` | PID of the current shell |
| `$!` | PID of the last background job |
| `$LINENO` | current line number |

`shift` drops `$1` and moves the rest down (`$2` becomes `$1`). Inside a function, `$1`, `$#`, `$@` refer to the **function's** arguments.

---

## 3. Variables and quoting

```bash
name="Alice"            # NO spaces around =
echo "$name"            # always quote expansions
echo "${name}_backup"   # braces when text follows
readonly PI=3.14
local x=5               # only inside functions
export VAR=value        # visible to child processes

now=$(date +%F)         # command substitution
files=$(ls /etc | wc -l)
```

| Quote | Effect |
| --- | --- |
| `"..."` | expands `$var`, `$(cmd)`; no word splitting or globbing (**default choice**) |
| `'...'` | everything literal, nothing expands |
| unquoted | expands AND splits on spaces AND globs `*`: breaks on filenames with spaces |
| `\x` | escape one character |

---

## 4. Parameter expansion (string tricks)

| Syntax | Result (`f=/var/log/app.tar.gz`) |
| --- | --- |
| `${#f}` | length: 19 |
| `${f##*/}` | remove longest `*/` from start: `app.tar.gz` (like basename) |
| `${f%/*}` | remove shortest `/*` from end: `/var/log` (like dirname) |
| `${f%.*}` | `/var/log/app.tar` |
| `${f%%.*}` | `/var/log/app` |
| `${f#*.}` | `tar.gz` |
| `${f/log/LOG}` | replace first match: `/var/LOG/app.tar.gz` |
| `${f//a/A}` | replace all matches |
| `${f:0:4}` | substring from 0, length 4: `/var` |
| `${var:-def}` | `def` if var unset or empty |
| `${var:=def}` | same, and assign it |
| `${var:?msg}` | exit with `msg` if unset or empty |
| `${var^^}` / `${var,,}` | UPPER / lower case |

---

## 5. Arithmetic

```bash
a=7; b=3
echo $(( a + b ))   $(( a - b ))   $(( a * b ))
echo $(( a / b ))   $(( a % b ))   $(( a ** 2 ))   # integer division: 2, modulo: 1, power: 49
(( count++ ))       # increment
(( a > b )) && echo bigger
total=$(( total + n ))
```

Bash does **integers only**. For decimals: `echo "scale=2; 7/3" | bc` or `awk 'BEGIN{printf "%.2f\n", 7/3}'`.

---

## 6. Tests and conditions

```bash
if [ "$x" -gt 5 ]; then
    echo big
elif [ "$x" -eq 5 ]; then
    echo five
else
    echo small
fi
```

Spaces inside `[ ]` are mandatory: `[ "$x" = y ]`, not `["$x"=y]`.

| Numbers | Strings | Files |
| --- | --- | --- |
| `-eq` equal | `=` / `==` equal | `-e` exists |
| `-ne` not equal | `!=` not equal | `-f` regular file |
| `-lt` less | `-z` empty | `-d` directory |
| `-le` less/equal | `-n` not empty | `-r` `-w` `-x` readable/writable/executable |
| `-gt` greater | `<` `>` sort order (in `[[ ]]`) | `-s` non-empty file |
| `-ge` greater/equal | | `-L` symlink, `f1 -nt f2` newer than |

Full operator tables: [section 17](#17-test-operators-full-summary).

Combine: `[ -f "$f" ] && [ -r "$f" ]`, `[ ! -d "$d" ]`, or inside `[[ ]]`: `[[ -f $f && -r $f ]]`, `||`.

`[[ ]]` extras (bash only): pattern `[[ $f == *.log ]]`, regex `[[ $s =~ ^[0-9]+$ ]]` (match in `${BASH_REMATCH[0]}`), no word splitting so quotes are optional on the left.

Check if input is a number: `[[ $n =~ ^[0-9]+$ ]] || { echo "not a number" >&2; exit 1; }`

Command success as a condition:
```bash
if grep -q "root" /etc/passwd; then echo found; fi
if ! id "$user" &>/dev/null; then echo "no such user"; fi
cmd1 && cmd2        # cmd2 only if cmd1 succeeded
cmd1 || cmd2        # cmd2 only if cmd1 failed
```

---

## 7. case

```bash
case "$1" in
    start)          echo "starting" ;;
    stop|halt)      echo "stopping" ;;
    *.txt)          echo "text file" ;;
    [0-9]*)         echo "starts with a digit" ;;
    "")             echo "empty" ;;
    *)              echo "unknown: $1" >&2; exit 1 ;;
esac
```

---

## 8. Loops

```bash
for f in /var/log/*.log; do echo "$f"; done          # files (glob)
for arg in "$@"; do echo "$arg"; done                # all arguments
for i in {1..10}; do echo "$i"; done                 # range
for i in {0..100..5}; do echo "$i"; done             # range with step
for (( i=0; i<5; i++ )); do echo "$i"; done          # C style
for u in $(cut -d: -f1 /etc/passwd); do echo "$u"; done   # words of a command's output

while [ "$n" -gt 0 ]; do echo "$n"; (( n-- )); done
until ping -c1 -W1 host &>/dev/null; do sleep 2; done

# read a file line by line (the safe way)
while IFS= read -r line; do
    echo "line: $line"
done < file.txt

# read fields (e.g. /etc/passwd)
while IFS=: read -r user _ uid gid _ home shell; do
    echo "$user $uid $shell"
done < /etc/passwd

# read command output line by line
ps -eo user= | sort | uniq -c | while read -r count user; do
    echo "$user runs $count processes"
done
```

`break` exits the loop, `continue` skips to the next iteration.
Empty glob: if no `*.log` exists the loop runs once with the literal `*.log`. Guard with `[ -e "$f" ] || continue` or `shopt -s nullglob`.
Pipe into `while` runs in a subshell: variables changed inside are lost afterwards. Use `done < <(command)` to keep them.

### for loops: forms, `break` and `continue`

| Form | Loops over |
| --- | --- |
| `for x in a b c` | a fixed list of words |
| `for x in "$@"` / `for x` | all script/function arguments (each kept whole, even with spaces) |
| `for f in *.txt` | files matching a glob |
| `for i in {1..10}` / `{1..10..2}` | a range (literal numbers only: `{1..$n}` does NOT work) |
| `for i in $(seq 1 "$n")` | a range with a variable end |
| `for (( i=0; i<n; i++ ))` | C-style counter (variables work) |

```bash
for f in /etc/*.conf; do
    # skip this item, go to the next one
    [[ -r "$f" ]] || continue
    if grep -q "secret" "$f"; then
        echo "found in $f"
        # leave the loop completely
        break
    fi
done
echo "after the loop"
```

| Command | Effect |
| --- | --- |
| `continue` | skip the rest of this iteration, start the next one |
| `break` | leave the loop; continue after `done` |
| `break 2` / `continue 2` | the same, for the 2nd enclosing loop (nested loops) |
| `return` / `exit` | leave the whole function / script, not just the loop |

```bash
for d in /home/*; do
    for f in "$d"/*; do
        # stop searching this user's files, move on to the next user
        [[ -f "$f" ]] || continue 2
        echo "$f"
    done
done
```

`break` and `continue` work the same in `while` and `until` loops. Remember the `;` or newline before `do` and `done`: `for i in 1 2 3; do echo "$i"; done`.

---

## 9. Reading input

```bash
read -r name                      # one line from stdin
read -rp "Your name: " name       # with prompt
read -rs -p "Password: " pw       # silent
read -r a b c                     # split into words
read -t 5 -r answer               # timeout 5 s
mapfile -t lines < file.txt       # whole file into array, one line per element
mapfile -t arr                    # from stdin (HackerRank style)
```

---

## 10. Arrays

```bash
arr=(apple banana cherry)
arr+=(date)                    # append
echo "${arr[0]}"               # first
echo "${arr[@]}"               # all elements
echo "${#arr[@]}"              # length
echo "${!arr[@]}"              # indices
echo "${arr[@]:1:2}"           # slice: 2 elements from index 1
unset 'arr[1]'                 # remove element

for item in "${arr[@]}"; do echo "$item"; done
for i in "${!arr[@]}"; do echo "$i: ${arr[$i]}"; done

declare -A age                 # associative array (dictionary)
age[alice]=30; age[bob]=25
for k in "${!age[@]}"; do echo "$k is ${age[$k]}"; done
(( age[alice]++ ))             # counting with keys
```

---

## 11. Functions

```bash
greet() {
    local who="${1:-world}"    # local variable, default value
    echo "Hello, $who"
    return 0                   # exit status 0-255 (NOT a value)
}
greet Alice
msg=$(greet Bob)               # capture output = how to "return" data

is_root() { [ "$(id -u)" -eq 0 ]; }
is_root || { echo "Run as root" >&2; exit 1; }
```

---

## 12. Output and redirection

```bash
echo "text"                 printf '%s\n' "$var"
printf '%-10s %5d\n' "$name" "$num"      # padded columns
printf '%.2f\n' 3.14159                   # decimals
echo "error" >&2                          # to stderr

cmd > out.txt          # stdout, overwrite
cmd >> out.txt         # append
cmd 2> err.txt         # stderr
cmd > all.txt 2>&1     # both (same as &> all.txt)
cmd 2>/dev/null        # discard errors
cmd < in.txt           # stdin from file
cmd | tee file         # screen + file

cat <<EOF > config.txt          # here-document
user=$USER
date=$(date +%F)
EOF
cat <<'EOF'                      # quoted 'EOF': no expansion
$literal
EOF
```

---

## 13. Exit codes and robustness

```bash
exit 0              # success; 1-255 = failure (choose distinct codes for distinct errors)
cmd; rc=$?          # save immediately, next command overwrites $?

set -e              # exit when a command fails
set -u              # error on unset variables
set -o pipefail     # pipeline fails if any part fails
set -x / set +x     # trace on / off

tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT                    # cleanup on any exit
trap 'echo "Interrupted" >&2; exit 130' INT TERM
trap 'echo "Error on line $LINENO" >&2' ERR
```

---

## 14. Option parsing with getopts

```bash
#!/bin/bash
verbose=0; count=5; output=""

usage() { echo "Usage: $0 [-v] [-n count] [-o file] dir" >&2; exit 1; }

while getopts ":vn:o:h" opt; do
    case "$opt" in
        v) verbose=1 ;;
        n) count="$OPTARG" ;;           # option with value: "n:"
        o) output="$OPTARG" ;;
        h) usage ;;
        :) echo "Option -$OPTARG needs a value" >&2; usage ;;
        \?) echo "Unknown option -$OPTARG" >&2; usage ;;
    esac
done
shift $(( OPTIND - 1 ))                 # $1 is now the first non-option argument

[ $# -eq 1 ] || usage
dir="$1"
```

Option string: letter = flag, `letter:` = takes a value, leading `:` = handle errors yourself.

---

## 15. Text-processing toolbox

```bash
grep -i -v -c -n -r -w -E -o 'pattern' file    # ignore case, invert, count, line no, recursive, word, extended, only match
grep -v -e '^#' -e '^$' file                   # drop comments and blank lines

cut -d: -f1,7 /etc/passwd                      # fields 1 and 7
cut -c1-5 file                                 # characters 1-5

sort file | uniq -c | sort -rn | head          # frequency count, top first
sort -t: -k3 -n /etc/passwd                    # sort by field 3 numerically
sort -u                                        # unique

tr 'a-z' 'A-Z'     tr -d '\r'     tr -s ' '    # upper case, delete chars, squeeze spaces
sed 's/old/new/g'  sed -n '5,10p'  sed '/^#/d'   sed -i 's/a/b/' file
awk -F: '$3 >= 1000 {print $1, $6}' /etc/passwd
awk '{sum += $2} END {print sum}' file
awk '{print NR": "$0}' file                    # number lines
wc -l -w -c        head -n 5     tail -n +2 (from line 2)
basename /a/b/c.txt .txt     dirname /a/b/c.txt
date +%F           date '+%Y-%m-%d %H:%M'      stat -c '%a %U %n' file
find DIR -type f -name '*.log' -mtime +7 -size +1M -exec ... {} \;
```

---

## 16. Patterns you'll reuse

```bash
# check required command exists
command -v rsync >/dev/null || { echo "rsync missing" >&2; exit 1; }

# must be root
[ "$EUID" -eq 0 ] || { echo "Run with sudo" >&2; exit 1; }

# timestamped backup
tar -czf "/backup/$(basename "$dir")-$(date +%F).tar.gz" -C "$(dirname "$dir")" "$(basename "$dir")"

# process every file safely (spaces in names)
find "$dir" -type f -name '*.txt' -print0 | while IFS= read -r -d '' f; do echo "$f"; done

# log with timestamp
log() { echo "$(date '+%F %T') $*" >> /var/log/myscript.log; }

# confirm
read -rp "Continue? [y/N] " ans
[[ $ans =~ ^[Yy]$ ]] || exit 0
```

---

## 17. Test operators: full summary

### File tests

| Test | True if the path… |
| --- | --- |
| `-e f` | exists (any type) |
| `-f f` | is a regular file |
| `-d f` | is a directory |
| `-L f` / `-h f` | is a symlink (even if broken) |
| `-b f` / `-c f` | is a block / character device |
| `-p f` / `-S f` | is a named pipe / socket |
| `-s f` | exists and is not empty |
| `-r f` / `-w f` / `-x f` | is readable / writable / executable by you |
| `-u f` / `-g f` / `-k f` | has setuid / setgid / sticky bit |
| `-O f` / `-G f` | is owned by your user / your group |
| `f1 -nt f2` / `f1 -ot f2` | f1 is newer / older than f2 |

`-f`, `-d` and the other type tests **follow symlinks**, so check `-L` first if links matter.

### String tests

| Test | True if |
| --- | --- |
| `-z "$s"` | string is empty |
| `-n "$s"` | string is not empty |
| `"$a" == "$b"` / `"$a" != "$b"` | equal / not equal |
| `"$s" == *.txt` | matches a glob (`[[ ]]` only, pattern unquoted) |
| `"$s" =~ ^[0-9]+$` | matches a regex (`[[ ]]` only, regex unquoted) |
| `"$a" < "$b"` | sorts before, alphabetically (`[[ ]]` only) |

### Number comparisons

| `[[ ]]` / `[ ]` | `(( ))` | Meaning |
| --- | --- | --- |
| `-eq` | `==` | equal |
| `-ne` | `!=` | not equal |
| `-lt` / `-le` | `<` / `<=` | less / less or equal |
| `-gt` / `-ge` | `>` / `>=` | greater / greater or equal |

```bash
[[ $n -gt 5 ]]
(( n > 5 ))
```

Both lines above test the same thing. Inside `[[ ]]`, `<` and `>` compare **text**, not numbers (`[[ 10 < 9 ]]` is true); use `-lt`/`-gt` or `(( ))` for numbers.

### Combining

| | `[[ ]]` | `[ ]` |
| --- | --- | --- |
| and | `[[ a && b ]]` | `[ a ] && [ b ]` |
| or | `[[ a \|\| b ]]` | `[ a ] \|\| [ b ]` |
| not | `[[ ! a ]]` | `[ ! a ]` |

### `[[ ]]` vs `[ ]` vs `(( ))`

- `[[ ]]`: bash keyword. Prefer it in scripts: no word splitting, supports `&&`, `||`, globs, `=~`.
- `[ ]` (= `test`): POSIX command. Always quote variables: `[ -f "$f" ]`.
- `(( ))`: arithmetic only. No `$` needed inside; true when the result isn't 0.
- Spaces are required inside the brackets and around operators: `[[ -f "$f" ]]`, never `[[-f "$f"]]`.

### Example: classify a path

```bash
if [[ ! -e "$p" && ! -L "$p" ]]; then echo "missing"
elif [[ -L "$p" ]]; then echo "symlink -> $(readlink "$p")"
elif [[ -d "$p" ]]; then echo "directory"
elif [[ -f "$p" && -x "$p" ]]; then echo "executable file"
elif [[ -f "$p" ]]; then echo "regular file ($(stat -c %s "$p") bytes)"
else echo "other type"
fi

[[ $# -eq 0 ]] && { echo "usage: $0 file..." >&2; exit 1; }
[[ $input =~ ^[0-9]+$ ]] || echo "not a number"
```

Reference: `help test`, `help [[`, `man bash` → `/CONDITIONAL EXPRESSIONS`.

---

## 18. IFS (Internal Field Separator)

IFS lists the characters bash splits text at. Default: **space, tab, newline**.

Used by:
- `read`, to split a line into variables: `IFS=: read -r name _ uid _ _ home shell <<< "$(getent passwd rocky)"` (the last variable gets the rest of the line)
- word splitting of unquoted `$var` / `$(cmd)`: why `for ip in $ips` splits at newlines, and why unquoted `$path` breaks `my file`

| Rule | Example |
| --- | --- |
| whitespace in IFS: a run counts as one separator; leading/trailing is dropped | `read -r count ip <<< "      2 10.0.0.5"` → `count=2`, `ip=10.0.0.5` |
| other characters: each one separates | `IFS=: read -r a b c <<< "x::z"` → `b` is empty |
| `IFS=` (empty): no splitting at all | `while IFS= read -r line` keeps the line as it is |
| first IFS character joins `"$*"` | `(IFS=,; echo "$*")` → `a,b,c` |

Set it **only for one command** (`IFS=, read …`). `IFS=,` on its own line stays changed for the rest of the script.

```bash
# loop over lines of a variable (not "< $var": that's a file name)
while IFS= read -r line; do
    echo "$line"
done <<< "$ips"

# split uniq -c output (leading spaces are ignored)
while read -r count ip; do
    echo "$ip: $count"
done < <(grep "Failed password" "$log" | grep -oP 'from \K[0-9.]+' | sort | uniq -c | sort -rn)
```

| Redirect | Feeds in |
| --- | --- |
| `< file` | a file |
| `<<< "$var"` | a variable |
| `< <(cmd)` | a command's output (loop runs in the current shell, so variables survive) |

---

## 19. Parameter expansion: quick summary

Edits a variable's value without running any command. More examples: [section 4](#4-parameter-expansion-string-tricks).

**Memory aid:** `#` is left of `$` on the keyboard → removes from the **start**; `%` is right of `$` → removes from the **end**. Single (`#`, `%`) = shortest match, double (`##`, `%%`) = longest match.

| Syntax | Example (`s="report.tar.gz,"`, `p="/home/rocky/"`) | Result |
| --- | --- | --- |
| `${#s}` | length | `14` |
| `${s%?}` | remove last character | `report.tar.gz` |
| `${s::-1}` | same (bash 4.2+, errors on an empty variable) | `report.tar.gz` |
| `${s#?}` | remove first character | `eport.tar.gz,` |
| `${p%/}` | remove a trailing `/` if there is one | `/home/rocky` |
| `${s%,}` | remove a trailing `,` (after building a list with `+=`) | `report.tar.gz` |
| `${s:0:6}` | substring: from index 0, length 6 | `report` |
| `${s: -4}` | last 4 characters (space before `-`!) | `.gz,` |
| `${s%%.*}` / `${s#*.}` | before the first dot / after the first dot | `report` / `tar.gz,` |
| `${s/,/;}` / `${s//./_}` | replace first / all | `report.tar.gz;` / `report_tar_gz,` |
| `${s^^}` / `${s,,}` | UPPER / lower case | `REPORT.TAR.GZ,` |
| `${2:-/tmp/backups}` | value of `$2`, or the default if unset/empty | `/tmp/backups` |
| `${var:+text}` | `text` only if var is set and not empty | |
| `${#arr[@]}` | number of array elements | |

Assign the result to keep it: `s=${s%?}`. Always quote when using it: `"${p%/}"`.
