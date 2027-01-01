# Connecting to a login node and transferring data

Added: 2027-01-01
Topic: hpc/02-using-a-cluster
Status: to-review

[HPC roadmap](../README.md)

## When a 200 GB transfer stalls overnight

A graduate student starts copying a 200 GB genomics dataset to the cluster with `scp -r` from their laptop before leaving the lab. At 2:00 AM their Wi-Fi drops for ten seconds. Because `scp` does not resume partial transfers, the morning starts with 140 GB of half-copied files and no easy way to tell which ones are intact. Worse, they sent the transfer to the login node instead of the data-transfer node, where bandwidth is throttled.

Setting up SSH properly and picking the right transfer tool avoids broken copies and keeps login nodes responsive.

## What I learned

Accessing an HPC cluster usually involves two separate tasks: **interactive shell access** (via SSH to a login node) and **bulk data movement** (via `rsync`, `sftp`, or Globus to a dedicated data-transfer node).

### SSH configuration for clusters

Typing long hostnames, usernames, jump hosts, and MFA prompts every session gets tedious. A `~/.ssh/config` block simplifies it and supports connection multiplexing (`ControlMaster`) so extra terminals or `rsync` sessions reuse your already-authenticated MFA connection.

```sshconfig
Host hpc-login
    HostName login.cluster.example.edu
    User jdoe
    IdentityFile ~/.ssh/id_ed25519_hpc
    ServerAliveInterval 60
    ServerAliveCountMax 3
    ControlMaster auto
    ControlPath ~/.ssh/cm-%r@%h:%p
    ControlPersist 10m

Host hpc-dtn
    HostName dtn.cluster.example.edu
    User jdoe
    IdentityFile ~/.ssh/id_ed25519_hpc
```

| Option | Purpose |
| --- | --- |
| `IdentityFile` | Points SSH at the specific Ed25519 key for this cluster |
| `ServerAliveInterval 60` | Sends a keepalive packet every 60 seconds so idle firewalls don't drop your session |
| `ControlMaster auto` | Reuses an existing SSH connection for new terminals and `rsync`/`scp` calls—avoids repeating 2FA prompts |
| `ControlPersist 10m` | Keeps the background master socket open for 10 minutes after the last terminal closes |

### Choosing a data-transfer tool

| Tool | Best for | Resumes interrupted transfers? | Notes |
| --- | --- | --- | --- |
| **`scp`** | Quick copy of a few small scripts or config files (<100 MB) | No | Simple syntax; modern OpenSSH uses SFTP underneath |
| **`sftp`** | Interactive browsing and ad-hoc file transfers | With `reget` / `reput` | Good when shell access is restricted |
| **`rsync`** | Syncing directories, source trees, and medium datasets (100 MB – ~100 GB) | Yes (`--partial` / `-P`) | Transfers only changed files/blocks; preserves permissions and timestamps |
| **`rclone`** | Object storage (S3, GCS, institutional cloud buckets) | Yes | Parallel transfers and checksum verification |
| **Globus** | Large datasets (100 GB – multi-TB) between institutions or to a DTN | Yes (automatic, unattended) | Web/CLI managed, parallel streams, end-to-end checksums, survives laptop sleep |

### Login node vs. data-transfer node (DTN)

- **Login nodes** share network interfaces with hundreds of interactive users and often have lower per-user bandwidth or CPU limits.
- **Data-transfer nodes (DTNs)** mount the same `/home`, `/project`, and `/scratch` filesystems but have dedicated 10–100 GbE uplinks and tuned TCP buffers. Always point large `rsync` or Globus transfers at the DTN.

## Why it matters

- `ControlMaster` turns a multi-step MFA login into a single prompt per work session.
- Using `rsync -avhP` instead of `scp` guarantees you can resume after a dropped connection and verify that source and destination match.
- Packing millions of tiny files (like image tiles or ML datasets) into a `tar` archive before transferring avoids metadata bottlenecks on both the network and the parallel filesystem.

## Example or commands

### Sync a directory safely with `rsync`

```bash
# Dry run first (-n) to see what would be copied
rsync -avhPn ./dataset/ hpc-dtn:/scratch/$USER/dataset/

# Actual transfer with progress and partial-file resume
rsync -avhP ./dataset/ hpc-dtn:/scratch/$USER/dataset/
```

| Flag | Meaning |
| --- | --- |
| `-a` | Archive mode: recursive, preserves symlinks, permissions, and timestamps |
| `-v` | Verbose: lists files being transferred |
| `-h` | Human-readable file sizes and transfer rates |
| `-P` | Combines `--partial` (keep partial files on interruption) and `--progress` |
| `-n` | Dry run: show changes without copying anything |
| `--bwlimit=50M` | Optional: cap transfer rate to avoid saturating a shared link |

### Pack many small files before transferring

Transferring 100,000 tiny files over SSH is dramatically slower than transferring one archive:

```bash
# Stream a compressed tarball directly over SSH without writing a local archive
tar -cf - ./many_small_files | ssh hpc-dtn "tar -xf - -C /scratch/\$USER/"
```

### Keep long interactive tasks alive with `tmux`

If your SSH connection drops while compiling or running a transfer on a DTN, `tmux` keeps the session running on the remote host:

```bash
tmux new -s transfer     # Start a named session
# Detach with Ctrl-b then d
tmux attach -t transfer  # Reattach after reconnecting
```

## Verification

Not yet tested against a live cluster DTN. The SSH configuration options, `rsync` flags, and `tar | ssh` pipeline are standard OpenSSH and GNU `rsync`/`tar` syntax. Verify `~/.ssh/config` permissions (`chmod 600 ~/.ssh/config`) on your client before connecting.

## Gotchas and follow-up

- **Trailing slash in `rsync`:** `rsync -a dir/ host:/dest/` copies the *contents* of `dir` into `/dest/`; `rsync -a dir host:/dest/` creates `/dest/dir/`. Always test with `-n` first.
- **Compressing already-compressed data:** Avoid `rsync -z` on `.gz`, `.bz2`, `.zst`, `.jpg`, or `.h5` files—compression burns CPU on the DTN and slows the transfer down.
- **Windows line endings (`CRLF`):** Scripts edited on Windows can fail in Slurm with `$'\r': command not found`. Fix them on the login node with `dos2unix job.sh` or `sed -i 's/\r$//' job.sh`.
- [ ] Configure a `~/.ssh/config` block with `ControlMaster` for a test VM or cluster.
- [ ] Next: [Environment modules and Lmod](environment-modules-and-lmod.md).

## Sources and related notes

- OpenSSH `ssh_config(5)` manual: <https://man.openbsd.org/ssh_config>
- Globus documentation: <https://docs.globus.org/>
- Related: [SSH](../../ssh/README.md), [SSH jump hosts](../../ssh/ssh-jumphost.md), [Anatomy of an HPC cluster](../01-foundations/anatomy-of-an-hpc-cluster.md)
