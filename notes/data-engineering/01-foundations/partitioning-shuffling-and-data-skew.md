# Partitioning, shuffling, and data skew

Added: 2027-01-01
Topic: data-engineering/01-foundations
Status: to-review

[Data engineering roadmap](../README.md)

## Why 199 tasks finished in 40 seconds and task #200 ran for two hours

A Spark job joins a 500 GB user-events table with a user-profiles table across 200 parallel tasks. Looking at the progress bar, 199 out of 200 tasks finish in under a minute. The last task sits at `199/200` for two hours before crashing with `OutOfMemoryError`.

Almost half of the events came from logged-out visitors whose `user_id` was `NULL` (or `0`). During the join shuffle, every single `NULL` row hashed to the **exact same partition**, dumping 200 GB onto one worker while the other 199 workers sat completely idle.

## What I learned

Almost every performance mystery in distributed data engines (Spark, Dask, Ray Data, Trino) comes down to three concepts: **partitioning** (how data is split), **shuffling** (moving data across the network between workers), and **data skew** (unevenly sized partitions).

### Two kinds of partitioning

| Type | Where it lives | How it works | What it optimizes |
| --- | --- | --- | --- |
| **Storage partitioning** (e.g., Hive-style `year=2026/month=12/day=01/`) | On disk / S3 | Splits files into directory prefixes by a low-cardinality column (usually date) | **Partition pruning:** queries with `WHERE day = '01'` skip scanning other folders entirely |
| **Compute (in-memory) partitioning** | Inside Spark/Dask workers | Splits a dataset into $N$ chunks processed in parallel by CPU cores | **Parallelism and memory fit:** keeps every core busy without blowing worker RAM |

### Narrow vs. wide transformations (what triggers a shuffle)

A **shuffle** is an all-to-all network redistribution where workers write intermediate data to disk, exchange it over the network by key hash, and re-read it. Shuffles are the single most expensive operation in distributed data processing.

| Operation class | Examples | Moves data across nodes? | Cost |
| --- | --- | --- | --- |
| **Narrow transformation** | `filter`, `select`, `map`, adding a column | **No**—each output partition depends on only 1 input partition | Cheap, scales linearly |
| **Wide transformation (shuffle)** | `GROUP BY`, `JOIN`, `DISTINCT`, `ORDER BY`, `repartition` | **Yes**—rows with the same key must land on the same worker | Expensive (disk spill + serialization + network I/O) |

### Data skew: the silent scaling killer

Even if you have 100 cores, a stage cannot finish until its **slowest single partition** finishes (a practical manifestation of Amdahl's law). Skew happens whenever one key dominates—such as `user_id = NULL`, a bot account, or a single mega-customer.

### How to fix shuffles and skew

| Problem | Fix | Why it works |
| --- | --- | --- |
| Joining a huge table (500 GB) with a small table (<100 MB) | **Broadcast join** | Copies the small table to every worker's RAM so the huge table is **never shuffled** |
| One hot key (`NULL`, `guest`, bot ID) stalls a `JOIN` or `GROUP BY` | **Filter `NULL`s early** or **key salting** (append random `0..9` suffix to the hot key, aggregate in two stages) | Splits the giant hot partition across 10 workers |
| Too many tiny partitions (e.g., 50,000 partitions of 1 MB) | **`coalesce` / merge** to ~128–256 MB per partition | Cuts scheduler overhead and avoids small-file explosions |
| Too few huge partitions (e.g., 4 partitions on a 64-core cluster) | **`repartition`** to 2×–4× total CPU cores | Keeps all cores busy and prevents per-task OOM |
| Over-partitioning on disk (e.g., partitioning by `user_id` or `timestamp`) | Partition storage only by coarse columns like `date` (leaving ≥128 MB per partition) | Avoids millions of tiny files on S3 |

## Why it matters

- Pushing `filter()` and `select()` **before** a `JOIN` or `GROUP BY` shrinks the data before the expensive network shuffle happens.
- Recognizing `199/200` straggler tasks immediately points you to **data skew**, rather than blindly throwing more servers at the problem (adding 50 more nodes won't help a single skewed partition!).
- Choosing good storage partition keys prevents the classic S3 "millions of 10 KB files" disaster.

## Example or commands

### Checking for key skew before running an expensive join (SQL / DuckDB / Spark SQL)

```sql
-- Check top 10 most frequent join keys and NULL count
SELECT
    user_id,
    COUNT(*) AS row_count
FROM events
GROUP BY user_id
ORDER BY row_count DESC
LIMIT 10;
```

If the top 1–2 rows (`NULL` or a single ID) account for 20%+ of the table, handle them separately before joining.

### Key salting pattern for a skewed `GROUP BY`

```sql
-- Stage 1: spread hot keys across 10 random buckets (0..9)
WITH salted AS (
    SELECT
        user_id,
        CAST(FLOOR(RANDOM() * 10) AS INT) AS salt,
        amount
    FROM events
),
partial_agg AS (
    SELECT user_id, salt, SUM(amount) AS partial_sum
    FROM salted
    GROUP BY user_id, salt
)
-- Stage 2: combine the 10 partial sums per key (tiny shuffle!)
SELECT user_id, SUM(partial_sum) AS total_amount
FROM partial_agg
GROUP BY user_id;
```

## Verification

Concept reference; the SQL skew-detection and two-stage salting queries are standard ANSI SQL supported by DuckDB, Spark SQL, and Trino. Note that Spark 3+ Adaptive Query Execution (**AQE**, `spark.sql.adaptive.skewJoin.enabled=true`) can also split skewed join partitions automatically at runtime.

## Gotchas and follow-up

- **High-cardinality storage partitioning is an anti-pattern:** Never partition Parquet folders by `user_id`, `uuid`, or `minute`. If each folder only holds a few kilobytes, listing and opening files takes longer than scanning a single unpartitioned file.
- **Filter before shuffling, aggregate before joining:** Reducing rows early shrinks network traffic and disk spill during wide transformations.
- **Broadcast joins have a memory ceiling:** Only broadcast a table that comfortably fits in every worker's RAM (Spark defaults to `10 MB` via `spark.sql.autoBroadcastJoinThreshold`, though 50–200 MB is often safe on modern workers).
- [ ] Run a skew-check query (`GROUP BY key ORDER BY COUNT(*) DESC LIMIT 10`) on a real dataset before designing a join or storage partition layout.
- [ ] Next: [Single-node high-speed analytics: DuckDB and Polars (before going distributed)](single-node-analytics-duckdb-polars.md).

## Sources and related notes

- Apache Spark SQL Performance Tuning (AQE & broadcast joins): <https://spark.apache.org/docs/latest/sql-performance-tuning.html>
- Related: [Row-oriented vs. columnar storage: CSV, JSON, Parquet, and Apache Arrow](row-vs-columnar-storage-parquet-arrow.md), [Amdahl's law and Gustafson's law](../../hpc/01-foundations/amdahls-law-and-gustafsons-law.md)
