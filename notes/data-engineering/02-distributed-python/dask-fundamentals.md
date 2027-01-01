# Dask fundamentals: Arrays, DataFrames, Delayed, and Futures

Added: 2027-01-01
Topic: data-engineering/02-distributed-python
Status: to-review

[Data engineering roadmap](../README.md)

## When `pd.read_parquet()` killed a 64 GB workstation

An engineer tries to load 80 GB of daily climate Parquet files with Pandas on a 64 GB RAM workstation. Memory climbs to 100%, swap thrashes, and the Linux OOM killer terminates Python before the first `.groupby()` even runs.

Switching the import to `dask.dataframe` lets the exact same workstation stream through all 80 GB in 100 MB partitions—never holding the whole dataset in RAM at once—and later scale the identical code across 10 cluster nodes without a rewrite.

## What I learned

**Dask** scales the existing PyData ecosystem (`NumPy`, `Pandas`, `xarray`, `scikit-learn`) from one laptop to a cluster by splitting large datasets into **chunks/partitions**, building a **task graph (DAG)** lazily, and executing that graph across a pool of workers.

### The four core Dask APIs

| API | Wraps / mimics | Execution style | Best used for |
| --- | --- | --- | --- |
| **Dask Array** (`dask.array`) | `NumPy` ndarray | Lazy (`.compute()`) | Multi-dimensional scientific arrays (climate grids, satellite imagery, `xarray`, HDF5/Zarr) |
| **Dask DataFrame** (`dask.dataframe`) | `Pandas` DataFrame | Lazy (`.compute()`) | Large tabular datasets split into many Pandas partitions (Parquet/CSV) |
| **Dask Delayed** (`@dask.delayed`) | Custom Python functions | Lazy (`.compute()`) | Parallelizing arbitrary Python workflows that don't fit neatly into an array or table |
| **Dask Futures** (`client.submit`) | `concurrent.futures` | **Eager** (runs immediately) | Dynamic, real-time, or stateful task submission where later tasks depend on earlier results |

### Dask schedulers: single-machine vs. distributed

| Scheduler | How it runs | Dashboard? | When to use it |
| --- | --- | --- | --- |
| **Threaded** (default for Array/Delayed) | Threads in one Python process | No | NumPy/Cython/compiled code that releases the Python GIL |
| **Processes** | Multiple Python processes | No | Pure Python code bound by the GIL (higher serialization cost) |
| **Distributed (`LocalCluster`)** | Local scheduler + worker processes | **Yes** (`http://localhost:8787`) | Recommended even on a single machine—gives you the live diagnostic dashboard and memory-spill controls |
| **Distributed (Cluster)** | Multi-node (`SLURMCluster`, `KubeCluster`, `dask-mpi`) | **Yes** | Scaling out across HPC or Kubernetes nodes |

### Lazy evaluation and the task graph

Calling `ddf.groupby("country").revenue.mean()` does **not** run immediately. It records a graph of small Pandas operations (one per partition) plus a final reduction. Nothing executes until you call `.compute()` (returns a concrete Pandas/NumPy object to the driver) or `.persist()` (computes and keeps the distributed result pinned in worker RAM for repeated queries).

## Why it matters

- **Low learning curve:** If you already know Pandas, NumPy, or `xarray`, you already know 90% of Dask.
- **The Dask Dashboard (`:8787`)** is one of the best debugging tools in distributed Python: it shows live task streams, per-worker RAM usage, data transfer (red bars), and spilling-to-disk warnings.
- **Chunk size controls everything:** Chunks that are too small drown the scheduler in overhead (~1 ms per task); chunks that are too large cause worker OOM kills. Aim for **~100 MB – 500 MB per chunk/partition**.

## Example or commands

### Starting a local distributed cluster and processing Parquet with Dask DataFrame

```python
import dask.dataframe as dd
from dask.distributed import Client

if __name__ == "__main__":
    # Start a local distributed cluster (4 workers, 2 threads each, 4 GB RAM cap/worker)
    client = Client(n_workers=4, threads_per_worker=2, memory_limit="4GB")
    print("Dashboard:", client.dashboard_link)

    # Lazily scan partitioned Parquet (only reads needed columns)
    ddf = dd.read_parquet(
        "bench_tmp/sales_parquet/**/*.parquet",
        columns=["country", "year", "revenue"],
    )

    # Build the task graph lazily
    filtered = ddf[ddf["year"] == 2026]
    result_graph = filtered.groupby("country")["revenue"].mean()

    # Trigger execution and bring the small summary back to the driver
    summary = result_graph.compute()
    print(summary)

    client.close()
```

### Parallelizing custom Python functions with `@dask.delayed`

```python
import dask

@dask.delayed
def process_file(path):
    # Expensive per-file work
    return len(path)

files = [f"sample_{i}.dat" for i in range(100)]
tasks = [process_file(f) for f in files]
total = dask.delayed(sum)(tasks)

# Execute all 100 tasks in parallel and reduce
print(total.compute())
```

## Verification

Not yet run on this host (`dask[complete]` is not installed globally). Install in a local virtual environment (`pip install "dask[complete]"`) and run the script against the Parquet directory generated in the Level 1 benchmark to observe the live dashboard at `http://localhost:8787`.

## Gotchas and follow-up

- **Never call `.compute()` on a huge DataFrame:** `.compute()` pulls the entire result into your driver script's RAM. Only call `.compute()` on small aggregated results—for large outputs, call `.to_parquet("out_dir/")` so workers write directly in parallel.
- **Avoid millions of tiny tasks:** Dask's centralized scheduler has ~0.5–1 ms overhead per task. Keep graphs under ~100,000 tasks by using larger chunks (~100–500 MB) or combining small work items inside one `@dask.delayed` function.
- **Threads vs. processes for Python code:** Pure-Python loops hit the GIL under `threads_per_worker > 1`. Use `threads_per_worker=1` with more worker processes for pure Python, and more threads per worker for NumPy/Arrow/C-extension workloads.
- [ ] Install `dask[complete]` in a local `venv`, run the `LocalCluster` script, and watch the task stream on `:8787`.
- [ ] Next: [Running Dask on a Slurm cluster (`dask-jobqueue` and `dask-mpi`)](dask-on-slurm.md).

## Sources and related notes

- Dask documentation & best practices: <https://docs.dask.org/en/stable/best-practices.html>
- Related: [Big Data and AI frameworks vs. HPC](../01-foundations/big-data-vs-hpc-spark-dask-ray.md), [Single-node high-speed analytics: DuckDB and Polars](../01-foundations/single-node-analytics-duckdb-polars.md)
