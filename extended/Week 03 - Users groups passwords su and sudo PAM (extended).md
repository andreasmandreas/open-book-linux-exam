# Week 3 (extended): Users, groups, passwords, su/sudo, PAM

Every process and every file belongs to a user (UID) and a group (GID). The kernel only works with these numbers; names are a convenience stored in `/etc/passwd` and `/etc/group`. Admin work means creating and restricting accounts and controlling who may become root.

Short version: [week-by-week/Week 03](../week-by-week/Week%2003%20-%20Users%20groups%20passwords%20su%20and%20sudo%20PAM.md)

---

## 1. Account types

| Type | UID | Purpose | Typical shell / home |
| --- | --- | --- | --- |
| root (superuser) | 0 | unrestricted administration | `/bin/bash`, `/root` |
| system / service accounts | 1–999 (1–200 static, 201–999 dynamic) | run daemons with minimal rights (`apache`, `chrony`, `sshd`) | `/sbin/nologin`, `/var/...` or `/` |
| regular users | 1000+ | people | `/bin/bash`, `/home/name` |

- **Least privilege / privilege separation:** each service runs as its own unprivileged user, so a compromised web server can't read the database's files.
- Admins should log in as themselves and escalate with `sudo` when needed. Actions are then logged per person, and a typo isn't automatically run as root.
- Ranges come from `/etc/login.defs` (`UID_MIN 1000`, `SYS_UID_MAX 999`).

How to recognise a service account: UID < 1000, shell `/sbin/nologin` (or `/bin/false`), home under `/var` or `/srv` or `/`, usually no password (`!!` or `*` in shadow).

---

## 2. The account files

### 2.1 `/etc/passwd` (world-readable)

```text
alice:x:1001:1001:Alice Smith:/home/alice:/bin/bash
  1   2   3    4       5          6          7
```

1 username · 2 password placeholder (`x` = hash is in shadow) · 3 UID · 4 primary GID · 5 GECOS/comment · 6 home directory · 7 login shell.

### 2.2 `/etc/shadow` (root only)

```text
alice:$6$Rk3…$Yt7…:20435:0:90:7:14:20819:
  1        2        3   4  5  6  7    8
```

1 user · 2 password hash (`!` or `!!` prefix = locked/no password) · 3 last change (days since 1970-01-01) · 4 min days between changes · 5 max days (expiry) · 6 warning days · 7 inactive days after expiry · 8 account expiry date (days since 1970).

**Hash format `$id$salt$hash`:** `$6$` = SHA-512 (RHEL default), `$5$` SHA-256, `$1$` MD5 (obsolete), `$y$` yescrypt (newer distros). The **salt** is random per password, so two users with the same password get different hashes, and precomputed tables don't work.

**How login checks a password:** read the salt from shadow → hash salt + typed password → compare with the stored hash. The plaintext is never stored. Hashes moved from `passwd` to `shadow` because `passwd` must stay readable by everyone (programs map UID → name), and readable hashes can be brute-forced offline.

### 2.3 `/etc/group` and `/etc/gshadow`

```text
wheel:x:10:alice,bob
 1    2  3   4
```

1 group name · 2 placeholder · 3 GID · 4 **supplementary** members (comma-separated). A user's **primary** group is *not* listed here; it's field 4 of `/etc/passwd`.

Read them safely with `getent passwd alice`, `getent group wheel` (works for local *and* network/LDAP accounts).

---

## 3. Primary vs supplementary groups

| | Primary group | Supplementary groups |
| --- | --- | --- |
| How many | exactly one | zero or more |
| Stored in | `/etc/passwd` field 4 | `/etc/group` member list |
| Effect | group owner of **new files** you create | extra access to files owned by those groups |
| Default on RHEL | a private group with the user's name ("user private group") | none |
| Set with | `useradd -g`, `usermod -g` | `useradd -G`, `usermod -aG` |

`newgrp devs` starts a new shell whose primary group is `devs` (you must be a member), useful to create files with that group without logging out. Group changes made by `usermod` apply at the **next login**; check with `id user` (reads the files) rather than `id` alone (shows your current process).

---

## 4. Creating and managing accounts, step by step

### 4.1 Create a user

```bash
sudo useradd -u 2001 -G wheel,devs -c "Amy Admin" -s /bin/bash amy
sudo passwd amy                          # interactive
echo 'amy:Secret123' | sudo chpasswd     # non-interactive
id amy                                   # uid=2001(amy) gid=2001(amy) groups=2001(amy),10(wheel),…
getent passwd amy
```

`useradd` options: `-u` UID, `-g` primary group (must exist), `-G` supplementary groups, `-c` comment, `-d` home, `-m`/`-M` create/don't create home (RHEL creates it by default), `-s` shell, `-e YYYY-MM-DD` account expiry, `-r` system account. The home directory is filled from `/etc/skel/`.

`useradd -p` expects an **already hashed** password. A plain password there is stored as-is and login fails, so use `passwd` or `chpasswd`, or `-p "$(openssl passwd -6 'pw')"`.

### 4.2 Modify

```bash
sudo usermod -aG devs alice     # ADD to group devs; without -a all other supplementary groups are removed!
sudo usermod -g devs alice      # change primary group
sudo usermod -s /sbin/nologin svc   # block interactive login
sudo usermod -L alice / -U alice    # lock / unlock password (adds/removes "!" in shadow)
sudo usermod -l newname oldname     # rename (home directory isn't renamed, see -d -m)
sudo gpasswd -d alice devs          # remove alice from one group
```

### 4.3 Groups

```bash
sudo groupadd -g 4000 auditors
sudo groupmod -n auditors2 auditors      # rename
sudo groupdel auditors2                  # fails if it's someone's primary group
```

### 4.4 Delete a user

```bash
sudo userdel olduser        # removes passwd/shadow/group entries only
sudo userdel -r olduser     # also home directory and mail spool
sudo find / -nouser 2>/dev/null    # files left behind elsewhere (shown by UID now)
```

Files outside the home directory remain, owned by a bare UID. If a new user later gets that UID, they own those files, so clean up or reassign (`find / -user OLD -exec chown NEW {} +` before deleting).

---

## 5. Password aging (`chage`)

```bash
sudo chage -l amy                    # show current policy
sudo chage -M 90 -m 1 -W 7 -I 14 amy # max 90 days, min 1, warn 7 days before, 14 inactive days after expiry
sudo chage -E 2027-06-30 ben         # account expires on this date
sudo chage -E -1 ben                 # remove account expiry
sudo chage -d 0 amy                  # force password change at next login
```

| Concept | Meaning |
| --- | --- |
| **password expiry** (`-M`) | after N days the user must set a new password at login |
| **inactive period** (`-I`) | days after expiry during which a change is still possible; then the account is locked |
| **account expiry** (`-E`) | account disabled on a date, whatever the password state |

Defaults for new users: `PASS_MAX_DAYS`, `PASS_MIN_DAYS`, `PASS_WARN_AGE` in `/etc/login.defs`. Current NIST guidance advises **against** forced periodic changes (people choose weaker, predictable passwords). Better: long passwords, MFA, central identity (LDAP/FreeIPA + Kerberos), SSH keys, secret managers like HashiCorp Vault.

---

## 6. Restricting logins

| Method | Scope | Notes |
| --- | --- | --- |
| `usermod -L user` / `passwd -l` | one user, password logins | SSH **key** logins may still work |
| `usermod -s /sbin/nologin user` | one user, interactive shells | prints "This account is currently not available" |
| `chage -E 0 user` | one user, everything | account expired |
| file `/etc/nologin` | all non-root users | its text is shown; existing sessions stay |
| `AllowUsers` / `DenyUsers` in sshd | SSH only | week 9 |

---

## 7. Who is logged in

| Command | Shows |
| --- | --- |
| `whoami` | effective user of this shell |
| `id [user]` | UID, GID, groups (and SELinux context with `-Z`) |
| `who` | logged-in sessions |
| `w` | sessions + what each runs + load average |
| `last [user]` | login history (`/var/log/wtmp`) |
| `lastb` | failed logins (`/var/log/btmp`, needs root) |
| `lastlog` | last login per account |

---

## 8. Becoming another user: `su` vs `sudo`

| | `su` | `sudo` |
| --- | --- | --- |
| Password asked | the **target** user's (root's) | **your own** |
| Granularity | whole shell as that user | per command, controlled by policy |
| Audit trail | "someone became root" | each command logged with who ran it |
| Needs | knowing root's password | a sudoers rule |

```bash
su alice        # non-login shell: keeps much of your environment, stays in your directory
su - alice      # login shell: alice's environment, home directory, profile files
su -            # root login shell
sudo cmd        # run one command as root
sudo -u alice cmd   # as another user
sudo -i         # root login shell via sudo
sudo -l         # what am I allowed to do?
```

Use `su -` (with the dash) when you need a "clean" environment, e.g. to test a user's `umask` or `PATH` exactly as at login.

---

## 9. sudoers

### 9.1 Editing safely

Always use `visudo`. It locks the file and **checks the syntax before saving**; one typo in a directly edited `/etc/sudoers` can break `sudo` for everyone. Prefer drop-in files:

```bash
sudo visudo -f /etc/sudoers.d/auditors
sudo visudo -c                 # check all files
```

Files in `/etc/sudoers.d/` are read in lexical order. Their names must not contain `.` or end in `~`, or they're ignored.

### 9.2 Rule syntax

```text
WHO     WHERE=(AS_USER:AS_GROUP)   [TAG:] COMMANDS
%wheel  ALL=(ALL:ALL)              ALL
alice   ALL=(root)                 /usr/bin/systemctl restart httpd
%auditors ALL=(root)               NOPASSWD: /usr/bin/journalctl
bob     ALL=(ALL)                  ALL, !/usr/bin/su
```

- `%name` = a group; without `%` = a user.
- Commands need **full paths** (`which journalctl`). A command without arguments allows any arguments; `cmd ""` allows none.
- On RHEL, the `wheel` group already has full sudo (`%wheel ALL=(ALL) ALL`), so `usermod -aG wheel user` is the standard way to make an admin.

### 9.3 How rules combine

- Rules **add up**: if any rule allows a command, it's allowed. You can't take away a right granted by another rule just by writing a later rule.
- For conflicting **tags** (`PASSWD`/`NOPASSWD`) on the same command, the **last matching** rule wins.
- `NOPASSWD` only skips sudo's password prompt. It has nothing to do with SSH or login authentication.

**Step by step: let group `auditors` read logs as root without a password**

```bash
which journalctl                     # /usr/bin/journalctl
sudo visudo -f /etc/sudoers.d/auditors
#   %auditors ALL=(root) NOPASSWD: /usr/bin/journalctl
sudo visudo -c
sudo -l -U amy                       # verify as root: lists the rule
su - amy -c 'sudo journalctl -n 3'   # test: no password prompt
```

---

## 10. PAM (Pluggable Authentication Modules)

PAM separates *how* users are authenticated from the programs that need authentication. `login`, `sshd`, `sudo`, `su`, `passwd` and the GUI login all call PAM, and PAM runs a configurable **stack of modules** from `/etc/pam.d/<service>`.

```text
# /etc/pam.d/sshd (excerpt)
auth       substack     password-auth
account    required     pam_nologin.so
session    required     pam_selinux.so open
```

| Module type | Decides |
| --- | --- |
| `auth` | is the user who they claim to be (password, OTP, smart card) |
| `account` | may they log in now (expired? `/etc/nologin`? time of day?) |
| `password` | rules for changing passwords (quality, history) |
| `session` | setup/teardown at login (limits, home directory, SELinux context) |

What PAM makes possible without changing programs: password + OTP (2FA), fingerprint or smart card login, lock after N failures (`pam_faillock`), password quality (`pam_pwquality`, `/etc/security/pwquality.conf`), login time restrictions, creating home directories on first login. On RHEL, change the common stacks with `authselect` rather than editing the files by hand.

---

## 11. Scenario: investigate and remove a suspicious account

1. **Lock first, investigate second:** `sudo usermod -L -s /sbin/nologin suspect` (stops new logins, keeps evidence).
2. Identity: `id suspect`, `getent passwd suspect` (UID 0 would be a backdoor root!), `sudo chage -l suspect`.
3. Privileges: `groups suspect` (wheel?), `sudo -l -U suspect`, `sudo grep -r suspect /etc/sudoers /etc/sudoers.d/`.
4. Activity: `ps -u suspect` (running processes), `last suspect`, `sudo lastb | grep suspect`, `sudo journalctl _UID=$(id -u suspect)`.
5. Persistence: `sudo crontab -l -u suspect`, `sudo ls -la ~suspect/.ssh/` (authorized_keys!), `systemctl --user` units.
6. Files: `sudo find / -user suspect 2>/dev/null`.
7. Remove: `sudo pkill -KILL -u suspect`, `sudo userdel -r suspect`, `sudo groupdel suspect` (if a leftover group exists), remove its sudoers rules.
8. Verify: `getent passwd suspect`, `getent group suspect`, `ls /home`.

---

## 12. Common mistakes

| Mistake | Fix |
| --- | --- |
| `usermod -G grp user` without `-a` | removes the user from all other groups; always `-aG` |
| `useradd -p plaintext` | use `passwd` / `chpasswd` |
| editing `/etc/sudoers` with vim | `visudo` |
| sudoers command without full path | `which cmd` |
| group change "not working" | log out and in, or `newgrp`, or check with `id user` |
| `userdel` without `-r` | home dir remains |
