# Introduction to Slurm: partitions, jobs, and states

Added: 2027-01-01
Topic: hpc/02-using-a-cluster
Status: to-review

[HPC roadmap](../README.md)

## Why a tiny 10-minute job waited six hours in the queue

A user submits a quick 2-core test script to the default partition, leaving the wall-time limit at the partition maximum of 7 days and asking for 256 GB of RAM "just to be safe". Hours later, smaller jobs submitted by other users keep jumping ahead and finishing while theirs sits in `PENDING (Priority)`.

The scheduler wasn't broken—it was doing **backfilling**. Because the user asked for 7 days and 256 GB, Slurm could not squeeze the job into short gaps between large running jobs. Understanding how Slurm schedules partitions, resources, and states gets jobs started dramatically faster.

## What I learned

**Slurm** (Simple Linux Utility for Resource Management) is the most widely used job scheduler and resource manager on modern HPC clusters. It has two main responsibilities:

1. **Resource allocation:** Granting exclusive or shared access to compute nodes, CPUs, memory, and GPUs for a bounded time.
2. **Job queueing and scheduling:** Deciding *when* and *where* queued jobs run based on priority, fair share, and cluster utilization.

### Core Slurm concepts

| Term | Meaning |
| --- | --- |
| **Node** | A physical compute server managed by `slurmd` |
| **Partition** | A logical queue / group of nodes with shared limits (max time, max nodes, allowed accounts, hardware type such as `cpu`, `gpu`, `bigmem`, `debug`) |
| **Job** | A resource allocation granted by Slurm (has a unique numeric `JobID`) |
| **Job step** | An individual execution launched inside a job via `srun` (shown as `<JobID>.0`, `<JobID>.1`, plus `.batch` and `.extern`) |
| **Task** | A process launched by Slurm (for MPI, 1 task = 1 MPI rank) |
| **CPUs per task** | Threads assigned to each task (for OpenMP, `--cpus-per-task` sets the thread count per rank) |
| **QOS (Quality of Service)** | Policy rules attached to jobs (priority boost, max running jobs per user, preemption rules) |
| **Account** | Billing/project group charged for CPU-hours or GPU-hours (`-A <account>`) |
| **GRES** | Generic Resource—most commonly GPUs (e.g., `--gres=gpu:a100:2`) |

### Common job states (`squeue` and `sacct`)

| Short code | Full state | What it means |
| --- | --- | --- |
| `PD` | `PENDING` | Waiting in the queue for resources, priority, or a dependency |
| `R` | `RUNNING` | Currently executing on allocated compute nodes |
| `CG` | `COMPLETING` | Finishing up, flushing I/O, or waiting for processes to exit |
| `CD` | `COMPLETED` | Finished with exit code `0` |
| `F` | `FAILED` | Exited with a non-zero exit code |
| `TO` | `TIMEOUT` | Hit its requested `--time` limit and was killed by Slurm |
| `OOM` | `OUT_OF_MEMORY` | Exceeded its requested `--mem` / `--mem-per-cpu` limit and was killed by cgroups |
| `CA` | `CANCELLED` | Cancelled by the user (`scancel`) or an administrator |
| `NF` | `NODE_FAIL` | Terminated because a compute node failed |

### Common `PENDING` reasons in `squeue`

| Reason | What it means |
| --- | --- |
| `Priority` | Higher-priority jobs are ahead in the queue |
| `Resources` | Top of the queue, waiting for enough free nodes/CPUs/GPUs to become available |
| `QOSMaxJobsPerUserLimit` | You already have the maximum allowed number of running jobs for this QOS |
| `AssocGrpCpuLimit` | Your group/account has hit its concurrent CPU cap |
| `Dependency` | Waiting for another job (`--dependency=afterok:<id>`) to finish |
| `ReqNodeNotAvail` | Requested nodes are down, draining, or reserved for upcoming maintenance |

### Fair-share and backfilling

- **Fair-share:** Slurm tracks recent usage by your account and user. Heavy recent usage temporarily lowers priority so quieter users get a turn; usage decays over time (typically with a half-life of 7–14 days).
- **Backfilling:** While Slurm holds nodes idle to assemble a large multi-node allocation for a top-priority job, it lets **short, small jobs** slip into the gap *if* their requested `--time` finishes before the big job is scheduled to start. Accurate, realistic `--time` and `--mem` requests make your jobs eligible for backfill.

## Why it matters

- Knowing the difference between `ntasks` (MPI processes) and `cpus-per-task` (OpenMP threads) prevents requesting the wrong resource shape.
- Tight, realistic `--time` and `--mem` requests let Slurm backfill your jobs into idle gaps instead of leaving them stuck behind large reservations.
- Reading job states (`TO` vs. `OOM` vs. `F`) immediately tells you whether to raise time, raise memory, or debug your code.

## Example or commands

### Inspecting partitions, limits, and your own queue

```bash
# Overview of partitions, time limits, and node states
sinfo

# Detailed partition limits (MaxTime, MaxNodes, AllowAccounts, DefMemPerCPU)
scontrol show partition

# Show your own jobs with estimated start time
squeue -u "$USER" --start

# Inspect your fair-share score and recent usage
sshare -u "$USER"

# Cancel a single job or all of your jobs
scancel <jobid>
scancel -u "$USER"
```

### Checking why a job is pending

```bash
squeue -u "$USER" -o "%.10i %.9P %.18j %.2t %.10M %.6D %R"
```

Illustrative output:

```text
     JOBID PARTITION               NAME ST       TIME  NODES NODELIST(REASON)
    482910   compute      mesh_refine_1  R      14:22      2 node[03-04]
    482911   compute      mesh_refine_2 PD       0:00      4 (Priority)
    482912       gpu         train_v2   PD       0:00      1 (Resources)
```

## Verification

Not yet tested on a live Slurm controller. Commands, state codes, and pending reasons follow the official Slurm `squeue`, `sinfo`, and `scontrol` documentation. Test these commands in the Level 2 single-VM Slurm lab.

## Gotchas and follow-up

- **Default memory is often tiny:** If you omit `--mem` or `--mem-per-cpu`, Slurm applies the partition default (sometimes only 1–4 GB per core), which causes unexpected `OOM` kills.
- **Jobs don't start at the exact `--start` estimate:** `squeue --start` is a live forecast that shifts whenever running jobs finish early or higher-priority jobs arrive.
- **Don't run a `while true; do squeue; sleep 1; done` loop:** Polling `slurmctld` every second from many users can overload the scheduler daemon. Use `watch -n 30 squeue -u "$USER"` or email notifications (`--mail-type=END,FAIL`) instead.
- [ ] Run `scontrol show partition` on a cluster or VM to find the default memory and max wall-time for each partition.
- [ ] Next: [Slurm job scripts with `sbatch`](slurm-job-scripts-sbatch.md).

## Sources and related notes

- Slurm overview and quick start: <https://slurm.schedmd.com/quickstart.html>
- `squeue` manual (job state codes and reason codes): <https://slurm.schedmd.com/squeue.html>
- Related: [Anatomy of an HPC cluster](../01-foundations/anatomy-of-an-hpc-cluster.md), [Environment modules and Lmod](environment-modules-and-lmod.md)
