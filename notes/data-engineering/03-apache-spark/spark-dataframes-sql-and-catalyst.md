# Spark DataFrames, Spark SQL, and the Catalyst optimizer

Added: 2027-01-01
Topic: data-engineering/03-apache-spark
Status: to-review

[Data engineering roadmap](../README.md) · [HPC roadmap](../../hpc/README.md)

## Why Spark SQL and PySpark DataFrames had the exact same runtime

Three engineers benchmark the same 200 GB aggregation: one writes Spark SQL, one writes PySpark DataFrames, and the third writes Python RDD lambdas (`rdd.filter(...).map(...).reduceByKey(...)`). The SQL and DataFrame jobs both finish in 14 seconds with byte-for-byte identical physical plans. The RDD job takes nearly 4 minutes.

Spark SQL and DataFrames are not separate engines—they are two front-ends to the same query optimizer (**Catalyst**) and execution engine (**Tungsten**).

## What I learned

### RDDs vs. DataFrames vs. Spark SQL

| API | Abstraction | Catalyst & Tungsten optimized? | When to use |
| --- | --- | --- | --- |
| **RDD** (Resilient Distributed Dataset) | Unstructured collection of JVM/Python objects | **No** (Spark cannot see inside lambdas) | Legacy code or rare low-level custom partitioning |
| **DataFrame** | Distributed table with named columns and a strict schema (`StructType`) | **Yes** | Default API for PySpark and Scala ETL pipelines |
| **Spark SQL** | ANSI-style SQL queries over views/tables (`spark.sql(...)`) | **Yes** (identical plan to DataFrame) | Complex joins, window functions, analytics teams |
| **Dataset** (Scala/Java only) | Typed DataFrame (`Dataset[Order]`) | **Yes** (with compile-time type safety) | Scala/Java codebases needing static types (unavailable in Python) |

Because DataFrames and SQL compile into the same internal tree, choose whichever is clearer to read—and freely mix them via `df.createOrReplaceTempView("events")` and `spark.sql(...)`.

### How the Catalyst optimizer works

When you submit a DataFrame pipeline or SQL query, Catalyst transforms it through four stages before any executor touches data:

```text
DataFrame / SQL
      │
      ▼
1. Analysis          ──► Resolves column names & data types against the Catalog (Schema)
      │                  (Unresolved Logical Plan ─► Analyzed Logical Plan)
      ▼
2. Logical           ──► Applies rule-based rewrites:
   Optimization          • Predicate pushdown (move filters as early as possible)
                         • Column pruning (drop unused columns before reading disk)
                         • Constant folding (evaluate `1 + 1` once, not per row)
                         • Boolean simplification
      │
      ▼
3. Physical          ──► Generates candidate physical plans (e.g., BroadcastHashJoin
   Planning              vs. SortMergeJoin) and picks the cheapest using a Cost Model
      │
      ▼
4. Code Generation   ──► Tungsten compiles fused operators into tight Java bytecode
   (Whole-Stage)         with off-heap binary memory layouts (no per-row JVM objects)
```

### What Tungsten adds underneath

Even with an optimal plan, naive JVM code is slow because Java objects carry heavy header overhead, scatter pointers across heap memory (poor CPU cache locality), and trigger long Garbage Collection pauses. **Tungsten** fixes this by:

- **Off-heap binary memory format:** Stores rows in compact contiguous byte arrays (`UnsafeRow`) managed directly by Spark rather than as millions of Java objects.
- **Whole-Stage Code Generation:** Fuses a chain of operators (`Filter` → `Project` → `HashAggregate`) into a single generated Java `while` loop—eliminating virtual function calls per row and keeping hot variables in CPU registers.

### Reading `.explain("formatted")`

`df.explain("formatted")` is the single best debugging tool in Spark. It prints the physical plan bottom-up (data flows from the bottom leaf up to the top operator) and shows what Catalyst pushed down to storage.

| Operator in `.explain()` | Meaning | What to check |
| --- | --- | --- |
| `Scan parquet` | Reading Parquet files | Look for **`ReadSchema`** (only needed columns?) and **`PushedFilters`** (filters pushed into Parquet row groups?) and **`PartitionFilters`** (directory partition pruning?). |
| `Filter` | Row-level filter inside Spark | Should appear *below* joins and aggregations; if it sits above a join, check for non-deterministic functions or UDFs blocking pushdown. |
| `Project` | Selecting/computing columns | Confirms unused columns were dropped early. |
| `Exchange` | **Network shuffle** | Every `Exchange` creates a new Stage boundary. Watch for `hashpartitioning(...)` or `SinglePartition` (danger: collapses all data to 1 task!). |
| `HashAggregate` | Aggregation (`groupBy`) | Usually appears in pairs: `partial_sum` (before `Exchange`) and `sum` (after `Exchange`) to shrink network traffic. |
| `BroadcastHashJoin` | Small table broadcast to all executors | Fast; avoids shuffling the large table. |
| `SortMergeJoin` | Both sides shuffled and sorted by join key | Standard for large-to-large joins; expensive if one side is actually small. |
| `WholeStageCodegen (N)` | Tungsten fused loop | Operators inside the same `*(N)` block run in one tight compiled loop. |

### Predicate pushdown and partition pruning in practice

If your Parquet dataset is partitioned on disk by `event_date=2027-01-01/` and you run:

```python
df.filter((F.col("event_date") == "2027-01-01") & (F.col("status") == 500)).select("user_id")
```

Catalyst applies three optimizations automatically:
1. **Partition pruning (`PartitionFilters`):** Skips every directory except `event_date=2027-01-01/`.
2. **Column pruning (`ReadSchema`):** Reads only the `user_id` and `status` column chunks from Parquet.
3. **Predicate pushdown (`PushedFilters`):** Uses Parquet row-group min/max statistics to skip blocks where `status == 500` cannot exist.

**What breaks pushdown?** Wrapping the filter column in a function or cast—for example `F.year("event_date") == 2027` or a Python UDF—prevents Spark from pushing the filter to Parquet or partition directories. Filter directly on the raw column with range comparisons (`event_date >= '2027-01-01'`).

## Verification

Untested on this host (`pyspark` is not installed globally; run inside a `venv` or the `apache/spark:3.5.3-python3` Docker container).

```python
from pyspark.sql import SparkSession
from pyspark.sql import functions as F

spark = SparkSession.builder.appName("catalyst-demo").master("local[4]").getOrCreate()

# Write a small partitioned Parquet dataset
raw = (
    spark.range(0, 200_000)
    .withColumn("event_date", F.when(F.col("id") % 2 == 0, "2027-01-01").otherwise("2027-01-02"))
    .withColumn("status", (F.col("id") % 5) * 100 + 100)
    .withColumn("payload", F.lit("x" * 100))
)
raw.write.mode("overwrite").partitionBy("event_date").parquet("/tmp/spark_catalyst_demo")

# Read back with selective filter and projection
events = spark.read.parquet("/tmp/spark_catalyst_demo")
query = (
    events
    .filter((F.col("event_date") == "2027-01-01") & (F.col("status") == 500))
    .groupBy("status")
    .agg(F.count("id").alias("error_count"))
)

# Inspect the physical plan
query.explain("formatted")
spark.stop()
```

Expected output highlights in `explain("formatted")`:
- `Scan parquet` shows `PartitionFilters: [isnotnull(event_date), (event_date = 2027-01-01)]`.
- `PushedFilters: [IsNotNull(status), EqualTo(status,500)]`.
- `ReadSchema: struct<id:bigint,status:bigint>` — notice `payload` is **not read from disk at all**.
- Two `HashAggregate` nodes separated by an `Exchange` (partial count on map side, final count after shuffle).

## Gotchas and follow-up

- **Wrapping partition columns disables pruning:** `WHERE substr(event_date, 1, 7) = '2027-01'` forces Spark to scan all dates; rewrite as `WHERE event_date >= '2027-01-01' AND event_date < '2027-02-01'`.
- **Implicit `inferSchema` on CSV/JSON is expensive:** Spark has to scan the entire dataset twice (once to guess types, once to process). Always pass an explicit `StructType` schema in production, or store data in Parquet/Iceberg where the schema is embedded.
- **`Window` without `partitionBy` triggers `Exchange SinglePartition`:** Calling `Window.orderBy("ts")` with no `partitionBy()` moves every row in the cluster to a single executor task, causing OOMs.
- [ ] Run the script above and compare `explain("formatted")` with `filter(F.col("event_date") == "2027-01-01")` vs. `filter(F.substring("event_date", 1, 10) == "2027-01-01")`.
- [ ] Next: [Joins, shuffles, broadcast variables, and memory tuning](spark-joins-shuffles-and-memory-tuning.md).

## Sources and related notes

- Apache Spark SQL Performance Tuning: <https://spark.apache.org/docs/latest/sql-performance-tuning.html>
- Related: [Spark architecture](spark-architecture-driver-executors-dags.md), [Row-oriented vs. columnar storage](../01-foundations/row-vs-columnar-storage-parquet-arrow.md)
