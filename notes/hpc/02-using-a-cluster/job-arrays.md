# Job arrays

Added: 2027-01-01
Topic: hpc/02-using-a-cluster
Status: to-review

[HPC roadmap](../README.md)

## How a `for` loop of 5,000 `sbatch` calls angered the cluster admins

A user needs to run the same preprocessing script on 5,000 FASTQ files. They write a Bash `for` loop that runs `sbatch` 5,000 times in a row. Within two minutes, `slurmctld` slows down for everyone on the cluster, their submission loop hits the per-user job limit (`QOSMaxSubmitJobPerUserLimit`), and the remaining 4,000 files never get queued.

Slurm **job arrays** exist specifically for this pattern: one `sbatch` submission creates thousands of independent tasks tracked under a single parent job ID, with built-in concurrency throttling.

## What I learned

A **job array** submits one batch script that Slurm runs $N$ times with different index values. Each element is an independent task scheduled separately across whatever compute nodes are free, identified as `<ArrayJobID>_<TaskID>` (for example, `501200_1`, `501200_2`, ..., `501200_500`).

### Array specification syntax (`--array` / `-a`)

| Syntax | Tasks created | Common use |
| --- | --- | --- |
| `--array=1-100` | Tasks `1` through `100` | 1-indexed list of files or rows in a manifest |
| `--array=0-99` | Tasks `0` through `99` | 0-indexed arrays (Python/C style) |
| `--array=1-1000%50` | Tasks `1` through `1000`, **at most 50 running at once** | Polite concurrency throttling so you don't overwhelm storage or hog the cluster |
| `--array=1,4,17,42` | Only tasks `1`, `4`, `17`, and `42` | Rerunning specific failed tasks |
| `--array=0-100:10` | `0, 10, 20, ..., 100` (step of 10) | Coarse parameter sweep |

### Key array environment variables

| Variable | Meaning | Example (for job `501200`, task `17`) |
| --- | --- | --- |
| `$SLURM_ARRAY_JOB_ID` | Parent array job ID | `501200` |
| `$SLURM_ARRAY_TASK_ID` | Index of this specific task | `17` |
| `$SLURM_JOB_ID` | Unique Slurm ID for this individual task | `501217` |
| `$SLURM_ARRAY_TASK_COUNT` | Total number of tasks in the array | `100` |
| `$SLURM_ARRAY_TASK_MIN` / `_MAX` | Lowest and highest task index | `1` / `100` |

### Output filename patterns for arrays

Always use `%A` (array job ID) and `%a` (array task ID) in `--output` and `--error` so tasks don't overwrite each other's logs:

```bash
#SBATCH --output=logs/%x-%A_%a.out
```

## Why it matters

- **Scheduler friendly:** One array submission puts far less load on `slurmctld` than thousands of separate `sbatch` calls.
- **Easy management:** You can cancel an entire array (`scancel 501200`), cancel one stuck task (`scancel 501200_17`), or change the concurrency throttle on a live array (`scontrol update ArrayTaskThrottle=20 JobId=501200`).
- **Simple failure recovery:** If 3 tasks out of 500 fail due to a transient node issue, you rerun only those 3 with `sbatch --array=17,84,312 job.sh`.

## Example or commands

### Mapping array indices to input files via a manifest (`samples.txt`)

Instead of hardcoding filenames or relying on fragile `ls` ordering, generate a static list of inputs first:

```bash
# Create a manifest file (one input path per line)
ls /scratch/$USER/raw_data/*.fastq.gz > samples.txt
wc -l samples.txt
# Suppose it prints: 250 samples.txt
```

Then write `process_array.sh`:

```bash
#!/bin/bash
#SBATCH --job-name=qc_samples
#SBATCH --partition=compute
#SBATCH --cpus-per-task=2
#SBATCH --mem=4G
#SBATCH --time=00:30:00
#SBATCH --array=1-250%25
#SBATCH --output=logs/%x-%A_%a.out

set -euo pipefail

# Read the Nth line of samples.txt matching SLURM_ARRAY_TASK_ID
INPUT_FILE=$(sed -n "${SLURM_ARRAY_TASK_ID}p" samples.txt)

echo "Array job $SLURM_ARRAY_JOB_ID, task $SLURM_ARRAY_TASK_ID processing: $INPUT_FILE"
./run_qc.sh "$INPUT_FILE" "/scratch/$USER/qc_out/"
```

### Managing a running job array

```bash
mkdir -p logs
sbatch process_array.sh

# View individual array tasks in squeue (-r expands pending ranges)
squeue -u "$USER" -r

# Throttle a live array down to 10 concurrent tasks
scontrol update ArrayTaskThrottle=10 JobId=501200

# Cancel a single task vs. the entire array
scancel 501200_17
scancel 501200

# Wait for the entire array to finish before running an aggregation job
sbatch --dependency=afterok:501200 merge_results.sh
```

### Packing very short tasks (avoiding 10-second array tasks)

If each task takes only 5–10 seconds, Slurm spends more time scheduling and tearing down cgroups than computing. Bundle 20–50 short items per array task using a small inner loop so each array task runs for at least 5–15 minutes.

## Verification

Not yet tested on a live Slurm cluster. `--array`, `%A`/`%a`, `sed -n "${SLURM_ARRAY_TASK_ID}p"`, and `scontrol update ArrayTaskThrottle` follow the official Slurm Job Array Support documentation. Verify this pattern in the Level 2 single-VM Slurm lab.

## Gotchas and follow-up

- **Never use `ls` inside the array script:** If files are added or deleted while the array is queued, `ls` returns a different list for later tasks. Always freeze the list into a manifest file (`samples.txt`) before `sbatch`.
- **Every `#SBATCH` resource applies *per task*:** `#SBATCH --mem=4G --cpus-per-task=2` means *each* array task gets 2 CPUs and 4 GB—not 4 GB split across all 250 tasks.
- **`MaxArraySize` limit:** Clusters cap the maximum array index (commonly `1001` or `10000`, visible via `scontrol show config | grep MaxArraySize`). If you have 50,000 items, bundle multiple items per task.
- [ ] Run a small 10-task job array (`--array=1-10%2`) on a Slurm VM using a manifest file and verify that at most 2 tasks run simultaneously.
- [ ] Next: [Monitoring and accounting with `squeue`, `sacct`, and `seff`](monitoring-and-accounting-squeue-sacct-seff.md).

## Sources and related notes

- Slurm Job Array Support: <https://slurm.schedmd.com/job_array.html>
- Related: [Slurm job scripts with `sbatch`](slurm-job-scripts-sbatch.md), [Types of parallelism](../01-foundations/types-of-parallelism.md)
