# Week 3 — Users, groups, passwords, su/sudo, PAM

Every process and file belongs to a user (UID) and group (GID); the kernel only cares about the numbers, names are for humans.

## Users and UID ranges

| UID | Meaning |
| --- | --- |
| 0 | root, the superuser, full access |
| 1–200 | System accounts statically assigned to system processes |
| 201–999 | System accounts assigned dynamically to daemons that own no files |
| 1000+ | Regular users (`useradd` takes the first free UID ≥ 1000 unless `-u`) |

- Three account types: superuser, system (service) accounts, regular users. Services get their own unprivileged account for least privilege and privilege separation. Clues for a service account: UID < 1000, shell `/sbin/nologin`, home under `/var` or `/srv`.
- Best practice: log in as a normal user and escalate only when needed, so actions are attributable.

## Account files

| File | Contents | Readable by |
| --- | --- | --- |
| `/etc/passwd` | name:x:UID:GID:GECOS:home:shell | everyone |
| `/etc/shadow` | name:hash:last change:min:max:warn:inactive:expire | root only |
| `/etc/group` | group:x:GID:member list | everyone |

- Password hashes moved from `/etc/passwd` to `/etc/shadow` because passwd must be world-readable.
- Hash format `$6$salt$hash`: `6` = SHA-512 (RHEL 9 default), `5` = SHA-256, `1` = MD5. Login re-hashes salt + typed password and compares, so the plaintext is never stored.

## Groups

- Primary group: exactly one per user (stored in `/etc/passwd`), assigned to new files. Each user gets a private group by default.
- Supplementary groups: listed in `/etc/group`, give extra shared access (role-based). `newgrp grp` temporarily switches the primary group.
- Inspect with `id user`, `groups user`.

## Management commands

- `useradd`, `usermod -aG wheel alice` (append to supplementary group; without `-a` the list is replaced), `userdel` (removes passwd/shadow entries), `userdel -r` (also home dir and mail spool).
- `groupadd`, `groupmod`, `groupdel`. After `userdel`, check for leftover files elsewhere: `find / -user NAME` or `find / -nouser`.
- `passwd`, `chage -l user` (show aging), `chage -M 90 -W 7 -I 14 -E 2027-01-01 user`.
- Password expiry forces a change after max days; the inactive period then locks it. Account expiry (`-E`) disables the account on a date regardless of password. Modern guidance (NIST) advises against forced periodic changes. Better than local passwords: LDAP + Kerberos, SSH keys, MFA on SSO, HashiCorp Vault.
- Restricting access: lock (`usermod -L`, `passwd -l`), shell `/sbin/nologin`, `/etc/nologin` file (blocks all non-root logins).

## Sessions

- `whoami` (effective user), `who` (who is logged in), `w` (logged in + what they run + load), `last` (login history from `/var/log/wtmp`), `lastb` (failed logins, `/var/log/btmp`, needs root).

## Becoming another user

|  | `su` | `sudo` |
| --- | --- | --- |
| Password asked | target user's | your own |
| Scope | whole shell | single command (`sudo -i` for root shell) |
| Control | none per command | fine-grained policy in sudoers, logged |

- `su alice` = non-login shell, keeps the current environment. `su - alice` = login shell, fresh environment from alice's profile. `su -` = root login shell.

## sudoers

- Edit with `visudo`: it locks the file and syntax-checks before saving (a broken sudoers breaks all sudo). Drop-ins go in `/etc/sudoers.d/`, processed in lexical order.
- Syntax `%wheel ALL=(ALL:ALL) ALL`: `%` = group; hosts = (run-as users:run-as groups) commands.
- Rules accumulate privileges. With conflicting tags (`PASSWD`/`NOPASSWD`) the last matching rule wins, so ordering cannot remove a permission granted earlier.
- `NOPASSWD` only skips the sudo password; it does not affect SSH login authentication. `sudo -l` shows a user's effective rights.

## PAM (Pluggable Authentication Modules)

- Framework that separates authentication policy from applications; SSH, sudo and graphical login reuse the same modules.
- Lets admins combine checks (password + OTP), add methods (fingerprint, smart card), lock after failures, restrict login times and set up sessions without rewriting programs.

## Homework: investigating a suspicious account

Collect evidence before removing: lock it first, then check `id`, `/etc/passwd` entry (UID, home, shell), groups (e.g. wheel = sudo), `sudo -l -U name`, running processes (`ps -u name`), `last name`, home contents, files owned elsewhere. Remove with `userdel -r` and `groupdel`, then verify with `grep name /etc/passwd /etc/group` and `ls` on the home path.
