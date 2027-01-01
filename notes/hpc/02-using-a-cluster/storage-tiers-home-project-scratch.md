# Storage tiers: home, project, and scratch

Added: 2027-01-01
Topic: hpc/02-using-a-cluster
Status: to-review

[HPC roadmap](../README.md)

## When a 200-task job array froze the entire cluster's `/home`

A user submits a 200-task job array that writes 50,000 tiny temporary files per task into `/home/$USER/tmp_out/`. Within ten minutes, not only do their own jobs stall, but every user on the login nodes notices `ls` and `vim` hanging for 30 seconds at a time.

`/home` was a small, backed-up NFS server meant for scripts and dotfiles—not 10 million concurrent file creations from compute nodes. Worse, the user hit their **inode quota** (file count limit) long before running out of gigabytes, causing every job to fail with `No space left on device` even though `df -h` showed free space.

## What I learned

HPC clusters split storage into **tiers** because no single filesystem is simultaneously cheap, huge, ultra-fast, and backed up. Matching your data to the right tier prevents lost results, quota crashes, and angry storage administrators.

### Comparing standard HPC storage tiers

| Tier | Typical path | Underlying tech | Quota (size & files) | Backed up? | Purged? | Best used for |
| --- | --- | --- | --- | --- | --- | --- |
| **Home** | `/home/$USER` | NFS / ZFS | Small (e.g., 20–100 GB, strict file count) | Yes (snapshots/backups) | Never | Source code, job scripts, SSH keys, dotfiles, small configs |
| **Project / Work** | `/project/<group>` or `/work/<group>` | GPFS / Lustre / NFS | Medium–Large (1–100+ TB, shared by group) | Often (or snapshots) | Never | Shared reference datasets, curated final results, team Conda/Apptainer images |
| **Scratch** | `/scratch/$USER` | Parallel FS (Lustre, BeeGFS, GPFS) | Very large (10–100+ TB, generous bandwidth) | **No** | **Yes** (files untouched for 30–90 days are auto-deleted) | Active job inputs, checkpoints, large intermediate outputs |
| **Node-local** | `$TMPDIR` or `/tmp` on compute node | Local NVMe / SSD | Node disk size (e.g., 500 GB – 4 TB) | **No** | **Immediate** (wiped when job ends) | Millions of small temporary files, SQLite DBs, ML dataset caches, heavy random I/O |

### Capacity quota vs. inode (file count) quota

Shared filesystems enforce **two** independent quotas:
1. **Space quota:** Total bytes stored (GB / TB).
2. **Inode (file count) quota:** Total number of files and directories.

Conda environments, Python `venv`s, `node_modules`, and unpacked image datasets easily contain 50,000–500,000 tiny files. Even if they only take 2 GB of disk space, they can exhaust your home directory's inode quota—and slow down metadata servers (`MDS`) on Lustre/BeeGFS.

### Parallel filesystem I/O habits

Parallel filesystems (Lustre, BeeGFS, GPFS) are engineered for **large sequential reads and writes** across many storage servers (`OST`s), not millions of tiny random reads/writes:

- **Stage small-file workloads to `$TMPDIR`:** Copy a single `.tar` or SquashFS archive from `/project` or `/scratch` to node-local NVMe (`$TMPDIR`) at job start, unpack or mount it locally, run the computation, and tar the final results back to `/scratch` before the job exits.
- **Bundle Conda/Python environments in containers:** Packing a Conda environment into an Apptainer `.sif` image turns 80,000 small files on `/home` into **1** file that loads much faster on compute nodes.
- **Use binary/parallel formats:** Prefer HDF5, NetCDF, Parquet, or Zarr over millions of tiny `.csv` or `.txt` files.

## Why it matters

- Putting active job I/O on `/scratch` or `$TMPDIR` keeps `/home` responsive and prevents jobs from dying on small home quotas.
- Copying final results off `/scratch` into `/project` (or institutional archive storage) protects you from automatic scratch purges.
- Understanding inode quotas explains the confusing `Disk quota exceeded` / `No space left on device` error when gigabytes are still free.

## Example or commands

### Checking space and inode quotas

Quota commands vary by filesystem, so check your cluster's docs for the site wrapper (often `myquota`, `diskusage_report`, or `quota -s`):

```bash
# Standard Linux filesystem usage (space and inodes)
df -h /home /scratch
df -ih /home /scratch

# Lustre-specific quota check (on Lustre filesystems)
lfs quota -hu "$USER" /scratch

# Find which directories under $HOME hold the most files (inode hogs)
find "$HOME" -xdev -printf '%h\n' | sort | uniq -c | sort -rn | head -n 15
```

### Staging data to node-local `$TMPDIR` inside a Slurm script

```bash
#!/bin/bash
#SBATCH --job-name=staged_io
#SBATCH --cpus-per-task=8
#SBATCH --mem=16G
#SBATCH --time=02:00:00

set -euo pipefail

# Fall back to /tmp if the cluster does not set SLURM_TMPDIR
WORKDIR="${SLURM_TMPDIR:-/tmp}/${SLURM_JOB_ID}"
mkdir -p "$WORKDIR"

# Ensure results are copied back even if the script exits early (except SIGKILL)
cleanup() {
    tar -cf "/scratch/$USER/results_${SLURM_JOB_ID}.tar" -C "$WORKDIR/out" . 2>/dev/null || true
    rm -rf "$WORKDIR"
}
trap cleanup EXIT

# 1. Stage single archive from shared storage to fast local NVMe
cp "/project/lab/datasets/tiles_100k.tar" "$WORKDIR/"
tar -xf "$WORKDIR/tiles_100k.tar" -C "$WORKDIR/"
mkdir -p "$WORKDIR/out"

# 2. Run heavy random-I/O workload against local NVMe
./process_tiles --input "$WORKDIR/tiles" --output "$WORKDIR/out"
```

### Level 2 lab project: single-VM Slurm sandbox

To practice all of Level 2 without waiting for cluster access, spin up a single Ubuntu 24.04 VM and install Slurm locally:

```bash
# On a disposable Ubuntu 24.04 VM (not a shared host)
sudo apt update && sudo apt install -y slurm-wlm munge
```

After configuring a single-node `/etc/slurm/slurm.conf` (pointing `SlurmctldHost` and `NodeName` to your VM's hostname, with `munge`, `slurmctld`, and `slurmd` running), run through these three exercises:
1. Submit a batch script with `sbatch` that prints `hostname`, `$SLURM_JOB_ID`, and `$TMPDIR`.
2. Open an interactive shell with `srun --pty bash` and verify it appears in `squeue`.
3. Submit a 10-task job array (`--array=1-10%2`) reading from a manifest file and verify throttling.

(Full multi-node Slurm configuration—`munge`, `slurmctld`, `slurmd`, and `slurmdbd`—is covered in detail in Level 5.)

## Verification

Not yet tested on a live parallel filesystem (`lfs quota` is Lustre-specific). The `df -ih`, `find`, and `trap cleanup EXIT` staging script are standard GNU/Bash utilities. Verify the single-VM Slurm exercises in a disposable VM before moving to Level 3.

## Gotchas and follow-up

- **Never use `touch` to defeat a scratch purge policy:** Administrators monitor for automated `find /scratch -exec touch` scripts; bypassing purge policies violates cluster rules and risks account suspension. Move data you need to keep to `/project` or archive storage.
- **Keep `XDG_CACHE_HOME`, `PIP_CACHE_DIR`, and `HF_HOME` off `/home`:** Tools like `pip`, `conda`, Hugging Face, and Apptainer default to caching gigabytes of files in `~/.cache`. Point those environment variables to `/scratch/$USER/.cache` in your job scripts.
- **`trap cleanup EXIT` does not run on `SIGKILL` (`OOM` or `TIMEOUT`):** If a job is killed hard by Slurm, files left in `$TMPDIR` are lost. Checkpoint periodically to `/scratch` for long runs.
- [ ] Check your own machine or cluster's inode usage with `df -ih` and find your largest file-count directories.
- [ ] Level 2 complete! Next: [Level 3: Parallel programming](../README.md#level-3-parallel-programming).

## Sources and related notes

- Lustre `lfs quota` documentation: <https://doc.lustre.org/lustre_manual.xhtml>
- Related: [Anatomy of an HPC cluster](../01-foundations/anatomy-of-an-hpc-cluster.md), [Filesystems and storage](../../file-system/README.md), [Case study: containerized simulation environments on a Slurm cluster](../case-studies/containerized-simulation-environments.md)
