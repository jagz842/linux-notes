# Slurm partitions, QOS, and fair-share scheduling

Added: 2027-01-01
Topic: hpc/05-cluster-administration
Status: to-review

[HPC roadmap](../README.md)

## When one lab's 5,000-job sweep locked out the rest of the department

A newly built cluster runs with default FIFO scheduling and a single partition. On Friday evening, one user submits 5,000 12-hour jobs. On Monday morning, another group tries to run a 10-minute interactive debugging job and sees it stuck in `PENDING (Priority)` behind 4,900 queued jobs.

Enabling **Multifactor Priority** with **Fair-Share** (`PriorityWeightFairshare`), adding a dedicated **short/debug QOS**, and setting `MaxTRESPerUser` limits stopped any single user from monopolizing the cluster while still letting them fill idle nodes when nobody else is waiting.

## What I learned

Slurm separates **where** a job runs (**Partitions**), **what rules and limits** apply to it (**QOS** and **Associations**), and **in what order** waiting jobs start (**Multifactor Priority + Fair-Share**).

### Partitions vs. Accounts vs. QOS

| Concept | Configured in | What it controls |
| --- | --- | --- |
| **Partition** | `slurm.conf` | A logical group of nodes (e.g., `cpu`, `gpu`, `highmem`, `debug`) with hardware-specific defaults (`MaxTime`, `AllowGroups`, `PreemptMode`) |
| **Account / Association** | `sacctmgr` (stored in `slurmdbd`) | Hierarchical billing/group structure (`cluster → department → lab → user`) that tracks historical usage and **FairShare** shares |
| **QOS (Quality of Service)** | `sacctmgr` | Flexible policy tier (`normal`, `debug`, `long`, `gpu-priority`) setting `Priority` boost, `MaxWall`, `MaxJobsPerUser`, `MaxTRESPerUser`, and preemption rules |

### How Multifactor Priority works

When `PriorityType=priority/multifactor` is enabled, every pending job gets a dynamic priority score:

$$\text{Priority} = w_{\text{age}} \cdot \text{Age} + w_{\text{fairshare}} \cdot \text{FairShare} + w_{\text{jobsize}} \cdot \text{JobSize} + w_{\text{partition}} \cdot \text{Partition} + w_{\text{qos}} \cdot \text{QOS}$$

- **Fair-Share (FairTree):** Compares each account/user's *assigned share* against their *recent actual usage* (decayed over `PriorityDecayHalfLife`, typically 7–14 days). Light recent users get a FairShare factor near `1.0` (jump to the front); heavy recent users drop toward `0.0` (still run on idle nodes, but yield to others).
- **Age:** Slowly increases priority while a job waits so large or low-fairshare jobs do not starve forever.
- **Backfill (`SchedulerType=sched/backfill`):** While a large high-priority job waits for 16 nodes to free up, Slurm slips smaller, shorter jobs into the gap *as long as they finish before the large job's estimated start time*.

## Why it matters

- Good scheduling policy balances **high cluster utilization** (never leave nodes idle) with **responsiveness and fairness** (interactive tests start quickly, heavy users don't starve small labs).
- Inspecting `sprio` and `sshare` lets both admins and users see *exactly* why a job is waiting.

## Example or commands

### Enabling Multifactor Priority + Backfill in `slurm.conf`

```ini
SchedulerType=sched/backfill
PriorityType=priority/multifactor
PriorityDecayHalfLife=14-0
PriorityCalcPeriod=5
PriorityMaxAge=7-0

# Weights (tune to institutional policy)
PriorityWeightAge=1000
PriorityWeightFairshare=10000
PriorityWeightJobSize=1000
PriorityWeightPartition=1000
PriorityWeightQOS=5000
```

### Managing accounts, users, and QOS with `sacctmgr`

```bash
# 1. Register the cluster and create a research group account with 100 shares
sudo sacctmgr -i add cluster labcluster
sudo sacctmgr -i add account physics Fairshare=100 Description="Physics Lab"

# 2. Add a user to the account
sudo sacctmgr -i add user alice Account=physics

# 3. Create a high-priority, short-walltime debug QOS capped at 1 job / 8 CPUs per user
sudo sacctmgr -i add qos debug Priority=10000 MaxWall=00:30:00 MaxJobsPerUser=1 MaxTRESPerUser=cpu=8

# 4. Allow the physics account to use both normal and debug QOS
sudo sacctmgr -i modify account physics set QOS=normal,debug
```

### Inspecting fair-share and pending job priority

```bash
# View fair-share tree, raw usage, and FairShare factor (0.0 to 1.0)
sshare -l

# Break down the exact priority components of every pending job
sprio -l
```

## Verification

Not yet tested against a live `slurmdbd` instance; `slurm.conf` priority parameters and `sacctmgr`/`sshare`/`sprio` syntax follow Slurm's Multifactor Priority and Resource Limits guides.

## Gotchas and follow-up

- **Set `AccountingStorageEnforce=limits,qos` in `slurm.conf`:** Without this setting, `sacctmgr` QOS and TRES limits are recorded in the database but **not enforced** by `slurmctld`.
- **Keep `PriorityWeightQOS` balanced:** If a `debug` QOS has a huge priority boost without strict `MaxWall` and `MaxJobsPerUser`, users will abuse it for production sweeps.
- **Avoid overlapping partitions without clear preemption rules:** Putting the same nodes in both `short` and `long` partitions works well only if `PreemptMode=REQUEUE` (or `CANCEL`) is explicitly configured and communicated to users.
- [ ] On your Slurm lab VM with `slurmdbd`, create two accounts (`labA`, `labB`) and inspect `sshare -l` and `sprio -l`.
- [ ] Next note: [Shared storage with NFS](shared-storage-with-nfs.md).

## Sources and related notes

- Slurm Multifactor Priority Plugin: <https://slurm.schedmd.com/priority_multifactor.html>
- Slurm Resource Limits (`sacctmgr`): <https://slurm.schedmd.com/resource_limits.html>
- Related: [Introduction to Slurm](../02-using-a-cluster/introduction-to-slurm.md), [Slurm administration](slurm-administration-munge-daemons.md)
