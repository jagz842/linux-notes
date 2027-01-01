# Big Data and AI frameworks vs. HPC: Spark, Dask, and Ray

Added: 2027-01-01
Topic: data-engineering/01-foundations
Status: to-review

[Data engineering roadmap](../README.md) · [HPC roadmap](../../hpc/README.md)

## Choosing the wrong hammer for a 10 TB dataset

A team gets access to a university Slurm cluster and needs to clean, join, and aggregate 10 TB of Parquet clickstream and sensor logs in Python. One engineer suggests rewriting the pipeline in C++ with MPI so it can use 20 compute nodes. Another suggests installing Hadoop and Spark directly on the cluster's Lustre filesystem.

Neither is a good fit. MPI is overkill (and fragile) for tabular ETL, while Spark fights traditional HPC filesystems and schedulers. Understanding where **MPI/HPC**, **Dask**, **Ray**, and **Apache Spark** each belong prevents weeks of wasted engineering.

## What I learned

All four technologies let you run work across multiple machines, which is why they often get lumped together. The real divide is **how tightly coupled the work is** and **what kind of failure model** the system expects.

### Two worlds of multi-node computing

1. **Traditional HPC (Slurm + MPI / OpenMP):** Built for tightly coupled numerical simulations (weather, fluid dynamics, molecular dynamics). Hundreds of processes exchange boundary data every millisecond over specialized low-latency interconnects (InfiniBand/RoCE). Speed matters more than automatic crash recovery.
2. **Distributed Data & AI (Spark, Dask, Ray):** Built for handing out chunks of data or Python/AI tasks across many machines, collecting results, and automatically retrying failed workers. Developer productivity (Python/SQL) and fault tolerance matter more than microsecond network latency.

### Comparing HPC, Dask, Ray, and Spark

| Dimension | Traditional HPC (Slurm + MPI) | **Dask** | **Ray** | **Apache Spark** |
| --- | --- | --- | --- | --- |
| **Plain-English role** | Ultra-fast messaging for tightly coupled physics/math | Scale Python `NumPy`, `Pandas`, and `xarray` across nodes | Scale Python AI/ML (training, tuning, RL, LLM serving) across CPUs/GPUs | Run SQL and massive batch/ETL table processing on commodity clusters |
| **Typical coupling** | Very tight (µs sync over InfiniBand) | Medium (task graphs) | Low-to-medium (tasks + stateful actors) | Coarse (batch stages, shuffles) |
| **Fault tolerance** | Minimal (checkpoint/restart; one dead rank usually stops the job) | Automatic task retry | Task and actor recovery, elastic scaling | Full lineage-based recomputation |
| **Primary language** | C, C++, Fortran | Python | Python (C++ core) | Scala / Java / PySpark (JVM) |
| **Typical cluster** | Bare-metal HPC with Slurm + Lustre/GPFS | Laptop, HPC (Slurm), or Kubernetes | GPU HPC (Slurm), cloud, or Kubernetes | Cloud, Databricks, Kubernetes, YARN |
| **Overlap with HPC** | Core foundation | **High** (`dask-jobqueue`, `dask-mpi`) | **High and growing** (GPU/AI Slurm clusters) | **Low** (mostly enterprise/cloud) |

### How Dask and Ray actually run on an HPC cluster

Slurm does not compete with Dask or Ray—**Slurm allocates the servers, and Dask or Ray runs inside that allocation**:

- **Dask on Slurm:** Either use `dask-jobqueue` (`SLURMCluster`) so Python dynamically submits worker jobs to Slurm, or allocate nodes first with `sbatch` and boot workers across them with `dask-mpi`.
- **Ray on Slurm:** Request multi-node GPU resources with `sbatch`, start `ray start --head` on the first node, and connect the remaining allocated nodes with `ray start --address=<head-ip>:6379`.
- **Spark on HPC:** Rarely native. When needed on an HPC center, it usually runs inside containers on node-local NVMe or on a separate Kubernetes/cloud cluster.

### Rule of thumb: do you even need a distributed framework?

Before reaching for Spark, Dask, or Ray, check whether the dataset actually exceeds **one modern server** (e.g., 64 cores, 256–512 GB RAM, fast NVMe):

| Dataset / workload | Best first choice |
| --- | --- |
| Tabular data up to ~100–500 GB on one node | **DuckDB** or **Polars** (single node, zero cluster overhead) |
| Independent Python/CLI tasks over thousands of files | **Slurm job arrays** (no framework needed) |
| Multi-node scientific Python (`NumPy`/`xarray`/`Pandas`) | **Dask** |
| Multi-node AI/ML pipelines, RL, tuning, or LLM serving | **Ray** |
| Multi-TB enterprise SQL/ETL pipelines & data lakes | **Apache Spark** |
| Tightly coupled PDE/physics simulations | **MPI + OpenMP / CUDA** |

## Why it matters

- Keeps your learning tracks clean: **HPC** focuses on bare-metal performance, schedulers, MPI, GPUs, and parallel filesystems; **Data Engineering** focuses on columnar formats, distributed Python/SQL engines, streaming, and lakehouses.
- Saves months of unnecessary complexity by choosing single-node tools (DuckDB/Polars) or Slurm job arrays before standing up a distributed engine.
- Clarifies how modern AI/science clusters combine both worlds (Slurm for resource allocation + Dask/Ray inside the job).

## Example or commands

### Conceptual pattern: starting a Ray cluster inside a Slurm job (illustrative)

```bash
#!/bin/bash
#SBATCH --job-name=ray_cluster
#SBATCH --nodes=2
#SBATCH --ntasks-per-node=1
#SBATCH --cpus-per-task=16
#SBATCH --gres=gpu:2
#SBATCH --time=02:00:00

# Get list of allocated hostnames
nodes=$(scontrol show hostnames "$SLURM_JOB_NODELIST")
head_node=$(echo "$nodes" | head -n 1)
head_ip=$(srun --nodes=1 --ntasks=1 -w "$head_node" hostname --ip-address | awk '{print $1}')
port=6379

# 1. Start Ray head on the first node
srun --nodes=1 --ntasks=1 -w "$head_node" \
    ray start --head --node-ip-address="$head_ip" --port=$port \
    --num-cpus="$SLURM_CPUS_PER_TASK" --num-gpus=2 --block &
sleep 10

# 2. Connect worker nodes to the head
for node in $(echo "$nodes" | tail -n +2); do
    srun --nodes=1 --ntasks=1 -w "$node" \
        ray start --address="${head_ip}:${port}" \
        --num-cpus="$SLURM_CPUS_PER_TASK" --num-gpus=2 --block &
done
sleep 10

# 3. Run your Python Ray driver script against the cluster
python3 train_with_ray.py --address="${head_ip}:${port}"
```

## Verification

Conceptual comparison and illustrative Slurm+Ray launch pattern based on official Ray and Dask Slurm deployment guides. Test the actual multi-node launch pattern in Level 2 of this track once you have a Slurm or Docker lab.

## Gotchas and follow-up

- **Distributed overhead can be slower than single-node code:** Serialization, network shuffles, and scheduler overhead mean a 5 GB dataset is almost always faster in DuckDB/Polars on one machine than in Spark or Dask across four nodes.
- **Avoid running Spark directly on Lustre/NFS for shuffle storage:** Always point Spark's `spark.local.dir` (and Dask's spill directory) to fast node-local NVMe (`$TMPDIR`), never `/home` or shared NFS.
- [ ] Decide whether to continue through [HPC Level 3](../../hpc/README.md#level-3-parallel-programming) first or explore [Level 1 data formats](../README.md#level-1-foundations-and-data-formats) next.

## Sources and related notes

- Dask on HPC / `dask-jobqueue`: <https://jobqueue.dask.org/>
- Ray on Slurm deployment guide: <https://docs.ray.io/en/latest/cluster/vms/user-guides/community/slurm.html>
- Apache Spark overview: <https://spark.apache.org/docs/latest/>
- Related: [Types of parallelism](../../hpc/01-foundations/types-of-parallelism.md), [Slurm job scripts with `sbatch`](../../hpc/02-using-a-cluster/slurm-job-scripts-sbatch.md), [Job arrays](../../hpc/02-using-a-cluster/job-arrays.md)
