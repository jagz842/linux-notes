# Deploying Spark: standalone, YARN, and Kubernetes

Added: 2027-01-01
Topic: data-engineering/03-apache-spark
Status: to-review

[Data engineering roadmap](../README.md) · [HPC roadmap](../../hpc/README.md)

## When migrating Spark from YARN to Kubernetes broke dynamic allocation

A data platform team migrates nightly Spark ETL jobs from an aging on-prem Hadoop/YARN cluster to Kubernetes. On day one, three things break: CI pipelines submitting in `--deploy-mode client` fail as soon as the CI runner container exits; executor pods never scale down because Kubernetes has no YARN External Shuffle Service; and when a driver pod finishes, its logs vanish before anyone can open the Spark UI.

Deploying Spark in production means choosing the right **cluster manager**, **deploy mode**, **shuffle/autoscaling mechanism**, and **log persistence**.

## What I learned

### Cluster managers compared

| Cluster manager | `--master` URI | Best fit | Trade-offs |
| --- | --- | --- | --- |
| **Local** | `local[*]` or `local[4]` | Unit tests, laptop development | Single JVM; no network shuffle or distributed failure modes |
| **Spark Standalone** | `spark://host:7077` | Small dedicated on-prem clusters, simple Docker Compose labs | Easy to run, but minimal multi-tenant scheduling or isolation |
| **Hadoop YARN** | `yarn` | Existing on-prem Hadoop/Cloudera clusters | Mature fair/capacity queues and External Shuffle Service, but heavy legacy ops and no native container isolation |
| **Kubernetes** | `k8s://https://<api>:6443` | Cloud-native platforms, isolated per-job Docker images, shared infra with ML/microservices | Native container isolation (`SparkApplication` CRD via Spark Operator), but requires tuning shuffle storage and event logging |
| **Cloud Managed** (EMR, Dataproc, Databricks, Synapse) | Managed by control plane | Teams that want zero cluster ops | Fastest time to value; higher vendor lock-in and markup |

### Deploy modes: `client` vs. `cluster`

| Deploy mode | Where the Driver runs | What happens if your laptop / CI runner disconnects | When to use |
| --- | --- | --- | --- |
| **`client`** | On the machine where you ran `spark-submit` | **Job dies immediately** | Interactive shells (`pyspark`, Jupyter notebooks), local debugging |
| **`cluster`** | Inside a worker node/pod managed by YARN or Kubernetes | **Job keeps running** until completion | **All production scheduled/batch jobs** |

### Anatomy of `spark-submit`

`spark-submit` is the universal CLI for launching Spark applications on any cluster manager:

```bash
spark-submit \
  --master k8s://https://k8s-api.internal:6443 \
  --deploy-mode cluster \
  --name nightly-log-aggregation \
  --num-executors 10 \
  --executor-cores 4 \
  --executor-memory 12g \
  --driver-memory 4g \
  --conf spark.executor.memoryOverhead=3g \
  --conf spark.kubernetes.container.image=registry.internal/spark-py:3.5.3 \
  --conf spark.eventLog.enabled=true \
  --conf spark.eventLog.dir=s3a://data-platform-logs/spark-events/ \
  local:///opt/app/log_pipeline.py \
  --input s3a://raw-logs/2027-01-01/ \
  --output s3a://curated-metrics/
```

| Flag / Config | What it controls |
| --- | --- |
| `--master` / `--deploy-mode` | Target cluster manager and where the driver lives (`client` vs. `cluster`) |
| `--num-executors`, `--executor-cores`, `--executor-memory` | Static compute footprint (or omit `--num-executors` when using dynamic allocation) |
| `spark.executor.memoryOverhead` | Non-JVM RAM (Python workers, Arrow, Netty); prevents Linux OOM-kill (`Exit 137`) |
| `spark.eventLog.enabled` + `spark.eventLog.dir` | Persists Spark UI event logs to S3/HDFS so the **Spark History Server** can display completed jobs |
| `local:///opt/app/...` | Tells Kubernetes the Python script is baked inside the Docker image (no upload needed) |

### Running Spark cleanly on Kubernetes

Three Kubernetes-specific patterns solve the migration headaches from the opening incident:

1. **Dynamic allocation without an External Shuffle Service:** Enable **Shuffle Tracking**:
   - `spark.dynamicAllocation.enabled=true`
   - `spark.dynamicAllocation.shuffleTracking.enabled=true`
   - Spark tracks which executors still hold active shuffle files and only scales down idle executors whose shuffle files are no longer needed.
2. **Fast local scratch for shuffles:** Mount an `emptyDir` backed by node-local NVMe SSDs on `/tmp/spark-local` and set `spark.local.dir=/tmp/spark-local` so shuffle spills do not choke the container overlay filesystem.
3. **Spark Operator (`SparkApplication` CRD):** Instead of wrapping `spark-submit` in bash scripts, most Kubernetes teams install the **Kubeflow Spark Operator** and submit declarative YAML manifests—giving native retries, Prometheus metrics, and Airflow/Argo integration.

## Verification — Level 3 project: local/Docker PySpark log pipeline

This project ingests synthetic raw web logs, joins them with a service metadata lookup table (using a broadcast join), aggregates hourly error rates and p95 latency, writes partitioned Parquet, and pauses so you can inspect the **Spark UI DAG** at `http://localhost:4040`.

Untested on this host (`pyspark` is not installed globally, though `/usr/bin/docker` is available). Save the script as `log_pipeline.py` and run it with Docker or a local `venv`.

```python
# log_pipeline.py
import os
from pyspark.sql import SparkSession
from pyspark.sql import functions as F

def main() -> None:
    spark = (
        SparkSession.builder
        .appName("level3-log-pipeline")
        .master("local[4]")
        .config("spark.sql.adaptive.enabled", "true")
        .config("spark.sql.shuffle.partitions", "8")
        .getOrCreate()
    )

    out_dir = "/tmp/spark_level3_metrics"

    # 1. Generate 500,000 synthetic raw access log rows
    raw_logs = (
        spark.range(0, 500_000, numPartitions=8)
        .withColumn("event_date", F.when(F.col("id") % 2 == 0, "2027-01-01").otherwise("2027-01-02"))
        .withColumn("hour", (F.col("id") % 24).cast("int"))
        .withColumn("service_id", (F.col("id") % 5).cast("int"))
        .withColumn("status", F.when(F.col("id") % 20 == 0, 500).when(F.col("id") % 7 == 0, 404).otherwise(200))
        .withColumn("latency_ms", ((F.col("id") * 37) % 800 + 10).cast("double"))
    )

    # 2. Small dimension table (5 services) -> broadcast join
    services = spark.createDataFrame(
        [(0, "auth"), (1, "checkout"), (2, "search"), (3, "catalog"), (4, "billing")],
        ["service_id", "service_name"],
    )

    # 3. Join + aggregate hourly metrics
    hourly_metrics = (
        raw_logs
        .join(F.broadcast(services), on="service_id", how="left")
        .groupBy("event_date", "hour", "service_name")
        .agg(
            F.count("*").alias("requests"),
            F.sum(F.when(F.col("status") >= 500, 1).otherwise(0)).alias("errors_5xx"),
            F.round(F.avg("latency_ms"), 2).alias("avg_latency_ms"),
            F.expr("percentile_approx(latency_ms, 0.95)").alias("p95_latency_ms"),
        )
        .withColumn("error_rate_pct", F.round(F.col("errors_5xx") * 100.0 / F.col("requests"), 2))
    )

    print("=== Physical plan ===")
    hourly_metrics.explain("formatted")

    # 4. Write partitioned Parquet
    (
        hourly_metrics
        .write
        .mode("overwrite")
        .partitionBy("event_date")
        .parquet(out_dir)
    )

    # 5. Read back and verify partition pruning
    result = spark.read.parquet(out_dir).filter(F.col("event_date") == "2027-01-01")
    result.orderBy("hour", "service_name").show(10, truncate=False)

    if os.environ.get("HOLD_UI") == "1":
        input("Inspect the Spark UI DAG at http://localhost:4040, then press Enter to exit...")

    spark.stop()

if __name__ == "__main__":
    main()
```

Run with Docker (maps port `4040` for the Spark UI and mounts the current directory):

```bash
docker run --rm -it \
  -p 4040:4040 \
  -v "$PWD:/work" \
  -e HOLD_UI=1 \
  apache/spark:3.5.3-python3 \
  /opt/spark/bin/spark-submit /work/log_pipeline.py
```

What to verify in the Spark UI (`http://localhost:4040`):
- **SQL / DataFrame tab:** Click the `parquet` write query and confirm `BroadcastHashJoin` (no shuffle on `raw_logs`) followed by two `HashAggregate` blocks separated by a single `Exchange`.
- **Stages tab:** Confirm 8 map tasks and 8 (or fewer, coalesced by AQE) reduce tasks with zero disk spill.
- **Filesystem:** Confirm `/tmp/spark_level3_metrics/event_date=2027-01-01/` and `event_date=2027-01-02/` contain `.parquet` files.

## Gotchas and follow-up

- **Never run Spark on Slurm when you don't have to:** While Spark *can* be started inside a Slurm allocation in Standalone mode, it lacks native Slurm integration and needs manual worker bootstrapping. On HPC clusters, Dask or Ray usually fit Slurm far better; Spark shines on Kubernetes, YARN, or cloud managed services.
- **Small files explosion on S3/Parquet writes:** Writing 200 shuffle partitions × 30 `partitionBy` dates creates 6,000 tiny Parquet files. Use `.repartition("event_date")` or `coalesce()` before `.write.parquet(...)` to target ~128–256 MB per output file.
- **Kubernetes RBAC for the driver pod:** The driver pod needs a Kubernetes `ServiceAccount` with permission to `create`, `get`, `list`, `watch`, and `delete` executor pods in its namespace.
- [ ] Run `log_pipeline.py` in Docker with `HOLD_UI=1` and inspect the DAG in the Spark UI.
- [ ] Level 3 complete! Next: [Batch vs. stream processing: event time, watermarks, and windows](../04-streaming-and-messaging/batch-vs-stream-processing-windows-watermarks.md).

## Sources and related notes

- Running Spark on Kubernetes: <https://spark.apache.org/docs/latest/running-on-kubernetes.html>
- Submitting Applications (`spark-submit`): <https://spark.apache.org/docs/latest/submitting-applications.html>
- Kubeflow Spark Operator: <https://www.kubeflow.org/docs/components/spark-operator/>
- Related: [Spark architecture](spark-architecture-driver-executors-dags.md), [Joins, shuffles, broadcast variables, and memory tuning](spark-joins-shuffles-and-memory-tuning.md), [Running Ray across multi-node GPU allocations on Slurm or Kubernetes](../02-distributed-python/ray-on-slurm-and-kubernetes.md)
