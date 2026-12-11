# Week 9 — Advanced SSH, archiving and file transfer

SSH client config and the agent make multi-hop access convenient and safe; sshd hardening limits who can log in; tar and rsync move data efficiently.

## SSH client basics

- `ssh user@host` (default user = local username), `ssh host 'cmd | grep x'` runs one command and exits. `exit` or Ctrl+D to leave.
- Debug with `ssh -v` (up to `-vvv`); `ssh -G host` prints the effective config.
- Keys: `ssh-keygen -t ed25519 -C "comment"` (RSA needs ≥ 3072 bits; reusing the default name overwrites the old key). Install with `ssh-copy-id user@host` (appends to `~/.ssh/authorized_keys`).
- User public key: stored on the server in `authorized_keys`. User private key: stays on the client, proves ownership. Server host key (`/etc/ssh/ssh_host_*_key`): proves the server's identity; never commit or share it.

## known\_hosts and host key checking

- `~/.ssh/known_hosts` stores host keys seen before, so later connections detect impostors. A changed key is expected after reinstall or rebuild, otherwise it may be a man-in-the-middle. Remove an old entry with `ssh-keygen -R host`.
- `StrictHostKeyChecking`: `yes` = refuse unknown or changed keys; `ask` (default) = prompt for new, refuse changed; `no`/`accept-new` = add automatically (CI pipelines). `HashKnownHosts` hides hostnames but makes manual edits harder.

## ssh-agent and jump hosts

- The agent keeps decrypted private keys in memory so the passphrase is typed once. Start with `eval $(ssh-agent)` (exports `SSH_AUTH_SOCK` and `SSH_AGENT_PID`), add keys with `ssh-add [file]` (non-standard names must be added explicitly), list with `ssh-add -l`.
- Agent forwarding (`ssh -A`) lets the remote host ask your agent to sign; root on that host can use your agent while you are connected.
- Jump: `ssh -J user@gateway user@target` or `ProxyJump gateway` in config. The key stays local and the session to the target is end-to-end encrypted; the gateway only relays. ProxyJumps can chain.

## Client config (`~/.ssh/config` per user, `/etc/ssh/ssh_config` system-wide)

```text
Host jump
    HostName 10.13.76.67
    User andrmu

Host linuxadm
    HostName 192.168.42.126
    User andrmu
    Port 22
    IdentityFile ~/.ssh/id_ed25519      # private key to offer
    PreferredAuthentications publickey
    ProxyJump jump

Host old-router                          # legacy device only
    HostName 192.0.2.10
    HostKeyAlgorithms +ssh-rsa           # server authentication
    PubkeyAcceptedAlgorithms +ssh-rsa    # user authentication
    KexAlgorithms +diffie-hellman-group14-sha256  # key exchange
```

`+` appends to the defaults. Scope weak legacy algorithms to one `Host` so everything else keeps modern defaults. List supported values with `ssh -Q key`, `ssh -Q kex`.

## Port forwarding (`-N` = no shell)

| Option | Listener on | Example | Path |
| --- | --- | --- | --- |
| `-L` local | your machine | `ssh -N -L 15432:db.internal:5432 user@server` | you:15432 → server → db.internal:5432 |
| `-R` remote | SSH server | `ssh -N -R 8080:localhost:3000 user@server` | server:8080 → you → localhost:3000 |
| `-D` dynamic | your machine | `ssh -D 1080 server` | SOCKS proxy; each connection picks its destination |

Local forwarding reaches services the server can reach but you cannot (e.g. a database behind a bastion).

## sshd hardening (`/etc/ssh/sshd_config` + `/etc/ssh/sshd_config.d/*.conf`)

- `PermitRootLogin no` (bots target "root"; admins use sudo so actions stay attributable), `PermitEmptyPasswords no`, `PasswordAuthentication no` when keys are used, `AllowUsers alice rocky`, `AllowGroups sshusers`, `ClientAliveInterval`/`ClientAliveCountMax` (idle timeout), protocol 2 is the only one today. `Port 2222` needs firewall + SELinux changes too.
- `ListenAddress` is the server's own address, not a client filter; binding to a network address (e.g. `192.168.42.0`) stops sshd starting.
- `/sbin/nologin` as a user's shell blocks that one account. The file `/etc/nologin` blocks all non-root logins (shows its text), existing sessions stay.
- Extras: Fail2Ban (bans IPs after failed attempts), 2FA via PAM.
- Safe workflow: keep the current session open → `sudo sshd -t` (syntax) → `sudo systemctl reload sshd` → test from a second terminal → `sudo sshd -T` (effective config incl. drop-ins).

## Archiving and compression

- `tar -cvf a.tar dir` create, `-tf` list, `-xf` extract (`-p` keep permissions, `-C dir` target), `--xattrs --selinux` keep extended attributes/contexts. Compression: `-z` gzip (`.tar.gz`, fastest, everywhere), `-j` bzip2 (smaller), `-J` xz (best ratio), `-a` from suffix.
- tar strips the leading `/` so extraction cannot overwrite absolute paths. Do not write the archive inside the directory being archived.
- A `.tar` only bundles; compression shrinks. Bundling alone speeds transfers by removing per-file overhead (one continuous stream). Single files: `gzip`/`gunzip`, `bzip2`/`bunzip2`, `xz`/`unxz`. Beware zip bombs (10 MB → 10 GB of zeros).

## Copy vs move, links

- Copy creates a new inode. Move within one filesystem just relinks the name (same inode, fast). Across filesystems a move is copy + delete.
- Plain `cp` follows symlinks (copies target content) and breaks hard-link relationships. `cp -a` keeps symlinks as links, preserves hard links within one operation, plus mode, ownership, timestamps and SELinux context.

## Moving files between hosts (`[user@]host:/path`, relative paths start in `$HOME`)

- `sftp user@host` then `put` / `get`. `scp` works like `cp` but is discouraged (CVE-2020-15778).
- `rsync -av src/ host:/dst/`: `-n` dry run, `-a` archive (recursive, perms, times, links), `-H` hard links, `-A` ACLs, `-X` xattrs/SELinux, `-z` compression, `--delete` mirror. Trailing slash on the source copies its contents; without it the directory itself is created inside the destination. Tab completion adds the slash.
- Compression (`-z`) does little for already-compressed data and only costs CPU.
