# Week 13 (extended): Storage management

Storage on Linux is a stack of **block devices**: disk → partition → (optional) LUKS encryption → (optional) LVM → filesystem → mount point. Each layer presents a block device to the layer above. `lsblk -f` shows the whole tree.

Short version: [week-by-week/Week 13](../week-by-week/Week%2013%20-%20Storage%20management.md)

---

## 1. The storage stack

```
application:  open(), read(), write()
      │
VFS (virtual filesystem: same API for every filesystem)
      │
filesystem:   xfs, ext4, btrfs, vfat, nfs …          ← mkfs, mount
      │
(page cache: 4 KiB pages in RAM; direct I/O bypasses it)
      │
block layer:  I/O schedulers, request queues
      │
device mapper (optional): LUKS, LVM, multipath, snapshots   ← /dev/mapper/*, /dev/dm-N
      │
drivers:      /dev/vda, /dev/sda, /dev/nvme0n1 (+ partitions)
      │
hardware:     virtio, SATA, SAS, NVMe (multipath = several paths to one disk)
```

Layers are optional and can be combined in different orders (LVM on LUKS, or LUKS on an LV).

### Filesystem categories

| Category | Examples | Notes |
| --- | --- | --- |
| block-based | **xfs** (RHEL default), ext4, btrfs, vfat | on a disk/partition/LV |
| network | nfs, smb/cifs, cephfs | files on another machine |
| pseudo | proc, sysfs | kernel information as files |
| special purpose | tmpfs (RAM), devtmpfs (`/dev`) | |

---

## 2. Device names and inspection

| Name | Device |
| --- | --- |
| `/dev/vda`, `/dev/vdb` | virtio disks (KVM/OpenStack VMs) |
| `/dev/sda`, `/dev/sdb` | SCSI/SATA/USB (and VirtualBox) |
| `/dev/nvme0n1` | NVMe disk (controller 0, namespace 1) |
| `/dev/vdb1`, `/dev/sda2` | partitions |
| `/dev/nvme0n1p1` | partition (a `p` is added when the disk name ends in a digit) |
| `/dev/mapper/NAME`, `/dev/dm-N` | device-mapper devices (LVM, LUKS) |

```bash
lsblk                                  # tree: disks, partitions, LVs, mount points
lsblk -f                               # + FSTYPE, LABEL, UUID, mount point
lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS
sudo blkid                             # UUIDs, labels, types of all block devices
sudo parted /dev/vdb print             # partition table
df -hT                                 # mounted filesystems, size, use, type
findmnt                                # mount tree; findmnt /mnt/data for one
swapon --show                          # active swap
```

**Never use `/dev/dm-N` names in configuration**: they depend on creation order. Use UUIDs, labels or `/dev/VG/LV`.

---

## 3. udev

`udevd` (part of systemd) receives kernel events when devices appear, creates the `/dev` nodes and **stable symlinks** (`/dev/disk/by-uuid/`, `by-id/`, `by-path/`, `by-label/`), applies rules and notifies other services (e.g. NetworkManager when a NIC appears).

```bash
sudo udevadm settle                       # wait until all events are processed (use in scripts after parted)
sudo udevadm monitor                      # watch KERNEL and UDEV events live (plug something in)
udevadm info --query=property --name=/dev/vdb1 | grep -E 'ID_FS_UUID|ID_PART'
```

If `udevadm monitor` shows no KERNEL event when you add a disk, the problem is in hardware or the driver, not in udev.

---

## 4. Partitions

### 4.1 Why partition

Separate OS and user data (reinstall without losing data), a dedicated swap area, limit how much one area can fill up (logs can't fill `/`), smaller areas for fsck and snapshots, different filesystems or mount options per area.

### 4.2 MBR vs GPT

| | MBR (msdos) | GPT |
| --- | --- | --- |
| Max disk size | 2 TiB | practically unlimited |
| Partitions | 4 primary (or 3 + extended with logical ones) | 128 by default |
| Copies of the table | 1 | 2 (start + backup at the end), with CRC checksums |
| Firmware | BIOS | UEFI (needs an EFI System Partition, FAT32, mounted at `/boot/efi`) |

- Writing a new label (`mklabel`) destroys the **table**, not the data blocks. The data is still there but unreachable unless the exact same table is recreated.
- A GPT partition has its own **PARTUUID**; the filesystem inside has a separate **UUID**. fstab normally uses the filesystem `UUID=` from `blkid`.

### 4.3 Step by step: partition with parted

```bash
lsblk                                            # make sure /dev/vdb is the EMPTY spare disk
sudo parted /dev/vdb print                       # "unrecognised disk label" = empty
sudo parted /dev/vdb mklabel gpt
sudo parted /dev/vdb mkpart data xfs 1MiB 1025MiB
sudo parted /dev/vdb mkpart lvmpart 1025MiB 3073MiB
sudo parted /dev/vdb set 2 lvm on
sudo parted /dev/vdb mkpart swap linux-swap 3073MiB 3585MiB
sudo udevadm settle
sudo parted /dev/vdb unit MiB print
lsblk /dev/vdb
```

- The arguments are `NAME FSTYPE START END`, measured from the start of the disk. Start at **1MiB** for alignment.
- The fstype argument is only a hint written to the table; the filesystem is created later with `mkfs`. Valid tokens include `xfs`, `ext4`, `linux-swap` (not `swap`), `fat32`.
- parted writes changes **immediately** (no "write" step like fdisk).
- `print` shows decimal units by default (537MB = 512MiB); `unit MiB print` shows what you typed.
- Interactive mode: `sudo parted /dev/vdb`, then `help mkpart`, `print`, `quit`.

---

## 5. Filesystems and mounting

### 5.1 Journaling

A journaling filesystem first records **what it's about to change** in a journal. After a crash it replays or discards the journal instead of being left half-updated, so recovery takes seconds instead of a full scan. `fsck` (`e2fsck` for ext4, `xfs_repair` for XFS) checks and repairs filesystems; XFS's repair isn't run automatically at boot.

| | XFS | ext4 |
| --- | --- | --- |
| RHEL default | yes | no |
| Grow online | yes (`xfs_growfs MOUNTPOINT`) | yes (`resize2fs DEVICE`) |
| **Shrink** | **no** | yes, offline |
| Create | `mkfs.xfs dev` | `mkfs.ext4 dev` (also creates `lost+found`) |

### 5.2 Step by step: create and mount persistently

```bash
sudo mkfs.xfs -L data /dev/vdb1              # -L = label (optional)
sudo mkdir -p /mnt/data
sudo mount /dev/vdb1 /mnt/data               # test mount
df -hT /mnt/data
sudo umount /mnt/data

sudo blkid /dev/vdb1                         # copy the UUID="…"
sudo vim /etc/fstab
#   UUID=<uuid>  /mnt/data  xfs  defaults  0 0
sudo systemctl daemon-reload                 # systemd regenerates mount units from fstab
sudo mount -a                                # mounts everything in fstab not yet mounted
findmnt /mnt/data
sudo findmnt --verify                        # checks all fstab lines (no output/errors = OK)
```

A freshly created filesystem's root directory is owned by root. `chown` it **after** mounting, or you change the empty mount-point directory underneath instead.

### 5.3 `/etc/fstab` fields

```text
# device             mount point   type  options                                   dump pass
UUID=1234-abcd       /mnt/data     xfs   defaults                                  0    0
/dev/vg01/lv01       /mnt/lv01     ext4  defaults                                  0    2
LABEL=myswap         none          swap  defaults                                  0    0
UUID=5678-ef01       /mnt/usb      xfs   defaults,nofail,x-systemd.device-timeout=5s 0 0
server:/export       /mnt/nfs      nfs   rw,sync                                   0    0
```

| Field | Meaning |
| --- | --- |
| device | `UUID=`, `LABEL=`, `/dev/VG/LV`, `/dev/mapper/…`, `server:/path` (avoid `/dev/sdX`: can change) |
| mount point | directory (`none` for swap) |
| type | `xfs`, `ext4`, `swap`, `nfs`, `vfat` … (`auto` works for local filesystems only) |
| options | `defaults` (rw, suid, dev, exec, auto, nouser, async); also `ro`, `noexec`, `nosuid`, `noatime`, `nofail`, `_netdev` |
| dump | legacy backup flag, `0` |
| pass | fsck order at boot: `1` root, `2` other ext4, `0` none (XFS and swap: 0) |

**A broken fstab line can stop the boot.** systemd waits ~90 s for a missing device, then drops into **emergency mode**. Always test with `mount -a` and `findmnt --verify` before rebooting. `nofail` lets boot continue without that mount (use for optional disks), but then programs may write into the empty mount-point directory.

### 5.4 Other mount tasks

```bash
sudo mount -o remount,ro /mnt/data     # change options without unmounting
sudo umount /mnt/data                  # "target is busy"? find who uses it:
sudo lsof +f -- /mnt/data;  sudo fuser -vm /mnt/data
cd /                                   # your own shell inside it also counts
```

---

## 6. LVM (Logical Volume Manager)

### 6.1 Concepts

```
disks/partitions/LUKS  →  PV (physical volume)
            PV + PV     →  VG (volume group): a pool, cut into physical extents (PE, default 4 MiB)
            VG          →  LV (logical volume): a flexible "partition" made of extents → filesystem
```

| Term | Is | Create |
| --- | --- | --- |
| PV | a block device initialized for LVM | `pvcreate /dev/vdb2` |
| VG | a pool of storage from one or more PVs | `vgcreate vg01 /dev/vdb2` |
| PE | allocation unit of a VG (`-s` sets the size) | `vgcreate -s 8M …` |
| LV | a slice of a VG used like a partition | `lvcreate -n data -L 1G vg01` |

Benefits: resize volumes online, span several disks, add disks later (`vgextend`), move data between disks (`pvmove`), snapshots.

### 6.2 Step by step: create an LV and mount it

```bash
sudo pvcreate /dev/vdb2
sudo vgcreate vg01 /dev/vdb2                 # VG size = sum of its PVs (you can't "give a VG a size")
sudo lvcreate -n data -L 1G vg01             # or -l 100%FREE, or -l 256 (extents)
sudo mkfs.xfs /dev/vg01/data
sudo mkdir -p /mnt/data
echo '/dev/vg01/data  /mnt/data  xfs  defaults  0 0' | sudo tee -a /etc/fstab
sudo systemctl daemon-reload && sudo mount -a
sudo pvs; sudo vgs; sudo lvs                 # summaries (pvdisplay/vgdisplay/lvdisplay for detail)
```

The LV appears as `/dev/vg01/data` = `/dev/mapper/vg01-data` (both are links to `/dev/dm-N`). Using `/dev/vg01/data` in fstab is fine and survives reformatting (the UUID would change).

**Extent size pitfall:** every LV is a whole number of extents. With `-s 2G`, an LV of "1G" is rounded up to 2 GiB. Check with `vgdisplay vg01 | grep "PE Size"`; change an empty VG with `vgchange -s 4M vg01`.

### 6.3 Growing

```bash
sudo vgextend vg01 /dev/vdc1                 # add another PV if the VG is full (vgs: VFree)
sudo lvextend -r -L +500M /dev/vg01/data     # -r also grows the filesystem
# or in two steps:
sudo lvextend -L 1.5G /dev/vg01/data
sudo xfs_growfs /mnt/data                    # XFS: takes the MOUNT POINT
sudo resize2fs /dev/vg01/data                # ext4: takes the DEVICE
df -h /mnt/data
```

`-L 1.5G` = total size; `-L +500M` = add 500 MiB. Growing works while mounted. Order: **LV first, then filesystem**.

### 6.4 Shrinking (ext4 only)

```bash
sudo umount /mnt/data
sudo e2fsck -f /dev/vg01/data
sudo resize2fs /dev/vg01/data 800M           # filesystem FIRST
sudo lvreduce -L 800M /dev/vg01/data         # then the LV
sudo mount -a; df -h /mnt/data
# shortcut that does fsck + resize in the right order:
sudo lvreduce -r -L 800M /dev/vg01/data
```

Shrinking the LV before the filesystem cuts off the end of the filesystem and destroys data. **XFS can't shrink**: back up, `lvremove`, `lvcreate` at the new size, `mkfs.xfs`, restore, and update fstab if it used the UUID (mkfs creates a new one).

---

## 7. Swap

Swap is disk space used as overflow for memory pages that haven't been used recently (and for hibernation).

| Pros | Cons |
| --- | --- |
| more usable memory, fewer out-of-memory kills | much slower than RAM; heavy swapping ("thrashing") makes the system unusable |
| idle pages make room for disk cache | pages (passwords, keys) can land on disk unencrypted; encrypt swap if that matters |

Swap can be a partition, an LV or a swap file (equally fast today). It has no filesystem and isn't mounted.

**Step by step: swap partition with a label, persistent**

```bash
sudo parted /dev/vdb mkpart swap linux-swap 3073MiB 3585MiB && sudo udevadm settle
sudo mkswap -L myswap /dev/vdb3        # writes the swap signature (+ label), prints the UUID
sudo swapon /dev/vdb3                  # activate now
echo 'LABEL=myswap  none  swap  defaults  0 0' | sudo tee -a /etc/fstab
sudo swapoff /dev/vdb3 && sudo swapon -a     # test the fstab line
swapon --show; free -h
```

- Label an existing swap area: `sudo swapoff /dev/vdb3; sudo swaplabel -L myswap /dev/vdb3; sudo swapon /dev/vdb3` ("Text file busy" = it's still active).
- Priority: `defaults,pri=10` (higher used first).
- Swap file: `sudo fallocate -l 1G /swapfile && sudo chmod 600 /swapfile && sudo mkswap /swapfile && sudo swapon /swapfile`, fstab `/swapfile none swap defaults 0 0`.
- `vm.swappiness` (0–100, default 60) tunes how eagerly the kernel swaps.

---

## 8. LUKS encryption

LUKS encrypts a block device. The data is encrypted with a random **master key**; the LUKS header stores that master key encrypted under each **key slot** (a passphrase, keyfile, FIDO2 token…), so you can change passphrases without re-encrypting. Default cipher: AES-XTS.

**Protects:** data at rest (stolen laptop or disk, discarded drives). **Doesn't protect:** a running, unlocked system (the key is in RAM; root can read the data). Lose all passphrases and the data is gone.

**Step by step: encrypted volume, unlocked at boot**

```bash
sudo cryptsetup luksFormat /dev/vdb4          # type YES in capitals; destroys existing data
sudo cryptsetup open /dev/vdb4 secret         # creates /dev/mapper/secret (asks the passphrase)
sudo mkfs.xfs /dev/mapper/secret
sudo mkdir -p /secret
sudo mount /dev/mapper/secret /secret
sudo cryptsetup luksDump /dev/vdb4            # header: version, cipher, key slots, UUID

# persistent:
sudo blkid /dev/vdb4                          # UUID of the LUKS container (TYPE="crypto_LUKS")
echo "secret  UUID=<luks-uuid>  none  luks" | sudo tee -a /etc/crypttab
echo "/dev/mapper/secret  /secret  xfs  defaults  0 0" | sudo tee -a /etc/fstab
sudo systemctl daemon-reload
```

- `/etc/crypttab` fields: mapping name, device, key file (`none` = ask at boot), options. It's processed before fstab.
- `lsblk -f` shows `crypto_LUKS` for the container and the filesystem on the mapping.
- Close: `sudo umount /secret && sudo cryptsetup close secret`.
- Add a passphrase: `sudo cryptsetup luksAddKey /dev/vdb4`.
- If root or `/usr` is on LUKS, the initramfs must contain it: `dracut -f` (week 14).

---

## 9. Full worked scenario (review lab style)

Task: "Create VG `extra_storage` (2 GiB) with a 1 GiB LV `vol_home`, XFS, mounted persistently on `/user-homes`, plus a 512 MiB swap partition that's active at boot."

```bash
lsblk                                                   # spare disk: /dev/vdc
sudo parted /dev/vdc mklabel gpt
sudo parted /dev/vdc mkpart lvm 1MiB 2049MiB            # 2 GiB → VG size
sudo parted /dev/vdc set 1 lvm on
sudo parted /dev/vdc mkpart swap linux-swap 2049MiB 2561MiB
sudo udevadm settle

sudo pvcreate /dev/vdc1
sudo vgcreate extra_storage /dev/vdc1                   # default 4 MiB extents
sudo lvcreate -n vol_home -L 1G extra_storage
sudo mkfs.xfs /dev/extra_storage/vol_home
sudo mkdir -p /user-homes
echo '/dev/extra_storage/vol_home  /user-homes  xfs  defaults  0 0' | sudo tee -a /etc/fstab

sudo mkswap /dev/vdc2
echo "UUID=$(sudo blkid -s UUID -o value /dev/vdc2)  none  swap  defaults  0 0" | sudo tee -a /etc/fstab

sudo systemctl daemon-reload
sudo mount -a && sudo swapon -a
sudo findmnt --verify
sudo lvs extra_storage; df -h /user-homes; swapon --show
```

Then reboot (if allowed) and check again.

---

## 10. Common mistakes

| Mistake | Fix |
| --- | --- |
| working on the system disk | check `lsblk` first; use the empty spare disk |
| `mkpart … swap` | type token is `linux-swap` |
| VG "too big/small" | VG size = partition size; `-s` is extent size |
| LV rounded up unexpectedly | extent size; `vgdisplay \| grep "PE Size"` |
| `lvreduce` before `resize2fs` | filesystem first, or `lvreduce -r` |
| trying to shrink XFS | recreate it |
| fstab UUID outdated after mkfs | `blkid` again, or use `/dev/VG/LV` |
| untested fstab, then reboot | `mount -a`, `findmnt --verify` first |
| `swaplabel`: "Text file busy" | `swapoff` first |
| `vgdisplay` hangs | another LVM command holds the lock (e.g. waiting for a y/n prompt in another window) |
