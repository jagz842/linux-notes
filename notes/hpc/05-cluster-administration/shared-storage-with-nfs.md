# Shared storage with NFS

Added: 2027-01-01
Topic: hpc/05-cluster-administration
Status: to-review

[HPC roadmap](../README.md)

## When a soft NFS mount silently corrupted checkpoint files

A cluster admin mounts `/home` and `/software` on compute nodes using the `soft` NFS mount option so nodes won't hang if the storage server reboots. During a brief 20-second network switch reload, 40 running MPI jobs receive silent I/O timeout errors (`EIO`) on writes—some crash, while others keep running and write truncated checkpoint files without realizing it.

Switching to `hard` mounts (with `nfsvers=4.2` and `nconnect=4`) ensured compute nodes paused and retried safely until the server returned, preserving data integrity.

## What I learned

**NFS (Network File System)** is the standard shared POSIX filesystem on small-to-medium HPC clusters for **`/home`**, **`/opt/software`** (modules/Spack), and small **`/project`** directories. Every login and compute node sees the exact same directory tree so job scripts, binaries, and Slurm output logs are immediately visible everywhere.

### Key NFSv4 mount options for HPC compute nodes

| Option | Recommended value | Why it matters |
| --- | --- | --- |
| `vers=4.2` | NFSv4.2 | Single TCP port (`2049`), firewall-friendly, better locking and server-side copy than NFSv3 |
| `hard` vs. `soft` | **`hard`** (always for read-write data) | Retries indefinitely on transient network blips instead of returning silent write errors (`soft` risks data corruption) |
| `rsize` / `wsize` | `1048576` (1 MiB) | Larger read/write RPC payloads improve sequential throughput |
| `nconnect=4` | `4`–`8` (Linux 5.3+) | Opens multiple parallel TCP connections to the NFS server, dramatically increasing throughput on 25/100GbE links |
| `noatime` | Enabled | Stops compute nodes from sending metadata write RPCs every time a shared library or Python file is read |
| `ro` (on `/software`) | Read-only on compute nodes | Prevents runaway jobs from modifying shared software; improves client-side caching |
| `_netdev` | Enabled in `/etc/fstab` | Tells `systemd` to wait until the network is up before attempting to mount |

### Important `/etc/exports` server options

| Option | Purpose |
| --- | --- |
| `rw` / `ro` | Read-write (`/home`) vs. read-only (`/opt/software`) |
| `sync` | Server confirms writes hit stable storage before replying (safer than `async`) |
| `root_squash` (default) | Maps remote `root` (UID 0) to `nobody` so a compromised compute node cannot overwrite root-owned files on the NFS server |
| `no_subtree_check` | Disables expensive parent-directory checks on every RPC (recommended by `exportfs`) |

### Where NFS hits its limits

Because all traffic goes through a **single NFS server** (one CPU, one network link, one set of disks), NFS is great for `/home` and `/software`—but collapses when hundreds of compute nodes stream terabytes of checkpoint data simultaneously. That is where **parallel filesystems** (Lustre, BeeGFS, GPFS) take over.

## Why it matters

- Slurm jobs expect `/home/$USER` and `/opt/software` to exist at identical paths across login and compute nodes.
- Misconfigured UIDs/GIDs or `no_root_squash` on NFS exports are classic sources of permission bugs and privilege escalation.

## Example or commands

### Server side (storage/head node, Ubuntu 24.04)

```bash
sudo apt update && sudo apt install -y nfs-kernel-server

# Create export directories
sudo mkdir -p /export/home /export/software

# /etc/exports — restrict to the private cluster subnet (10.0.1.0/24)
cat <<'EOF' | sudo tee -a /etc/exports
/export/home     10.0.1.0/24(rw,sync,no_subtree_check,root_squash)
/export/software 10.0.1.0/24(ro,sync,no_subtree_check,root_squash)
EOF

# Apply exports and verify
sudo exportfs -ra
sudo exportfs -v
```

### Client side (compute and login nodes)

```bash
sudo apt update && sudo apt install -y nfs-common
sudo mkdir -p /home /opt/software

# Add to /etc/fstab
cat <<'EOF' | sudo tee -a /etc/fstab
10.0.1.1:/export/home     /home          nfs4  rw,hard,vers=4.2,rsize=1048576,wsize=1048576,nconnect=4,noatime,_netdev  0  0
10.0.1.1:/export/software /opt/software  nfs4  ro,hard,vers=4.2,rsize=1048576,wsize=1048576,nconnect=4,noatime,_netdev  0  0
EOF

sudo mount -a
nfsstat -m   # Verify negotiated NFS version and options
```

## Verification

Not yet tested on a multi-node lab; `/etc/exports`, `exportfs -ra`, `nfsstat -m`, and NFSv4.2 `nconnect=4` options are standard on Ubuntu 24.04 / RHEL 9 kernels.

## Gotchas and follow-up

- **Tune NFS server thread count (`RPCNFSDCOUNT`):** Default Linux installations often start only 8 `nfsd` threads. On a cluster serving 32+ compute nodes, increase threads (e.g., 64–128 in `/etc/nfs.conf` under `[nfsd] threads=64`) to prevent client queuing.
- **Avoid `hard` hangs on rebooting clients without `autofs` or clean shutdown ordering:** Always include `_netdev` (or `x-systemd.automount`) in `/etc/fstab` so nodes don't stall for 90 seconds during boot if the NFS server is offline.
- **Keep `idmapd` domain consistent (or match numeric UIDs via LDAP):** With `sec=sys` (default) on modern kernels, NFSv4 uses numeric UIDs/GIDs when they match; if usernames map to `nobody:nogroup`, check `/etc/idmapd.conf` and LDAP/SSSD consistency.
- [ ] Export `/export/shared` from one VM and mount it on a second VM with `vers=4.2,hard,nconnect=4`, then inspect `nfsstat -m`.
- [ ] Next note: [Parallel filesystems: Lustre, BeeGFS, and IBM Storage Scale (GPFS)](parallel-filesystems-lustre-beegfs-gpfs.md).

## Sources and related notes

- `nfs(5)` and `exports(5)` man pages (`man 5 nfs`)
- Related: [Storage tiers: home, project, and scratch](../02-using-a-cluster/storage-tiers-home-project-scratch.md), [Filesystems and storage](../../file-system/README.md)
