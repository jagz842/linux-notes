# Joins, shuffles, broadcast variables, and memory tuning

Added: 2027-01-01
Topic: data-engineering/03-apache-spark
Status: to-review

[Data engineering roadmap](../README.md) · [HPC roadmap](../../hpc/README.md)

## When a 15 MB lookup table triggered a 200 GB shuffle spill

A nightly pipeline joins a 500 GB events table against a 15 MB country-metadata table. Someone had previously set `spark.sql.autoBroadcastJoinThreshold=-1` to debug an earlier driver OOM and never reverted it. As a result, Spark fell back to a **Sort-Merge Join**, shuffling all 500 GB across the network into 200 partitions. One partition (`country = "US"`) held 40% of all rows, spilled 180 GB to local disk, and stretched a 4-minute job into 45 minutes.

Most Spark performance problems come down to three things: **choosing the right join strategy, controlling shuffles/skew, and sizing executor memory properly**.

## What I learned

### Spark join strategies

Spark chooses among four physical join strategies based on table size, join condition, and hints:

| Join strategy | How it works | Requirements | When it wins |
| --- | --- | --- | --- |
| **Broadcast Hash Join (`BHJ`)** | Driver collects the small table and broadcasts a copy to every executor; each executor probes a local hash table. **Zero shuffle on the large table.** | Equi-join (`=`), one side fits in executor + driver RAM (`spark.sql.autoBroadcastJoinThreshold`, default `10 MB`) | Large fact table × small dimension/lookup table (even up to ~100–200 MB if driver/executor RAM allows) |
| **Sort-Merge Join (`SMJ`)** | Both tables are shuffled by join key, sorted within each partition, then merged in a streaming pass. | Equi-join (`=`), sortable keys | Large × large joins; scales smoothly because it can spill sorted runs to disk |
| **Shuffle Hash Join (`SHJ`)** | Both tables are shuffled by join key; builds an in-memory hash table on the smaller partition without sorting. | Equi-join (`=`), smaller side's partition fits in memory | Medium × large joins where one side is too big to broadcast but much smaller than the other |
| **Broadcast Nested Loop Join (`BNLJ`)** | Broadcasts one side and checks every row pair ($O(N \times M)$). | Non-equi joins (`<`, `>`, `OR`) or cross joins | Last resort—watch for this in `.explain()`, as it can explode runtimes |

To force a broadcast join explicitly in PySpark:

```python
from pyspark.sql import functions as F

joined = large_events.join(F.broadcast(small_countries), on="country_code", how="left")
```

### Controlling shuffles and Adaptive Query Execution (AQE)

Every shuffle writes temporary files to local disk on the map side (`spark.local.dir`), transfers blocks over TCP, and reads them on the reduce side. Two settings govern how painful that shuffle is:

- **`spark.sql.shuffle.partitions` (default `200`):** Too high (e.g., `200` partitions for 50 MB of data) creates tiny tasks and scheduling overhead; too low (e.g., `200` partitions for 500 GB) creates 2.5 GB partitions that spill to disk or OOM. Aim for **128–256 MB per partition** after a shuffle.
- **Adaptive Query Execution (`spark.sql.adaptive.enabled=true`, default since Spark 3.2):** Instead of guessing plans before reading data, AQE re-optimizes the plan **between stages** using real shuffle statistics.

| AQE feature | Config key | What it fixes automatically |
| --- | --- | --- |
| **Coalesce post-shuffle partitions** | `spark.sql.adaptive.coalescePartitions.enabled` (`true`) | Merges tiny empty/small shuffle partitions so you don't spawn 200 tasks for 10 MB of data |
| **Dynamic join switching** | `spark.sql.adaptive.autoBroadcastJoinThreshold` | Converts a `SortMergeJoin` to a `BroadcastHashJoin` at runtime if a filter shrinks one side below the threshold |
| **Skew join optimization** | `spark.sql.adaptive.skewJoin.enabled` (`true`) | Detects oversized shuffle partitions (e.g., 5× median and > 256 MB) and splits them into smaller sub-partitions, replicating the matching side |

### Executor memory layout and sizing

Spark's **Unified Memory Management** splits each executor's JVM heap (`spark.executor.memory`) into three regions, plus an off-heap **Memory Overhead** outside the JVM:

```text
Container / Pod RAM Limit = spark.executor.memory + spark.executor.memoryOverhead
┌──────────────────────────────────────────────────────────┬──────────────────────┐
│                  JVM Heap (spark.executor.memory)        │  Memory Overhead     │
│ ┌──────────┬────────────────────┬──────────────────────┐ │ (default max(384MB,  │
│ │ Reserved │    User Memory     │   Unified Memory     │ │  10% of heap))       │
│ │ (300 MB) │      (40%)         │        (60%)         │ │                      │
│ │          │  UDFs, metadata,   │ Execution  ◄──►      │ │ Python worker RAM,   │
│ │  Spark   │  internal structs  │ (shuffles,  Storage  │ │ Arrow buffers,       │
│ │ internal │                    │  sorts,     (cached  │ │ Netty off-heap,      │
│ │          │                    │  joins)     blocks)  │ │ OS overhead          │
│ └──────────┴────────────────────┴──────────────────────┘ └──────────────────────┘
```

Key tuning rules:
- **Execution can evict Storage:** If a shuffle needs memory, Spark evicts cached (`persist()`) blocks to make room. Storage cannot evict active Execution memory.
- **Avoid "tiny" (1 core) and "fat" (32+ cores) executors:**
  - 1-core executors waste broadcast memory (every executor keeps its own copy of broadcast tables) and can't share memory across tasks.
  - 32-core executors suffer massive JVM Garbage Collection pauses and saturate single-process HDFS/S3 I/O threads.
  - **Sweet spot:** **4 to 5 cores per executor** (`--executor-cores 5`), dividing node RAM evenly across executors while reserving 1 core and a few GB for the OS/cluster daemon.
- **Increase `spark.executor.memoryOverhead` for PySpark:** Python workers run *outside* the JVM heap. If a container is killed by the Linux OOM killer (`Exit code 137` / `Container killed by YARN/K8s for exceeding memory limits`), raising `spark.executor.memory` won't help—raise `spark.executor.memoryOverhead` (or `spark.executor.pyspark.memory`).

### Caching and persistence (`cache()` vs. `persist()`)

Only cache a DataFrame if it is **reused multiple times** in the same job (e.g., iterative ML or branching into two outputs) and is expensive to recompute. Caching a DataFrame used only once slows the job down and wastes memory. Always call `df.unpersist()` when done.

| Storage level | Memory | Disk | Serialized | When to use |
| --- | --- | --- | --- | --- |
| `MEMORY_AND_DISK` (DataFrame default) | Yes | Spill | No (JVM) | Safe default; avoids recomputing spilled partitions |
| `MEMORY_AND_DISK_SER` | Yes | Spill | Yes | Tighter RAM footprint at the cost of CPU serialization |
| `MEMORY_ONLY` | Yes | No | No | Only when you are certain the DataFrame fits in RAM |
| `DISK_ONLY` | No | Yes | Yes | Very large intermediate results you don't want to recompute |

## Verification

Untested on this host (`pyspark` is not installed globally; run inside a `venv` or `apache/spark:3.5.3-python3` Docker container).

```python
from pyspark.sql import SparkSession
from pyspark.sql import functions as F

spark = (
    SparkSession.builder
    .appName("joins-aqe-demo")
    .master("local[4]")
    .config("spark.sql.adaptive.enabled", "true")
    .config("spark.sql.shuffle.partitions", "200")
    .getOrCreate()
)

events = spark.range(0, 500_000).withColumn("country_id", (F.col("id") % 50).cast("int"))
countries = spark.range(0, 50).withColumnRenamed("id", "country_id").withColumn("name", F.concat(F.lit("C_"), F.col("country_id")))

# 1. Force SortMergeJoin by disabling auto-broadcast
spark.conf.set("spark.sql.autoBroadcastJoinThreshold", -1)
print("=== SortMergeJoin plan ===")
events.join(countries, "country_id").explain("formatted")

# 2. Explicit broadcast hint eliminates the shuffle on `events`
print("=== BroadcastHashJoin plan ===")
events.join(F.broadcast(countries), "country_id").explain("formatted")

spark.stop()
```

Expected output:
- Plan 1 shows `SortMergeJoin` with two `Exchange hashpartitioning(country_id, 200)` nodes and two `Sort` nodes.
- Plan 2 shows `BroadcastHashJoin` with `BroadcastExchange` on `countries` and **no `Exchange` on `events`**.

## Gotchas and follow-up

- **Broadcast timeout (`300s`):** If the small table is actually the result of a slow upstream aggregation, `BroadcastExchange` can time out (`spark.sql.broadcastTimeout`). Materialize or simplify the small side first, or check if it's genuinely small.
- **Broadcasting a table that is too large kills the driver:** The driver must collect the entire broadcast table into its own heap before sending it out. Never blindly wrap a DataFrame in `F.broadcast()` without knowing its upper size bound.
- **Broadcast variables for lookup dicts (`sc.broadcast(py_dict)`):** When passing a static Python dictionary or model weights into a UDF, broadcast it once per executor instead of letting Spark serialize a copy inside every single task closure.
- [ ] Run the script above and verify that `BroadcastHashJoin` removes the `Exchange` on the `events` side of the plan.
- [ ] Next: [PySpark performance: avoiding Python UDF bottlenecks with Arrow/Pandas UDFs](pyspark-performance-and-arrow-udfs.md).

## Sources and related notes

- Apache Spark Tuning Guide: <https://spark.apache.org/docs/latest/tuning.html>
- Adaptive Query Execution (AQE): <https://spark.apache.org/docs/latest/sql-performance-tuning.html#adaptive-query-execution>
- Related: [Partitioning, shuffling, and data skew](../01-foundations/partitioning-shuffling-and-data-skew.md), [Spark DataFrames, Spark SQL, and the Catalyst optimizer](spark-dataframes-sql-and-catalyst.md)
