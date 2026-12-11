# Week 14 — Boot process and troubleshooting

Booting is a chain of stages, each loading the next into memory and jumping to its first instruction: firmware → shim → GRUB → kernel + initramfs → systemd in the initramfs → real root → real systemd → `default.target`.

## UEFI boot on RHEL, step by step

1. Power on: the CPU starts at the reset vector (`0xFFFFFFF0` on x86), mapped to the firmware flash chip.
2. CPU jumps into the firmware (UEFI; BIOS is the older, more limited predecessor).
3. POST (Power-On Self Test): probes CPU, RAM and other hardware; fails with beep codes or LEDs.
4. Firmware enumerates boot options (ESP entries, network boot PXE/HTTP, UEFI shell, removable media via `\EFI\BOOT\BOOTX64.EFI`) stored in NVRAM (`Boot0001`, `BootOrder`) and picks the highest priority.
5. Firmware reads the ESP (EFI System Partition: FAT32, mounted at `/boot/efi`).
6. Firmware verifies and runs the first-stage bootloader `/boot/efi/EFI/redhat/shimx64.efi`.
7. shim verifies and starts the second-stage bootloader `grubx64.efi` (GRUB2).
8. GRUB reads `/boot/efi/EFI/redhat/grub.cfg`, a stub pointing to `/boot/grub2/grub.cfg`; entries live in `/boot/loader/entries/` (BLS).
9. GRUB selects an entry (user choice or default at timeout), loads the kernel (`vmlinuz`) and `initramfs` into memory and hands control to the kernel with its command line.
10. The kernel initializes, unpacks the initramfs into a tmpfs as temporary `/` and runs `/init` (systemd).
11. systemd in the initramfs works towards `initrd.target`: loads drivers, unlocks LUKS, activates LVM, and `sysroot.mount` mounts the real root (from `root=`) at `/sysroot`.
12. `initrd-switch-root.service` runs `switch_root`: `/sysroot` becomes `/` and the initramfs contents are freed.
13. The temporary systemd re-executes itself as the real `/sbin/init` (`execve`, keeping PID 1).
14. Real systemd starts `default.target` (e.g. `multi-user.target`); `getty.target` gives login prompts.

Legacy BIOS (as on the course VMs, SeaBIOS) instead loads GRUB from the MBR boot code. `ls /sys/firmware/efi` exists only after a UEFI boot, so the system does know its boot mode.

## Key components

- POST: verifies hardware is present and working before anything boots.
- ESP: FAT32 partition holding `.efi` programs (bootloaders, firmware tools); GPT + UEFI needs it, mounted at `/boot/efi`.
- GRUB2: shows the menu, lets you edit entries, loads kernel + initramfs with the kernel command line and passes control to the kernel. Firmware (via shim) hands control to GRUB; GRUB hands it to the kernel.
- `vmlinuz`: the compressed kernel (bzImage: decompressor + kernel; with EFI stub it is a signed PE file). `initramfs`: compressed cpio archive of a small root filesystem unpacked into RAM. `initrd`: older variant, a filesystem image mounted as a RAM disk.
- Why the initramfs: to load drivers not built into the kernel (storage controllers, out-of-tree modules) and run userspace tools needed to mount root (cryptsetup for LUKS, lvm, RAID, NFS/iSCSI). Without these needs a system could boot without it.
- `/sysroot`: where the real root is mounted inside the initramfs before switching.
- PID 1 (`/sbin/init` → `/usr/lib/systemd/systemd`): first userspace process; starts and supervises all others, is the ancestor of every process and adopts orphans.
- Kernel arguments: `root=` = which device holds the root filesystem; `console=` = where kernel/console output goes (e.g. `ttyS0` serial, `tty0`). Others: `ro`, `quiet`, `rd.*` for dracut (`rd.break`, `rd.lvm.lv=`, `rd.luks.uuid=`), `systemd.unit=`, `selinux=0`, `enforcing=0`, `ipv6.disable=1`. See `cat /proc/cmdline`.

## Secure Boot

- Every stage verifies the signature of the next before running it; the anchor of trust is the firmware and its key database (`db` allowed, `dbx` revoked).
- Chain: firmware checks shim (signed by Microsoft UEFI CA) → shim checks GRUB (Red Hat key built into shim, plus MOK owner keys) → GRUB checks the kernel → the kernel checks modules (unsigned modules refused).
- Guarantee: only signed, untampered boot code runs, blocking bootkits. It does not protect a running system or encrypt data.
- Own modules: sign them and enroll your key with `mokutil --import key.der`. `mokutil --sb-state` shows status.

## systemd targets

| Target | State |
| --- | --- |
| `graphical.target` | multi-user + display manager |
| `multi-user.target` | full system without GUI (servers) |
| `rescue.target` | single-user root shell, local filesystems, basic services |
| `emergency.target` | minimal root shell, root mounted read-only, nothing else |
| `initrd.target` | goal inside the initramfs |

- `default.target` is a symlink (`/etc/systemd/system/default.target`) to the target reached at boot: `systemctl get-default`, `systemctl set-default multi-user.target`. One boot only: `systemd.unit=rescue.target` on the kernel line.
- `systemctl start` a target adds its dependencies; `systemctl isolate` also stops everything not needed. `systemctl list-dependencies default.target`.

## Boot entries and kernel arguments

- Temporary (one boot): in GRUB press `e`, edit the `linux` line, boot with Ctrl+X or F10.
- Persistent: `grubby --info=ALL`, `grubby --default-kernel`, `grubby --update-kernel=ALL --args="ipv6.disable=1"`, `--remove-args=`. Applies at next boot. Defaults in `/etc/default/grub` + `grub2-mkconfig -o /boot/grub2/grub.cfg`; never hand-edit generated `grub.cfg`.
- UEFI entries: `efibootmgr -v` (UEFI boots only).

## initramfs tools

- Rebuild when adding storage drivers or changing LUKS/LVM/root setup (`/etc/crypttab`, root fstab entry): `dracut -f` (RHEL), `update-initramfs -u` (Debian). Package managers rebuild it on kernel updates.
- dracut builds from the current system state (a broken config gets packed in); keep a backup copy. `--hostonly` (default, only this machine's drivers) vs `--no-hostonly` (generic). `dracut --print-cmdline` shows needed `rd.*` args.
- Inspect: `lsinitrd` (dracut modules + file list; a dracut module is a feature bundle, not a kernel module), `ls -lh /boot/initramfs-*`. Unpack: `lsinitrd --unpack` in a target dir or `/usr/lib/dracut/skipcpio` + `cpio -idm` (image can contain several archives, e.g. early microcode).

## Recovery techniques

- Emergency target: add `systemd.unit=emergency.target` → root password → `mount -o remount,rw /` → fix (e.g. `/etc/fstab`) → `exit` continues boot.
- `rd.break`: stops inside the initramfs before switch-root, real root read-only at `/sysroot`. `mount -o remount,rw /sysroot` → `chroot /sysroot` (so commands use the real system's binaries and `/etc`) → fix → `touch /.autorelabel` (SELinux policy is not loaded, so edited files like `/etc/shadow` lose labels) → `exit`, `exit`.
- Reset a forgotten root password: `rd.break` → remount rw → `chroot /sysroot` → `passwd root` → `touch /.autorelabel` → exit twice.
- GRUB loads but root is not found: firmware, bootloader and kernel worked; the failure is in the initramfs stage. Check `root=` / `rd.*` args, missing storage/LUKS/LVM modules in the initramfs (rebuild with dracut), changed UUIDs, fstab/crypttab.

## Post-boot analysis

- `journalctl -b` (this boot), `-b -1` (previous; needs persistent journal), `--list-boots`, `-p err`.
- `systemctl --failed`, `systemctl status UNIT`, `findmnt --verify` (check fstab; `echo $?` = 0 is fine).
- `systemd-analyze time` (kernel/initrd/userspace durations), `blame` (slowest units), `critical-chain` (what boot waited on; `@` activation time, `+` duration), `security` (service exposure scores).

## Installing RHEL

- Images: DVD ISO (full, offline install), minimal ISO (small working system, add packages later), boot ISO (installer only, packages from the network), cloud images (with cloud-init), live images, WSL. Verify with `sha256sum`.
- Anaconda is the installer; Kickstart files automate it (boot option `inst.ks=URL`, often via PXE). A kickstart can define packages/modules, users, install source, partitions and filesystems, network, firewall, SELinux, timezone/locale, logging server and `%pre`/`%post` scripts. Template saved at `/root/anaconda-ks.cfg`.
