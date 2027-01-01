# Running Dask on a Slurm cluster (`dask-jobqueue` and `dask-mpi`)

Added: 2027-01-01
Topic: data-engineering/02-distributed-python
Status: to-review

[Data engineering roadmap](../README.md) · [HPC roadmap](../../hpc/README.md)

## Why a Jupyter notebook sat idle waiting for 16 nodes at once

A climate scientist opens a JupyterLab session on a cluster's Open OnDemand portal and wants 16 compute nodes of Dask workers to analyze a 2 TB `xarray` dataset. If they submit a single rigid 16-node `sbatch` job, they wait hours in the queue for all 16 nodes to be free simultaneously.

With `dask-jobqueue` (`SLURMCluster`), each Dask worker is submitted as its own small 1-node Slurm job. As soon as the first 2 nodes start, Dask begins processing immediately, scales up to 16 nodes as more backfill slots open, and releases idle workers automatically when the notebook sits quiet.

## What I learned

There are **two main ways** to run Dask on a Slurm HPC cluster: **`dask-jobqueue`** (dynamic, elastic, one Slurm job per worker) and **`dask-mpi`** (static, all workers inside a single `sbatch` MPI allocation). Choosing the right one depends on whether you are working interactively or running a batch production script.

### `dask-jobqueue` vs. `dask-mpi`

| Dimension | `dask-jobqueue` (`SLURMCluster`) | `dask-mpi` |
| --- | --- | --- |
| **How workers launch** | Python calls `sbatch` under the hood to submit independent worker jobs | You submit **one** `sbatch` script and launch everything with `srun` / `mpirun` |
| **Scaling** | **Elastic** (`cluster.scale(10)` or `cluster.adapt(minimum=2, maximum=20)`) | **Fixed** for the duration of the Slurm job |
| **Best workflow** | Interactive Jupyter / Open OnDemand notebooks, exploratory analysis | Unattended production `sbatch` batch pipelines |
| **Queue behavior** | Fast start (small 1-node worker jobs backfill easily); workers can arrive gradually | Waits until the full multi-node allocation starts, then all workers are ready together |
| **Worker lifetime** | Individual workers can hit their own `--time` limit while the driver stays alive | Scheduler, client, and all workers share the same Slurm wall-time |

### Important Slurm + Dask concepts

- **Network interface (`interface`):** HPC compute nodes often have multiple NICs (management Ethernet `eth0` vs. fast InfiniBand/IPoIB `ib0`). Always point Dask at the fast cluster fabric (`interface="ib0"` or `interface="enp..."`) so worker-to-worker shuffles don't crawl over the slow management network.
- **Local spill directory (`local_directory`):** When a Dask worker's RAM fills up, it spills chunks to disk. Point `local_directory` to fast node-local NVMe (`$SLURM_TMPDIR` or `/tmp`), **never** to `/home` or slow NFS.
- **Dashboard SSH port forwarding:** Since compute nodes are not exposed directly to your laptop, forward the scheduler's `:8787` dashboard port over SSH (or view it via `jupyter-server-proxy` in Open OnDemand).

## Why it matters

- Lets scientific Python users tap into hundreds of HPC cores without writing a single line of C or MPI.
- Using `cluster.adapt()` avoids burning allocation while you read plots in Jupyter—Dask automatically `scancel`s idle worker jobs after a timeout.
- Misconfiguring `local_directory` or `interface` is the #1 reason Dask runs slower on an HPC cluster than on a laptop.

## Example or commands

### Option A: Interactive elastic workers with `dask-jobqueue` (`SLURMCluster`)

```python
from dask_jobqueue import SLURMCluster
from dask.distributed import Client

cluster = SLURMCluster(
    queue="compute",                # Slurm partition (-p)
    account="proj_climate",         # Slurm account (-A)
    cores=16,                       # CPUs per Slurm job
    processes=4,                    # 4 worker processes × 4 threads each
    memory="64GB",                  # Total RAM per Slurm job
    walltime="02:00:00",
    interface="ib0",                # High-speed cluster network interface
    local_directory="$SLURM_TMPDIR",
    job_extra_directives=["--output=logs/dask-worker-%j.out"],
)

# Inspect the exact sbatch script dask-jobqueue will submit!
print(cluster.job_script())

# Scale dynamically between 1 and 8 worker jobs based on workload
cluster.adapt(minimum_jobs=1, maximum_jobs=8)

client = Client(cluster)
print("Dashboard:", client.dashboard_link)
```

### Option B: Unattended batch pipeline with `dask-mpi`

In a Slurm batch script (`run_dask_mpi.sh`), rank 0 becomes the Dask scheduler, rank 1 runs your Python client script, and ranks `2..N-1` become Dask workers:

```bash
#!/bin/bash
#SBATCH --job-name=dask_mpi_etl
#SBATCH --partition=compute
#SBATCH --nodes=4
#SBATCH --ntasks-per-node=8
#SBATCH --cpus-per-task=2
#SBATCH --mem=64G
#SBATCH --time=02:00:00
#SBATCH --output=logs/%x-%j.out

module purge
module load gcc/13.2.0 openmpi/4.1.6 python/3.11.6
source /project/lab/venvs/dask-env/bin/activate

# Launch Dask across all 32 MPI ranks (1 scheduler + 1 client + 30 workers)
srun python3 my_dask_mpi_pipeline.py
```

Inside `my_dask_mpi_pipeline.py`:

```python
from dask_mpi import initialize
from dask.distributed import Client

# Rank 0 starts scheduler, rank 1 continues below, ranks 2+ become workers
initialize(interface="ib0", local_directory="/tmp")

client = Client()
# ... run your Dask Array / DataFrame / xarray workflow ...
```

### Viewing the Dask Dashboard from your laptop

```bash
# Forward local port 8787 to the scheduler node's port 8787 via the login node
ssh -N -L 8787:<scheduler-node>:8787 hpc-login
# Then open http://localhost:8787 in your browser
```

## Verification

Not yet tested on a live Slurm cluster. The `SLURMCluster` parameters, `cluster.job_script()` inspection call, and `dask_mpi.initialize()` pattern follow the official `dask-jobqueue` and `dask-mpi` documentation. Note that `dask-mpi` requires `mpi4py` built against the cluster's MPI module.

## Gotchas and follow-up

- **Always print `cluster.job_script()` first:** Checking the generated `#SBATCH` headers catches wrong partition names, missing accounts, or bad `--mem` flags before submitting 20 broken worker jobs.
- **Don't run the Dask scheduler on a login node for heavy workloads:** Even though `SLURMCluster` puts *workers* on compute nodes, running your driver/scheduler on a login node can still trigger login-node memory/CPU limits if you `.compute()` large objects. Run the driver inside an interactive `srun` job or Open OnDemand Jupyter session.
- **Implicit BLAS/OpenMP oversubscription:** Set `OMP_NUM_THREADS=1` and `OPENBLAS_NUM_THREADS=1` in `job_script_prologue` when running multiple Dask worker threads/processes per node.
- [ ] On a Slurm VM or cluster, print `SLURMCluster(...).job_script()` and verify the generated `#SBATCH` directives match site policies.
- [ ] Next: [Ray Core: tasks, actors, and the object store](ray-core-tasks-actors-object-store.md).

## Sources and related notes

- `dask-jobqueue` Slurm documentation: <https://jobqueue.dask.org/en/latest/generated/dask_jobqueue.SLURMCluster.html>
- `dask-mpi` documentation: <https://mpi.dask.org/>
- Related: [Dask fundamentals](dask-fundamentals.md), [Slurm job scripts with `sbatch`](../../hpc/02-using-a-cluster/slurm-job-scripts-sbatch.md), [SSH jump hosts](../../ssh/ssh-jumphost.md)
