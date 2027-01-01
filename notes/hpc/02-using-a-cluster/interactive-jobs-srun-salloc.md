# Interactive jobs with `srun` and `salloc`

Added: 2027-01-01
Topic: hpc/02-using-a-cluster
Status: to-review

[HPC roadmap](../README.md)

## Debugging a crash without editing-and-waiting 15 times

A researcher's PyTorch training script fails on a GPU node with a CUDA out-of-memory error during data loading. Each time they tweak the batch size and submit via `sbatch`, they wait 20 minutes in the queue, only for the job to crash in 15 seconds.

Instead of iterating blind through batch submissions, they request a 1-hour interactive GPU allocation with `salloc` / `srun --pty bash`, land directly on a compute node, and fix the bug in ten minutes of live testing.

## What I learned

Batch jobs (`sbatch`) are ideal for unattended production runs, but compiling large C++ projects, debugging crashes, profiling, and prototyping GPU code are much faster in an **interactive session** on a compute node. Slurm provides two commands for this: `salloc` and `srun`.

### `sbatch` vs. `salloc` vs. `srun`

| Command | Allocates resources? | Runs on compute node? | Typical use |
| --- | --- | --- | --- |
| **`sbatch`** | Yes (queued, returns immediately) | Yes (runs script unattended) | Production jobs, long runs, job arrays |
| **`salloc`** | Yes (blocks until granted, then starts a shell) | Depends on cluster config (often gives a shell on the login node with Slurm env vars set, or directly on the compute node on newer Slurm) | Reserve nodes interactively, then run `srun` commands inside the allocation |
| **`srun`** | Yes if run standalone; reuses the existing allocation if run inside `sbatch` or `salloc` | Yes (launches parallel job steps directly on compute nodes) | Starting an interactive shell (`--pty bash`) or launching MPI/parallel steps inside a job |

### Why `--pty` matters for interactive shells

Passing `--pty bash` tells `srun` to allocate a **pseudo-terminal (PTY)** for task 0. Without `--pty`, interactive programs like `bash`, `vim`, `htop`, `python3`, or `gdb` won't have proper prompt rendering, line editing, or `Ctrl-C` handling.

### Interactive debugging partitions (`debug` / `interactive`)

Most clusters maintain a small `debug` or `interactive` partition with:
- Short wall-time limits (e.g., 30 minutes to 2 hours)
- Higher priority or reserved nodes so you wait seconds instead of hours
- Strict per-user caps (e.g., 1–2 interactive jobs at a time)

Always check `sinfo` for a `debug` or `dev` partition before requesting an interactive session on the main production queue.

## Why it matters

- Keeps heavy builds (`make -j 16`), interactive Python/R sessions, and GPU debugging off the login node while still giving you an immediate shell.
- Lets you inspect the real compute environment (`nvidia-smi`, `lscpu`, `$TMPDIR`, mounted scratch) before writing a multi-node `sbatch` script.
- Inside an `sbatch` script, wrapping executables with `srun` ensures Slurm tracks each step in `sacct` and properly binds MPI ranks across nodes.

## Example or commands

### Start an interactive shell on a CPU compute node

```bash
# Direct interactive shell with srun (classic Slurm workflow)
srun --partition=debug --nodes=1 --ntasks=1 --cpus-per-task=4 --mem=8G --time=00:30:00 --pty bash -i

# Or using salloc (recommended on Slurm 20.11+, which launches a shell on the allocated node when configured)
salloc --partition=debug --nodes=1 --ntasks=1 --cpus-per-task=4 --mem=8G --time=00:30:00
```

Once your prompt changes from `user@login01` to `user@node07`, you are on a compute node:

```bash
hostname
echo "Allocated job: $SLURM_JOB_ID"
nproc
# When done, ALWAYS exit to release the allocation!
exit
```

### Start an interactive GPU session

```bash
srun --partition=gpu --gres=gpu:1 --cpus-per-task=4 --mem=16G --time=01:00:00 --pty bash -i
# Inside the GPU node:
nvidia-smi
```

### Attaching to a currently running batch job to inspect it

If a batch job (`JobID 482920`) is already running and looks stuck, you can open a shell inside its live allocation (using `--overlap` on Slurm 20.11+) to run `top`, `nvidia-smi`, or `strace`:

```bash
srun --jobid=482920 --overlap --pty bash
```

### Running a one-off command without opening a shell

```bash
srun --partition=debug --cpus-per-task=8 --mem=16G --time=00:20:00 make -j 8
```

## Verification

Not yet tested on a live Slurm cluster. Flags (`--pty`, `--overlap`, `--jobid`) follow the official Slurm `srun(1)` and `salloc(1)` manuals. Note that whether `salloc` drops you on the login node or the first compute node depends on the cluster's `SallocDefaultCommand` setting in `slurm.conf`.

## Gotchas and follow-up

- **Idle interactive jobs still burn allocation:** If you leave an interactive 4-GPU shell open while going to lunch, your account is billed for all 4 GPUs until you type `exit` or hit `--time`. Always `exit` as soon as you finish testing.
- **Disconnecting kills the allocation:** If your laptop sleeps or SSH drops during an interactive `srun` session, the job terminates immediately. Run `srun`/`salloc` inside `tmux` on the login node if your connection is flaky—or switch to `sbatch` once your script works.
- **`srun` inside `sbatch` inherits CPUs differently in newer Slurm:** Starting in Slurm 22.05, `srun` inside an `sbatch` script does **not** automatically inherit `--cpus-per-task` unless you either pass `--cpus-per-task=$SLURM_CPUS_PER_TASK` to `srun` or set `export SRUN_CPUS_PER_TASK=$SLURM_CPUS_PER_TASK`.
- [ ] On a Slurm VM or cluster, test `srun --pty bash`, verify `hostname` and `$SLURM_JOB_ID`, and confirm the job disappears from `squeue` after typing `exit`.
- [ ] Next: [Job arrays](job-arrays.md).

## Sources and related notes

- Slurm `srun` manual: <https://slurm.schedmd.com/srun.html>
- Slurm `salloc` manual: <https://slurm.schedmd.com/salloc.html>
- Related: [Slurm job scripts with `sbatch`](slurm-job-scripts-sbatch.md), [Job arrays](job-arrays.md)
