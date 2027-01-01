# Slurm job scripts with `sbatch`

Added: 2027-01-01
Topic: hpc/02-using-a-cluster
Status: to-review

[HPC roadmap](../README.md)

## Why `#SBATCH --mem=32G` was silently ignored

A user writes a Slurm batch script with a `cd /scratch/$USER/run` line near the top, then adds `#SBATCH --mem=32G` and `#SBATCH --time=04:00:00` right underneath it. The job gets killed with `OUT_OF_MEMORY` after 3 minutes.

`sbatch` stops parsing `#SBATCH` directives as soon as it sees the first non-comment executable command (`cd`). Everything after that line was treated as an ordinary Bash comment, so the job ran with the partition's tiny default memory and time limit.

## What I learned

`sbatch` submits a shell script to Slurm so it runs unattended on allocated compute nodes. The script has two distinct parts:

1. **Header (`#SBATCH` directives):** Must appear immediately after the `#!/bin/bash` shebang, before any executable commands.
2. **Body (shell commands):** Runs on the first allocated compute node once the job starts.

### Common `#SBATCH` directives

| Directive | Short flag | Meaning | Example |
| --- | --- | --- | --- |
| `--job-name=<name>` | `-J` | Human-readable name shown in `squeue` and `sacct` | `#SBATCH --job-name=fluid_sim` |
| `--account=<acct>` | `-A` | Project/allocation account to charge | `#SBATCH --account=proj_cfd` |
| `--partition=<part>` | `-p` | Queue/partition to submit to | `#SBATCH --partition=compute` |
| `--nodes=<N>` | `-N` | Number of compute nodes | `#SBATCH --nodes=1` |
| `--ntasks=<N>` | `-n` | Total number of tasks (processes / MPI ranks) | `#SBATCH --ntasks=16` |
| `--ntasks-per-node=<N>` | — | Tasks placed on each node | `#SBATCH --ntasks-per-node=16` |
| `--cpus-per-task=<N>` | `-c` | CPU cores allocated per task (for OpenMP/threads) | `#SBATCH --cpus-per-task=4` |
| `--mem=<size>` | — | Total RAM **per node** (mutually exclusive with `--mem-per-cpu`) | `#SBATCH --mem=32G` |
| `--mem-per-cpu=<size>` | — | RAM per allocated CPU core | `#SBATCH --mem-per-cpu=4G` |
| `--gres=<spec>` | — | Generic resources, e.g., GPUs | `#SBATCH --gres=gpu:a100:1` |
| `--time=<limit>` | `-t` | Maximum wall-clock runtime (`D-HH:MM:SS` or `HH:MM:SS`) | `#SBATCH --time=04:00:00` |
| `--output=<path>` | `-o` | File for standard output (`%j` = JobID, `%x` = job name) | `#SBATCH --output=logs/%x-%j.out` |
| `--error=<path>` | `-e` | File for standard error (omit to merge stderr into `--output`) | `#SBATCH --error=logs/%x-%j.err` |
| `--mail-type=<events>` | — | Email triggers (`BEGIN`, `END`, `FAIL`, `TIME_LIMIT_90`) | `#SBATCH --mail-type=END,FAIL` |
| `--mail-user=<addr>` | — | Destination email address | `#SBATCH --mail-user=user@example.edu` |

### Useful Slurm environment variables available inside a job

| Variable | What it holds |
| --- | --- |
| `$SLURM_JOB_ID` | Unique numeric ID of the running job |
| `$SLURM_SUBMIT_DIR` | Directory where `sbatch` was invoked (Slurm starts your script here by default) |
| `$SLURM_CPUS_PER_TASK` | Value of `--cpus-per-task` (use it to set `OMP_NUM_THREADS`) |
| `$SLURM_NTASKS` | Total number of tasks allocated |
| `$SLURM_JOB_NODELIST` | Compact list of allocated compute nodes |
| `$SLURM_TMPDIR` / `$TMPDIR` | Fast node-local scratch directory (on clusters that configure it) |

### Matching resource requests to workload type

| Workload type | Recommended directives | Launch command |
| --- | --- | --- |
| Serial (1 core) | `--ntasks=1 --cpus-per-task=1 --mem=8G` | `./my_script.py` |
| Shared-memory / OpenMP / Python `multiprocessing` | `--nodes=1 --ntasks=1 --cpus-per-task=16 --mem=32G` | `export OMP_NUM_THREADS=$SLURM_CPUS_PER_TASK; ./app` |
| Distributed MPI | `--nodes=2 --ntasks-per-node=32 --cpus-per-task=1 --mem=64G` | `srun ./mpi_app` |
| Hybrid MPI + OpenMP | `--nodes=2 --ntasks-per-node=4 --cpus-per-task=8 --mem=64G` | `export OMP_NUM_THREADS=$SLURM_CPUS_PER_TASK; srun ./hybrid_app` |
| Single-GPU job | `--partition=gpu --gres=gpu:1 --ntasks=1 --cpus-per-task=8 --mem=32G` | `python3 train.py` |

## Why it matters

- Batch scripts are self-documenting: the exact resources, modules, and commands live in one version-controlled file.
- Using `export OMP_NUM_THREADS=$SLURM_CPUS_PER_TASK` ensures your program's thread count always stays synchronized with what you asked Slurm for.
- Dependencies (`sbatch --dependency=afterok:<jobid> postprocess.sh`) let you chain multi-stage pipelines (simulation -> analysis -> cleanup) without babysitting the queue.

## Example or commands

### Complete OpenMP batch script (`run_sim.sh`)

```bash
#!/bin/bash
#SBATCH --job-name=heat_2d
#SBATCH --partition=compute
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=8
#SBATCH --mem=16G
#SBATCH --time=01:00:00
#SBATCH --output=logs/%x-%j.out

set -euo pipefail

# Print job metadata to the log for reproducibility
echo "Job $SLURM_JOB_ID started on $(hostname) at $(date)"
echo "CPUs per task: $SLURM_CPUS_PER_TASK"

# Clean, pinned software environment
module purge
module load gcc/13.2.0

# Match OpenMP threads to allocated cores
export OMP_NUM_THREADS="$SLURM_CPUS_PER_TASK"

# Run the workload via srun so Slurm tracks the job step
srun ./heat_solver --grid 4096 --steps 10000

echo "Finished at $(date)"
```

### Submitting, testing, and chaining jobs

```bash
# Make sure the log directory exists before submitting!
mkdir -p logs

# Dry-run: check syntax and estimated start time without actually queueing
sbatch --test-only run_sim.sh

# Submit the job
sbatch run_sim.sh
# Output: Submitted batch job 482920

# Override a directive from the command line (CLI flags win over #SBATCH lines)
sbatch --time=02:00:00 --mem=32G run_sim.sh

# Chain a follow-up job to run only if job 482920 succeeds (exit code 0)
sbatch --dependency=afterok:482920 postprocess.sh
```

## Verification

Not yet tested on a live Slurm cluster. Directives, `%x`/`%j` filename patterns, and `--test-only`/`--dependency` syntax follow the official Slurm `sbatch(1)` manual. Verify this script in the Level 2 single-VM Slurm lab.

## Gotchas and follow-up

- **Missing `--output` directory silently kills the job:** If you specify `#SBATCH --output=logs/%x-%j.out` and `logs/` does not exist, Slurm will fail immediately with no output file explaining why. Always `mkdir -p logs` beforehand.
- **No executable lines before `#SBATCH`:** Only blank lines and `#` comments may precede `#SBATCH` directives.
- **Exported login environment:** By default `sbatch` inherits your current shell's environment variables (`--export=ALL`). Using `module purge` inside the script (or `#SBATCH --export=NONE` where supported) prevents subtle bugs caused by stale login-shell variables.
- [ ] Write and submit a minimal `sbatch` script on a Slurm VM that logs `hostname`, `$SLURM_JOB_ID`, and `$SLURM_CPUS_PER_TASK`.
- [ ] Next: [Interactive jobs with `srun` and `salloc`](interactive-jobs-srun-salloc.md).

## Sources and related notes

- Slurm `sbatch` manual: <https://slurm.schedmd.com/sbatch.html>
- Related: [Introduction to Slurm](introduction-to-slurm.md), [Interactive jobs with `srun` and `salloc`](interactive-jobs-srun-salloc.md)
