# Week 14 (extended): Boot process and troubleshooting

Booting is a chain of stages: each stage loads the next into memory and hands over control. Knowing the order tells you **where** a boot failed and therefore **which tool** fixes it: firmware settings, the GRUB menu, kernel arguments, the initramfs, or systemd targets.

Short version: [week-by-week/Week 14](../week-by-week/Week%2014%20-%20Boot%20process%20and%20troubleshooting.md)

---

## 1. The boot chain (UEFI, RHEL 9)

1. **Power on.** The CPU starts executing at a fixed address (the reset vector, `0xFFFFFFF0` on x86), which is mapped to the firmware's flash chip.
2. **Firmware (UEFI)** starts. (Legacy **BIOS** is the older, more limited predecessor.)
3. **POST** (Power-On Self Test) checks CPU, RAM and devices; failures are reported with beep codes or LEDs.
4. The firmware reads its **boot entries** from NVRAM (`BootOrder`, `Boot0001`…; shown by `efibootmgr -v`) and tries them in order: disks (via their EFI System Partition), network boot (PXE/HTTP), USB (default path `\EFI\BOOT\BOOTX64.EFI`).
5. It reads the **ESP** (EFI System Partition: a FAT32 partition, mounted at `/boot/efi` once Linux runs).
6. With Secure Boot, it verifies and starts **shim** (`/boot/efi/EFI/redhat/shimx64.efi`, the first-stage bootloader).
7. shim verifies and starts **GRUB 2** (`grubx64.efi`, the second stage).
8. GRUB reads its config: `/boot/efi/EFI/redhat/grub.cfg` is a small stub that points to `/boot/grub2/grub.cfg`; the menu entries come from **Boot Loader Specification** files in `/boot/loader/entries/`.
9. GRUB shows the menu, takes the default entry after the timeout (or your choice), and loads the **kernel** (`/boot/vmlinuz-VERSION`) and the **initramfs** (`/boot/initramfs-VERSION.img`) into memory, passing the **kernel command line**.
10. The **kernel** initializes hardware and memory, unpacks the initramfs into a RAM filesystem (tmpfs) as a temporary `/`, and starts `/init` from it, which is **systemd**.
11. **systemd in the initramfs** works towards `initrd.target`: loads storage drivers, unlocks LUKS, activates LVM/RAID, then mounts the real root filesystem (from `root=`) on **`/sysroot`** (`sysroot.mount`).
12. `initrd-switch-root.service` runs **switch-root**: `/sysroot` becomes `/`, and the initramfs contents are freed.
13. systemd **re-executes itself** from the real root (`/sbin/init` → `/usr/lib/systemd/systemd`), keeping PID 1.
14. The real systemd starts **`default.target`** (usually `multi-user.target` or `graphical.target`): mounts from fstab, network, services, login prompts (`getty.target`).

**Legacy BIOS** (e.g. SeaBIOS on course VMs) differs in steps 4–8: the BIOS runs boot code from the disk's MBR, which loads GRUB from `/boot`; there's no ESP, shim or Secure Boot. Check the mode: `ls /sys/firmware/efi` exists only after a UEFI boot.

### Which stage failed?

| Symptom | Stage |
| --- | --- |
| no picture, beeps | hardware / POST |
| "No bootable device", firmware menu | boot entries / disk / ESP |
| `grub>` prompt or "grub rescue" | GRUB config or files missing |
| GRUB menu OK, then kernel panic "unable to mount root fs" | kernel args (`root=`) or initramfs (driver, LUKS, LVM) |
| drops to a `dracut` shell | initramfs couldn't find/mount root |
| "Timed out waiting for device", emergency mode | **fstab** / a mount after switch-root |
| boots, but a service is failed | systemd unit (week 6) |

---

## 2. Key components explained

### POST and firmware

POST verifies the hardware before anything is loaded. UEFI firmware then knows how to read FAT32 and run `.efi` programs directly, so the bootloader is just a file on the ESP.

### GRUB 2

Shows the menu, lets you **edit an entry for one boot** (`e`), loads kernel + initramfs, and passes the kernel command line. Configuration:

| File | Role |
| --- | --- |
| `/etc/default/grub` | settings: `GRUB_TIMEOUT`, `GRUB_CMDLINE_LINUX` (default kernel args) |
| `/boot/grub2/grub.cfg` | **generated**: don't edit; regenerate with `grub2-mkconfig -o /boot/grub2/grub.cfg` |
| `/boot/loader/entries/*.conf` | one file per installed kernel (BLS); managed with `grubby` |

### Kernel and initramfs

- `vmlinuz`: the compressed kernel (a self-extracting image; with the EFI stub it's a signed PE executable).
- **initramfs**: a compressed cpio archive with a minimal root filesystem: the drivers and tools needed to **find and mount the real root**.

Why an initramfs exists: the kernel can't contain every possible storage driver, and mounting root may need userspace tools: `cryptsetup` (LUKS), `lvm`, `mdadm` (software RAID), network setup (NFS/iSCSI root). A system with root on a plain disk whose driver is built into the kernel could boot without one.

(`initrd` is the older variant: a filesystem image mounted as a RAM disk. The name survives in `initrd.target`, `rd.*` arguments.)

### `/sysroot` and switch-root

Inside the initramfs, the real root is mounted at `/sysroot`. switch-root makes it `/`. That's why at the `rd.break` shell you work with `/sysroot`, while in emergency mode (after switch-root) the real root is already `/`.

### PID 1

systemd is the first userspace process: it starts all others, supervises them, and adopts orphaned processes. If PID 1 dies, the kernel panics.

---

## 3. Kernel command line

```bash
cat /proc/cmdline
# BOOT_IMAGE=(hd0,gpt2)/vmlinuz-5.14.0-… root=/dev/mapper/rl-root ro crashkernel=… resume=… rd.lvm.lv=rl/root rd.lvm.lv=rl/swap rhgb quiet
```

| Argument | Meaning |
| --- | --- |
| `root=` | device containing the root filesystem |
| `ro` | mount root read-only first (fsck), remounted rw later |
| `rd.lvm.lv=VG/LV` | activate this LV in the initramfs |
| `rd.luks.uuid=` | unlock this LUKS device in the initramfs |
| `rd.break` | stop in the initramfs shell before switch-root |
| `systemd.unit=X.target` | boot into this target instead of the default |
| `enforcing=0` / `selinux=0` | SELinux permissive / disabled for this boot |
| `console=ttyS0` / `tty0` | where kernel and console output goes (serial / screen) |
| `rhgb quiet` | graphical boot, fewer messages (remove them to see boot messages) |
| `ipv6.disable=1` | example of a module parameter |

Full lists: `man 7 kernel-command-line`, `man 7 dracut.cmdline`.

### Temporary (one boot): edit in GRUB

1. Reboot; at the GRUB menu press **any arrow key** to stop the countdown.
2. Highlight the entry, press **`e`**.
3. Go to the line starting with `linux` (Ctrl+E jumps to its end), add the argument.
4. **Ctrl+X** (or F10) boots it. Nothing is saved.

### Persistent: grubby

```bash
sudo grubby --info=ALL                    # all entries: kernel, args, root
sudo grubby --default-kernel              # which kernel boots by default
sudo grubby --set-default /boot/vmlinuz-5.14.0-…
sudo grubby --update-kernel=ALL --args="ipv6.disable=1"
sudo grubby --update-kernel=ALL --remove-args="rhgb quiet"
sudo grubby --info=DEFAULT | grep args    # check (applies at the next boot)
```

`--update-kernel=ALL` updates every installed kernel **and** (on RHEL 9) the default command line used for kernels installed later. `DEFAULT` or a single path only changes that one entry.

---

## 4. Secure Boot

Each stage **verifies the signature** of the next before running it:

1. firmware → shim (signed with Microsoft's UEFI CA, whose key is in the firmware's `db`; revoked signatures in `dbx`);
2. shim → GRUB (Red Hat's key built into shim, plus **MOK**, machine owner keys you enroll);
3. GRUB → kernel;
4. kernel → kernel modules (unsigned modules are refused).

It guarantees that only signed, unmodified boot code runs (blocks bootkits). It doesn't protect a running system or encrypt data.

```bash
mokutil --sb-state                 # SecureBoot enabled/disabled
sudo mokutil --import mykey.der    # enroll your own key (confirmed in MokManager at next boot)
```

Self-built kernel modules (e.g. third-party drivers) must be signed with an enrolled key, or Secure Boot must be off.

---

## 5. systemd targets

| Target | System state |
| --- | --- |
| `graphical.target` | multi-user + graphical login |
| `multi-user.target` | full system, text logins (servers) |
| `rescue.target` | single-user root shell; local filesystems mounted, basic services; asks for root's password |
| `emergency.target` | minimal root shell; root filesystem mounted **read-only**, almost nothing else |
| `initrd.target` | goal inside the initramfs |

```bash
systemctl get-default                          # target used at boot
sudo systemctl set-default multi-user.target   # persistent (symlink /etc/systemd/system/default.target)
sudo systemctl isolate rescue.target           # switch NOW; stops units not needed by the target
systemctl list-units --type=target             # currently active targets
systemctl list-dependencies multi-user.target
```

For one boot only: kernel argument `systemd.unit=rescue.target` (or `emergency.target`).

`isolate` vs `start`: `start` adds a target's units to what's running; `isolate` also stops everything that target doesn't need.

---

## 6. initramfs tools (dracut)

**When to rebuild:** after changing anything needed to **mount root**: new storage controller or driver, LUKS on root (crypttab entry for it), LVM or RAID for root, root filesystem UUID/type, network root, early-loaded module options in `/etc/modprobe.d/`. Kernel package updates rebuild it automatically. Data mounts (`/mnt/...`, `/home` on its own disk) are **not** in the initramfs: they come from the real `/etc/fstab` after switch-root.

```bash
sudo cp /boot/initramfs-$(uname -r).img /boot/initramfs-$(uname -r).img.bak   # backup
sudo dracut -f                                     # rebuild for the running kernel
sudo dracut -f --kver 5.14.0-427.el9.x86_64        # for a specific kernel
sudo dracut -f --no-hostonly                       # generic image with all drivers (moving disks between machines)
lsinitrd | less                                    # dracut modules + file list
lsinitrd -f /etc/crypttab                          # show one file inside
dracut --print-cmdline                             # rd.* args this system needs
```

- dracut builds from the **current** system: a broken config gets packed in too, so fix config first, then rebuild.
- `--hostonly` (default) includes only what this machine needs.
- A "dracut module" is a feature bundle (lvm, crypt, nfs…), not a kernel module.
- Unpack to inspect: `mkdir /tmp/ir && cd /tmp/ir && lsinitrd --unpack`. Images can contain several archives (e.g. early CPU microcode first); `/usr/lib/dracut/skipcpio` skips the first.
- Debian/Ubuntu equivalent: `update-initramfs -u`.

---

## 7. Recovery procedures, step by step

### 7.1 Reset a forgotten root password (`rd.break`)

1. Reboot. At the GRUB menu press `e` on the default entry.
2. At the end of the `linux` line, add **`rd.break`** (on some setups also `enforcing=0`, which avoids the relabel; the course method uses autorelabel). Ctrl+X.
3. You get a `switch_root:/#` shell **inside the initramfs**. The real root is mounted **read-only** at `/sysroot`.
4. Make it writable and enter it:

   ```bash
   mount -o remount,rw /sysroot
   chroot /sysroot
   ```

   `chroot` makes `/sysroot` the apparent `/`, so `passwd` edits the real `/etc/shadow` using the real system's tools.
5. Set the password and schedule a relabel:

   ```bash
   passwd root
   touch /.autorelabel
   ```

   SELinux policy isn't loaded at this point, so the rewritten `/etc/shadow` gets no correct label; without a relabel, logins could fail after boot.
6. `exit` (leave chroot), `exit` again (continue booting). The system relabels all files (takes a while), reboots once more, and then accepts the new password.

### 7.2 Fix a broken `/etc/fstab` (emergency mode)

Symptom: boot waits ("A start job is running for dev-disk-by…" / "Timed out waiting for device"), then "You are in emergency mode".

1. Enter **root's password** at the emergency prompt. (If you don't land there automatically, add `systemd.unit=emergency.target` to the kernel line.)
2. The real root **is** `/` now, but read-only:

   ```bash
   mount -o remount,rw /
   ```

3. Find the bad entry:

   ```bash
   mount -a               # prints the failing line's error
   findmnt --verify       # lists fstab problems
   blkid; lsblk -f        # real UUIDs/devices for comparison
   ```

4. Fix it: correct the UUID or device, fix the mount point or type, comment the line out (`#`), or add `nofail` for an optional disk: `vi /etc/fstab`.
5. Apply and test:

   ```bash
   systemctl daemon-reload
   mount -a               # no errors now
   ```

6. `reboot`, or `exit`/Ctrl+D to continue booting.

A missing mount-point **directory** doesn't cause this (systemd creates it); a missing **device** does. No initramfs rebuild is needed for data mounts.

### 7.3 Boot into a different target to repair something

Add `systemd.unit=rescue.target` (more services, local filesystems) or `emergency.target` (minimal) to the kernel line, log in as root, fix, `systemctl default` or reboot.

### 7.4 Root filesystem not found

GRUB menu works, but boot ends in a `dracut:/#` shell or "Cannot open root device". Firmware, GRUB and kernel are fine; the **initramfs** can't find or mount root. Check:

- the `root=` and `rd.lvm.lv=`/`rd.luks.uuid=` arguments (`grubby --info=DEFAULT`);
- whether the initramfs has the needed driver or module (`lsinitrd | grep -i lvm`);
- whether the root UUID changed;

then rebuild with `dracut -f` (from a rescue environment or an older kernel entry if needed).

### 7.5 Endless "start job" at boot

Wait for its timeout, or reboot with `systemd.mask=NAME.service` (skip that unit once) or `systemd.debug_shell` (root shell on tty9: `systemctl list-jobs`, `systemctl cancel JOBID`), then fix the cause (usually fstab, crypttab or a service without a timeout).

---

## 8. Analysing a boot afterwards

```bash
journalctl -b                    # this boot
journalctl -b -1 -p err          # errors of the previous boot (needs a persistent journal)
journalctl --list-boots
systemctl --failed
systemd-analyze                  # time spent: firmware, loader, kernel, initrd, userspace
systemd-analyze blame            # units sorted by start-up time
systemd-analyze critical-chain   # the chain the boot waited on (@ = activated at, + = took)
systemd-analyze security         # exposure score per service
findmnt --verify                 # fstab check
```

---

## 9. Installing RHEL

| Image | Content | Use |
| --- | --- | --- |
| DVD ISO | installer + all packages | offline installs |
| minimal ISO (Rocky) | installer + a small package set | small servers, practice VMs |
| boot ISO | installer only | packages downloaded during install (network needed) |
| cloud / KVM guest image | pre-installed disk (`.qcow2`), configured by **cloud-init** | clouds, OpenStack, quick VMs |
| WSL image | Linux under Windows | |

Verify downloads: `sha256sum image.iso` against the published `CHECKSUM` file.

**Anaconda** is the installer (graphical, or text mode with the boot argument `inst.text`). **Kickstart** automates it: a text file answering every installer question, given with `inst.ks=http://server/ks.cfg` (often via PXE). After a manual install, the answers are saved as `/root/anaconda-ks.cfg`, a good template. A kickstart can define: install source and packages/modules, partitioning and filesystems (incl. LVM, LUKS), network, users and passwords, time zone and NTP, SELinux mode, firewall, services, a logging server, and `%pre`/`%post` scripts.

---

## 10. Common mistakes

| Mistake | Fix |
| --- | --- |
| `rd.break` but forgot `remount,rw /sysroot` | "Read-only file system" |
| `passwd` without `chroot` | changes the initramfs, not the real system |
| forgot `touch /.autorelabel` | login fails after reboot (SELinux labels) |
| emergency mode: editing without `remount,rw /` | "Read-only file system" |
| `/sysroot` in emergency mode | root is already `/` there |
| editing `/boot/grub2/grub.cfg` | use `grubby` or `/etc/default/grub` + `grub2-mkconfig` |
| `grubby --update-kernel=DEFAULT` | only one kernel; use `ALL` for "persistent" |
| `isolate` for "boot into X from now on" | `set-default` |
| rebuilding the initramfs for a data mount | not needed: fix fstab, `daemon-reload` |
| rebooting with an untested fstab | `mount -a` + `findmnt --verify` first |
