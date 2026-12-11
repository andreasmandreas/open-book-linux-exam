# Week 13 — Storage management

Storage is a stack of block devices: disk → partition → optional LUKS → optional LVM → filesystem → mount point; each layer looks like a block device to the one above, and `lsblk --fs` shows the tree.

## The storage stack

- Kernel view, top to bottom: VFS API (`open`, `read` work the same on every filesystem) → filesystem → block layer (I/O schedulers, `struct bio` requests) → device mapper (optional virtual block devices: LUKS, LVM, multipath, snapshots) → drivers (device nodes such as `/dev/vda`, `/dev/sda`, `/dev/nvme0n1`) → hardware interfaces (SATA, SAS, SCSI, NVMe; multipath = several paths for redundancy and load balancing).
- Layers are optional and can be stacked in other orders (LVM on LUKS or LUKS on an LV).
- Reads and writes normally go through the page cache (4 KiB pages in RAM); direct I/O bypasses it. Pages can be moved to swap.
- Filesystem categories: block-based (ext4, xfs, btrfs), network (nfs, smb, ceph), pseudo (`proc`, `sysfs`: kernel info as files), special purpose (`tmpfs`, `devtmpfs` for `/dev`), raw flash (jffs2).

## Partitions and partition tables

- A partition is a contiguous section of a disk described in the partition table. Benefits: separate OS from user data (easier upgrades and reinstalls), dedicated swap, smaller area for diagnostics/fsck, smaller area to snapshot for backups, limit how much one area can fill.

|  | MBR (msdos) | GPT |
| --- | --- | --- |
| Max disk size | 2 TiB | practically unlimited |
| Partitions | 4 primary (more via extended) | 128 by default |
| Table copies | 1 | 2 (header at start + backup at end), CRC checks |
| Firmware | BIOS | UEFI (needs an ESP: FAT32 at `/boot/efi`) |

- Overwriting the label (`mklabel`) destroys the table, not the data; data stays on disk but is unreachable unless the exact table is recreated.
- Partition (GPT PARTUUID) vs filesystem UUID: different IDs. fstab normally uses the filesystem `UUID=` from `blkid`.
- Device names: disk + number (`/dev/vdb1`); a `p` is added when the disk name ends in a digit (`/dev/nvme0n1p1`). `vd*` virtio, `sd*` SCSI/SATA/USB, `nvme*` NVMe.

## parted

```bash
sudo parted /dev/vdb print
sudo parted /dev/vdb mklabel gpt                     # wipes the table
sudo parted /dev/vdb mkpart lvm-demo 1MiB 6145MiB   # start/end from disk start
sudo parted /dev/vdb mkpart swap linux-swap 6145MiB 100%
sudo udevadm settle
```

Changes are written immediately. The fs-type argument is only a hint; `mkfs` creates the filesystem. Start at 1MiB (2048 sectors of 512 B) for alignment.

## udev

- Userspace device manager (part of systemd): receives kernel uevents, creates `/dev` nodes and stable symlinks (`/dev/disk/by-uuid/`, `by-id/`, `by-path/`), runs rules, notifies daemons (e.g. NIC plugged → kernel → udevd → NetworkManager).
- `udevadm settle` (wait for event queue, use in scripts), `udevadm monitor` (KERNEL vs UDEV events; no KERNEL event = hardware/driver issue), `udevadm info --query=property --name=/dev/vdb1` (`ID_FS_UUID` = filesystem UUID, `ID_PART_TABLE_UUID` = table UUID).

## LUKS (Linux Unified Key Setup)

- Encrypts a block device. The data is encrypted with a master (volume) key; the LUKS header stores that key encrypted under each passphrase/key slot (passphrases, FIDO2, YubiKey). Default cipher AES-XTS.
- The OS uses it by unlocking: `cryptsetup open` creates `/dev/mapper/NAME`, a virtual block device that decrypts on the fly; you put a filesystem or LVM on it.
- Protects data at rest (stolen disk or laptop, discarded drives). Does not protect a running unlocked system: the key sits in RAM (cold-boot attacks), root can read it. Cons: CPU overhead, all data lost if every passphrase is lost.

```bash
sudo cryptsetup luksFormat /dev/vdb1      # type YES; destroys data
sudo cryptsetup open /dev/vdb1 cryptdata  # -> /dev/mapper/cryptdata
sudo mkfs.ext4 /dev/mapper/cryptdata
sudo cryptsetup luksDump /dev/vdb1        # header, key slots
sudo umount /mnt/x && sudo cryptsetup close cryptdata
```

`/etc/crypttab` (`name UUID=<luks-uuid> none luks`; `none` = prompt at boot) is processed before fstab.

## LVM (Logical Volume Manager)

- Physical volume (PV): a disk, partition or LUKS mapping initialized for LVM. Volume group (VG): pool made from one or more PVs, cut into physical extents (default 4 MiB). Logical volume (LV): a resizable "virtual partition" carved from a VG that holds a filesystem.
- Benefits: resize online, span disks, add disks later (`vgextend`), snapshots.

```bash
sudo pvcreate /dev/vdb1;  sudo pvs
sudo vgcreate week13vg /dev/vdb1;  sudo vgs
sudo lvcreate -L 5G -n data week13vg   # or -l 100%FREE
sudo lvs   # LV at /dev/week13vg/data = /dev/mapper/week13vg-data -> /dev/dm-N
```

Never put `dm-N` names in config; they change with creation order.

## Filesystems and mounting

- Linux filesystems: ext2/3/4, XFS (RHEL default), btrfs, FAT32/vfat, NTFS, ZFS. Goals: fast indexing, integrity, permissions/ACLs, journaling.
- Journaling: changes are first written to a journal, so after a crash the filesystem replays or discards them instead of being left inconsistent; `fsck` (`e2fsck`, `xfs_repair`) checks and repairs, and at boot replays the journal quickly.
- `mkfs.ext4 [-L label] dev`, `mkfs.xfs dev`, `blkid dev`, `mount dev /mnt/x`, `umount /mnt/x` (busy? `lsof`/`fuser -vm`), `findmnt [-T path]`, `df -hT`, `mount -o remount,ro /mnt/x`. Options: `ro`, `noatime`, `noexec`, `nofail`.
- `lost+found` is created by `mkfs.ext4` for fsck recoveries. A fresh filesystem's root is owned by root; `chown` after mounting.

## /etc/fstab

```text
# device         mount point        type  options                                  dump pass
UUID=1234-...    /mnt/ics0021-data  ext4  defaults                                 0    2
UUID=abcd-...    /mnt/optional      ext4  defaults,nofail,x-systemd.device-timeout=5s 0 2
UUID=5678-...    none               swap  defaults                                 0    0
```

- pass: 1 = root, 2 = others, 0 = no fsck. dump: legacy, 0.
- systemd turns each line into a `.mount` unit (`systemd-escape --path --suffix=mount /mnt/optional`). After editing: `systemctl daemon-reload`, then test with `mount -a` / `swapon -a` and `findmnt --verify` before rebooting. A broken entry can drop boot into emergency mode; `nofail` lets boot continue but apps may then write into the empty mount point.

## Resizing

- Grow: LV first, then filesystem (`lvextend -L +2G /dev/vg/data` + `resize2fs /dev/vg/data`, or `lvextend -r`). ext4 and XFS grow online; XFS uses `xfs_growfs /mountpoint`.
- Shrink (ext4 only, offline): `umount` → `e2fsck -f` → `resize2fs dev 1G` → `lvreduce -L 1G dev` → mount and verify. Shrinking the LV before the filesystem cuts off data. `lvreduce -r` does it in the right order.
- XFS cannot be shrunk; back up, recreate, restore.

## Swap

- Disk space used as overflow memory for rarely used pages (and hibernation). Trade-off: more capacity and fewer OOM kills vs much slower than RAM (thrashing). SSD wear is a minor concern today.
- Partition/LV or swap file (as fast today). Has no filesystem and is never mounted.
- `mkswap dev` → `swapon dev` → fstab `UUID=... none swap defaults 0 0` (`pri=` for priority) → `swapon -a`. Check with `swapon --show`, `free -h`. Swap file: `fallocate -l 1G /swapfile; chmod 600 /swapfile; mkswap; swapon`.
- `vm.swappiness` (0–100) tunes how eagerly the kernel swaps.
- Confidentiality risk: memory pages (passwords, keys) can land on disk in plain text and survive; encrypt swap.

## Inspection cheat sheet

`lsblk -f` (tree, FSTYPE `crypto_LUKS`, `LVM2_member`, `swap`), `lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS`, `blkid`, `pvs/vgs/lvs` (`*display` for detail), `findmnt`, `df -h`, `lspci | grep -i storage`, `cat /etc/fstab /etc/crypttab`.
