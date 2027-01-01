# Workflow managers: Snakemake and Nextflow

Added: 2027-01-01
Topic: hpc/06-advanced
Status: to-review

[HPC roadmap](../README.md)

## When a 6-stage Bash pipeline failed at step 5 of 120 samples

A bioinformatics group runs a 6-stage genomics pipeline across 120 samples using a chain of handwritten `sbatch --dependency=afterok:...` Bash scripts. At hour 18, a transient storage hiccup fails stage 5 on 7 samples. Figuring out which outputs were truncated, cleaning up half-written files, and manually resubmitting only the 7 broken samples plus stage 6 takes an entire afternoon.

Rewriting the pipeline in **Snakemake** (or **Nextflow**) let the workflow engine build the full **DAG (Directed Acyclic Graph)**, submit each step to Slurm with per-step CPU/RAM/container settings, automatically retry transient failures, and resume from the exact failed tasks without recomputing the 113 completed samples.

## What I learned

Handwritten `sbatch --dependency` chains break down once a pipeline has branching steps, hundreds of samples, heterogeneous resource needs (2 CPUs for QC, 32 CPUs + 128 GB RAM for assembly), and container dependencies. **Workflow managers** separate *what* the pipeline does from *where* it runs (laptop, Slurm cluster, AWS Batch, or Kubernetes).

### Snakemake vs. Nextflow

| Aspect | Snakemake | Nextflow |
| --- | --- | --- |
| **Language / DSL** | Python-based (`Snakefile`) | Groovy-based DSL2 (`main.nf`) |
| **Execution model** | **Pull-based** (like GNU `make`): declare target output files; Snakemake resolves the backward DAG of rules needed to produce them | **Dataflow / push-based**: processes connect via asynchronous **channels**; data streams through as soon as upstream items finish |
| **Resume & caching** | Tracks existing output files, timestamps, and input/code provenance (`--rerun-triggers`) | Hashes every task's inputs, script, and container into a unique `work/` directory (`nextflow run -resume`) |
| **Slurm & container support** | Native Slurm executor plugin (`snakemake-executor-plugin-slurm`) + `--use-apptainer` / `--use-conda` | Built-in `executor = 'slurm'` + `apptainer.enabled = true` / `docker.enabled = true` |
| **Ecosystem** | Huge in academic Python/bioinformatics & scientific computing | Massive curated pipeline registry (**nf-core**: `nf-core/rnaseq`, `nf-core/sarek`, etc.) |

### Why workflow managers pair naturally with containers

Instead of loading fragile `module load` chains inside every step, both Snakemake and Nextflow let each rule/process declare its own **Apptainer/Docker image**. That makes the exact same pipeline run reproducibly on your workstation today and on a national Slurm supercomputer tomorrow.

## Why it matters

- Eliminates fragile, hard-to-resume Bash `sbatch` spaghetti for multi-stage scientific pipelines.
- Built-in retries, automatic resource scaling (e.g., double RAM on OOM retry), and container pinning save days of manual debugging.

## Example or commands

### Minimal `Snakefile` (Snakemake)

```python
SAMPLES = ["S1", "S2", "S3"]

rule all:
    input:
        expand("results/{sample}.summary.txt", sample=SAMPLES)

rule process_sample:
    input:
        "data/{sample}.fastq.gz"
    output:
        "results/{sample}.summary.txt"
    threads: 4
    resources:
        mem_mb=8000,
        runtime=30
    shell:
        "zcat {input} | wc -l > {output}"
```

Run locally or submit automatically to Slurm:

```bash
# Dry run to inspect the DAG and commands before executing
snakemake -n

# Execute via Slurm (Snakemake 8+ with snakemake-executor-plugin-slurm)
snakemake --executor slurm --jobs 20 --use-apptainer
```

### Minimal `main.nf` (Nextflow DSL2)

```groovy
nextflow.enable.dsl = 2

process PROCESS_SAMPLE {
    cpus 4
    memory '8 GB'
    time '30m'
    container 'docker://ubuntu:24.04'

    input:
    path fastq

    output:
    path "${fastq.simpleName}.summary.txt"

    script:
    """
    zcat ${fastq} | wc -l > ${fastq.simpleName}.summary.txt
    """
}

workflow {
    Channel.fromPath("data/*.fastq.gz") | PROCESS_SAMPLE
}
```

Run on Slurm with automatic resume:

```bash
# Submit steps to Slurm using a nextflow.config profile and resume cached steps
nextflow run main.nf -profile slurm -resume
```

## Verification

Not yet executed against a live Slurm cluster; the `Snakefile` (Snakemake 8+) and `main.nf` (Nextflow DSL2) syntax follow current upstream documentation.

## Gotchas and follow-up

- **Never run the Snakemake/Nextflow controller for 48 hours on a busy login node:** Lightweight orchestrators can run inside `tmux` on a dedicated workflow node or as a small 1-CPU Slurm controller job that submits worker jobs to the cluster.
- **Avoid submitting 100,000 tiny 2-second Slurm jobs:** Flooding `slurmctld` with thousands of tiny jobs degrades scheduling for everyone. Use Snakemake **rule grouping** (`--groups`) or Nextflow batching to bundle fast tasks into larger jobs.
- **Clean up Nextflow's `work/` directory:** Nextflow caches every intermediate file in `work/` so `-resume` works; on `/scratch`, remember to prune old `work/` runs (`nextflow clean -f`) so you don't blow your inode or space quota.
- [ ] Run the `Snakefile` dry-run (`snakemake -n`) or Nextflow local test on 3 dummy files to observe DAG resolution and `-resume` caching.
- [ ] Next note: [HPC in the cloud](hpc-in-the-cloud.md).

## Sources and related notes

- Snakemake documentation: <https://snakemake.readthedocs.io/>
- Nextflow documentation: <https://www.nextflow.io/docs/latest/>
- Related: [Job arrays](../02-using-a-cluster/job-arrays.md), [Singularity containers](../../virtualization/singularity/README.md)
