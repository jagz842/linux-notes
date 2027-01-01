# Data engineering and distributed computing

[Home](../../README.md) · [All topics](../../docs/topics.md) · [Reading queue](../../docs/LATEST.md)

A learning path for distributed data processing, Big Data frameworks (Spark, Dask, Ray), streaming, and modern data platforms. Kept separate from [High-performance computing (HPC)](../hpc/README.md) so traditional supercomputing (Slurm, MPI, OpenMP) and data/AI engineering each stay focused, with cross-links where they overlap.

## How this section is organized

- Notes for each level live in their own folder, such as `01-foundations/`. A folder appears when its first note is written.
- The roadmap below lists planned topics. A plain-text item is not written yet; a link is a written note.
- Create a note with the helper, giving the level folder as the destination:

  ```bash
  python3 scripts/new_note.py data-engineering/02-distributed-python "Dask fundamentals"
  ```

  The helper adds the note to **New notes** at the bottom of this page and to the reading queue. Then turn the matching roadmap item into a link.

## Roadmap

### Level 0: Prerequisites

Existing notes in other topics that this track builds on.

| Skill | Where to study it |
| --- | --- |
| Shell, scripting, text processing | [Shell and scripting](../shell/README.md) |
| Containers and Docker | [Docker](../virtualization/docker/README.md) |
| SQL fundamentals | [SQL backup and commands](../applications/sql/sql-db-backup-and-restore.txt) |
| Networking and ports | [Networking](../networking/README.md) |
| HPC clusters and Slurm (for Dask/Ray on HPC) | [High-performance computing (HPC)](../hpc/README.md) |

### Level 1: Foundations and data formats

- [Big Data and AI frameworks vs. HPC: Spark, Dask, and Ray](01-foundations/big-data-vs-hpc-spark-dask-ray.md)
- [Row-oriented vs. columnar storage: CSV, JSON, Parquet, and Apache Arrow](01-foundations/row-vs-columnar-storage-parquet-arrow.md)
- [Object storage (S3, MinIO) vs. HDFS vs. POSIX filesystems](01-foundations/object-storage-vs-hdfs-vs-posix.md)
- [Partitioning, shuffling, and data skew](01-foundations/partitioning-shuffling-and-data-skew.md)
- [Single-node high-speed analytics: DuckDB and Polars (before going distributed)](01-foundations/single-node-analytics-duckdb-polars.md)

**Level project:** Convert a multi-gigabyte CSV dataset to partitioned Parquet and benchmark queries in DuckDB/Polars vs. Pandas.

### Level 2: Distributed Python (Dask and Ray)

- [Dask fundamentals: Arrays, DataFrames, Delayed, and Futures](02-distributed-python/dask-fundamentals.md)
- [Running Dask on a Slurm cluster (`dask-jobqueue` and `dask-mpi`)](02-distributed-python/dask-on-slurm.md)
- [Ray Core: tasks, actors, and the object store](02-distributed-python/ray-core-tasks-actors-object-store.md)
- [Ray for AI/ML: Ray Data, Ray Train, Ray Tune, and Ray Serve](02-distributed-python/ray-for-ai-ml.md)
- [Running Ray across multi-node GPU allocations on Slurm or Kubernetes](02-distributed-python/ray-on-slurm-and-kubernetes.md)

**Level project:** Scale a Python `xarray`/Pandas pipeline with Dask or a multi-worker hyperparameter sweep with Ray.

### Level 3: Apache Spark

- [Spark architecture: driver, executors, DAGs, stages, and tasks](03-apache-spark/spark-architecture-driver-executors-dags.md)
- [Spark DataFrames, Spark SQL, and the Catalyst optimizer](03-apache-spark/spark-dataframes-sql-and-catalyst.md)
- [Joins, shuffles, broadcast variables, and memory tuning](03-apache-spark/spark-joins-shuffles-and-memory-tuning.md)
- [PySpark performance: avoiding Python UDF bottlenecks with Arrow/Pandas UDFs](03-apache-spark/pyspark-performance-and-arrow-udfs.md)
- [Deploying Spark: standalone, YARN, and Kubernetes](03-apache-spark/deploying-spark-standalone-yarn-kubernetes.md)

**Level project:** Run a local/Docker PySpark pipeline that ingests raw logs, aggregates metrics, and writes partitioned Parquet, then inspect the Spark UI DAG.

### Level 4: Streaming and messaging

- [Batch vs. stream processing: event time, watermarks, and windows](04-streaming-and-messaging/batch-vs-stream-processing-windows-watermarks.md)
- [Apache Kafka architecture: topics, partitions, consumer groups, and offsets](04-streaming-and-messaging/apache-kafka-architecture.md)
- [Spark Structured Streaming and Apache Flink basics](04-streaming-and-messaging/spark-structured-streaming-and-flink.md)

**Level project:** Produce synthetic sensor events into a local Kafka container and compute rolling 1-minute averages in a streaming consumer.

### Level 5: Lakehouse, orchestration, and operations

- [Open table formats: Apache Iceberg and Delta Lake (ACID, time travel, schema evolution)](05-lakehouse-and-operations/open-table-formats-iceberg-and-delta.md)
- [Workflow orchestration: Apache Airflow, Dagster, and Prefect](05-lakehouse-and-operations/workflow-orchestration-airflow-dagster-prefect.md)
- [Data quality, lineage, and observability](05-lakehouse-and-operations/data-quality-lineage-and-observability.md)
- [Deploying data platforms on Kubernetes vs. cloud managed services](05-lakehouse-and-operations/data-platforms-kubernetes-vs-cloud-managed.md)

**Level project:** Build an orchestrated pipeline (Airflow or Prefect) that loads data into an Iceberg/Delta table with automated quality checks.

## New notes

<!-- new-notes -->
- [Deploying data platforms on Kubernetes vs. cloud managed services](05-lakehouse-and-operations/data-platforms-kubernetes-vs-cloud-managed.md)
- [Data quality, lineage, and observability](05-lakehouse-and-operations/data-quality-lineage-and-observability.md)
- [Workflow orchestration: Apache Airflow, Dagster, and Prefect](05-lakehouse-and-operations/workflow-orchestration-airflow-dagster-prefect.md)
- [Open table formats: Apache Iceberg and Delta Lake (ACID, time travel, schema evolution)](05-lakehouse-and-operations/open-table-formats-iceberg-and-delta.md)
- [Spark Structured Streaming and Apache Flink basics](04-streaming-and-messaging/spark-structured-streaming-and-flink.md)
- [Apache Kafka architecture: topics, partitions, consumer groups, and offsets](04-streaming-and-messaging/apache-kafka-architecture.md)
- [Batch vs. stream processing: event time, watermarks, and windows](04-streaming-and-messaging/batch-vs-stream-processing-windows-watermarks.md)
- [Deploying Spark: standalone, YARN, and Kubernetes](03-apache-spark/deploying-spark-standalone-yarn-kubernetes.md)
- [PySpark performance: avoiding Python UDF bottlenecks with Arrow/Pandas UDFs](03-apache-spark/pyspark-performance-and-arrow-udfs.md)
- [Joins, shuffles, broadcast variables, and memory tuning](03-apache-spark/spark-joins-shuffles-and-memory-tuning.md)
- [Spark DataFrames, Spark SQL, and the Catalyst optimizer](03-apache-spark/spark-dataframes-sql-and-catalyst.md)
- [Spark architecture: driver, executors, DAGs, stages, and tasks](03-apache-spark/spark-architecture-driver-executors-dags.md)
- [Running Ray across multi-node GPU allocations on Slurm or Kubernetes](02-distributed-python/ray-on-slurm-and-kubernetes.md)
- [Ray for AI/ML: Ray Data, Ray Train, Ray Tune, and Ray Serve](02-distributed-python/ray-for-ai-ml.md)
- [Ray Core: tasks, actors, and the object store](02-distributed-python/ray-core-tasks-actors-object-store.md)
- [Running Dask on a Slurm cluster (`dask-jobqueue` and `dask-mpi`)](02-distributed-python/dask-on-slurm.md)
- [Dask fundamentals: Arrays, DataFrames, Delayed, and Futures](02-distributed-python/dask-fundamentals.md)
- [Single-node high-speed analytics: DuckDB and Polars (before going distributed)](01-foundations/single-node-analytics-duckdb-polars.md)
- [Partitioning, shuffling, and data skew](01-foundations/partitioning-shuffling-and-data-skew.md)
- [Object storage (S3, MinIO) vs. HDFS vs. POSIX filesystems](01-foundations/object-storage-vs-hdfs-vs-posix.md)
- [Row-oriented vs. columnar storage: CSV, JSON, Parquet, and Apache Arrow](01-foundations/row-vs-columnar-storage-parquet-arrow.md)
- [Big Data and AI frameworks vs. HPC: Spark, Dask, and Ray](01-foundations/big-data-vs-hpc-spark-dask-ray.md)
