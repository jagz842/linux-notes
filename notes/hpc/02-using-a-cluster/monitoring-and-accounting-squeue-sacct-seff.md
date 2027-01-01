# Monitoring and accounting with `squeue`, `sacct`, and `seff`

Added: 2027-01-01
Topic: hpc/02-using-a-cluster
Status: to-review

[HPC roadmap](../README.md)

## Discovering that a 64-core job only used 1 core for 12 hours

A user runs a 64-core, 128 GB batch job for 12 hours and gets the expected output file. Everything looks successful until the weekly allocation report arrives showing they burned 768 core-hours. Running `seff` on the finished job reveals **CPU Efficiency: 1.56%** and **Memory Efficiency: 4.10%**.

Their script forgot to set `OMP_NUM_THREADS` (or called a serial library), so 63 cores sat completely idle for half a day. Checking `squeue`, `sacct`, and `seff` turns blind job submission into evidence-based resource tuning.

## What I learned

Slurm separates **live monitoring** (what is queued or running right now) from **historical accounting** (what finished jobs actually consumed, stored in `slurmdbd`).

### Choosing the right inspection tool

| Tool | Scope | What it shows | When to use it |
| --- | --- | --- | --- |
| **`squeue`** | Active jobs (`PD`, `R`, `CG`) | State, elapsed time, nodes, pending reason | Check if your job started or why it is waiting |
| **`sstat`** | Running job steps (`R`) | Live peak RSS memory, CPU time, disk I/O of an active job | Catch memory leaks or idle CPUs *before* a 24-hour job finishes |
| **`scontrol show job <id>`** | Active & very recently finished jobs | Full metadata: script path, stdout path, TRES, time limit, exit code | Quick deep dive on a running or just-failed job (vanishes after `MinJobAge`, typically 5 min) |
| **`sacct`** | Historical jobs (from `slurmdbd`) | Final state, exit code, elapsed time, `MaxRSS`, `TotalCPU`, node list | Post-mortem on completed, failed, `OOM`, or `TIMEOUT` jobs |
| **`seff <id>`** | Finished jobs (wrapper around `sacct`) | Clean summary of **CPU efficiency %** and **Memory efficiency %** | Right-size `--cpus-per-task` and `--mem` before launching a 500-task array |

### Interpreting `sacct` output

A single Slurm job usually appears as **multiple rows** in `sacct`:
- `<JobID>`: The overall allocation record (has the final `State` and `Elapsed` time, but often leaves `MaxRSS` blank).
- `<JobID>.batch`: The batch script itself (where `MaxRSS` lives if you didn't use `srun`).
- `<JobID>.0`, `<JobID>.1`: Each `srun` job step (where `MaxRSS` lives for `srun`-launched binaries).
- `<JobID>.extern`: Background tracking step for SSH/prolog/epilog.

### Reading `ExitCode` (`signal:return` vs. `return:signal`)

In `sacct`, `ExitCode` is shown as `<exit_status>:<signal>`:

| `ExitCode` | `State` | Likely meaning |
| --- | --- | --- |
| `0:0` | `COMPLETED` | Normal clean exit |
| `1:0` or `2:0` | `FAILED` | Application error (bad CLI arg, missing file, Python exception) |
| `0:9` or `137:0` | `OUT_OF_MEMORY` | Killed by `SIGKILL` (signal 9) from the cgroup OOM killer—increase `--mem` |
| `0:15` or `0:9` | `TIMEOUT` | Hit `--time` limit (Slurm sends `SIGTERM` 15, then `SIGKILL` 9)—increase `--time` or add checkpointing |
| `127:0` | `FAILED` | Command not found (often a missing `module load` or typo in binary name) |

## Why it matters

- Running `seff` on a single test job before submitting a 200-task array can save tens of thousands of core-hours and slash queue wait times.
- Checking `MaxRSS` in `sacct` lets you set `--mem` to ~1.2×–1.5× observed peak memory instead of guessing.
- Distinguishing `OUT_OF_MEMORY` (`0:9`) from an application bug (`1:0`) saves hours of debugging the wrong layer.

## Example or commands

### Monitor active jobs

```bash
# Compact view of your own active jobs
squeue -u "$USER"

# Live memory and CPU usage of a running job step
sstat -j 482920.batch --format=JobID,AveCPU,MaxRSS,AveVMSize,MaxDiskRead,MaxDiskWrite
```

### Audit completed jobs with `sacct`

```bash
# Inspect a specific job with the most useful accounting columns
sacct -j 482920 --format=JobID,JobName%16,State,ExitCode,AllocCPUS,Elapsed,TotalCPU,ReqMem,MaxRSS

# Inspect all your jobs from the last 3 days
sacct -u "$USER" --starttime=now-3days --format=JobID,JobName%16,Partition,State,Elapsed,ReqMem,MaxRSS
```

Illustrative `sacct` output:

```text
JobID             JobName      State ExitCode  AllocCPUS    Elapsed   TotalCPU     ReqMem     MaxRSS
------------ ------------ ---------- -------- ---------- ---------- ---------- ---------- ----------
482920            heat_2d  COMPLETED      0:0          8   00:14:32  01:51:18        16G
482920.batch        batch  COMPLETED      0:0          8   00:14:32  00:00:01        16G     18420K
482920.0      heat_solver  COMPLETED      0:0          8   00:14:30  01:51:17        16G   5248120K
```

Here, `TotalCPU` (`1h 51m 17s` = 6,677 s) divided by `8 CPUs × 870 s` (6,960 s) is **95.9% CPU efficiency**, and peak `MaxRSS` was ~5.0 GiB out of 16 GiB requested—so future runs can safely lower `--mem=8G`.

### Quick efficiency summary with `seff`

```bash
seff 482920
```

Illustrative `seff` output:

```text
Job ID: 482920
Cluster: research
User/Group: jdoe/cfd_lab
State: COMPLETED (exit code 0)
Nodes: 1
Cores per node: 8
CPU Utilized: 01:51:18
CPU Efficiency: 95.67% of 01:56:16 core-walltime
Job Wall-clock time: 00:14:32
Memory Utilized: 5.01 GB
Memory Efficiency: 31.31% of 16.00 GB
```

## Verification

Not yet tested on a live Slurm accounting database (`slurmdbd`). Command flags and output columns follow the official Slurm `sacct(1)`, `sstat(1)`, and `seff` documentation. Note that `sacct` and `seff` require `slurmdbd` accounting to be enabled on the cluster (configured in Level 5).

## Gotchas and follow-up

- **Short jobs may show `MaxRSS = 0` or low `seff` memory:** Slurm polls memory usage on an interval (often 30 seconds, `JobAcctGatherFrequency`). A job that finishes in 10 seconds can slip between polling ticks and report zero memory.
- **Per-task vs. per-node `ReqMem` suffixes:** In `sacct`, `4Gn` means 4 GB per **node** (`--mem=4G`), whereas `4Gc` means 4 GB per **CPU** (`--mem-per-cpu=4G`).
- **Low CPU efficiency on GPU jobs is normal:** If a PyTorch job requests 8 CPUs and 1 GPU, the CPUs only feed data while the GPU does the math—so 20% CPU efficiency is fine as long as GPU utilization (`nvidia-smi` / DCGM) is high.
- [ ] After running a job on a Slurm cluster or VM, run `sacct` and `seff` and adjust `--mem` and `--cpus-per-task` based on actual usage.
- [ ] Next: [Storage tiers: home, project, and scratch](storage-tiers-home-project-scratch.md).

## Sources and related notes

- Slurm `sacct` manual: <https://slurm.schedmd.com/sacct.html>
- Slurm `sstat` manual: <https://slurm.schedmd.com/sstat.html>
- Related: [Introduction to Slurm](introduction-to-slurm.md), [Job arrays](job-arrays.md)
