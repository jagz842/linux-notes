# PySpark performance: avoiding Python UDF bottlenecks with Arrow/Pandas UDFs

Added: 2027-01-01
Topic: data-engineering/03-apache-spark
Status: to-review

[Data engineering roadmap](../README.md) · [HPC roadmap](../../hpc/README.md)

## When a 3-line Python UDF slowed a 2-minute job to 35 minutes

A PySpark pipeline processes 80 million log records in 2 minutes using built-in DataFrame functions. A developer adds a tiny helper to normalize a URL path: `@udf("string") def clean_url(s): return s.strip().lower().split("?")[0]`. Runtime jumps from 2 minutes to 35 minutes, and executor CPUs peg at 100% inside `python3` processes while the JVM sits waiting on sockets.

Replacing that 3-line UDF with `F.split(F.lower(F.trim("url")), r"\?")[0]` drops the runtime right back to 2 minutes. Knowing **where code executes in PySpark**—JVM vs. Python worker—is the single biggest lever for PySpark speed.

## What I learned

### Why standard PySpark is fast (and why `@udf` breaks it)

When you use built-in `pyspark.sql.functions` (`F.col`, `F.when`, `F.regexp_extract`, etc.) or `spark.sql(...)`, **Python does not touch a single row of data**. Your Python script only sends the logical plan to the JVM driver over Py4J; executors run pure compiled JVM bytecode via Catalyst and Tungsten.

When you add a standard Python `@udf`, Spark has to spawn a separate `python3` worker process next to every executor JVM and stream every row back and forth across a local socket:

```text
Standard Python @udf (row-at-a-time):
  JVM Executor ──(pickle 1 row)──► socket ──► Python Worker (loop) ──(pickle 1 row)──► socket ──► JVM Executor
  • Huge serialization/deserialization overhead
  • Black box to Catalyst (blocks predicate pushdown & Whole-Stage CodeGen)
  • Runs at single-threaded Python interpreter speed

Pandas UDF with Apache Arrow (columnar batches):
  JVM Executor ──(Arrow columnar batch, 10k rows)──► Python Worker (NumPy/Pandas C-vectorized) ──(Arrow batch)──► JVM
  • Zero-copy / low-overhead columnar transfer via Apache Arrow
  • Vectorized C/C++ execution across thousands of rows per call
```

### The PySpark transformation performance hierarchy

Always reach for the highest tier that can express your logic:

| Priority | Approach | Execution engine | Relative speed | When to use |
| --- | --- | --- | --- | --- |
| **1 (Best)** | Built-in `pyspark.sql.functions` / Spark SQL | JVM (Catalyst + Tungsten) | Fastest (1× baseline) | 90% of ETL: strings, dates, math, regex, JSON, window functions |
| **2** | Higher-order SQL functions (`F.transform`, `F.filter`, `F.aggregate`) | JVM (Catalyst + Tungsten) | ~1× | Transforming nested `ArrayType` / `MapType` columns without exploding or writing UDFs |
| **3** | **Pandas UDF** (`@pandas_udf`, Arrow-backed) | JVM ↔ Arrow ↔ Vectorized Pandas/NumPy | ~2–5× slower than JVM | Custom scientific/ML logic (SciPy, scikit-learn, PyTorch inference, complex stats) that SQL cannot express |
| **4 (Avoid)** | Standard Python `@udf` | JVM ↔ Pickle ↔ Row-by-row Python | **10–100× slower** | Last resort only on tiny datasets |

### Types of Pandas UDFs (Arrow-backed)

Spark uses **Apache Arrow** to pass chunks of rows (`spark.sql.execution.arrow.maxRecordsPerBatch`, default `10000`) directly as `pandas.Series` or `pandas.DataFrame` objects.

| Pandas UDF pattern | Type hint | Best use case |
| --- | --- | --- |
| **Series to Series** | `pd.Series -> pd.Series` | Column-wise vectorized math or string ops (`df.withColumn(...)`) |
| **Iterator of Series to Iterator of Series** | `Iterator[pd.Series] -> Iterator[pd.Series]` | **Expensive one-time setup per partition** (e.g., loading a scikit-learn/PyTorch model once, then scoring every batch in the partition) |
| **Grouped Map (`applyInPandas`)** | `pd.DataFrame -> pd.DataFrame` | Arbitrary group-level modeling (e.g., fitting one time-series forecast model per `store_id`) |
| **Series to Scalar** | `pd.Series -> float` (or `int`, `str`) | Custom aggregations inside `groupBy().agg(...)` or `Window` functions |

Example of the **Iterator pattern** for batch inference (loads the model once per partition instead of once per batch):

```python
from typing import Iterator
import pandas as pd
from pyspark.sql.functions import pandas_udf

@pandas_udf("double")
def predict_batch(batches: Iterator[pd.Series]) -> Iterator[pd.Series]:
    # Expensive initialization happens ONCE per partition
    weights = load_model_weights()
    for s in batches:
        yield s * weights["scale"] + weights["bias"]
```

### Arrow configuration knobs

| Config | Default | Why it matters |
| --- | --- | --- |
| `spark.sql.execution.arrow.pyspark.enabled` | `false` (Spark 3.x) | Set to `true` to speed up `df.toPandas()` and `spark.createDataFrame(pdf)` using Arrow instead of row-by-row pickling |
| `spark.sql.execution.arrow.maxRecordsPerBatch` | `10000` | Lower this (e.g., `2000`) if wide rows or ML models inside a Pandas UDF cause Python worker OOMs |
| `spark.executor.memoryOverhead` | `max(384m, 10% heap)` | Python workers and Arrow buffers live here—increase when running heavy Pandas UDFs or ML inference |

## Verification

Untested on this host (`pyspark`, `pandas`, and `pyarrow` are not installed globally; run inside a `venv` with `pip install pyspark pandas pyarrow` or a Docker image containing PySpark + PyArrow).

```python
import time
import pandas as pd
from pyspark.sql import SparkSession
from pyspark.sql import functions as F
from pyspark.sql.functions import udf, pandas_udf

spark = (
    SparkSession.builder
    .appName("udf-benchmark")
    .master("local[4]")
    .config("spark.sql.execution.arrow.pyspark.enabled", "true")
    .getOrCreate()
)

df = spark.range(0, 1_000_000).withColumn("x", F.col("id").cast("double"))

# 1. Built-in JVM expression
t0 = time.perf_counter()
df.select((F.col("x") * 2.5 + 1.0).alias("y")).agg(F.sum("y")).collect()
print(f"Built-in F.* : {time.perf_counter() - t0:.2f}s")

# 2. Arrow-backed Pandas UDF
@pandas_udf("double")
def scale_pandas(s: pd.Series) -> pd.Series:
    return s * 2.5 + 1.0

t0 = time.perf_counter()
df.select(scale_pandas(F.col("x")).alias("y")).agg(F.sum("y")).collect()
print(f"Pandas UDF   : {time.perf_counter() - t0:.2f}s")

# 3. Standard row-by-row Python UDF
@udf("double")
def scale_py(v: float) -> float:
    return v * 2.5 + 1.0

t0 = time.perf_counter()
df.select(scale_py(F.col("x")).alias("y")).agg(F.sum("y")).collect()
print(f"Python @udf  : {time.perf_counter() - t0:.2f}s")

spark.stop()
```

Expected behavior: Built-in `F.*` finishes fastest (sub-second), `@pandas_udf` is close behind, and `@udf` is typically **5–20× slower** due to row-by-row pickling across the JVM–Python boundary.

## Gotchas and follow-up

- **Python version mismatch between driver and executors:** PySpark refuses to run UDFs if the driver and executor Python minor versions differ (e.g., `3.11` vs. `3.12`). Always pin the same virtual environment or container image everywhere (`PYSPARK_PYTHON` and `PYSPARK_DRIVER_PYTHON`).
- **`applyInPandas` loads an entire group into memory:** If one group key has 50 million rows (skew), `applyInPandas` loads all 50 million rows into a single Pandas DataFrame in one Python worker and OOMs. Check group sizes before using `applyInPandas`.
- **UDFs disable Catalyst null/predicate pushdown:** Even a Pandas UDF is opaque to Catalyst. Always apply your `.filter()` and `.select()` *before* invoking a UDF so fewer rows cross the Arrow boundary.
- [ ] Run the 3-way benchmark script above and record the timing gap between built-in `F.*`, `@pandas_udf`, and `@udf`.
- [ ] Next: [Deploying Spark: standalone, YARN, and Kubernetes](deploying-spark-standalone-yarn-kubernetes.md).

## Sources and related notes

- Apache Spark Arrow & Pandas UDF Guide: <https://spark.apache.org/docs/latest/api/python/user_guide/sql/arrow_pandas.html>
- Related: [Row-oriented vs. columnar storage: Parquet and Arrow](../01-foundations/row-vs-columnar-storage-parquet-arrow.md), [Spark DataFrames, Spark SQL, and the Catalyst optimizer](spark-dataframes-sql-and-catalyst.md)
