# Week 4 — Files, permissions, special bits, umask, ACLs, find

Access to a file is decided by its owner, group and mode bits, optionally extended by an ACL; new files get their mode from 666/777 minus the umask.

## File types (first character of `ls -l`)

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

## Filesystem hierarchy (FHS)

- `/etc` config, `/home` users, `/root` root's home, `/usr` installed software (`/usr/bin`, `/usr/sbin`, `/usr/local`), `/var` persistent changing data (logs, caches, spools), `/tmp` and `/var/tmp` temp, `/run` runtime data since boot (tmpfs, wiped on reboot), `/dev` devices (`/dev/shm` is tmpfs), `/proc` and `/sys` virtual kernel interfaces, `/boot` boot files.
- On Rocky, `/bin` and `/sbin` are symlinks into `/usr`. Disks are mounted into the single tree; there are no drive letters.

## Inodes and links

- An inode stores all metadata except the name: type, mode, owner, size, timestamps, link count and pointers to data blocks. A directory is a list of name → inode entries.
- The inode count is fixed when the filesystem is made, so you can run out of inodes with free space left (`df -i`). Default block size is about 4 KiB.
- Hard link (`ln a b`): another name for the same inode; same filesystem only; data lives until the last link is removed.
- Symlink (`ln -s target link`): a small file holding a path; can cross filesystems and point at directories; breaks if the target is removed.
- `mv` within one filesystem only renames (inode unchanged, fast). Across filesystems it copies then deletes.

## Permissions

| Bit | Regular file | Directory |
| --- | --- | --- |
| `r` (4) | read contents | list names |
| `w` (2) | modify contents | create, delete, rename entries |
| `x` (1) | execute | traverse / `cd` into / access entries by name |

- The kernel checks in order and stops at the first match: owner (UID) → group (process in owning group) → other. Most specific wins, so an owner with `r--` cannot write even if "other" has `rw-`.
- `chmod u=rw,g=r,o= f` or `chmod 640 f`; `chmod -R`; `chown alice:research f`; `chgrp research f`; `chown --from=old new f`.
- Conversions: `rwxr-xr--` = 754, `755` = `rwxr-xr-x`, `640` = `rw-r-----`.

## Special bits

| Bit | Octal | Symbolic | On a file | On a directory | Shown as |
| --- | --- | --- | --- | --- | --- |
| setuid | 4 | `u+s` | runs with the file owner's identity (e.g. `passwd`, `sudo`) | no effect | `rws` in user part |
| setgid | 2 | `g+s` | runs with the file's group | new entries inherit the directory's group | `rws` in group part |
| sticky | 1 | `o+t` | no effect | only the file owner (or dir owner/root) can delete or rename | `rwt` in other part (`/tmp`) |

- Example: `chmod 2770 /srv/shared` = collaborative group directory. Capital `S`/`T` means the bit is set without `x`.
- Changing a directory's group alone does not make new files inherit it; new files get the creating process's primary group unless setgid is set.

## umask

- New files start from 666, directories from 777; umask bits are removed. `umask 022` → 644 / 755. `umask 027` → 640 / 750. `umask 007` → 660 / 770.
- The umask is per process and inherited by children. `umask 027` in a shell only lasts for that shell. To persist it, put it in `~/.bashrc` or `~/.bash_profile` and verify in a fresh login shell (`su - user`).

## ACLs

- Add named users and groups beyond owner/group/other: `setfacl -m u:grace:r file`, `setfacl -m g:reviewers:rx dir`, `setfacl -x u:grace file` (remove entry), `setfacl -b file` (remove all), `getfacl file`. A `+` after the mode in `ls -l` means an ACL is present.
- The mask (`setfacl -m m::rx`) caps the effective permissions of named users, named groups and the owning group (not the owner or other). `getfacl` shows `#effective:` when the mask cuts an entry.
- Default ACL (`setfacl -d -m u:alice:rx dir`) on a directory is inherited by new children; existing files are unchanged. The access ACL controls the directory itself.
- Evaluation order: owner → named user ACL → owning group / named group ACLs (union) → other.
- Use ACLs when owner/group/other cannot express the policy (one extra user). A group plus a setgid directory is usually simpler.

## find and locate

- `find PATH TESTS ACTIONS` walks the tree live: `-name`, `-iname`, `-type f|d|l`, `-user`, `-group`, `-nouser`, `-size +10M`, `-mtime -7`, `-maxdepth N`, `!`/`-not`, `-o`, `-a`; actions `-print`, `-delete`, `-exec cmd {} \;`.
- `-perm 0644` exact mode; `-perm -g=w` (or `-0020`) all listed bits set; `-perm /111` any of the bits set. `-perm -4100` = setuid and owner-execute. `-perm -1000` = sticky.
- Skip subtrees with `-prune`, then add `-print`: `find /var \( -path /var/log -o -path /var/cache \) -prune -o -type f -perm /111 -print`.
- `locate` queries a database built by `updatedb`, so it is fast but can be stale and ignores live permission checks.
