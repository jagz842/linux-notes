# Single-node high-speed analytics: DuckDB and Polars (before going distributed)

Added: 2027-01-01
Topic: data-engineering/01-foundations
Status: to-review

[Data engineering roadmap](../README.md)

## Replacing a 6-node Spark cluster with a single Python process

A team maintains a 6-node cloud Spark cluster costing thousands of dollars a month to run daily ETL over 40 GB of Parquet files. Debugging failures takes hours of reading JVM stack traces, and cluster startup alone adds 6 minutes to every run.

An engineer tests the exact same aggregation on a single 16-core, 64 GB RAM workstation using **DuckDB** (and **Polars**). It finishes in 11 seconds—with zero cluster management, zero network shuffles, and a fraction of the cost.

## What I learned

"Big Data" in 2010 meant anything over 50 GB because servers had 8 GB of RAM and spinning hard drives. Today, a single workstation or cloud VM can have **32–128 cores, 128–512 GB of RAM, and 7 GB/s NVMe SSDs**.

Modern single-node analytical engines—**DuckDB** (in-process SQL OLAP engine in C++) and **Polars** (DataFrame library in Rust)—use vectorized execution, SIMD instructions, multi-core parallelism, Apache Arrow memory layouts, and streaming out-of-core execution. Before standing up Spark, Dask, or Ray, always check whether a single node is faster and simpler.

### Pandas vs. Polars vs. DuckDB vs. Spark

| Tool | Primary interface | Multi-core by default? | Out-of-core (larger than RAM)? | Query optimizer (lazy execution)? | Best fit |
| --- | --- | --- | --- | --- | --- |
| **Pandas** | Python DataFrame | Mostly single-threaded | No (loads whole table into RAM; needs ~3×–5× file size) | No (eager) | Small datasets (<1–2 GB), quick notebooks, wide ecosystem |
| **Polars** | Python / Rust DataFrame (expression API) | **Yes** (all cores) | **Yes** (`scan_parquet` + streaming engine) | **Yes** (predicate/projection pushdown, parallel plans) | Fast, expressive Python pipelines on 1 GB – 200+ GB on one node |
| **DuckDB** | SQL (embedded in Python, CLI, R, C++) | **Yes** (all cores) | **Yes** (spills cleanly to disk when RAM fills) | **Yes** (full relational optimizer) | Ad-hoc SQL over Parquet/CSV/S3/JSON, fast ETL, embedded analytics |
| **Spark / Dask** | Distributed SQL / DataFrame | Yes (multi-node) | Yes (distributed) | Yes | Truly multi-TB datasets, multi-user shared clusters, or org-wide pipelines |

### Why DuckDB and Polars are 10×–100× faster than Pandas

1. **Lazy query optimization:** Calling `pl.scan_parquet(...)` or running a DuckDB `SELECT` builds a logical plan first. It pushes `WHERE` filters and column selections straight down into the Parquet reader so unneeded columns and row groups are never even loaded into RAM.
2. **Vectorized SIMD execution:** Instead of processing one Python object at a time (with Python interpreter overhead), they process tight columnar batches (vectors of 1,024–2,048 values) in C++/Rust using CPU SIMD instructions (AVX2 / AVX-512).
3. **True multi-threading:** No Python GIL bottleneck—every core on the node works in parallel automatically.
4. **Zero-copy Arrow interop:** DuckDB can query a Polars DataFrame (or PyArrow table) directly in memory without copying bytes, and vice versa.

## Why it matters

- **Scale up before scaling out:** Moving from 1 node to 10 nodes adds network serialization, cluster ops, and distributed debugging. Only go distributed when your dataset or SLA genuinely outgrows one beefy machine.
- **Instant local development:** You can develop and test queries locally in seconds with DuckDB/Polars on a subset of Parquet files before promoting a multi-TB job to Spark or Dask.
- **Fits directly into Slurm jobs:** On an HPC cluster, a single 32-core, 128 GB compute node running DuckDB or Polars in an `sbatch` script often outperforms a complex multi-node Dask/Spark setup for <500 GB datasets.

## Example or commands

### Level 1 lab project: CSV -> partitioned Parquet + DuckDB vs. Polars vs. Pandas benchmark

Create an isolated Python virtual environment so you don't pollute your system Python:

```bash
python3 -m venv .venv-data
source .venv-data/bin/activate
pip install duckdb polars pyarrow pandas
```

Run a self-contained benchmark script (`bench_level1.py`) that generates a 5-million-row CSV (~300 MB), converts it to partitioned Parquet, and times the same `GROUP BY` query across Pandas, Polars (lazy), and DuckDB:

```python
import time
from pathlib import Path
import duckdb
import pandas as pd
import polars as pl

work = Path("bench_tmp")
work.mkdir(exist_ok=True)
csv_path = work / "sales.csv"
pq_dir = work / "sales_parquet"

# 1. Generate 5,000,000 synthetic rows (~300 MB CSV) quickly with DuckDB
t0 = time.perf_counter()
duckdb.sql(f"""
    COPY (
        SELECT
            i AS event_id,
            CASE (i % 5)
                WHEN 0 THEN 'US' WHEN 1 THEN 'DE' WHEN 2 THEN 'JP'
                WHEN 3 THEN 'BR' ELSE 'PK'
            END AS country,
            2024 + (i % 3) AS year,
            (i % 1000) * 0.37 AS revenue,
            'payload_column_to_ignore_' || (i % 100) AS extra_text
        FROM range(5_000_000) t(i)
    ) TO '{csv_path}' (HEADER, DELIMITER ',')
""")
print(f"Generated CSV ({csv_path.stat().st_size / 1e6:.1f} MB) in {time.perf_counter() - t0:.2f}s")

# 2. Convert CSV -> Zstd Parquet partitioned by year
t0 = time.perf_counter()
duckdb.sql(f"""
    COPY (SELECT * FROM read_csv_auto('{csv_path}'))
    TO '{pq_dir}' (FORMAT PARQUET, COMPRESSION ZSTD, PARTITION_BY (year), OVERWRITE_OR_IGNORE)
""")
pq_bytes = sum(p.stat().st_size for p in pq_dir.rglob("*.parquet"))
print(f"Converted to partitioned Parquet ({pq_bytes / 1e6:.1f} MB) in {time.perf_counter() - t0:.2f}s")

# 3. Benchmark: Pandas on CSV (reads all columns eagerly)
t0 = time.perf_counter()
df = pd.read_csv(csv_path)
res_pd = df[df["year"] == 2026].groupby("country")["revenue"].mean()
print(f"Pandas (CSV):              {time.perf_counter() - t0:.3f}s")

# 4. Benchmark: Polars lazy scan on partitioned Parquet
t0 = time.perf_counter()
res_pl = (
    pl.scan_parquet(f"{pq_dir}/**/*.parquet", hive_partitioning=True)
    .filter(pl.col("year") == 2026)
    .group_by("country")
    .agg(pl.col("revenue").mean())
    .collect()
)
print(f"Polars (Parquet, lazy):    {time.perf_counter() - t0:.3f}s")

# 5. Benchmark: DuckDB SQL on partitioned Parquet
t0 = time.perf_counter()
res_db = duckdb.sql(f"""
    SELECT country, AVG(revenue) AS avg_rev
    FROM read_parquet('{pq_dir}/**/*.parquet', hive_partitioning = true)
    WHERE year = 2026
    GROUP BY country
""").fetchall()
print(f"DuckDB (Parquet, SQL):     {time.perf_counter() - t0:.3f}s")
```

Notice why Polars and DuckDB crush Pandas here:
- **Partition pruning:** Both skip `year=2024/` and `year=2025/` completely.
- **Column pruning:** Both skip `event_id` and `extra_text` completely.
- **Multi-threading + SIMD:** Both use all available CPU cores.

## Verification

Not yet run on this host (`duckdb`, `polars`, `pyarrow`, and `pandas` are not installed globally). The benchmark script uses standard DuckDB SQL, Polars lazy `scan_parquet`, and Pandas APIs. Run it inside a local `.venv-data` virtual environment to record your own timings for the Level 1 project.

## Gotchas and follow-up

- **Polars eager (`read_parquet`) vs. lazy (`scan_parquet`):** Always prefer `pl.scan_parquet(...).filter(...).select(...).collect()` over `pl.read_parquet(...)`. Eager reading disables predicate pushdown and loads the entire file before filtering.
- **DuckDB is for OLAP (analytics), not OLTP (high-concurrency web apps):** Like SQLite, DuckDB runs in-process with a single writer at a time. Don't use it as a multi-writer transactional backend for a web service—use PostgreSQL for that.
- **Set DuckDB's `temp_directory` on HPC clusters:** When spilling large queries to disk, point `SET temp_directory = '/tmp/duckdb_spill';` to fast local NVMe (`$TMPDIR`) instead of `/home`.
- [ ] Run `bench_level1.py` in a Python `venv` (bump `5_000_000` to `50_000_000` if you want a multi-GB CSV) and record the size reduction and speedup.
- [ ] Level 1 complete! Next: [Dask fundamentals: Arrays, DataFrames, Delayed, and Futures](../02-distributed-python/dask-fundamentals.md).

## Sources and related notes

- DuckDB documentation: <https://duckdb.org/docs/>
- Polars user guide: <https://docs.pola.rs/>
- Related: [Row-oriented vs. columnar storage: CSV, JSON, Parquet, and Apache Arrow](row-vs-columnar-storage-parquet-arrow.md), [Partitioning, shuffling, and data skew](partitioning-shuffling-and-data-skew.md), [CPU architecture for HPC](../../hpc/01-foundations/cpu-architecture-for-hpc.md)
