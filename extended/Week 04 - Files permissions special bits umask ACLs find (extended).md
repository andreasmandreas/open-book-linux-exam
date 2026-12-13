# Week 4 (extended): Files, permissions, special bits, umask, ACLs, find

Whether a process may read, write or execute a file is decided by the file's owner, group and mode bits, optionally extended by an ACL. New files get their initial mode from the creating process's umask. This week also covers where things live (FHS), inodes and links, and finding files.

Short version: [week-by-week/Week 04](../week-by-week/Week%2004%20-%20Files%20permissions%20special%20bits%20umask%20ACLs%20find.md)

---

## 1. Reading `ls -l`

```text
-rw-r-----. 1 alice devs 1234 Dec 13 10:00 report.txt
│└┬┘└┬┘└┬┘│ │ └─┬─┘ └┬─┘ └┬─┘ └────┬─────┘ └───┬────┘
│ │  │  │ │ │   │    │    │        │            └ name
│ │  │  │ │ │   │    │    │        └ modification time
│ │  │  │ │ │   │    │    └ size in bytes
│ │  │  │ │ │   │    └ group owner
│ │  │  │ │ │   └ user owner
│ │  │  │ │ └ hard link count
│ │  │  │ └ "." = SELinux context present; "+" = ACL present
│ │  │  └ other (everyone else)
│ │  └ group
│ └ user (owner)
└ file type
```

### File types (first character)

| Char | Type | Example |
| --- | --- | --- |
| `-` | regular file | text, binaries, images |
| `d` | directory | `/etc` |
| `l` | symbolic link | `/bin -> usr/bin` |
| `b` | block device | `/dev/sda`, `/dev/vda` |
| `c` | character device | `/dev/tty`, `/dev/null` |
| `s` | socket | `/run/systemd/journal/socket` |
| `p` | named pipe (FIFO) | created by `mkfifo` |

Extensions mean nothing to Linux. `file name` inspects the content, `stat name` shows all inode metadata.

---

## 2. The filesystem hierarchy (FHS)

| Path | Holds |
| --- | --- |
| `/etc` | system configuration |
| `/home`, `/root` | user homes, root's home |
| `/usr` | installed software: `/usr/bin`, `/usr/sbin`, `/usr/lib`, `/usr/share`, `/usr/local` (locally built) |
| `/var` | variable data that persists: logs (`/var/log`), spools, caches, databases, `/var/tmp` |
| `/tmp` | temporary files (may be cleaned at boot) |
| `/run` | runtime data since boot (tmpfs, in RAM, wiped on reboot) |
| `/dev` | device files (`/dev/shm` = shared-memory tmpfs) |
| `/proc`, `/sys` | virtual filesystems: kernel and process information as files |
| `/boot` | kernel, initramfs, bootloader files |
| `/opt`, `/srv`, `/mnt`, `/media` | add-on software, served data, temporary mounts, removable media |

On RHEL `/bin`, `/sbin`, `/lib` are symlinks into `/usr`. There are no drive letters: every disk is **mounted** somewhere in the single tree (week 13).

---

## 3. Inodes and links

An **inode** stores everything about a file *except its name*: type, mode, owner, group, size, timestamps, link count, and pointers to the data blocks. A **directory** is a list of `name → inode number` entries.

- The number of inodes is fixed when the filesystem is created, so you can run out of inodes with free space left (`df -i`), e.g. with millions of tiny files.
- `ls -i` shows inode numbers.

| | Hard link: `ln target link` | Symbolic link: `ln -s target link` |
| --- | --- | --- |
| What it is | a second name (directory entry) for the **same inode** | a small file containing a **path** |
| Inode | same as target | its own |
| Target deleted | still works: data lives until the last name is removed | broken ("dangling") |
| Across filesystems | no | yes |
| For directories | no | yes |
| Shown by `ls -l` | normal file, link count > 1 | `l` type, `name -> target` |

**Step by step: see a hard link in action**

```bash
echo hello > a.txt
ln a.txt b.txt
ls -li a.txt b.txt      # same inode number, link count 2
rm a.txt
cat b.txt               # hello (data still there)
ln -s b.txt c.txt; rm b.txt; cat c.txt   # No such file or directory (dangling symlink)
```

`mv` within one filesystem only changes the directory entry (fast, same inode). Across filesystems it copies the data and deletes the original.

---

## 4. Permissions

### 4.1 What r, w, x mean

| Bit | Value | On a regular file | On a directory |
| --- | --- | --- | --- |
| `r` | 4 | read the contents | **list** the names inside (`ls`) |
| `w` | 2 | change the contents | **create, delete, rename** entries (needs `x` too) |
| `x` | 1 | execute as a program | **enter / traverse** (`cd`), access entries by name |

Consequences people often get wrong:

- Deleting a file depends on `w` on the **directory**, not on the file.
- `r` without `x` on a directory: you can see the names but can't open anything inside.
- `x` without `r` on a directory: you can't list it, but you can reach a file whose **name you know** (`chmod o+x /home/user` lets others reach `/home/user/shared` without seeing the rest of the home directory).
- To reach a file, you need `x` on **every** directory in its path.

### 4.2 How the kernel decides

The kernel checks in this order and **stops at the first category that matches**:

1. process UID = file owner → use the **user** bits
2. else, process is in the file's group → use the **group** bits
3. else → use the **other** bits

Root bypasses read/write checks (but not SELinux). Because only one category applies, an owner with `r--` can't write even if "other" has `rw-`.

### 4.3 Changing permissions and owners

```bash
chmod 640 file                 # numeric: rw- r-- ---
chmod u=rw,g=r,o= file         # symbolic: set exactly
chmod g+w,o-r file             # symbolic: add/remove bits (others unchanged)
chmod a+x script.sh            # a = all (u+g+o)
chmod -R g+rX dir              # recursive; X = x only on dirs and already-executable files
chown alice file               # owner
chown alice:devs file          # owner and group
chown :devs file  /  chgrp devs file   # group only
chown -R alice:devs dir
```

| Octal | Symbolic | Typical use |
| --- | --- | --- |
| 755 | `rwxr-xr-x` | programs, public directories |
| 644 | `rw-r--r--` | normal files |
| 700 | `rwx------` | private directory (`~/.ssh`) |
| 600 | `rw-------` | private file (`authorized_keys`, keys) |
| 750 / 640 | | group-readable, others nothing |

Conversion: add r=4, w=2, x=1 per triplet. `rwxr-x---` = 7,5,0 = **750**.

**Numeric replaces all bits, symbolic `+`/`-` changes only the named ones.** If a task says "add execute for others", use `chmod o+x`; `chmod 701` would also wipe any existing group bits.

---

## 5. Special bits: setuid, setgid, sticky

| Bit | Octal | Symbolic | On an executable file | On a directory | `ls -l` shows |
| --- | --- | --- | --- | --- | --- |
| setuid | 4000 | `u+s` | runs with the **file owner's** UID (e.g. `passwd` runs as root to write `/etc/shadow`) | no effect on Linux | `s` in user `x` position |
| setgid | 2000 | `g+s` | runs with the file's group | **new files and subdirectories inherit the directory's group** | `s` in group `x` position |
| sticky | 1000 | `o+t` | no effect | only the file's **owner** (or the dir owner/root) may delete or rename it | `t` in other `x` position (`/tmp` = 1777) |

**Lowercase vs uppercase:** `s`/`t` = special bit **and** `x` set. `S`/`T` = special bit set but `x` missing, which is usually a mistake (nobody can enter or execute). Example: `drwxrwSr-T` means group and others can't enter the directory; fix with `chmod 3775`.

**Step by step: a group collaboration directory**

Requirements: group `database` can create files; members can delete only their own; new files belong to `database`; others can look but not change.

```bash
sudo mkdir /home/dbadmin1/review2
sudo chown dbadmin1:database /home/dbadmin1/review2
sudo chmod 3775 /home/dbadmin1/review2     # 2 setgid + 1 sticky, rwx rwx r-x
ls -ld /home/dbadmin1/review2               # drwxrwsr-t. dbadmin1 database
# others must also be able to traverse the parent, without listing it:
sudo chmod o+x /home/dbadmin1               # drwx-----x
```

Test as a member: `sudo -u memberuser touch /home/dbadmin1/review2/f; ls -l` → group `database`.

---

## 6. umask: default permissions for new files

New files start from **666** (no execute by default), new directories from **777**. The umask bits are **removed**:

| umask | New file | New directory | Use |
| --- | --- | --- | --- |
| 022 | 644 `rw-r--r--` | 755 | common default for root |
| 002 | 664 `rw-rw-r--` | 775 | group collaboration (RHEL default for regular users) |
| 027 | 640 `rw-r-----` | 750 | others get nothing |
| 007 | 660 `rw-rw----` | 770 | group collaboration, others nothing |
| 077 | 600 | 700 | private |

```bash
umask          # show (0022)
umask -S       # symbolic: u=rwx,g=rx,o=rx
umask 027      # set for this shell and its children only
```

The umask is a per-process setting inherited by child processes, gone when the shell exits.

**Step by step: persistent umask 007 for user operator1**

```bash
echo 'umask 007' | sudo tee -a /home/operator1/.bashrc   # sudo echo >> wouldn't work
sudo su - operator1 -c 'umask; touch ~/t; ls -l ~/t'    # 0007, -rw-rw----
```

For all users: a script in `/etc/profile.d/`, e.g. `/etc/profile.d/umask.sh`. If a directory has a **default ACL**, the ACL (not the umask) determines new files' modes.

---

## 7. ACLs (access control lists)

Standard permissions have one owner and one group. ACLs add **named users and named groups** with their own permissions. Package `acl` provides the tools (`dnf install acl` on minimal installs).

### 7.1 Commands

```bash
setfacl -m u:grace:r file          # named user grace: read
setfacl -m g:reviewers:rx dir      # named group
setfacl -m m::rx file              # set the mask explicitly
setfacl -x u:grace file            # remove one entry
setfacl -b file                    # remove all ACL entries
setfacl -R -m u:ben:rX dir         # recursive, existing files
setfacl -d -m u:ben:rX dir         # DEFAULT ACL: inherited by new files and subdirectories
getfacl file
```

### 7.2 Reading `getfacl`

```text
# file: srv/audit
# owner: root
# group: auditors
# flags: -st                      ← setgid and sticky set
user::rwx                         ← owner
user:ben:r-x                      ← named user
group::rwx                        ← owning group
mask::rwx                         ← maximum for named users, named groups, owning group
other::---
default:user::rwx                 ← defaults for new entries
default:user:ben:r-x
default:group::rwx
default:mask::rwx
default:other::---
```

### 7.3 The mask

The mask caps the effective permissions of **named users, named groups and the owning group**. It doesn't affect the owner or "other". If an entry has more than the mask allows, `getfacl` shows `#effective:`:

```text
user:grace:rwx    #effective:r-x
mask::r-x
```

With an ACL present, the **group** triplet in `ls -l` shows the **mask**, not the owning group's permissions. `chmod g=…` on such a file changes the mask.

### 7.4 Access vs default ACLs

- **Access ACL**: controls access to this file or directory itself.
- **Default ACL** (directories only): template copied to new files and subdirectories created inside. Existing contents are not changed; use `-R` for those.

**Step by step: give ben read-only access to a directory and everything in it, now and in future**

```bash
sudo setfacl -R -m u:ben:rX /srv/audit    # existing files and dirs
sudo setfacl -d -m u:ben:rX /srv/audit    # future ones
getfacl /srv/audit | grep ben
sudo -u ben ls /srv/audit; sudo -u ben touch /srv/audit/x    # list OK, create denied
```

### 7.5 Evaluation order

owner → named users → owning group and named groups (if the process matches several, the union) → other. The first matching *category* decides, as with normal permissions.

**When to use ACLs:** when owner/group/other can't express the policy (one extra user needs access, two groups need different rights). For simple teamwork, a group plus a setgid directory is easier to maintain.

---

## 8. Finding files

### 8.1 `find`: searches the live tree

General form: `find START... TESTS ACTIONS`.

| Test | Meaning |
| --- | --- |
| `-name '*.conf'` / `-iname` | name glob (quote it!), case-insensitive |
| `-type f` / `d` / `l` | regular file / directory / symlink |
| `-user alice` / `-group devs` | owner |
| `-nouser` / `-nogroup` | owner no longer exists |
| `-size +10M` / `-size -1k` / `-size 100c` | larger / smaller / exactly (c = bytes) |
| `-mtime -7` / `-mtime +30` | modified less than 7 / more than 30 days ago |
| `-mmin -60` | modified in the last 60 minutes |
| `-perm 644` | mode exactly 644 |
| `-perm -g=w` (= `-020`) | **all** of these bits set |
| `-perm /111` | **any** of these bits set |
| `-maxdepth N` / `-mindepth N` | limit depth |
| `-samefile f` / `-inum N` | hard links of a file |

Combine tests with `-a` (and, the default), `-o` (or), `!` or `-not`, and `\( … \)` for grouping.

| Action | Effect |
| --- | --- |
| `-print` | default |
| `-ls` | `ls -dils` style |
| `-delete` | delete (careful: put it last) |
| `-exec cmd {} \;` | run cmd once per file |
| `-exec cmd {} +` | run cmd once with many files |
| `-print0` | NUL-separated, for `xargs -0` or `read -d ''` |

**Examples**

```bash
find / -type f -perm -4000 2>/dev/null          # setuid files
find / -type d -perm -1000 2>/dev/null          # sticky directories
find /home -user alice -exec cp -a {} /root/alice-files/ \;
find /etc -name '*.conf' -newer /etc/passwd
find / -nouser -o -nogroup 2>/dev/null
find /tmp -type f -mtime +30 -delete
```

**Excluding directories with `-prune`:**

```bash
find /var \( -path /var/log -o -path /var/cache \) -prune -o -type f -perm /111 -print
```

Read it as: "if the path is /var/log or /var/cache, prune it (don't descend), **otherwise** (`-o`) if it's an executable regular file, print it". The explicit `-print` is needed; without it the pruned directories would be printed too.

**Saving results as a normal user into a root-only location:**

```bash
sudo bash -c 'find / -type f -perm -4000 > /root/setuid.txt 2>/dev/null'
```

`sudo find … > /root/x` fails because the redirection is done by your own (unprivileged) shell.

### 8.2 `locate`: searches a database

`locate passwd` is very fast because it queries a database built by `updatedb` (usually daily). It can be outdated (new files missing, deleted ones still listed) and needs `dnf install plocate` on minimal systems. Run `sudo updatedb` to refresh.

---

## 9. Common mistakes

| Mistake | Effect | Fix |
| --- | --- | --- |
| `chmod 701 dir` to "add o+x" | wiped group bits | `chmod o+x dir` |
| capital `S`/`T` after setting special bits | nobody can enter/execute | add the `x` bits (e.g. 3775) |
| `chgrp` on a dir without setgid | new files still get the creator's group | `chmod g+s dir` |
| default ACL set, existing files unchanged | old files still inaccessible | also `setfacl -R -m …` |
| `umask` typed in a shell "doesn't stick" | per-process setting | put it in `~/.bashrc` |
| `find -name *.conf` unquoted | shell expands the glob first | `-name '*.conf'` |
| `-perm 4000` | matches only mode exactly 4000 | `-perm -4000` |
