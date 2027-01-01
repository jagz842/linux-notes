# Slurm administration: munge, slurmctld, slurmd, and slurmdbd

Added: 2027-01-01
Topic: hpc/05-cluster-administration
Status: to-review

[HPC roadmap](../README.md)

## When every `sinfo` command failed with `Invalid credential`

After adding a new compute node `c04` to a test cluster, `sinfo` marks `c04` as `DOWN` with reason `Not responding`, and `/var/log/slurm/slurmctld.log` fills with `slurm_unpack_received_msg: Zero Bytes were transmitted or received` and `Munge decode failed: Invalid credential`.

The admin had installed `munge` on `c04`, which auto-generated a brand-new random `/etc/munge/munge.key` instead of using the cluster's shared key from the head node. Copying the head node's `munge.key` (with `0400` permissions owned by `munge:munge`) and restarting `munge` and `slurmd` brought `c04` online immediately.

## What I learned

Slurm is a modular set of Linux daemons authenticated by **MUNGE** and configured through `/etc/slurm/slurm.conf` (and `slurmdbd.conf` for accounting).

### The four core daemons and where they run

| Daemon | Runs on | Default port | Responsibility |
| --- | --- | --- | --- |
| **`munged`** | **Every node** (head, login, compute, DB) | Local socket (`/run/munge/munge.socket.2`) | Creates and validates cryptographic credentials proving UID/GID using a shared secret key (`/etc/munge/munge.key`) |
| **`slurmctld`** | **Controller / head node** (+ optional backup) | TCP `6817` | Central brain: monitors nodes, maintains job queue, schedules jobs, enforces limits |
| **`slurmd`** | **Every compute node** | TCP `6818` | Executes job steps, sets up cgroups, enforces memory/CPU limits, reports node health to `slurmctld` |
| **`slurmdbd`** | **Controller or DB node** | TCP `6819` | Accounting proxy between `slurmctld` and MariaDB/MySQL; stores job history (`sacct`), accounts, QOS, and fair-share usage |

*(Login nodes only need `munged`, the Slurm client binaries like `sbatch`/`squeue`, and `/etc/slurm/slurm.conf`—they do **not** run `slurmd` or `slurmctld`.)*

### Crucial prerequisites for a healthy Slurm cluster

1. **Identical `/etc/munge/munge.key`** on every node (`chown munge:munge`, `chmod 400`).
2. **Synchronized clocks (`chrony`)** across all nodes—MUNGE rejects credentials if clocks drift by more than a few minutes (default TTL is 300s).
3. **Consistent UIDs and GIDs** across all nodes (via LDAP/SSSD or synced `/etc/passwd` + `/etc/group`)—MUNGE encodes numeric UID/GID, not usernames.
4. **Identical `/etc/slurm/slurm.conf`** on all nodes (or configless Slurm where `slurmd` fetches config from `slurmctld`).

### Essential admin commands (`scontrol`)

| Command | What it does |
| --- | --- |
| `scontrol show config` | Displays active Slurm configuration |
| `scontrol show node c01` | Detailed state, CPU/RAM/GRES, and `Reason` if down/drained |
| `scontrol update NodeName=c01 State=DRAIN Reason="BIOS update"` | Stops new jobs on `c01` while letting running jobs finish |
| `scontrol update NodeName=c01 State=RESUME` | Returns a drained/down node to `IDLE` |
| `scontrol reconfigure` | Reloads `slurm.conf` across `slurmctld` and `slurmd` without killing running jobs |
| `slurmd -C` | Prints the exact `NodeName=... CPUs=... RealMemory=...` line to paste into `slurm.conf` |

## Why it matters

- Almost every Slurm outage traces back to one of four things: MUNGE key/time mismatch, UID/GID mismatch, firewall blocking `6817`/`6818`/`6819`, or `RealMemory`/CPU count mismatch between `slurm.conf` and actual hardware.
- Using `cgroup` confinement (`ProctrackType=proctrack/cgroup`, `TaskPlugin=task/cgroup`) prevents one runaway job from starving other users sharing a compute node.

## Example or commands

### Verifying MUNGE across nodes

```bash
# Local test (must print STATUS: Success (0))
munge -n | unmunge

# Cross-node test from head node to compute node c01
munge -n | ssh c01 unmunge
```

### Minimal `/etc/slurm/slurm.conf` skeleton (2 compute nodes + accounting)

```ini
ClusterName=labcluster
SlurmctldHost=head01

AuthType=auth/munge
ProctrackType=proctrack/cgroup
TaskPlugin=task/cgroup,task/affinity
SelectType=select/cons_tres
SelectTypeParameters=CR_Core_Memory

# Accounting via slurmdbd
AccountingStorageType=accounting_storage/slurmdbd
AccountingStorageHost=head01
JobAcctGatherType=jobacct_gather/cgroup

# Compute nodes (generate exact numbers on each node with `slurmd -C`)
NodeName=c[01-02] CPUs=4 Sockets=1 CoresPerSocket=4 ThreadsPerCore=1 RealMemory=7800 State=UNKNOWN
PartitionName=compute Nodes=c[01-02] Default=YES MaxTime=24:00:00 State=UP
```

### Starting services in the right order

```bash
# 1. On DB/head node
sudo systemctl enable --now munge mariadb slurmdbd slurmctld

# 2. On compute nodes
sudo systemctl enable --now munge slurmd

# 3. Verify cluster state
sinfo -Nel
```

## Verification

Not yet tested on a multi-node production cluster; service names, ports (`6817`/`6818`/`6819`), `munge -n | unmunge`, `slurmd -C`, and `scontrol` commands follow official Slurm administration documentation.

## Gotchas and follow-up

- **Set `RealMemory` slightly below physical RAM (e.g., 95%):** If you set `RealMemory` higher than what `slurmd -C` reports, `slurmctld` immediately marks the node `DRAIN (Low RealMemory)`. Leaving headroom also keeps the Linux OS from OOM-ing.
- **Keep `/etc/slurm/slurmdbd.conf` `chmod 600` owned by `slurm:slurm`:** `slurmdbd` refuses to start if its config file (which holds the MariaDB password) is world-readable.
- **Check `/var/log/slurm/` first:** `slurmctld.log` and `slurmd.log` almost always tell you the exact reason a node was drained or failed to register.
- [ ] Run `slurmd -C` and `munge -n | unmunge` in a disposable Ubuntu VM to see the generated hardware line and MUNGE credential metadata.
- [ ] Next note: [Slurm partitions, QOS, and fair-share scheduling](slurm-partitions-qos-fair-share.md).

## Sources and related notes

- Slurm Quick Start Administrator Guide: <https://slurm.schedmd.com/quickstart_admin.html>
- Related: [Introduction to Slurm](../02-using-a-cluster/introduction-to-slurm.md), [Time synchronization with chrony](time-synchronization-chrony-slurm.md), [systemd and services](../../systemd/README.md)
