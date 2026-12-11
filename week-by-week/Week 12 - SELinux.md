# Week 12 — SELinux

SELinux is a mandatory access control layer in the kernel that answers "Can this subject do this action on this object?" from a central whitelist policy, after normal Unix permissions have already allowed the access.

## DAC vs MAC

- DAC (discretionary): the owner sets permissions (`chmod`, ACLs). MAC (mandatory): permissions are set centrally by policy and enforced by the kernel; neither the owner nor root can override them.
- Both are checked: Unix DAC first, then SELinux. Access needs both to allow it. If SELinux allows but DAC denies, the access is denied.
- SELinux whitelists: anything not explicitly allowed is denied (a blacklist would need every bad case listed).
- SELinux was started by the NSA in the 1990s and is the main Linux Security Module (LSM) on RHEL; Debian/Ubuntu use AppArmor.
- Architecture: the process makes a system call → the kernel asks the LSM hook → SELinux checks the policy (recent decisions cached in the Access Vector Cache, AVC) → allow or deny + audit log.

## Why use it

- Fine-grained subject→object mapping, centrally managed (ACLs are per file and owner-controlled).
- Fine-grained actions beyond rwx: bind to a port, connect, transition domain, getattr, mmap\_zero.
- Controls ports (a firewall cannot restrict which process binds which port).
- Labels are stored per inode (xattr), not per path, so hard links cannot bypass them.
- Root and owners cannot bypass it; strong audit logs and troubleshooting tools; permissive mode for testing; MLS/MCS.

## Attacks it mitigates (examples from the lecture)

- DNS zone tampering when BIND's `allow-update` is open: boolean `named_write_master_zones=off` stops `named_t` writing `named_zone_t`.
- Web path traversal (`../`): `httpd_t` may read `httpd_sys_content_t` but not `user_home_t`, `admin_home_t` and so on.
- Kernel NULL-pointer bugs (CVE-2019-9213): `mmap_zero` permission is denied (boolean `mmap_low_allowed`).
- Takeaway: SELinux sets the baseline behaviour of services like a firewall does for the network; correct configuration and patching are still needed.

## Vocabulary

| Term | Meaning | Example |
| --- | --- | --- |
| Context (label) | user:role:type:level | `system_u:system_r:httpd_t:s0` |
| SELinux user (`_u`) | class of user; many Linux users map to one | `unconfined_u`, `user_u`, `sysadm_u`, `system_u` |
| Role (`_r`) | purpose of the subject | `system_r`, `object_r` (files), `webadm_r` |
| Type (`_t`) | category of a file, port, socket; decides most rules | `httpd_sys_content_t`, `user_home_t` |
| Domain | the type of a process | `httpd_t` |
| Level | MLS sensitivity + MCS categories | `s0`, `s0-s0:c0.c1023` |
| Policy | the whole active rule set (usually `targeted`) |  |
| Module | piece of policy that defines types, file-context rules and allow rules | `.pp` from `.te` + `.fc` |
| Boolean | on/off switch for rules prepared by policy authors | `httpd_can_network_connect`, `httpd_enable_homedirs` |

- File `system_u:object_r:httpd_sys_content_t:s0`: SELinux user `system_u`, role `object_r` (all files), type `httpd_sys_content_t` (web content Apache may read), level `s0`.
- A typical login shell is `unconfined_u:unconfined_r:unconfined_t:s0-s0:c0.c1023` (`id -Z`). Unconfined does not mean unrestricted: some rules (e.g. mmap\_zero, MCS) still apply, and programs you start can transition into confined domains.
- Only one policy is active (normally `targeted`: confines selected services, leaves users unconfined; `mls` is optional).

## MLS and MCS

- MLS (Multi-Level Security): sensitivities `s0`–`s15` like military classification; each file one sensitivity, each process a clearance range; Bell–LaPadula "no read up" plus write equality (write only at your level). Not enabled by default.
- MCS (Multi-Category Security): categories `c0`–`c1023` for compartments (c100 finance, c101 HR). `c100.c102` = range, `c100,c102` = list. Used for containers and VMs (sVirt).

## Modes

- Enforcing (deny + log), permissive (log only; useful because the app keeps running so you see every denial, not just the first), disabled (no enforcement, no labeling, no logs).
- `getenforce`, `sestatus`, `setenforce 0|1` (runtime). Persistent: `SELINUX=enforcing` in `/etc/selinux/config`. Boot params: `enforcing=0` (permissive for one boot), `selinux=0` (disabled). Permanently disable on RHEL 9 only via `grubby --update-kernel ALL --args selinux=0`; it cannot be disabled at runtime.
- Fix order instead of disabling: 1) switch a boolean, 2) fix labels, 3) extend the policy with a module, 4) make one domain permissive (`semanage permissive -a httpd_t`), 5) global permissive. Disabling is rarely justified.

## Inspecting contexts

- Files `ls -Z`, processes `ps -eZ` / `ps axZ`, ports `semanage port -l`, login mapping `semanage login -l`, roles `seinfo -r`, users `seinfo -u`, booleans `getsebool -a` / `semanage boolean -l`, rules `sesearch --allow -s httpd_t`.

## Labeling files

| Tool | Effect |
| --- | --- |
| `chcon -t httpd_sys_content_t file` | temporary: survives reboot, lost on `restorecon` or relabel |
| `matchpathcon /path` | show what the policy says the label should be |
| `restorecon -Rv /path` | reset labels to the policy (+ local rules) |
| `semanage fcontext -a -t httpd_sys_content_t '/srv/web(/.*)?'` then `restorecon -Rv /srv/web` | persistent local rule (`file_contexts.local`); list with `semanage fcontext -l -C` |
| `touch /.autorelabel` + reboot | relabel all filesystems (slow on big storage) |

- New files inherit labels from their parent directory or `.fc` rules. `mv` within a filesystem keeps the label (same inode); `cp` creates a new inode with the destination's label unless `cp --preserve=context` or `cp -a`.
- Ports: `semanage port -a -t http_port_t -p tcp 8080`.
- Booleans: `setsebool -P httpd_can_network_connect on` (`-P` = persistent).

## Troubleshooting denials

- Denials are AVC records in `/var/log/audit/audit.log` (auditd) and summarized in the journal by setroubleshoot.
- `ausearch -m AVC,USER_AVC -ts recent -c httpd` (cooked: time, syscall, exit, command, executable; `--raw` for tools). `sealert -l ID` gives readable analysis with plugin suggestions and confidence scores.
- `audit2allow -M mymod < raw-denials` writes `mymod.te` and `mymod.pp`, then `semodule -i mymod.pp`. It allows everything that was denied and never creates proper types, so review it first.
- Hidden `dontaudit` rules can suppress denials: `semodule -DB` disables them, `semodule -B` restores.

## Writing a policy module

```te
module my_httpd 1.0;
require {
    type httpd_t;
    type var_t;
    class file getattr;
}
allow httpd_t var_t:file getattr;
```

```te
# new file type (secret.te)
module secret 1.0;
require { attribute file_type; }
type secret_content_t;
typeattribute secret_content_t file_type;
```

```text
# secret.fc
/srv/week12-web/policy\.txt  --  system_u:object_r:secret_content_t:s0
```

```bash
checkmodule -M -m -o secret.mod secret.te
semodule_package -o secret.pp -m secret.mod -f secret.fc
sudo semodule -i secret.pp        # -X priority; semodule -l lists, -r removes
sudo restorecon -Rv /srv/week12-web   # installing does not relabel existing files
```

A new type with no allow rules is unreadable by `httpd_t` automatically (whitelist), so no deny rule is needed. Macros like `gen_require` need `make -f /usr/share/selinux/devel/Makefile`.

## Typical exam scenarios

- Apache `DocumentRoot /srv/my-dear-docs` gives 403: files are `var_t`/`default_t`. Fix with `semanage fcontext -a -t httpd_sys_content_t '/srv/my-dear-docs(/.*)?'` + `restorecon -Rv`.
- App works in staging (no SELinux) but not production: read AVCs with `ausearch`/`sealert`, then try a boolean, fix labels or the port type, or write a minimal module; never just disable SELinux.
- Making one domain permissive while tuning a custom config keeps the rest of the system enforced and shows all denials for that app.
