# Practical Exam Quick Reference (ICS0021 / RHEL 9)

Command templates and the man page to open when you forget the syntax. `man N name` = section N. Inside `man`: `/word` search, `n` next, `G` end (EXAMPLES is usually near the end), `q` quit.

---

## 0. Finding help fast

| Need | Command |
| --- | --- |
| Find a man page by topic | `man -k keyword` (= `apropos`); refresh index: `sudo mandb` |
| Pages with an exact name | `man -f passwd` -> passwd(1), passwd(5) |
| Short option list | `command --help` |
| Bash builtins (`if`, `for`, `test`, `umask`, `read`) | `help if`, `help test` |
| Example-heavy pages | `man 7 nmcli-examples`, `man 5 firewalld.richlanguage`, `man 8 semanage-fcontext`, `man 5 crontab`, `man 7 systemd.time` |
| Sample configs | `/usr/share/doc/<package>/` |
| Which package has a command | `dnf provides '*/cmd'` |
| Is a command an alias/builtin/file | `type cmd` |

**Always verify after a change** (`ls -l`, `id`, `systemctl status`, `nmcli con show`, `findmnt`, `ls -Z`...) and **make it persistent** (`--permanent`, `enable`, fstab, `-P`).

---

## 1. Users, groups, sudo

Man: `useradd(8)` `usermod(8)` `userdel(8)` `groupadd(8)` `chage(1)` `passwd(1)` `passwd(5)` `shadow(5)` `group(5)` `sudoers(5)` `visudo(8)`

```bash
sudo groupadd -g 50000 database
sudo useradd -u 1500 -g database -G wheel -c "DB Admin" -s /bin/bash dbadmin1
echo 'dbadmin1:Secret123' | sudo chpasswd        # or: sudo passwd dbadmin1
sudo usermod -aG database alice                   # -a keeps existing groups!
sudo usermod -s /sbin/nologin svcuser             # block interactive login
sudo usermod -L alice / -U alice                  # lock / unlock
sudo userdel -r olduser                           # also removes home + mail
id alice; groups alice; getent passwd alice; getent group database
```

Password aging:
```bash
sudo chage -l alice                               # show
sudo chage -M 90 -m 0 -W 7 -I 14 alice            # max, min, warn, inactive days
sudo chage -E 2027-01-31 alice                    # account expiry date
sudo chage -d 0 alice                             # force change at next login
```
Defaults for new users: `/etc/login.defs` (`PASS_MAX_DAYS`, `UID_MIN`).

sudo (always `sudo visudo` or `sudo visudo -f /etc/sudoers.d/name`):
```text
%database   ALL=(ALL)  ALL
dbadmin1    ALL=(ALL)  NOPASSWD: ALL
operator1   ALL=(root) /usr/bin/systemctl restart httpd
```
Check: `sudo -l -U dbadmin1`, `sudo visudo -c`.

---

## 2. Permissions, special bits, umask, ACLs

Man: `chmod(1)` `chown(1)` `umask` (`help umask`) `setfacl(1)` `getfacl(1)` `acl(5)` `find(1)` (section EXPRESSION / -perm)

```bash
sudo chown dbadmin1:database dir                  # owner:group  (-R recursive)
chmod 640 file;  chmod u=rw,g=r,o= file;  chmod o+x dir   # +/- add/remove, = set
chmod 2770 shared        # setgid: new files inherit group
chmod 1777 tmpdir        # sticky: delete only own files
chmod 3775 dir           # setgid + sticky  -> drwxrwsr-t
chmod u+s /path/bin      # setuid (4)
ls -ld dir               # capital S/T = special bit set but x missing!
```
Octal: r=4 w=2 x=1; special digit: setuid 4, setgid 2, sticky 1.
Directory: `r` list, `w` create/delete, `x` enter/traverse (`o+x` without `r` = reach known names, can't list).

umask (new file = 666 - umask, dir = 777 - umask):
```bash
umask                    # show
echo 'umask 007' | sudo tee -a /home/user/.bashrc     # persistent for one user
sudo su - user -c umask                               # verify in fresh login shell
```
| umask | file | dir |
| --- | --- | --- |
| 022 | 644 | 755 |
| 002 | 664 | 775 |
| 027 | 640 | 750 |
| 007 | 660 | 770 |

ACLs:
```bash
setfacl -m u:alice:rwx dir        # named user
setfacl -m g:devs:rx dir          # named group
setfacl -m m::rx dir              # mask (caps named users/groups/owning group)
setfacl -d -m g:devs:rwx dir      # default ACL (inherited by NEW files)
setfacl -R -m u:alice:rX dir      # recursive, X = x only on dirs
setfacl -x u:alice file; setfacl -b file   # remove one / all
getfacl file                      # ls -l shows "+" when an ACL exists
```

find:
```bash
find /etc -type f -name '*.conf'
find / -user alice -type f 2>/dev/null
find / -nouser -o -nogroup
find /usr/bin -perm -4000          # setuid set (-  = all these bits)
find /tmp -type d -perm -1000      # sticky
find /usr -perm /111 -type f       # any x bit (/ = any of these bits)
find /home -perm 0644              # exact mode
find /var -size +10M -mtime -7
find / -user alice -exec cp -a {} /root/found/ \;
find /var \( -path /var/log -o -path /var/cache \) -prune -o -type f -print
```

Links: `ln target hardlink` (same inode, same fs), `ln -s target symlink`, `ls -li`, `find / -samefile f`.

---

## 3. Bash scripting

Man: `bash(1)` (search: `CONDITIONAL EXPRESSIONS`, `Special Parameters`, `Parameter Expansion`), `test(1)`, `help for`

```bash
#!/bin/bash
set -euo pipefail                      # optional: stop on error/unset var/pipe fail

if [ $# -ne 2 ]; then
    echo "Usage: $0 <file> <dir>" >&2
    exit 1
fi
file="$1"; dir="$2"

if [ -f "$file" ] && [ -d "$dir" ]; then
    echo "ok"
elif [ ! -e "$file" ]; then
    echo "missing $file" >&2; exit 2
else
    echo "other"
fi

for f in "$dir"/*.log; do echo "$f"; done
for i in {1..5}; do echo "$i"; done
for host in servera serverb; do ssh "$host" hostname; done

while read -r name mode; do
    [[ -z "$name" || "$name" == \#* ]] && continue    # skip empty/comment lines
    chmod "$mode" "$dir/$name"
done < "$file"

case "$1" in
    start) echo starting ;;
    stop|halt) echo stopping ;;
    *) echo "unknown"; exit 1 ;;
esac

count=$(wc -l < "$file")               # command substitution
total=$(( count * 2 ))                 # arithmetic
greet() { local who="$1"; echo "Hi $who"; return 0; }
greet "$USER"
```

| Test | Meaning |
| --- | --- |
| `-f` `-d` `-e` `-r` `-w` `-x` `-s` | file / dir / exists / readable / writable / executable / non-empty |
| `-z "$s"` `-n "$s"` | empty / non-empty string |
| `=` `!=` | string equal / not |
| `-eq -ne -lt -le -gt -ge` | numbers |

Special params: `$0 $1 $# $@ $? $$`. Quote variables: `"$var"`.
Run/check: `chmod +x s.sh; ./s.sh`, `bash -n s.sh` (syntax), `bash -x s.sh` (trace), `shellcheck s.sh`.
Streams: `> >> 2> 2>&1 &> < |`, `cmd | tee file`, `cmd 2>/dev/null`.
Config without comments: `grep -v -e '^#' -e '^$' file`.

---

## 4. Scheduling: at, cron, anacron, timers

Man: `at(1)` `crontab(1)` `crontab(5)` `anacrontab(5)` `systemd.timer(5)` `systemd.time(7)`

```bash
echo "date >> /tmp/at.log" | at now + 5 minutes      # at 14:30, at teatime tomorrow
atq; atrm 3
crontab -e            # current user;  sudo crontab -e -u alice   ;  crontab -l
```
```text
# m   h    dom  mon  dow   command
  0   8    *    *    *     /usr/local/bin/backup.sh      # daily 08:00
  */15 *   *    *    *     cmd                            # every 15 min
  30  18   *    *    1     cmd                            # Mondays 18:30
  0   9    *    *    1-5   cmd                            # weekdays 09:00
  */5 9-17 *    *    *     cmd                            # every 5 min 09-17
  0   0    1,15 *    *     cmd                            # 1st and 15th
  0   12   *    6-8  *     cmd                            # noon Jun-Aug
```
System-wide (`/etc/crontab`, `/etc/cron.d/x`) has a user field: `0 2 * * * root /usr/bin/cmd`.
anacrontab: `period(days) delay(min) job-id command` -> `7 10 weekly.backup /usr/local/bin/backup.sh`

Timer = two files with the same name in `/etc/systemd/system/`. The service says WHAT runs, the timer says WHEN.

`report.service`:
```ini
[Unit]
Description=Generate report
[Service]
Type=oneshot
ExecStart=/usr/local/bin/report.sh
# optional: User=student
```
(No `[Install]` section: the timer starts it, you enable only the timer.)

`report.timer`:
```ini
[Unit]
Description=Run report
[Timer]
# alternatives: OnBootSec=5min / OnUnitActiveSec=1min  (comments only at line start!)
OnCalendar=*-*-* 02:00:00
Persistent=true
AccuracySec=1s
[Install]
WantedBy=timers.target
```
```bash
sudo systemctl daemon-reload && sudo systemctl enable --now report.timer
systemctl list-timers;  systemd-analyze calendar 'Mon *-*-* 09:00'
```

---

## 5. Processes and signals

Man: `ps(1)` `top(1)` `kill(1)` `signal(7)` `pkill(1)` `nice(1)` `renice(1)`

```bash
ps aux --sort=-%cpu | head      # top CPU users
ps -eo pid,ppid,ni,stat,user,cmd --forest
pgrep -a sleep; pstree -p
top            # P cpu, M mem, k kill, r renice, q quit
kill PID       # SIGTERM (15);  kill -9 PID  SIGKILL;  kill -STOP / -CONT PID
pkill -u alice; killall dd
nice -n 10 cmd &;  renice -n 15 -p PID      # -20 high .. 19 low
cmd &; jobs; fg %1; bg %1; Ctrl+Z (stop), Ctrl+C (SIGINT)
```

---

## 6. systemd services and journal

Man: `systemctl(1)` `systemd.unit(5)` `systemd.service(5)` `systemd.special(7)` `journalctl(1)` `journald.conf(5)`

```bash
systemctl status sshd
sudo systemctl enable --now httpd          # start now + at boot
sudo systemctl disable --now cups
sudo systemctl restart|reload sshd
sudo systemctl mask --now nfs-server       # can't be started at all
systemctl is-active / is-enabled sshd
systemctl --failed;  systemctl list-units --type=service
systemctl cat sshd;  sudo systemctl edit --full myapp;  sudo systemctl daemon-reload
systemctl get-default;  sudo systemctl set-default multi-user.target
```
Minimal service `/etc/systemd/system/myapp.service`:
```ini
[Unit]
Description=My app
After=network.target
[Service]
# Type=oneshot for run-once scripts (no end-of-line comments in unit files)
Type=simple
ExecStart=/usr/local/bin/myapp.sh
Restart=on-failure
User=appuser
[Install]
WantedBy=multi-user.target
```
Journal:
```bash
journalctl -u sshd -p err --since "1 hour ago"
journalctl -b -1;  journalctl --list-boots;  journalctl -f;  journalctl -t mytag
```
Persistent journal: `/etc/systemd/journald.conf` -> `[Journal]` `Storage=persistent`, then `sudo systemctl restart systemd-journald` (or just `sudo mkdir /var/log/journal` with Storage=auto).

---

## 7. Logging and time

Man: `rsyslog.conf(5)` `logger(1)` `logrotate(8)` `timedatectl(1)` `chrony.conf(5)` `chronyc(1)`

```bash
logger -p local0.err -t mytag "message"
# /etc/rsyslog.d/50-custom.conf:
#   local0.*        /var/log/custom.log
#   authpriv.info   @@logserver:601        (@@ TCP, @ UDP)
sudo rsyslogd -N1 && sudo systemctl restart rsyslog
```
Priorities: 0 emerg 1 alert 2 crit 3 err 4 warning 5 notice 6 info 7 debug.

```bash
timedatectl;  sudo timedatectl set-timezone Europe/Tallinn;  timedatectl list-timezones
sudo timedatectl set-ntp true
# /etc/chrony.conf:  server classroom.example.com iburst
sudo systemctl restart chronyd;  chronyc sources -v;  chronyc tracking
```

---

## 8. Networking

Man: `nmcli(1)` `nmcli-examples(7)` `nm-settings(5)` `ip-address(8)` `ip-route(8)` `ss(8)` `hostnamectl(1)` `hosts(5)` `nsswitch.conf(5)`

```bash
nmcli dev status;  nmcli con show [--active];  ip -br a;  ip r
sudo nmcli con add con-name static type ethernet ifname eth0 \
     ipv4.method manual ipv4.addresses 172.25.250.111/24 \
     ipv4.gateway 172.25.250.254 ipv4.dns 172.25.250.254 \
     connection.autoconnect yes
sudo nmcli con up static
sudo nmcli con mod static +ipv4.addresses 10.0.0.5/24     # add 2nd address
sudo nmcli con mod static ipv4.method auto                 # back to DHCP
sudo nmcli con mod static connection.zone internal         # firewalld zone
sudo nmcli con del oldprofile;  sudo nmcli con reload       # after editing files
sudo hostnamectl hostname serverb.lab.example.com
echo '172.25.250.111 serverb.lab.example.com serverb private' | sudo tee -a /etc/hosts
getent hosts private;  dig +short example.com
ss -tulpn;  ping -c3 host;  tracepath host;  ip r get 8.8.8.8
```
Netmask -> prefix: 255.0.0.0=/8, 255.255.0.0=/16, 255.255.255.0=/24, .128=/25, .192=/26.

---

## 9. SSH

Man: `ssh(1)` `ssh_config(5)` `sshd_config(5)` `ssh-keygen(1)` `ssh-copy-id(1)` `ssh-agent(1)`

```bash
ssh-keygen -t ed25519 -f ~/.ssh/review3_key -N ''     # no passphrase
ssh-copy-id -i ~/.ssh/review3_key.pub student@servera
ssh -i ~/.ssh/review3_key student@servera hostname
eval $(ssh-agent); ssh-add ~/.ssh/key
ssh -J user@gateway user@target
ssh -N -L 8080:internal:80 user@server       # local forward
ssh-keygen -R host                             # remove old known_hosts entry
ssh -v host;  ssh -G host
```
Client `~/.ssh/config` (SERVER options never go in ssh_config!):
```text
Host linuxadm
    HostName 192.168.42.126
    User andrmu
    IdentityFile ~/.ssh/id_ed25519
    ProxyJump jump
```
Server: `/etc/ssh/sshd_config` or `/etc/ssh/sshd_config.d/50-exam.conf` (first value wins):
```text
PermitRootLogin no
PasswordAuthentication no
PubkeyAuthentication yes
AllowUsers student alice
```
```bash
sudo sshd -t && sudo systemctl reload sshd;  sudo sshd -T | grep -i permitroot
```
Keep a second session open; perms `~/.ssh` 700, `authorized_keys` 600.

---

## 10. Archives and transfer

Man: `tar(1)` `rsync(1)` `sftp(1)` `gzip(1)`

```bash
tar -czvf /root/etc.tar.gz /etc            # -z gzip, -j bzip2, -J xz
tar -tf archive.tar.gz                     # list
tar -xzvf archive.tar.gz -C /tmp/restore   # extract to dir;  -p keep perms
rsync -av /src/ host:/dst/                 # trailing / on src = contents only
rsync -avn ...                             # dry run;  -A ACLs, -X xattrs/SELinux, -H hardlinks
sftp user@host   # put / get
cp -a src dst    # keep perms, owners, times, links, context
```

---

## 11. Firewall (firewalld)

Man: `firewall-cmd(1)` `firewalld.richlanguage(5)` `firewalld.zones(5)` `firewalld.ipset(5)`

```bash
firewall-cmd --get-default-zone; firewall-cmd --get-active-zones
firewall-cmd --list-all [--zone=public]
sudo firewall-cmd --permanent --add-service=http
sudo firewall-cmd --permanent --add-port=8080/tcp
sudo firewall-cmd --permanent --zone=internal --add-source=192.168.42.0/24
sudo firewall-cmd --permanent --remove-service=cockpit
sudo firewall-cmd --permanent --add-forward-port=port=80:proto=tcp:toport=8080
sudo firewall-cmd --permanent --add-rich-rule='rule family=ipv4 source address=192.168.42.166 port port=4242 protocol=tcp drop'
sudo firewall-cmd --permanent --add-rich-rule='rule priority=-1 family=ipv4 source address=10.0.0.5 reject'
sudo firewall-cmd --reload                       # apply permanent config
sudo firewall-cmd --add-service=ssh --timeout=10m   # runtime test, auto-revert
firewall-cmd --get-services;  firewall-cmd --info-service=http
```
Without `--permanent` = runtime only (lost on reload/reboot). `--runtime-to-permanent` saves runtime.
Non-standard port for a service also needs SELinux: `sudo semanage port -a -t http_port_t -p tcp 8080`.

---

## 12. Packages

Man: `dnf(8)` `dnf.conf(5)` `yum.conf(5)` `rpm(8)`

```bash
sudo dnf install -y zsh;  sudo dnf remove pkg;  sudo dnf upgrade
dnf search keyword;  dnf info pkg;  dnf provides '*/semanage'
dnf list installed | grep pkg;  dnf repolist --all
sudo dnf install ./local.rpm               # resolves deps (rpm -i does not)
dnf group list;  sudo dnf group install "Development Tools"
dnf module list nodejs;  sudo dnf module install nodejs:22/common
dnf history;  sudo dnf history undo ID
rpm -qa | grep x;  rpm -qi pkg;  rpm -ql pkg;  rpm -qf /path/file
rpm -qc pkg (config files);  rpm -qpl file.rpm;  rpm -qp --scripts file.rpm
rpm -V pkg (verify);  rpm -K file.rpm (signature)
```
Repo file `/etc/yum.repos.d/custom.repo`:
```ini
[custom]
name=Custom repo
baseurl=http://content.example.com/rhel9/x86_64/BaseOS
enabled=1
gpgcheck=1
gpgkey=http://content.example.com/rhel9/RPM-GPG-KEY
```
Or: `sudo dnf config-manager --add-repo URL`.

---

## 13. SELinux

Man: `selinux(8)` `getenforce(8)` `setenforce(8)` `semanage(8)` `semanage-fcontext(8)` `semanage-port(8)` `semanage-boolean(8)` `restorecon(8)` `chcon(1)` `setsebool(8)` `getsebool(8)` `booleans(8)` `ausearch(8)` `sealert(8)` `audit2allow(1)` `semodule(8)`
(Missing `semanage`/`sealert`? `dnf install policycoreutils-python-utils setroubleshoot-server`. Service-specific pages: `dnf install selinux-policy-doc`, then `man -k _selinux`, e.g. `man httpd_selinux`.)

```bash
getenforce; sestatus
sudo setenforce 0|1                          # runtime; persistent: /etc/selinux/config SELINUX=enforcing
ls -Z file;  ps -eZ | grep httpd;  id -Z

# persistent file context (regex path!), then apply
sudo semanage fcontext -a -t httpd_sys_content_t '/custom(/.*)?'
sudo restorecon -Rv /custom
semanage fcontext -l | grep httpd_sys_content;  semanage fcontext -l -C (local changes)
matchpathcon /custom/index.html              # what the policy says it should be
sudo chcon -t httpd_sys_content_t file       # temporary only

# ports
semanage port -l | grep http
sudo semanage port -a -t http_port_t -p tcp 82

# booleans
getsebool -a | grep httpd;  semanage boolean -l | grep home
sudo setsebool -P httpd_enable_homedirs on   # -P = persistent

# troubleshooting
sudo ausearch -m AVC -ts recent
sudo sealert -a /var/log/audit/audit.log
sudo ausearch -m AVC -ts recent --raw | audit2allow -M mymod && sudo semodule -i mymod.pp
sudo semanage permissive -a httpd_t          # one domain permissive
```
Order of fixes: boolean -> labels (fcontext/port) -> module -> permissive domain. Never disable.

---

## 14. Storage: partitions, filesystems, LVM, swap, LUKS

Man: `lsblk(8)` `parted(8)` `mkfs.xfs(8)` `mkfs.ext4(8)` `mount(8)` `fstab(5)` `findmnt(8)` `lvm(8)` `pvcreate(8)` `vgcreate(8)` `lvcreate(8)` `lvextend(8)` `xfs_growfs(8)` `resize2fs(8)` `mkswap(8)` `swapon(8)` `cryptsetup(8)` `crypttab(5)`

```bash
lsblk -f;  sudo blkid;  df -hT;  findmnt /mnt/data;  swapon --show
sudo parted /dev/vdb print
sudo parted /dev/vdb mklabel gpt
sudo parted /dev/vdb mkpart data xfs 1MiB 1GiB
sudo parted /dev/vdb mkpart lvm 1GiB 6GiB
sudo parted /dev/vdb set 2 lvm on
sudo parted /dev/vdb mkpart swap linux-swap 6GiB 7GiB
sudo udevadm settle
```
Filesystem + persistent mount:
```bash
sudo mkfs.xfs /dev/vdb1           # or mkfs.ext4
sudo mkdir -p /mnt/data
sudo blkid /dev/vdb1              # copy UUID
# /etc/fstab:
# UUID=xxxx  /mnt/data  xfs  defaults  0 0
sudo systemctl daemon-reload && sudo mount -a && findmnt --verify
```
LVM:
```bash
sudo pvcreate /dev/vdb2
sudo vgcreate vg01 /dev/vdb2               # -s 8M = extent size
sudo lvcreate -n lv01 -L 2G vg01           # -l 100%FREE  or  -l 50 (extents)
sudo mkfs.ext4 /dev/vg01/lv01
# fstab: /dev/vg01/lv01  /mnt/lv01  ext4  defaults 0 0
sudo vgextend vg01 /dev/vdb3
sudo lvextend -r -L +1G /dev/vg01/lv01     # -r resizes the filesystem too
sudo xfs_growfs /mnt/xfsmount;  sudo resize2fs /dev/vg01/lv01
pvs; vgs; lvs   (pvdisplay/vgdisplay/lvdisplay for detail)
```
Shrink ext4 only (never XFS): `umount` -> `e2fsck -f` -> `resize2fs dev 1G` -> `lvreduce -L 1G dev` (or `lvreduce -r -L 1G`).

Swap:
```bash
sudo mkswap /dev/vdb3;  sudo swapon /dev/vdb3
# fstab: UUID=xxxx  none  swap  defaults  0 0      (pri=10 for priority)
sudo swapon -a;  swapon --show;  free -h
```
LUKS:
```bash
sudo cryptsetup luksFormat /dev/vdb4
sudo cryptsetup open /dev/vdb4 secret      # -> /dev/mapper/secret
sudo mkfs.xfs /dev/mapper/secret
# /etc/crypttab:  secret  UUID=<luks-uuid>  none
# /etc/fstab:     /dev/mapper/secret  /secret  xfs  defaults  0 0
```
Never reboot with an untested fstab: `mount -a` + `findmnt --verify` first.

---

## 15. Boot and recovery

Man: `bootup(7)` `systemd.special(7)` `kernel-command-line(7)` `dracut.cmdline(7)` `grubby(8)` `dracut(8)` `lsinitrd(1)` `systemd-analyze(1)`

```bash
cat /proc/cmdline;  sudo grubby --info=ALL;  sudo grubby --default-kernel
sudo grubby --update-kernel=ALL --args="ipv6.disable=1"     # --remove-args= to undo
sudo systemctl set-default multi-user.target
sudo systemctl isolate rescue.target
sudo dracut -f;  sudo lsinitrd | less
systemd-analyze blame;  journalctl -b -1 -p err
```
GRUB menu: press `e`, edit the `linux` line, `Ctrl+X` to boot (one boot only).

Reset root password:
```text
add: rd.break           (end of the linux line)
mount -o remount,rw /sysroot
chroot /sysroot
passwd root
touch /.autorelabel
exit ; exit
```
Broken fstab / emergency mode:
```text
add: systemd.unit=emergency.target   (or you land there automatically)
root password
mount -o remount,rw /
mount -a                 # shows the bad line
vi /etc/fstab            # fix or comment out; check UUIDs with blkid
systemctl daemon-reload; mount -a
reboot
```

---

## 16. Containers (podman)

Man: `podman(1)` `podman-run(1)` `podman-generate-systemd(1)` `podman-systemd.unit(5)` `containers-registries.conf(5)`

```bash
podman search httpd;  podman pull registry.access.redhat.com/ubi9/httpd-24
podman images;  podman ps -a
podman run -d --name web -p 8080:8080 -v /srv/web:/var/www/html:Z ubi9/httpd-24
podman exec -it web /bin/bash;  podman logs web
podman stop web;  podman rm web;  podman rmi IMAGE
podman inspect web
```
`:Z` relabels the volume for SELinux. Rootless containers run as your user; persistent user service: `loginctl enable-linger user` + systemd user unit / Quadlet (`~/.config/containers/systemd/*.container`).

---

## 17. Exam checklist

- [ ] Read the whole task; note exact names, paths, users, ports, sizes.
- [ ] Prefer symbolic `chmod o+x` when adding one bit; numbers replace all bits.
- [ ] Persistent? (`--permanent`, `enable`, fstab, crypttab, `-P`, `nmcli`, `.bashrc`, `grubby`)
- [ ] Runtime too? (`--reload`, `--now`, `mount -a`, `con up`, `restorecon`, `reload sshd`)
- [ ] Verify each task with a read-only command before moving on.
- [ ] Before any reboot: `findmnt --verify`, `sshd -t`, keep a console/second session.
- [ ] Reboot at the end if allowed and re-check everything.
