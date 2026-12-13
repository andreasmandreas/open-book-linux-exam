# Week 12 (extended): SELinux

SELinux is a **mandatory access control** (MAC) layer in the kernel. After normal Unix permissions have allowed an access, SELinux checks a central policy: "may a process of **this type** do **this action** on an object of **that type**?" Anything not explicitly allowed is denied, even for root.

Short version: [week-by-week/Week 12](../week-by-week/Week%2012%20-%20SELinux.md)

---

## 1. DAC vs MAC

| | DAC (discretionary) | MAC (mandatory) |
| --- | --- | --- |
| Who sets the rules | the file's **owner** (`chmod`, ACLs) | a **central policy**, loaded by the admin |
| Can root override it? | yes | no |
| Granularity | read/write/execute per user/group/other | per process **type** and object **type**, with many actions (bind a port, connect, transition, mmap…) |
| Example | `chmod 644 index.html` | `httpd_t` may read `httpd_sys_content_t` |

Both are checked: **DAC first, then SELinux**. Access needs **both** to allow it. If DAC denies, SELinux isn't even asked; if DAC allows but SELinux denies, the access fails with "Permission denied" and an AVC record is logged.

SELinux uses a **whitelist**: everything not allowed is denied. A blacklist would need every bad case listed in advance.

### Architecture

1. A process makes a system call (open a file, bind a port).
2. The kernel's **LSM** (Linux Security Module) hook asks SELinux.
3. SELinux looks up the decision in the **policy** (recent answers are cached in the **AVC**, the Access Vector Cache).
4. Allow → continue. Deny → error + an **AVC denial** in the audit log.

SELinux was started by the NSA and is the standard LSM on RHEL/Fedora. Debian/Ubuntu use **AppArmor**, which is path-based.

---

## 2. Why use it (what it protects against)

- **Contains compromised services**: an exploited web server (`httpd_t`) can still only touch web-labeled files and http ports, not `/etc/shadow`, home directories or SSH keys.
- **Path traversal**: even if `../../home/user/.ssh/id_rsa` gets past the application, `httpd_t` may not read `user_home_t`/`ssh_home_t`.
- **Unwanted writes**: with `named_write_master_zones` off, the DNS server can't modify its zone files even if its own config would allow dynamic updates.
- **Kernel exploits**: e.g. NULL-pointer dereference bugs that need `mmap` at address 0 are blocked (`mmap_zero` permission, boolean `mmap_low_allowed`).
- **Ports**: controls which program may bind which port, which a firewall can't do.
- Labels are stored **per inode** (extended attribute), not per path, so hard links or renames can't sidestep them.
- Strong audit logs; permissive mode for testing; MLS/MCS for multi-level or multi-tenant isolation.

Think of it as the baseline behaviour of each service, like a firewall for system calls. It doesn't replace patching or correct configuration.

---

## 3. Contexts (labels)

Every process, file, directory, port and socket has a **context**:

```text
user      :role    :type                :level
system_u  :object_r:httpd_sys_content_t :s0
```

| Part | Meaning | Examples |
| --- | --- | --- |
| SELinux **user** (`_u`) | class of user; many Linux users map to one | `unconfined_u`, `user_u`, `staff_u`, `sysadm_u`, `system_u` |
| **role** (`_r`) | what the subject may become; files always have `object_r` | `system_r`, `unconfined_r`, `object_r` |
| **type** (`_t`) | the most important part: almost all rules are type rules ("type enforcement") | `httpd_sys_content_t`, `user_home_t`, `http_port_t` |
| **level** | MLS sensitivity + MCS categories | `s0`, `s0-s0:c0.c1023` |

A process's type is called its **domain** (`httpd_t`, `sshd_t`, `unconfined_t`).

```bash
ls -Z /var/www/html            # files
ls -Zd /srv/web                # a directory itself
ps -eZ | grep httpd            # processes
id -Z                          # your own context
sudo semanage port -l | grep http_port_t
sudo semanage login -l         # Linux user → SELinux user mapping
seinfo -r; seinfo -u           # roles, users (setools-console)
```

A normal login shell is `unconfined_u:unconfined_r:unconfined_t:s0-s0:c0.c1023`. **Unconfined doesn't mean unrestricted**: some rules still apply (mmap_zero, MCS), and programs you start can transition into confined domains (e.g. starting `httpd` gives `httpd_t`).

### Policy

Only **one** policy is active, normally **`targeted`**: selected network services and daemons are confined, users and most other processes run unconfined. (`minimum` confines fewer; `mls` adds Multi-Level Security.) The policy is built from hundreds of **modules** (one per service: apache, ssh, named…), each defining types, rules, file-context patterns and booleans.

```bash
sestatus | grep -i policy
sudo semodule -l | wc -l
```

---

## 4. MLS and MCS

- **MLS** (Multi-Level Security): sensitivity levels `s0`–`s15`, like classified/secret/top-secret. Each file has one level, each process a clearance range. Bell–LaPadula rules: no read up (can't read above your level); writing is restricted to your level. Not used by the default policy.
- **MCS** (Multi-Category Security): categories `c0`–`c1023` act as compartments (`c100` finance, `c101` HR). `c100.c102` = range c100–c102; `c100,c102` = just those two. Used to separate **containers and VMs** from each other (sVirt): each gets a unique category pair, so one container can't read another's files even if both have the same type.

---

## 5. Modes

| Mode | Policy enforced? | Denials logged? |
| --- | --- | --- |
| **enforcing** | yes | yes |
| **permissive** | no | yes (useful for debugging: the app keeps running, so you see **all** denials, not just the first) |
| **disabled** | no | no labeling at all |

```bash
getenforce
sestatus                         # current mode and mode from config file
sudo setenforce 0                # permissive now (runtime only)
sudo setenforce 1                # enforcing now
sudo sed -i 's/^SELINUX=.*/SELINUX=enforcing/' /etc/selinux/config   # persistent, next boot
```

| Change | Takes effect |
| --- | --- |
| `setenforce` | immediately, lost at reboot |
| `SELINUX=` in `/etc/selinux/config` | next boot (no command edits it; use an editor or sed, and don't touch `SELINUXTYPE=`) |
| kernel arg `enforcing=0` | that boot (permissive) |
| kernel arg `selinux=0` | disabled (on RHEL 9 the supported way to disable: `grubby --update-kernel ALL --args selinux=0`) |

Switching from or to **disabled** always needs a reboot; when re-enabling, run `touch /.autorelabel` so all files get labels at boot.

**Never disable SELinux to fix a problem.** Fix order:

1. a **boolean** (a prepared switch);
2. fix **labels** (files: fcontext + restorecon; ports: semanage port);
3. a small custom **policy module**;
4. make **one domain** permissive (`semanage permissive -a httpd_t`);
5. global permissive (temporarily, for diagnosis only).

---

## 6. Labeling files

### 6.1 How files get labels

- New files inherit the type of their **parent directory**, unless a policy rule (type transition) says otherwise.
- `mv` within a filesystem **keeps** the old label (same inode). That's why a file created in `/home/user` and moved to `/var/www/html` keeps `user_home_t` and Apache can't read it.
- `cp` creates a new file with the **destination's** default label (unless `cp --preserve=context` or `cp -a`).
- The policy's **file-context rules** (regex → type) say what each path *should* be: `semanage fcontext -l`.

### 6.2 Tools

| Tool | Effect | Persistent? |
| --- | --- | --- |
| `chcon -t TYPE file` | set a label directly | survives reboot, but **lost on `restorecon` or relabel** |
| `chcon --reference=ref file` | copy another file's label | same |
| `matchpathcon /path` | show what the policy says the label should be | — |
| `restorecon -Rv /path` | reset labels to the policy (+ your local rules) | — |
| `semanage fcontext -a -t TYPE 'REGEX'` | add a local file-context rule (`file_contexts.local`) | yes |
| `semanage fcontext -l -C` | list only your local rules | — |
| `semanage fcontext -d 'REGEX'` | delete a local rule | — |
| `touch /.autorelabel` + reboot | relabel everything | — |

### 6.3 Step by step: serve a website from a custom directory

Task: Apache's `DocumentRoot` is `/srv/my-dear-docs`; the site returns 403 Forbidden.

```bash
ls -Zd /srv/my-dear-docs                  # default_t or var_t → httpd may not read it
matchpathcon /var/www/html                # the type web content should have: httpd_sys_content_t

sudo semanage fcontext -a -t httpd_sys_content_t '/srv/my-dear-docs(/.*)?'
sudo restorecon -Rv /srv/my-dear-docs     # apply the rule to existing files
ls -Z /srv/my-dear-docs                   # httpd_sys_content_t
curl http://localhost/                    # works
```

`'/srv/my-dear-docs(/.*)?'` is a **regex**: the directory itself plus everything below. Quote it. `semanage fcontext` only stores the rule; `restorecon` applies it. Writable web content (uploads) uses `httpd_sys_rw_content_t`.

---

## 7. Ports

A confined service may only bind ports labeled for it:

```bash
sudo semanage port -l | grep -w http_port_t     # 80, 81, 443, 488, 8008, 8009, 8443, 9000
sudo semanage port -a -t http_port_t -p tcp 30080
sudo semanage port -m -t http_port_t -p tcp 8081   # -m if the port already has another type
sudo semanage port -d -t http_port_t -p tcp 30080  # remove
```

Typical symptom: the service **fails to start** with "Permission denied: could not bind to address 0.0.0.0:30080" in `journalctl -u httpd`, even though it's started by root, and nothing listens on the port. The firewall is a separate layer and has to be opened as well.

**Step by step: Apache on port 30080**

```bash
systemctl status httpd; journalctl -u httpd -n 20      # bind ... Permission denied
sudo ausearch -m AVC -ts recent | grep 30080           # name_bind denied for httpd_t
sudo semanage port -a -t http_port_t -p tcp 30080
sudo systemctl enable --now httpd
ss -tlnp | grep 30080
sudo firewall-cmd --permanent --add-port=30080/tcp && sudo firewall-cmd --reload
curl http://serverb:30080                              # from another host
```

---

## 8. Booleans

Booleans are on/off switches for **conditional rules** that policy authors prepared for common needs:

```te
if (httpd_enable_homedirs) {
    allow httpd_t user_home_dir_t:dir { search getattr };
    allow httpd_t user_home_t:file { read open getattr };
}
```

```bash
getsebool -a | grep httpd                       # name --> on/off
sudo semanage boolean -l | grep httpd_enable    # (current , default) description
sudo setsebool -P httpd_enable_homedirs on      # -P = persistent (without it: lost at reboot)
sudo semanage boolean -l -C                     # booleans you changed
sesearch -A -b httpd_enable_homedirs            # rules it controls (setools-console)
```

`semanage boolean -l` shows `(on , off)` when it's on now but would revert at boot (you forgot `-P`).

- Booleans are **system-wide**: they apply to all users and processes, not per user.
- Hundreds exist; one boolean can switch many rules.

| Boolean | Allows |
| --- | --- |
| `httpd_can_network_connect` | Apache to make outgoing connections (reverse proxy) |
| `httpd_can_network_connect_db` | Apache to connect to databases |
| `httpd_enable_homedirs` | serve `~/public_html` |
| `httpd_use_nfs` | serve content from NFS |
| `use_nfs_home_dirs` | logins (sshd etc.) with home directories on NFS |
| `ftpd_anon_write` | anonymous FTP uploads |
| `samba_enable_home_dirs` | share home directories via Samba |

**Finding the right one:** `semanage boolean -l | grep -i <service or resource>`, read the description; or reproduce the problem and run `sealert`/`audit2why`, which often names the boolean; or `man httpd_selinux` (package `selinux-policy-doc`; `man -k _selinux` lists all service pages).

---

## 9. Troubleshooting denials, step by step

1. **Reproduce** the failure.
2. **Confirm it's SELinux:** `getenforce` (Enforcing?), and briefly `setenforce 0` → does it work now? → `setenforce 1` again.
3. **Read the denial:**

   ```bash
   sudo ausearch -m AVC,USER_AVC -ts recent          # raw records, cooked
   sudo ausearch -m AVC -ts recent -c httpd          # only for one command
   sudo sealert -a /var/log/audit/audit.log          # readable analysis + suggested fixes (setroubleshoot-server)
   sudo journalctl -t setroubleshoot                 # summaries with "sealert -l ID" hints
   sudo ausearch -m AVC -ts recent | audit2why       # why it was denied, boolean hints
   ```

4. **Read the AVC record:**

   ```text
   avc: denied { read } for pid=1234 comm="httpd" name="index.html" dev="vda1" ino=5678
        scontext=system_u:system_r:httpd_t:s0 tcontext=unconfined_u:object_r:user_home_t:s0 tclass=file
   ```

   `{ read }` = action, `comm` = program, `scontext` = the process's domain, `tcontext` = the object's type, `tclass` = object class (file, dir, tcp_socket…).

5. **Choose the fix:** wrong file type → fcontext + restorecon; port → semanage port; feature switch → boolean; truly custom need → module.
6. **Verify** in enforcing mode.

**Hidden denials:** some denials are marked `dontaudit` (expected noise) and not logged. If nothing shows up: `sudo semodule -DB` (disable dontaudit, rebuild), reproduce, then `sudo semodule -B` to restore.

---

## 10. Custom policy modules

### 10.1 From denials with audit2allow

```bash
sudo ausearch -m AVC -ts recent --raw | audit2allow -M mymod   # writes mymod.te (readable) + mymod.pp
cat mymod.te                                                   # REVIEW what it allows!
sudo semodule -i mymod.pp
```

`audit2allow` allows exactly what was denied: often too much (e.g. httpd reading all `user_home_t`), and it never creates proper new types. Prefer labels or booleans when they fit.

### 10.2 Writing a module by hand

Allow rule (`my_httpd.te`):

```te
module my_httpd 1.0;

require {
    type httpd_t;
    type var_t;
    class file getattr;
}

allow httpd_t var_t:file getattr;
```

New file type that **nothing** may access (whitelisting means no deny rule is needed):

```te
# secret.te
module secret 1.0;

require {
    attribute file_type;
}

type secret_content_t;
typeattribute secret_content_t file_type;
```

```text
# secret.fc  (path regex, file type flag, context)
/srv/week12-web/policy\.txt  --  system_u:object_r:secret_content_t:s0
```

Build and install:

```bash
checkmodule -M -m -o secret.mod secret.te
semodule_package -o secret.pp -m secret.mod -f secret.fc
sudo semodule -i secret.pp                   # -X 300 = priority; semodule -l lists; -r removes
sudo restorecon -Rv /srv/week12-web          # installing does NOT relabel existing files
ls -Z /srv/week12-web/policy.txt             # secret_content_t
curl http://localhost:18081/policy.txt       # 403: httpd_t has no rule for this type
```

`--` in the `.fc` file = regular files only. Policy macros like `gen_require` need the devel Makefile: `make -f /usr/share/selinux/devel/Makefile secret.pp`.

### 10.3 Permissive domain

```bash
sudo semanage permissive -a httpd_t     # only httpd is permissive; the rest stays enforcing
sudo semanage permissive -l
sudo semanage permissive -d httpd_t
```

Good for tuning one application in production: you collect all its denials without weakening the rest of the system.

---

## 11. Typical exam scenarios

| Situation | Likely fix |
| --- | --- |
| web content in a non-default directory → 403 | `semanage fcontext -a -t httpd_sys_content_t '/dir(/.*)?'` + `restorecon -Rv /dir` |
| file moved from a home dir into the web root → 403 | `restorecon -v file` |
| service fails to bind a non-standard port | `semanage port -a -t <svc>_port_t -p tcp PORT` |
| Apache as reverse proxy can't connect to backend | `setsebool -P httpd_can_network_connect on` |
| SSH key login fails for users with NFS homes | `setsebool -P use_nfs_home_dirs on` |
| sshd on port 2222 won't start | `semanage port -a -t ssh_port_t -p tcp 2222` |
| rsyslog can't write a log outside /var/log | label that directory `var_log_t` |
| root password reset via rd.break | `touch /.autorelabel` before rebooting |
| works on staging (SELinux off), fails in production | read AVCs, fix labels/booleans/ports; never disable |

---

## 12. Packages you may need

| Command | Package |
| --- | --- |
| `semanage`, `audit2allow`, `audit2why` | `policycoreutils-python-utils` |
| `sealert`, setroubleshoot logs | `setroubleshoot-server` |
| `sesearch`, `seinfo` | `setools-console` |
| `checkmodule`, `semodule_package` | `checkpolicy`, `policycoreutils` |
| `*_selinux` man pages | `selinux-policy-doc` |
