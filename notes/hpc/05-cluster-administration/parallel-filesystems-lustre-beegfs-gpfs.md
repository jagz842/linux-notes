# Parallel filesystems: Lustre, BeeGFS, and IBM Storage Scale (GPFS)

Added: 2027-01-01
Topic: hpc/05-cluster-administration
Status: to-review

[HPC roadmap](../README.md)

## When 200 compute nodes wrote a checkpoint at the exact same second

A climate simulation running on 200 nodes finishes timestep 1,000 and dumps a 4 TB restart file. On a single-server NFS share with a 25 Gbps link (~3 GB/s max), all 200 nodes sit idle for over 22 minutes waiting for disk writes to finish.

On a **parallel filesystem** (Lustre) backed by 24 storage targets over InfiniBand, the file is **striped** across all 24 targets simultaneously. All 200 nodes stream directly to the storage servers in parallel at 120 GB/s, finishing the 4 TB checkpoint in 34 seconds.

## What I learned

A **parallel filesystem** decouples **metadata** (file names, permissions, directory layout) from **bulk file data**, and stripes file data across dozens or hundreds of independent storage servers so aggregate bandwidth scales linearly as you add hardware.

### Core architecture (using Lustre terminology)

| Component | Role | Bottleneck if overloaded |
| --- | --- | --- |
| **MDS / MDT** (Metadata Server / Target) | Handles `open()`, `stat()`, `ls`, `mkdir`, and tracks which storage targets hold each file | Millions of tiny files (`find`, Conda envs, unpacked datasets) saturate the MDS |
| **OSS / OST** (Object Storage Server / Target) | Stores the actual striped chunks of file data on NVMe/RAID arrays | Large sequential reads/writes scale linearly with the number of OSTs |
| **Client** (Compute nodes) | Queries the MDS once to open a file, then reads/writes directly to the OSTs over InfiniBand/RDMA or Ethernet | Misaligned stripe counts (e.g., 1 OST for a 1 TB file) throttle a single job to one server |

### Comparing the big three HPC parallel filesystems

| Filesystem | License & ecosystem | Strengths | Trade-offs |
| --- | --- | --- | --- |
| **Lustre** | Open source (GPLv2); dominant on Top500 supercomputers | Extreme sequential throughput (100s of GB/s to TB/s), RDMA/LNet native, mature MPI-IO integration | Complex administration; kernel-module dependency on servers/clients; sensitive to small-file metadata storms |
| **BeeGFS** | Open-core (ThinkParQ); very popular on small-to-medium & AI clusters | Much simpler to deploy and tune than Lustre; scales metadata across multiple servers easily; supports RDMA and NVMe-on-compute ("BeeOND" burst buffers) | Smaller Top500 footprint than Lustre; enterprise features (mirroring/HA) require license |
| **IBM Storage Scale (GPFS)** | Commercial (IBM) | Rock-solid enterprise reliability, strong metadata and small-file performance, built-in tiering/snapshots/AFM caching, widely used for `/project` and `/scratch` | Proprietary licensing cost; requires IBM support contract |

### File striping explained

When a large file (e.g., 500 GB HDF5 output written by 128 MPI ranks) is created on Lustre:
- **Stripe count (`-c`):** How many OSTs the file is spread across (`-c 1` for small files, `-c -1` to stripe across *all* OSTs for huge parallel files).
- **Stripe size (`-S`):** Chunk size per OST before moving to the next OST (typically `1M` to `4M`).
- Striping is set on a **directory** *before* files are created; existing files keep whatever striping they were created with.

## Why it matters

- Understanding metadata vs. data paths explains why `ls -l` or unpacking 100,000 tiny files hurts every user on the cluster (MDS bottleneck), whereas streaming a 500 GB HDF5 file flies (OST parallelism).
- Setting proper directory striping (`lfs setstripe`) before a big MPI-IO run can increase write throughput by 5×–20×.

## Example or commands

### Inspecting and tuning Lustre striping (`lfs`)

```bash
# Check overall Lustre capacity and per-OST fullness
lfs df -h /scratch

# Check your space and inode quota on Lustre
lfs quota -hu "$USER" /scratch

# Create a directory for huge parallel checkpoints striped across 8 OSTs (4 MiB chunks)
mkdir -p /scratch/$USER/large_checkpoints
lfs setstripe -c 8 -S 4M /scratch/$USER/large_checkpoints

# Verify the striping policy on that directory or a specific file
lfs getstripe /scratch/$USER/large_checkpoints
```

### Inspecting BeeGFS status and striping (`beegfs-ctl`)

```bash
# Check BeeGFS storage and metadata targets
beegfs-df

# Set directory striping to 4 storage targets with 2 MiB chunks
beegfs-ctl --setpattern --chunksize=2m --numtargets=4 /scratch/$USER/large_checkpoints
```

## Verification

Not yet tested on a live Lustre/BeeGFS deployment; `lfs df`/`lfs setstripe`/`lfs getstripe` and `beegfs-df`/`beegfs-ctl` commands follow upstream Lustre and BeeGFS administration manuals.

## Gotchas and follow-up

- **Never stripe small files across many OSTs:** Striping a 10 KB file across 8 OSTs wastes metadata locks and slows down reads. Keep default `-c 1` for normal files and only widen striping on directories holding multi-GB files.
- **Avoid `ls -l` on huge Lustre directories:** Plain `ls` queries only the MDS, whereas `ls -l` must contact every OST to fetch exact file sizes—running `ls -l` on 100,000 files can take minutes.
- **Watch OST imbalance:** If one OST fills to 100%, writes pinned to that OST fail with `No space left on device` even when `lfs df -h` shows terabytes free on other OSTs.
- [ ] Read your target cluster's storage documentation to see whether `/scratch` runs Lustre, BeeGFS, or GPFS and what its default stripe count is.
- [ ] Next note: [High-speed networking: InfiniBand and RDMA](high-speed-networking-infiniband-rdma.md).

## Sources and related notes

- Lustre Operations Manual: <https://doc.lustre.org/lustre_manual.xhtml>
- BeeGFS Documentation: <https://doc.beegfs.io/>
- Related: [Storage tiers: home, project, and scratch](../02-using-a-cluster/storage-tiers-home-project-scratch.md), [Shared storage with NFS](shared-storage-with-nfs.md)
