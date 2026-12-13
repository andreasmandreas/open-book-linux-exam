# Week 9 (extended): Advanced SSH, archiving and file transfer

SSH gives encrypted remote shells, command execution, file transfer and tunnels. This week covers key-based authentication, the agent and jump hosts, client configuration, port forwarding, hardening the SSH server, and moving data with tar and rsync.

Short version: [week-by-week/Week 09](../week-by-week/Week%2009%20-%20Advanced%20SSH%20archiving%20and%20file%20transfer.md)

---

## 1. SSH basics

```bash
ssh user@host                  # default user = your local username
ssh -p 2222 user@host          # non-default port
ssh host 'df -h | grep /home'  # run one command remotely, then exit
exit   or   Ctrl+D             # leave
ssh -v host                    # debug (-vv, -vvv for more)
ssh -G host                    # print the effective client config for host
```

Connection steps: TCP to port 22 → key exchange (encrypted channel) → **server authentication** (host key) → **user authentication** (public key, then password if allowed) → session.

---

## 2. The three kinds of keys

| Key | Where | Purpose |
| --- | --- | --- |
| **server host key** | `/etc/ssh/ssh_host_*_key` (+ `.pub`) on the server | proves the server's identity to clients |
| **user private key** | `~/.ssh/id_ed25519` on the client | proves you are you; never leaves your machine |
| **user public key** | `~/.ssh/authorized_keys` on the server | lets the server verify your private key |

Never share or commit private keys (including host keys). Permissions: `~/.ssh` 700, private keys and `authorized_keys` 600.

---

## 3. Key-based login, step by step

```bash
# 1. on the CLIENT: create a key pair
ssh-keygen -t ed25519 -C "andreas@laptop"
#   Enter → default file ~/.ssh/id_ed25519 (reusing the default name overwrites an existing key!)
#   passphrase: protects the private key file; empty = no passphrase

# 2. copy the public key to the server user's authorized_keys
ssh-copy-id user@server
#   or a specific key:  ssh-copy-id -i ~/.ssh/review3_key.pub user@server

# 3. test
ssh user@server            # no password prompt (maybe the key passphrase)
```

- `ssh-copy-id` logs in once with the password, creates `~/.ssh` if needed, **appends** the key and sets permissions.
- Run it **on the machine that has the key**, and name the **target** at the end. Don't use `sudo`, or root's keys and config are used.
- Key types: `ed25519` (modern, recommended), RSA (≥ 3072 bits). `ssh-keygen -t ed25519 -f ~/.ssh/review3_key -N ''` = custom name, no passphrase (non-interactive).
- Manual alternative: append the one-line `.pub` content to `~/.ssh/authorized_keys` on the server, then `chmod 700 ~/.ssh; chmod 600 ~/.ssh/authorized_keys`.

### Which keys does ssh offer?

Only the **default names** (`id_rsa`, `id_ecdsa`, `id_ed25519`, …) and keys loaded in the agent. A key named `review3_key` must be given with `-i ~/.ssh/review3_key` or `IdentityFile` in the config.

### "It still asks for a password": checklist

| Symptom / check | Cause |
| --- | --- |
| prompt says `Enter passphrase for key` | that's the key's passphrase, so the key works; use `ssh-agent` |
| `user@host's password:` | key not accepted, see below |
| `ssh -v`: no "Offering public key" line | key has a non-default name: use `-i` |
| "Offering public key", then password | server rejected it: wrong user, wrong permissions, wrong SELinux label (`restorecon -Rv ~/.ssh`), `PubkeyAuthentication no`, home dir on NFS without `use_nfs_home_dirs` |
| server side | `sudo journalctl -u sshd -n 20` (e.g. "bad ownership or modes") |

---

## 4. known_hosts and host key checking

On first contact, ssh shows the server's host key fingerprint and asks to trust it. It's then stored in `~/.ssh/known_hosts`. On later connections a **different** key causes a loud warning ("REMOTE HOST IDENTIFICATION HAS CHANGED"): either the server was reinstalled or recreated, or someone is intercepting the connection (man-in-the-middle).

```bash
ssh-keygen -R serverb            # remove the old entry after a legitimate change
ssh-keyscan serverb              # fetch a host key (verify it out-of-band!)
```

| `StrictHostKeyChecking` | New host | Changed key |
| --- | --- | --- |
| `yes` | refuse | refuse |
| `ask` (default) | prompt | refuse |
| `accept-new` | add automatically | refuse |
| `no` | add automatically | connect anyway (unsafe) |

`accept-new` is reasonable for automation. `HashKnownHosts yes` stores hostnames hashed (privacy) but makes manual edits harder.

---

## 5. ssh-agent and jump hosts

### ssh-agent

Keeps decrypted private keys in memory so you type a passphrase once per session.

```bash
eval "$(ssh-agent)"        # start; exports SSH_AUTH_SOCK and SSH_AGENT_PID
ssh-add                    # add default keys (asks the passphrase once)
ssh-add ~/.ssh/review3_key # add a non-default key
ssh-add -l                 # list loaded keys
ssh-add -D                 # remove all
```

**Agent forwarding** (`ssh -A host` or `ForwardAgent yes`) lets the remote host use your local agent to authenticate onward. Risk: root on that remote host can use your agent while you're connected. Use it only for trusted hosts, and prefer ProxyJump.

### Jump hosts (bastions)

```bash
ssh -J user@gateway user@internal-host
ssh -J gw1,gw2 target                    # chained jumps
```

With `-J`/`ProxyJump`, your client opens an SSH session **through** the gateway to the target. Authentication and encryption are end-to-end between you and the target; your key never sits on the gateway, and the gateway only relays encrypted traffic. This is safer than logging into the gateway and SSHing onward from there.

---

## 6. Client configuration: `~/.ssh/config`

Per-user config (`~/.ssh/config`, mode 600) overrides the system-wide `/etc/ssh/ssh_config` and `ssh_config.d/`. **First match wins** for each option, so put specific `Host` blocks before general ones (`Host *` last).

```text
Host jump
    HostName 10.13.76.67
    User andrmu

Host linuxadm
    HostName 192.168.42.126
    User andrmu
    Port 22
    IdentityFile ~/.ssh/id_ed25519
    IdentitiesOnly yes
    PreferredAuthentications publickey
    ProxyJump jump

Host old-router
    HostName 192.0.2.10
    HostKeyAlgorithms +ssh-rsa
    PubkeyAcceptedAlgorithms +ssh-rsa
    KexAlgorithms +diffie-hellman-group14-sha256

Host *
    ServerAliveInterval 60
```

Now `ssh linuxadm` connects through `jump` with the right user and key; `scp file linuxadm:` and `rsync … linuxadm:` use it too.

| Option | Meaning |
| --- | --- |
| `HostName` | real address (the `Host` name is just an alias) |
| `IdentityFile` | private key to offer |
| `IdentitiesOnly yes` | offer only that key (avoids "Too many authentication failures" with many agent keys) |
| `HostKeyAlgorithms` | algorithms accepted for the **server's** host key |
| `PubkeyAcceptedAlgorithms` | algorithms for **your** key (user authentication) |
| `KexAlgorithms` | key exchange algorithms |
| `+value` | add to the defaults (`-value` removes, `^value` puts first) |

**Legacy devices:** if an old router only speaks `ssh-rsa` (SHA-1) or old key exchange, enable those **only in its own `Host` block**, so every other connection keeps the secure defaults. `ssh -Q key`, `ssh -Q kex`, `ssh -Q cipher` list what your client supports.

**Don't put server options in client files.** `PermitRootLogin` in `/etc/ssh/ssh_config.d/` makes **every** `ssh` command on that machine fail with "Bad configuration option" (exit code 255).

---

## 7. Port forwarding (tunnels)

| Type | Listener opens on | Command | Traffic path |
| --- | --- | --- | --- |
| **Local** `-L` | your machine | `ssh -N -L 15432:db.internal:5432 user@bastion` | you:15432 → bastion → db.internal:5432 |
| **Remote** `-R` | the SSH server | `ssh -N -R 8080:localhost:3000 user@server` | server:8080 → back to you → your localhost:3000 |
| **Dynamic** `-D` | your machine (SOCKS proxy) | `ssh -N -D 1080 user@server` | apps using the proxy → server → any destination |

- `-N` = don't open a shell, only forward. `-f` = go to background.
- In `-L A:B:C`, B:C is resolved **from the SSH server's point of view**, so `localhost` there means the server itself.
- Typical use of `-L`: reach a database or web admin panel that only the bastion can reach. Then connect your client to `localhost:15432`.
- Remote forwards listen only on the server's loopback unless the server has `GatewayPorts yes`.

---

## 8. Hardening the SSH server

Configuration: `/etc/ssh/sshd_config` plus drop-ins in `/etc/ssh/sshd_config.d/*.conf`. On RHEL 9 the `Include` for drop-ins is at the **top** of the main file, and for each option the **first value read wins**, so drop-ins override the main file.

```text
# /etc/ssh/sshd_config.d/50-hardening.conf
PermitRootLogin no
PasswordAuthentication no
PubkeyAuthentication yes
PermitEmptyPasswords no
AllowGroups sshusers
ClientAliveInterval 300
ClientAliveCountMax 2
```

| Option | Why |
| --- | --- |
| `PermitRootLogin no` | bots guess passwords for "root"; admins should log in personally and use sudo (attributable) |
| `PasswordAuthentication no` | only keys: no password brute-forcing (set up and test keys first!) |
| `AllowUsers` / `AllowGroups` | whitelist who may log in at all |
| `ClientAliveInterval` + `CountMax` | drop dead or idle sessions |
| `MaxAuthTries` | attempts per connection |
| `Port 2222` | less log noise; also needs firewall **and** SELinux port changes (`semanage port -a -t ssh_port_t -p tcp 2222`) |
| `ListenAddress` | the server's **own** address to listen on, not a client filter (a network address like `192.168.42.0` stops sshd from starting) |

### Per-user rules: `Match`

```text
PasswordAuthentication no

Match User backup
    PasswordAuthentication yes
Match Address 192.168.42.0/24
    PermitRootLogin prohibit-password
```

Everything after a `Match` line applies only to matching connections until the next `Match`, so `Match` blocks go at the **end** of a file.

### Safe procedure (don't lock yourself out)

1. Keep your current session open; open a second one for testing.
2. Edit the drop-in file.
3. `sudo sshd -t`: syntax check (no output = OK).
4. `sudo systemctl reload sshd` (existing sessions survive).
5. Test a **new** login from another terminal.
6. `sudo sshd -T | grep -Ei 'permitroot|passwordauth|allow'`: effective settings including drop-ins. Use `-C user=x,host=y,addr=z` to evaluate `Match` blocks.

### Blocking logins in other ways

| Method | Effect |
| --- | --- |
| user shell `/sbin/nologin` | that user can't get a shell |
| file `/etc/nologin` | all non-root logins refused (its text is shown); existing sessions stay |
| `DenyUsers` / `AllowUsers` | SSH-specific |
| Fail2Ban | bans IPs after repeated failures (reads logs, adds firewall rules) |
| 2FA via PAM | key + one-time code |

---

## 9. Archiving and compression

A **tar archive** bundles many files and directories (with permissions, owners, timestamps) into one file. **Compression** makes it smaller. They're separate steps that tar can combine.

```bash
tar -cvf etc.tar /etc              # create (c), verbose (v), file name (f)
tar -czvf etc.tar.gz /etc          # + gzip (z)
tar -cjvf etc.tar.bz2 /etc         # + bzip2 (j)
tar -cJvf etc.tar.xz /etc          # + xz (J)
tar -caf etc.tar.xz /etc           # a = choose compression from the suffix
tar -tzf etc.tar.gz                # list (t) contents
tar -xzf etc.tar.gz -C /tmp/restore     # extract (x) into a directory
tar -xzf etc.tar.gz etc/hosts      # extract one file (path as stored in the archive)
tar -cpzf a.tgz --xattrs --selinux --acls dir   # keep extended attributes, contexts, ACLs
```

| Compression | Speed | Size | Availability |
| --- | --- | --- | --- |
| gzip | fastest | largest | everywhere |
| bzip2 | slower | smaller | common |
| xz | slowest | smallest | common on Linux |

- tar removes the leading `/` from stored paths ("Removing leading `/' from member names"), so extracting can't overwrite absolute system paths by accident; files land relative to the current directory or `-C`.
- To store paths starting at a directory's name: `tar -czf backup.tgz -C /home student` → entries `student/...`.
- Don't write the archive **inside** the directory you're archiving.
- Bundling alone speeds up transfers of many small files (one stream instead of per-file overhead). Already compressed data (images, videos, `.gz`) barely shrinks.
- Single files: `gzip file` / `gunzip file.gz`, `bzip2`/`bunzip2`, `xz`/`unxz`.
- Beware **zip bombs**: tiny archives that expand to gigabytes of zeros. Check sizes before extracting untrusted archives.

---

## 10. Copy, move, links

| Operation | What happens |
| --- | --- |
| `mv` within one filesystem | rename: same inode, instant, keeps everything (incl. SELinux label) |
| `mv` across filesystems | copy + delete |
| `cp` | new file and inode: new owner (the copier), default label of the destination |
| `cp -a` | archive mode: recursive, keeps mode, ownership, timestamps, symlinks, hard links within the copy, xattrs/SELinux context |

Plain `cp` **follows symlinks** (copies the target's content) and turns hard links into separate files.

---

## 11. Copying between hosts

Remote paths are `[user@]host:path`. A relative path starts in the remote user's home: `server:docs/` = `~/docs/` there.

### sftp

```bash
sftp user@server
sftp> ls / cd / lcd (local cd)
sftp> put localfile          # upload
sftp> get remotefile         # download
sftp> exit
```

### scp

`scp file user@server:/tmp/` works like `cp`, but is **discouraged** (legacy protocol, CVE-2020-15778); newer OpenSSH versions use SFTP underneath. Prefer `rsync` or `sftp`.

### rsync

```bash
rsync -av src/ user@server:/backup/src/        # copy the CONTENTS of src
rsync -av src  user@server:/backup/            # creates /backup/src
rsync -avn --delete src/ server:/mirror/       # -n dry run first!
rsync -aHAX --delete src/ server:/mirror/      # + hard links, ACLs, xattrs/SELinux
rsync -avz src/ server:dst/                    # compress over slow links
rsync -av -e 'ssh -p 2222 -i ~/.ssh/key' src/ server:dst/
```

| Option | Meaning |
| --- | --- |
| `-a` | archive: recursive + permissions, times, symlinks, owner/group (owner needs root on the target) |
| `-v` / `-n` | verbose / dry run |
| `-z` | compression in transit (useless for already compressed data) |
| `-H -A -X` | hard links, ACLs, extended attributes (SELinux) |
| `--delete` | remove files on the target that no longer exist in the source (mirror) |
| `--progress` / `-P` | progress (+ resume partial files) |

**The trailing slash rule:** `src/` = "the contents of src"; `src` = "the directory src itself". Tab completion adds the slash automatically, so check before pressing Enter. rsync only transfers differences, so repeated runs are fast.

---

## 12. Scenario (review lab): keys between two servers

Task: on serverb, as student, create a key pair `review3_key` without passphrase so student on serverb can log in to servera without a password.

```bash
ssh student@serverb
ssh-keygen -t ed25519 -f ~/.ssh/review3_key -N ''
ssh-copy-id -i ~/.ssh/review3_key.pub student@servera
ssh -i ~/.ssh/review3_key -o BatchMode=yes student@servera hostname   # servera…, no prompt
```

The key is created on the machine you connect **from** and installed on the machine you connect **to**. A grader typically runs that last command on serverb.

---

## 13. Common mistakes

| Mistake | Fix |
| --- | --- |
| server options in `/etc/ssh/ssh_config.d/` | they belong in `sshd_config.d/` |
| `sudo ssh-copy-id` | run as the user who owns the key |
| key path `/home/student/id_rsa.pub` | it's in `~/.ssh/` |
| forgot `-i` for a custom key name | `-i` or `IdentityFile` |
| `PasswordAuthentication no` before keys work | test key login first, keep a session open |
| `PermitRootLogin no` in a graded RH lab | graders log in as root, so undo it or `lab finish` afterwards |
| `rsync src dst` vs `src/ dst` | check the trailing slash |
