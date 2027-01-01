# Spark architecture: driver, executors, DAGs, stages, and tasks

Added: 2027-01-01
Topic: data-engineering/03-apache-spark
Status: to-review

[Data engineering roadmap](../README.md) · [HPC roadmap](../../hpc/README.md)

## When a single `.collect()` crashed a 20-node cluster

An engineer builds a PySpark pipeline to aggregate 400 GB of clickstream logs across 20 worker nodes. Every step—`read.parquet()`, `filter()`, `withColumn()`, `groupBy()`—returns in milliseconds in the notebook. Wanting to sanity-check the output before writing it, they call `rows = agg_df.collect()`. Two minutes later, the entire job dies with `java.lang.OutOfMemoryError: Java heap space` on the **driver**, even though the 20 executors had hundreds of gigabytes of free RAM.

Understanding why the earlier steps did zero work and why `.collect()` killed a single JVM requires knowing how Spark splits control from compute: **driver, executors, lazy DAGs, stages, and tasks**.

## What I learned

Apache Spark uses a **master–worker (driver–executor)** architecture running on the JVM. Even when you write PySpark, the execution engine is still the JVM; Python sends instructions to the JVM driver over a local bridge (Py4J).

```text
                        ┌─────────────────────────────┐
                        │       Cluster Manager       │
                        │ (Standalone / YARN / K8s)   │
                        └──────────────┬──────────────┘
                    allocates resources│
         ┌─────────────────────────────┴─────────────────────────────┐
         ▼                                                           ▼
┌─────────────────────┐      schedules tasks & tracks DAG   ┌─────────────────────┐
│       Driver        │ ──────────────────────────────────► │     Executor 1      │
│  - SparkSession     │                                     │  - Task slots (CPU) │
│  - DAG Scheduler    │ ◄────────────────────────────────── │  - Heap / Cache     │
│  - Task Scheduler   │      results & heartbeats           └─────────────────────┘
│  - Spark UI (:4040) │                                     ┌─────────────────────┐
└─────────────────────┘ ──────────────────────────────────► │     Executor N      │
                                                            │  - Task slots (CPU) │
                                                            │  - Heap / Cache     │
                                                            └─────────────────────┘
```

### Core architecture components

| Component | Where it runs | What it owns | Common failure mode |
| --- | --- | --- | --- |
| **Driver** | Client machine (`client` mode) or a cluster node/pod (`cluster` mode) | `SparkSession`, building the DAG, splitting into stages/tasks, scheduling, hosting Spark UI (`:4040`) | Driver OOM from `.collect()`, `.toPandas()`, or broadcasting huge tables |
| **Executors** | Worker nodes/pods allocated for the application | Running tasks in parallel threads, caching partitions in memory/disk, writing shuffle files | Executor OOM (skewed partition, huge UDF batch) or heartbeat timeout from long GC pauses |
| **Cluster Manager** | Standalone Master, YARN ResourceManager, or Kubernetes API | Granting CPU/RAM containers to the Spark application; knows nothing about Spark's internal DAG | Resource starvation, queue preemption, or pod eviction |
| **Task Slot** | Inside an Executor (1 slot = 1 `spark.executor.cores` thread) | Executing one **Task** (processing one data partition) at a time | Straggler tasks holding up an entire stage |

### Lazy evaluation: transformations vs. actions

Spark does **not** execute data transformations immediately. Calling `.filter()` or `.select()` only appends a node to a logical plan (**DAG** — Directed Acyclic Graph). Computation only starts when you call an **action**.

| Category | Examples | What happens when called |
| --- | --- | --- |
| **Narrow transformation** | `select()`, `filter()`, `withColumn()`, `drop()`, `map()` | Lazy. Each output partition depends on **at most one** input partition. No network shuffle; Spark pipelines consecutive narrow steps together. |
| **Wide transformation** | `groupBy()`, `join()`, `repartition()`, `distinct()`, `orderBy()` | Lazy. Output partitions depend on **multiple** input partitions. Forces a **shuffle** across the network. |
| **Action** | `write.parquet()`, `count()`, `show()`, `collect()`, `take(n)` | Eager. Triggers the DAG Scheduler to compile and submit a **Job** to the executors. |

Why be lazy? Because seeing the entire pipeline up to the action lets Spark's optimizer push filters down to Parquet files, prune unused columns, and fuse multiple narrow operations into a single pass over memory.

### How a DAG becomes Jobs, Stages, and Tasks

When an action fires, Spark breaks the work into a strict hierarchy:

1. **Application:** Your entire Spark program (one `SparkSession`).
2. **Job:** Created by each **action** (`count()`, `write()`, etc.). One application can run many jobs.
3. **Stage:** Created by cutting the job's DAG at every **shuffle boundary** (wide transformation). Everything between two shuffles is fused into one stage.
4. **Task:** The smallest unit of execution: **one task processes one partition** inside a stage. If a stage has 200 partitions, Spark launches 200 tasks across available executor slots.

```text
Action: df.filter(...).groupBy("country").count().write.parquet(...)
  │
  ├── Stage 0 (Map side):  Read Parquet ─► Filter ─► Partial HashAggregate ─► Shuffle Write
  │        [1 task per input partition, e.g., 64 tasks]
  │        ═══════════════ SHUFFLE BOUNDARY (network exchange) ═══════════════
  └── Stage 1 (Reduce side): Shuffle Read ─► Final HashAggregate ─► Write Parquet
           [1 task per shuffle partition, e.g., 200 tasks]
```

### Fault tolerance: lineage replay vs. checkpointing

Unlike MPI—where losing one rank typically aborts the whole job—Spark tolerates executor loss automatically:

- **Lineage replay:** Every partition knows the exact DAG of transformations that produced it. If Executor 4 dies while running Task 17 of Stage 1, the driver re-schedules Task 17 on another executor using the saved shuffle files (or re-computes the missing upstream partition if shuffle files were also lost).
- **Checkpointing (`df.checkpoint()`):** For very long iterative DAGs (such as ML algorithms or graph loops), replaying 100 stages is slow and can overflow the driver's stack. Checkpointing materializes the DataFrame to durable storage (S3/HDFS) and truncates its lineage.

### Reading the Spark UI (`http://localhost:4040`)

Every active `SparkSession` serves a live web UI on port `4040` (or `4041`, `4042` if multiple sessions run on the same host).

| Spark UI Tab | What to inspect first |
| --- | --- |
| **Jobs** | Timeline of actions, total duration, and failed jobs. Click a job to see its **DAG Visualization**. |
| **Stages** | Per-stage task distribution (Min / 25th / Median / 75th / Max duration). A huge gap between Median and Max means **data skew**. Also shows Shuffle Read/Write and **Spill (Memory/Disk)**. |
| **Storage** | Cached (`persist()`/`cache()`) DataFrames, fraction cached in RAM vs. spilled to disk. |
| **Executors** | Memory used, GC time (red flag if GC > 10% of task time), active/failed tasks, and links to `stdout`/`stderr` logs. |
| **SQL / DataFrame** | High-level query plans, row counts flowing between operators, and whole-stage codegen blocks. |

## Verification

This host has OpenJDK 21 (`/usr/bin/java`) and Docker (`/usr/bin/docker`), while `pyspark` is not installed globally. The script below is untested on this host; run it inside a virtual environment (note: PySpark 3.5 targets Java 8/11/17, while PySpark 4.x supports Java 17/21, or use the official Docker image `apache/spark:3.5.3-python3` to avoid local JDK mismatches).

```bash
# Option A: virtual environment (if using PySpark 4.x on JDK 21)
python3 -m venv .venv-spark && source .venv-spark/bin/activate
pip install pyspark

# Option B: official Docker image with bundled JDK + Spark + Python
docker run --rm -it -p 4040:4040 apache/spark:3.5.3-python3 /opt/spark/bin/pyspark
```

Minimal script to observe lazy evaluation, stage splitting at a shuffle, and the Spark UI:

```python
from pyspark.sql import SparkSession
from pyspark.sql import functions as F

spark = (
    SparkSession.builder
    .appName("architecture-demo")
    .master("local[4]")          # 1 JVM acting as driver + 4 local task slots
    .getOrCreate()
)

# 1. Lazy transformations: nothing executes yet
df = spark.range(0, 5_000_000, numPartitions=8)
narrow = df.withColumn("bucket", (F.col("id") % 100)).filter(F.col("id") % 2 == 0)
wide = narrow.groupBy("bucket").agg(F.count("*").alias("rows"), F.avg("id").alias("avg_id"))

print("DAG built — zero jobs have run yet. Open http://localhost:4040")

# 2. Action: triggers 1 Job with 2 Stages (split at the groupBy shuffle)
wide.orderBy("bucket").show(5)

input("Inspect Jobs/Stages/SQL tabs at http://localhost:4040, then press Enter to stop...")
spark.stop()
```

Expected behavior:
- Before `.show(5)`, the Spark UI **Jobs** tab is empty.
- After `.show(5)`, the **Jobs** tab shows a completed job with **2 stages**: Stage 0 (8 tasks reading `range` + filtering + partial aggregate + shuffle write) and Stage 1 (shuffle read + final aggregate + sort).

## Gotchas and follow-up

- **Never `.collect()` or `.toPandas()` on unbounded DataFrames:** Both pull every row from all executors into the single driver's memory. Use `.show(20)`, `.take(20)`, or `.limit(1000).toPandas()` for inspection, and `.write.parquet()` for full outputs.
- **One action = one re-evaluation unless cached:** Calling `df.count()` and then `df.write.parquet(...)` on an uncached DataFrame executes the entire upstream DAG **twice**.
- **Spark UI disappears when `spark.stop()` runs:** For post-mortem inspection, enable event logging (`spark.eventLog.enabled=true`) and run the **Spark History Server**.
- **JDK version mismatch:** Spark 3.5 fails or throws reflection errors on JDK 21 unless specific JVM flags are set; use JDK 17 for Spark 3.5 or upgrade to Spark 4.x for JDK 21.
- [ ] Run the script above (via Docker or `venv`), open `http://localhost:4040`, and trace the shuffle boundary in the Stage DAG visualization.
- [ ] Next: [Spark DataFrames, Spark SQL, and the Catalyst optimizer](spark-dataframes-sql-and-catalyst.md).

## Sources and related notes

- Apache Spark Cluster Mode Overview: <https://spark.apache.org/docs/latest/cluster-overview.html>
- Apache Spark Web UI Guide: <https://spark.apache.org/docs/latest/web-ui.html>
- Related: [Big Data and AI frameworks vs. HPC](../01-foundations/big-data-vs-hpc-spark-dask-ray.md), [Partitioning, shuffling, and data skew](../01-foundations/partitioning-shuffling-and-data-skew.md)
