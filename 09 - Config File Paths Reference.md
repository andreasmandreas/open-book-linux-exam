# Config File Paths Reference (RHEL 9 / Rocky)

Default locations of configuration files, data and logs for every course topic (weeks 2–15). Paths are for RHEL 9; Rocky 10 differences are noted where known.

## Finding config files yourself

```bash
rpm -qc PACKAGE              # all config files of a package, e.g. rpm -qc chrony
rpm -qf /path/to/file        # which package owns a file
rpm -qd PACKAGE              # its documentation and man pages
man 5 FILE                   # file formats are in section 5: man 5 crontab, man 5 sshd_config
systemctl cat NAME           # unit file + drop-ins actually used
systemd-analyze cat-config systemd/journald.conf   # systemd config + all drop-ins in order
man 7 hier                   # what each standard directory is for
```

General rules:
- `/etc/...` = **your** configuration (kept on package updates). `/usr/lib/...` = package defaults (don't edit; override in `/etc`).
- `NAME.d/` directories (`sudoers.d`, `sshd_config.d`, `rsyslog.d`, `conf.d` …) take **drop-in files**: add your own file there instead of editing the main one.
- After editing: reload/restart the service, and use the syntax checker if one exists (`visudo -c`, `sshd -t`, `rsyslogd -N1`, `apachectl configtest`, `findmnt --verify`).

---

## Week 2: Shell, environment, man, Vim

| Path | Purpose |
| --- | --- |
| `/etc/profile`, `/etc/profile.d/*.sh` | system-wide settings for **login** shells |
| `/etc/bashrc` | system-wide settings for interactive bash shells |
| `~/.bash_profile` | user's login-shell settings (sources `~/.bashrc`) |
| `~/.bashrc` | user's interactive-shell settings: aliases, functions, prompt |
| `~/.bash_logout` | runs when a login shell exits |
| `~/.bash_history` | command history (`HISTFILE`) |
| `/etc/skel/` | template files copied into new users' homes |
| `/etc/environment` | simple `VAR=value` environment for all sessions (read by PAM) |
| `/etc/shells` | list of valid login shells |
| `/etc/vimrc`, `~/.vimrc` | Vim settings (system / user) |
| `/etc/man_db.conf` | man page search paths |
| `/usr/share/man/` | man pages |

## Week 3: Users, groups, sudo, PAM

| Path | Purpose |
| --- | --- |
| `/etc/passwd` | accounts: name, UID, GID, home, shell (readable by all) |
| `/etc/shadow` | password hashes and ageing (root only) |
| `/etc/group` | groups and their supplementary members |
| `/etc/gshadow` | group passwords and admins |
| `/etc/login.defs` | defaults: UID/GID ranges, password ageing, `UMASK`, `CREATE_HOME` |
| `/etc/default/useradd` | `useradd` defaults: shell, home base, skel (`useradd -D`) |
| `/etc/skel/` | files copied into new home directories |
| `/etc/sudoers` | sudo rules (edit with `visudo`) |
| `/etc/sudoers.d/` | drop-in sudo rules (`visudo -f /etc/sudoers.d/NAME`) |
| `/etc/pam.d/` | PAM stack per service: `su`, `sudo`, `sshd`, `login`, `system-auth`, `password-auth` |
| `/etc/security/pwquality.conf` (+ `.d/`) | password complexity rules |
| `/etc/security/faillock.conf` | account lockout after failed logins |
| `/etc/security/limits.conf` (+ `limits.d/`) | resource limits (`ulimit`) per user/group |
| `/etc/authselect/` | managed PAM/NSS profiles (`authselect current`) |
| `/etc/subuid`, `/etc/subgid` | subordinate ID ranges (rootless containers) |
| `/etc/nologin` | if it exists, blocks logins of non-root users |
| `/var/log/secure` | authentication log: su, sudo, ssh logins |

## Week 4: Files, permissions, ACLs, find

| Path | Purpose |
| --- | --- |
| `/etc/login.defs` (`UMASK`), `/etc/bashrc`, `/etc/profile` | default umask |
| `/etc/updatedb.conf` | what `updatedb` indexes for `locate` |
| `/var/lib/mlocate/mlocate.db` (RHEL 9) / `/var/lib/plocate/plocate.db` (newer) | `locate` database |
| `/etc/fstab` | mount options (ACLs are on by default for XFS/ext4) |

## Week 5: cron, anacron, at

| Path | Purpose |
| --- | --- |
| `/var/spool/cron/USER` | each user's crontab (edit with `crontab -e`, never directly) |
| `/etc/crontab` | system crontab (has a **user** field) |
| `/etc/cron.d/` | drop-in system crontabs (also with a user field) |
| `/etc/cron.hourly/`, `cron.daily/`, `cron.weekly/`, `cron.monthly/` | scripts run by run-parts (hourly via `cron.d/0hourly`, the rest via anacron) |
| `/etc/anacrontab` | anacron jobs: period, delay, job-id, command |
| `/var/spool/anacron/` | timestamps of the last anacron runs |
| `/etc/cron.allow`, `/etc/cron.deny` | who may use `crontab` |
| `/etc/at.allow`, `/etc/at.deny` | who may use `at` |
| `/var/spool/at/` | queued `at` jobs |
| `/var/log/cron` | cron and anacron log |

## Week 6: Processes, systemd, services

| Path | Purpose |
| --- | --- |
| `/etc/systemd/system/` | **your** units, overrides, `*.wants/` enable symlinks |
| `/etc/systemd/system/NAME.service.d/*.conf` | drop-in overrides (`systemctl edit NAME`) |
| `/usr/lib/systemd/system/` | units from packages |
| `/run/systemd/system/` | runtime units (gone at reboot) |
| `~/.config/systemd/user/` | a user's own units (`systemctl --user`) |
| `/etc/systemd/system/default.target` | symlink to the boot target (`systemctl set-default`) |
| `/etc/systemd/system.conf`, `user.conf` | systemd manager defaults (timeouts, limits) |
| `/usr/lib/systemd/system-preset/`, `/etc/systemd/system-preset/` | which services are enabled by default on install |
| `/etc/sysctl.conf`, `/etc/sysctl.d/*.conf` | kernel parameters (`sysctl -p`, `sysctl --system`) |
| `/usr/lib/sysctl.d/` | package defaults for sysctl |
| `/etc/tmpfiles.d/`, `/usr/lib/tmpfiles.d/` | create/clean temporary files and dirs (`systemd-tmpfiles`) |
| `/etc/tuned/` | tuned profiles and active profile |
| `/proc/PID/` | live process information (cmdline, status, fd) |

## Week 7: Time and logging

| Path | Purpose |
| --- | --- |
| `/etc/chrony.conf` | NTP servers/pools, `makestep`, `rtcsync`, `allow` |
| `/etc/chrony.keys` | NTP authentication keys |
| `/var/lib/chrony/drift` | measured clock drift |
| `/etc/localtime` | symlink to the time zone (`timedatectl set-timezone`) |
| `/usr/share/zoneinfo/` | time zone database |
| `/etc/adjtime` | whether the RTC keeps UTC or local time |
| `/etc/systemd/journald.conf` (+ `journald.conf.d/`) | journal storage, size limits, rate limits (Rocky 10: default in `/usr/lib/systemd/journald.conf`, use the `.d/` drop-in in `/etc`) |
| `/var/log/journal/` | **persistent** journal (if it exists or `Storage=persistent`) |
| `/run/log/journal/` | volatile journal (RAM, lost at reboot) |
| `/etc/rsyslog.conf`, `/etc/rsyslog.d/*.conf` | rsyslog rules (`facility.priority  destination`) |
| `/var/log/messages` | general system log |
| `/var/log/secure`, `/var/log/cron`, `/var/log/maillog`, `/var/log/boot.log` | auth, cron, mail, boot messages |
| `/etc/logrotate.conf`, `/etc/logrotate.d/` | log rotation rules |
| `/var/lib/logrotate/logrotate.status` | when each log was last rotated |

## Week 8: Networking

| Path | Purpose |
| --- | --- |
| `/etc/NetworkManager/system-connections/*.nmconnection` | connection profiles (keyfile format, RHEL 9 default; manage with `nmcli`) |
| `/etc/sysconfig/network-scripts/ifcfg-*` | old (ifcfg) profiles, still read on RHEL 9 if present |
| `/etc/NetworkManager/NetworkManager.conf`, `conf.d/` | NetworkManager settings (e.g. `dns=none`) |
| `/etc/hostname` | static hostname (`hostnamectl set-hostname`) |
| `/etc/hosts` | static name → IP mappings |
| `/etc/resolv.conf` | DNS servers and search domains (written by NetworkManager) |
| `/etc/nsswitch.conf` | lookup order: `hosts: files dns …` |
| `/etc/services` | port number ↔ service name |
| `/etc/sysctl.d/` | e.g. `net.ipv4.ip_forward = 1` |

## Week 9: SSH, archives, transfer

| Path | Purpose |
| --- | --- |
| `/etc/ssh/sshd_config` | SSH server config (includes `sshd_config.d/*.conf` **first**: first value wins) |
| `/etc/ssh/sshd_config.d/` | drop-ins, e.g. `50-redhat.conf`; put hardening here (`sshd -t` to check) |
| `/etc/ssh/ssh_config`, `ssh_config.d/` | system-wide SSH client defaults |
| `/etc/ssh/ssh_host_*_key` (`.pub`) | server host keys (private keys: never share or commit) |
| `/etc/ssh/ssh_known_hosts` | system-wide known host keys |
| `~/.ssh/config` | user's client config: `Host` aliases, `ProxyJump`, `IdentityFile`, forwards |
| `~/.ssh/authorized_keys` | public keys allowed to log in as this user (mode 600, `~/.ssh` 700) |
| `~/.ssh/known_hosts` | host keys this user has accepted |
| `~/.ssh/id_ed25519`, `id_ed25519.pub` | user's key pair |
| `/etc/crypto-policies/`, `/etc/crypto-policies/config` | system-wide crypto policy (`update-crypto-policies`) |
| `/etc/nologin` | blocks non-root logins |

## Week 10: Name resolution, NAT, firewalls

| Path | Purpose |
| --- | --- |
| `/etc/firewalld/firewalld.conf` | firewalld settings (`DefaultZone`, backend) |
| `/etc/firewalld/zones/*.xml` | **your** zone changes (written by `--permanent`) |
| `/usr/lib/firewalld/zones/`, `/usr/lib/firewalld/services/` | default zones and service definitions |
| `/etc/firewalld/services/*.xml` | custom service definitions |
| `/etc/firewalld/ipsets/`, `/etc/firewalld/policies/` | ipsets, inter-zone policies |
| `/etc/sysconfig/nftables.conf` | nftables service rules (when not using firewalld) |
| `/etc/sysctl.d/*.conf` | `net.ipv4.ip_forward = 1` for routing/NAT |
| `/etc/hosts`, `/etc/resolv.conf`, `/etc/nsswitch.conf` | resolution order and sources |
| `/etc/named.conf`, `/var/named/` | BIND DNS server config and zone files |
| `/etc/unbound/unbound.conf` | Unbound caching resolver |
| `/etc/avahi/avahi-daemon.conf` | mDNS (Avahi) |

## Week 11: Software, RPM, DNF, building RPMs

| Path | Purpose |
| --- | --- |
| `/etc/dnf/dnf.conf` | DNF global settings (`gpgcheck`, `installonly_limit`, `keepcache`) |
| `/etc/yum.repos.d/*.repo` | repository definitions (`baseurl`, `enabled`, `gpgcheck`, `gpgkey`) |
| `/etc/pki/rpm-gpg/` | imported repository GPG keys |
| `/etc/dnf/plugins/versionlock.list` | versionlocked packages (`dnf versionlock`) |
| `/etc/dnf/modules.d/` | enabled module streams |
| `/etc/dnf/automatic.conf` | automatic updates (`dnf-automatic.timer`) |
| `/var/cache/dnf/` | downloaded metadata and packages |
| `/var/lib/rpm/` | RPM database (installed packages) |
| `/var/log/dnf.log`, `/var/log/dnf.rpm.log` | DNF logs (`dnf history` for a summary) |
| `~/rpmbuild/{SPECS,SOURCES,BUILD,BUILDROOT,RPMS,SRPMS}` | rpmbuild tree (`rpmdev-setuptree`) |
| `~/.rpmmacros`, `/usr/lib/rpm/macros`, `/usr/lib/rpm/macros.d/` | RPM macros (`rpm --eval '%{_bindir}'`) |

## Week 12: SELinux

| Path | Purpose |
| --- | --- |
| `/etc/selinux/config` | mode at boot (`SELINUX=enforcing`) and policy (`SELINUXTYPE=targeted`) |
| `/etc/selinux/targeted/contexts/files/file_contexts` | default file labels from the policy |
| `/etc/selinux/targeted/contexts/files/file_contexts.local` | your `semanage fcontext` rules |
| `/etc/selinux/targeted/policy/policy.NN` | compiled policy loaded at boot |
| `/var/lib/selinux/targeted/active/` | module store (your modules: `modules/400/`), `booleans.local` |
| `/var/log/audit/audit.log` | AVC denials (`ausearch -m AVC`, `audit2why`, `sealert`) |
| `/etc/audit/auditd.conf`, `/etc/audit/rules.d/` | audit daemon settings and audit rules |
| `/.autorelabel` | if present at boot, relabel the whole filesystem |

## Week 13: Storage

| Path | Purpose |
| --- | --- |
| `/etc/fstab` | filesystems and swap mounted at boot (test with `mount -a`, `findmnt --verify`) |
| `/etc/crypttab` | LUKS devices unlocked at boot |
| `/etc/lvm/lvm.conf` | LVM settings |
| `/etc/lvm/backup/`, `/etc/lvm/archive/` | automatic VG metadata backups (`vgcfgrestore`) |
| `/dev/disk/by-uuid/`, `by-label/`, `by-id/`, `by-path/` | stable device names (from udev) |
| `/dev/mapper/` | device-mapper devices (LVM, LUKS) |
| `/proc/mounts`, `/proc/swaps`, `/proc/partitions` | live kernel view of mounts, swap, partitions |
| `/etc/udev/rules.d/`, `/usr/lib/udev/rules.d/` | udev rules (yours / packages) |
| `/etc/exports`, `/etc/exports.d/` | NFS server exports |
| `/etc/nfs.conf` | NFS settings |
| `/etc/auto.master`, `/etc/auto.master.d/*.autofs`, map files (e.g. `/etc/auto.misc`) | autofs |
| `/etc/mdadm.conf` | software RAID |

## Week 14: Boot

| Path | Purpose |
| --- | --- |
| `/etc/default/grub` | GRUB settings: `GRUB_TIMEOUT`, `GRUB_CMDLINE_LINUX` |
| `/boot/grub2/grub.cfg` | generated GRUB menu config (don't edit; `grub2-mkconfig -o …`) |
| `/boot/efi/EFI/redhat/grub.cfg` (Rocky: `EFI/rocky/`) | UEFI stub that points to `/boot/grub2/grub.cfg` |
| `/boot/loader/entries/*.conf` | one boot entry per kernel (BLS; `grubby`) |
| `/boot/vmlinuz-VERSION`, `/boot/initramfs-VERSION.img` | kernel and initramfs |
| `/etc/dracut.conf`, `/etc/dracut.conf.d/` | initramfs build settings (`dracut -f`) |
| `/etc/modprobe.d/`, `/etc/modules-load.d/` | kernel module options / modules loaded at boot |
| `/proc/cmdline` | kernel arguments of the current boot |
| `/etc/systemd/system/default.target` | default boot target |
| `/root/anaconda-ks.cfg` | kickstart file of the installation |
| `/etc/os-release`, `/etc/redhat-release` | OS name and version |

## Week 15: Services and containers

| Path | Purpose |
| --- | --- |
| `/etc/httpd/conf/httpd.conf` | Apache main config (`Listen`, `DocumentRoot`) |
| `/etc/httpd/conf.d/*.conf`, `/etc/httpd/conf.modules.d/` | Apache drop-ins (vhosts, `ssl.conf`) and modules |
| `/var/www/html/` | Apache default web root (`httpd_sys_content_t`) |
| `/var/log/httpd/access_log`, `error_log` | Apache logs |
| `/etc/nginx/nginx.conf`, `/etc/nginx/conf.d/` | NGINX config |
| `/usr/share/nginx/html/`, `/var/log/nginx/` | NGINX web root and logs |
| `/etc/pki/tls/certs/`, `/etc/pki/tls/private/` | TLS certificates and private keys |
| `/etc/my.cnf`, `/etc/my.cnf.d/`, `/var/lib/mysql/` | MariaDB/MySQL config and data |
| `/var/lib/pgsql/data/postgresql.conf`, `pg_hba.conf` | PostgreSQL config and client authentication |
| `/etc/containers/registries.conf` (+ `.d/`), `~/.config/containers/registries.conf` | registries for short image names |
| `/etc/containers/containers.conf`, `storage.conf` | Podman defaults and storage settings |
| `/var/lib/containers/storage/` | rootful images and containers |
| `~/.local/share/containers/storage/` | rootless images and containers |
| `/etc/containers/systemd/` | rootful Quadlet files (`*.container`) |
| `~/.config/containers/systemd/` | rootless Quadlet files |
| `/var/lib/systemd/linger/USER` | exists when lingering is on (`loginctl enable-linger`) |
