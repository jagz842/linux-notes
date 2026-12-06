# RAIDZ1, ZFS layouts, and traditional RAID: choosing a layout for a new NAS

Study notes comparing RAIDZ1 with other ZFS layouts and with traditional RAID. The scenario, drive sizes, and figures are examples, not a verified history.

## The decision

An administrator is planning a small NAS with four 4 TB drives. The first question is whether single parity is enough: RAIDZ1 gives the most usable space, but a second drive failure during a rebuild loses the whole pool. The sections below set out what is needed to decide.

## 1. RAIDZ1 overview

RAIDZ1 is a ZFS software layout, comparable to RAID 5, that stripes data and one parity block across the drives of a virtual device (vdev).

| Property | Detail |
| --- | --- |
| Drive count | Technical minimum of 2; 3 to 5 is the practical standard |
| Fault tolerance | Survives 1 drive failure per vdev. A second failure during a rebuild loses the pool |
| Usable capacity | `(N - 1) × size of the smallest drive`. Four 4 TB drives give 12 TB |
| Sequential read/write | Fast, roughly `N - 1` times a single drive |
| Random IOPS | Slow, about the speed of one drive |
| Main risk | Resilvering (rebuilding) stresses every remaining disk. On drives of 4 TB or more, long rebuilds raise the chance of a second failure |

## 2. ZFS layout comparison

| Layout | Redundancy | Usable capacity | Random IOPS | Best use case |
| --- | --- | --- | --- | --- |
| RAIDZ1 | Single parity (1 drive) | N - 1 drives | Low (1x drive) | Small arrays (drives under 4 TB), SSD pools, secondary backups |
| RAIDZ2 | Double parity (2 drives) | N - 2 drives | Low (1x drive) | General NAS, large media servers (8 TB+ drives) |
| RAIDZ3 | Triple parity (3 drives) | N - 3 drives | Low (1x drive) | Very large vdevs (10 to 15+ large drives) |
| Striped mirrors (RAID 10) | 1 drive per mirror pair | 50% of raw total | High, scales per pair | Virtual machines, databases, easy 2-drive expansion |

**Rule of thumb:** choose RAIDZ2 over RAIDZ1 for large hard drives, so a second failure during a multi-day rebuild is survivable. Choose mirrors when you need high random I/O or fast rebuilds.

## 3. Traditional RAID vs. ZFS (RAID-Z)

| Area | Traditional RAID | ZFS |
| --- | --- | --- |
| Architecture | Block-level layer beneath a separate filesystem (ext4, NTFS, XFS) | Volume management and filesystem combined in one layer |
| Bit rot | No end-to-end checksums, so silent corruption goes undetected | Checksums every block and repairs bad data from parity or mirrors |
| Write hole | Parity and data can desync on power loss. Needs a battery-backed hardware cache | Not affected: atomic copy-on-write transactions never overwrite live data in place |
| Rebuild | Copies every sector, including empty space | Resilvers only stored data, so partly full pools recover faster |
| Hardware | Hardware RAID ties the array to a specific controller. Uses little RAM | Portable across standard HBA/SATA controllers. Wants substantial RAM for the ARC read cache |
| Expansion | Easy to add single drives to RAID 5/6 | Historically meant adding whole vdevs. Single-drive RAIDZ expansion arrived in OpenZFS 2.3 |

## Example commands

Not tested for this note. Replace the pool name and device paths, and run them on a disposable system first.

```bash
# Four-drive RAIDZ1 pool (use /dev/disk/by-id paths in practice)
sudo zpool create tank raidz1 /dev/disk/by-id/DISK1 /dev/disk/by-id/DISK2 /dev/disk/by-id/DISK3 /dev/disk/by-id/DISK4

# Striped mirrors instead
sudo zpool create tank mirror DISK1 DISK2 mirror DISK3 DISK4

zpool status tank
zpool list tank
```

## Gotchas and follow-up

- [ ] Test a resilver in a VM by offlining and replacing a file-backed vdev.
- [ ] Look into ZFS hardware sizing: RAM for the ARC and HBA choice.

## Related notes

- [Find deleted open files with lsof](deleted-open-files.md)
- [LVM](../lvm/README.md)
