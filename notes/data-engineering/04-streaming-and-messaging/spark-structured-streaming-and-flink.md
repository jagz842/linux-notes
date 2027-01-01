# Spark Structured Streaming and Apache Flink basics

Added: 2027-01-01
Topic: data-engineering/04-streaming-and-messaging
Status: to-review

[Data engineering roadmap](../README.md) · [HPC roadmap](../../hpc/README.md)

## When a 2-second micro-batch SLA turned into a 50-millisecond fraud-scoring requirement

A payments team runs a **Spark Structured Streaming** job reading transactions from Kafka and writing enriched Parquet tables to S3 every 30 seconds. It works effortlessly and reuses the exact same PySpark DataFrame code as their batch ETL. Six months later, Risk Engineering asks for real-time card-fraud blocking that must evaluate stateful velocity rules in **under 50 milliseconds per event**. Spark's micro-batch scheduling overhead cannot hit 50 ms p99 latency, so the team introduces **Apache Flink** for the low-latency fraud path while keeping Spark for lakehouse ingestion.

Both Spark Structured Streaming and Apache Flink are industry-standard stream processors—choosing between them comes down to **latency requirements, state complexity, and operational ecosystem**.

## What I learned

### Micro-batch (Spark) vs. true event-at-a-time streaming (Flink)

| Dimension | **Spark Structured Streaming** | **Apache Flink** |
| --- | --- | --- |
| **Execution model** | **Micro-batch** (treats a stream as an unbounded table appended every trigger interval; Continuous mode is limited) | **Native record-by-record streaming** (batch is treated as a special case of a bounded stream) |
| **Typical latency** | Hundreds of milliseconds to seconds (great for 1s–60s triggers) | **Single-digit to tens of milliseconds** |
| **State backend** | In-memory or RocksDB state store, checkpointed per micro-batch | Mature **RocksDB** incremental checkpoints (Chandy-Lamport barriers) scaling to terabytes of state |
| **Event-time & CEP** | Event-time watermarks, tumbling/sliding/session windows, stream–static and stream–stream joins | Richest event-time semantics, custom timers (`KeyedProcessFunction`), Complex Event Processing (CEP) |
| **API & ecosystem** | Same DataFrame / Spark SQL API as batch Spark (PySpark + Scala) | Java/Scala primary; Flink SQL and PyFlink available |
| **Best fit** | Kafka → Iceberg/Delta/Parquet lakehouse ingestion, teams already operating Spark | Ultra-low-latency alerting, fraud detection, complex stateful event-driven apps |

### How Spark Structured Streaming works

Spark models a stream as an **unbounded table**: each new batch of Kafka records appends rows to the input table, runs your normal DataFrame query, and writes results to a sink.

Three concepts control every Structured Streaming query:

1. **Output Mode:**
   - `append`: Only new rows finalized past the watermark are written (required for Parquet/S3 file sinks).
   - `update`: Only rows whose aggregate changed in this micro-batch are emitted (great for Kafka or upsert sinks).
   - `complete`: Rewrites the entire result table every trigger (only for small aggregations).
2. **Trigger:**
   - `processingTime="10 seconds"`: Run a micro-batch every 10 seconds.
   - `availableNow=True`: Process all currently available Kafka offsets in batches and **exit cleanly**—huge cost saver for "near-real-time" hourly/15-min jobs without keeping a cluster running 24/7.
3. **Checkpoint location (`checkpointLocation`):**
   - Stores committed Kafka offsets and stateful operator snapshots on durable storage (S3/HDFS). **Never delete the checkpoint directory** unless you intend to reset the stream from scratch.

### How Apache Flink works (in brief)

A Flink cluster consists of a **JobManager** (coordinates DAG + checkpoints) and **TaskManagers** (execute parallel operator subtasks). Instead of pausing for micro-batches, Flink injects lightweight **checkpoint barriers** into the live event stream. When an operator receives barriers from all upstream inputs, it asynchronously snapshots its RocksDB state to S3/HDFS—achieving **exactly-once stateful processing** without sacrificing millisecond latency.

## Verification — Level 4 project: Kafka sensor stream + rolling 1-minute averages

This project spins up a local Kafka container (KRaft), produces synthetic temperature sensor events (`sensor-1`..`sensor-5`) with event timestamps, and computes rolling 1-minute averages in a streaming consumer.

Untested on this host (`docker` is installed; `kafka-python` / `pyspark` are not installed globally).

### Step 1: Start local Kafka and create the topic

```bash
docker run -d --name kafka-lab -p 9092:9092 \
  -e KAFKA_NODE_ID=1 \
  -e KAFKA_PROCESS_ROLES=broker,controller \
  -e KAFKA_LISTENERS=PLAINTEXT://:9092,CONTROLLER://:9093 \
  -e KAFKA_ADVERTISED_LISTENERS=PLAINTEXT://localhost:9092 \
  -e KAFKA_CONTROLLER_LISTENER_NAMES=CONTROLLER \
  -e KAFKA_LISTENER_SECURITY_PROTOCOL_MAP=CONTROLLER:PLAINTEXT,PLAINTEXT:PLAINTEXT \
  -e KAFKA_CONTROLLER_QUORUM_VOTERS=1@localhost:9093 \
  -e KAFKA_OFFSETS_TOPIC_REPLICATION_FACTOR=1 \
  apache/kafka:3.8.0

docker exec -it kafka-lab /opt/kafka/bin/kafka-topics.sh \
  --bootstrap-server localhost:9092 \
  --create --topic sensors --partitions 3 --replication-factor 1
```

### Step 2: Synthetic sensor producer (`produce_sensors.py`)

```python
# Run in a venv: pip install kafka-python-ng
import json, random, time
from datetime import datetime, timezone
from kafka import KafkaProducer

producer = KafkaProducer(
    bootstrap_servers="localhost:9092",
    key_serializer=lambda k: k.encode(),
    value_serializer=lambda v: json.dumps(v).encode(),
)

sensors = [f"sensor-{i}" for i in range(1, 6)]
print("Producing sensor events (Ctrl+C to stop)...")
try:
    while True:
        sid = random.choice(sensors)
        event = {
            "sensor_id": sid,
            "temp_c": round(random.uniform(18.0, 32.0), 2),
            "event_time": datetime.now(timezone.utc).isoformat(),
        }
        producer.send("sensors", key=sid, value=event)
        time.sleep(0.2)
except KeyboardInterrupt:
    producer.flush()
```

### Step 3: Spark Structured Streaming consumer (`stream_avg.py`)

```python
# Run with:
# spark-submit --packages org.apache.spark:spark-sql-kafka-0-10_2.12:3.5.3 stream_avg.py
from pyspark.sql import SparkSession
from pyspark.sql import functions as F
from pyspark.sql.types import StructType, StructField, StringType, DoubleType, TimestampType

spark = (
    SparkSession.builder
    .appName("level4-sensor-streaming")
    .master("local[4]")
    .config("spark.sql.shuffle.partitions", "4")
    .getOrCreate()
)
spark.sparkContext.setLogLevel("WARN")

schema = StructType([
    StructField("sensor_id", StringType()),
    StructField("temp_c", DoubleType()),
    StructField("event_time", TimestampType()),
])

raw = (
    spark.readStream
    .format("kafka")
    .option("kafka.bootstrap.servers", "localhost:9092")
    .option("subscribe", "sensors")
    .option("startingOffsets", "latest")
    .load()
)

parsed = (
    raw.select(F.from_json(F.col("value").cast("string"), schema).alias("d"))
    .select("d.*")
)

# Rolling 1-minute average updated every 10 seconds, with 30s watermark for late data
rolling = (
    parsed
    .withWatermark("event_time", "30 seconds")
    .groupBy(
        F.window("event_time", "1 minute", "10 seconds"),
        F.col("sensor_id"),
    )
    .agg(
        F.round(F.avg("temp_c"), 2).alias("avg_temp_c"),
        F.count("*").alias("samples"),
    )
)

query = (
    rolling.writeStream
    .outputMode("update")
    .format("console")
    .option("truncate", "false")
    .option("checkpointLocation", "/tmp/chk_level4_sensors")
    .trigger(processingTime="10 seconds")
    .start()
)

query.awaitTermination()
```

Expected behavior: Every 10 seconds, the console prints updated 1-minute sliding windows per `sensor_id` with `avg_temp_c` and `samples`. Stop both scripts and remove the container with `docker rm -f kafka-lab`.

## Gotchas and follow-up

- **Missing Kafka connector JAR in Spark:** Spark does not bundle Kafka support by default—you must pass `--packages org.apache.spark:spark-sql-kafka-0-10_2.12:<spark_version>` matching both your Scala (`2.12` vs. `2.13`) and Spark versions.
- **Unbounded state growth without a watermark:** Calling `groupBy("sensor_id")` or `dropDuplicates("event_id")` on a stream *without* `withWatermark()` forces Spark/Flink to retain every key ever seen in memory forever until the cluster OOMs.
- **Small files in streaming-to-Parquet:** A 10-second trigger writing directly to raw Parquet creates 8,640 tiny files per day per partition. Write to an **open table format (Iceberg or Delta Lake)** with scheduled compaction instead.
- [ ] Run the Kafka container + `produce_sensors.py` + `stream_avg.py` and observe rolling 1-minute averages updating in the console.
- [ ] Level 4 complete! Next: [Open table formats: Apache Iceberg and Delta Lake](../05-lakehouse-and-operations/open-table-formats-iceberg-and-delta.md).

## Sources and related notes

- Spark Structured Streaming Programming Guide: <https://spark.apache.org/docs/latest/structured-streaming-programming-guide.html>
- Apache Flink Architecture: <https://nightlies.apache.org/flink/flink-docs-stable/docs/concepts/flink-architecture/>
- Related: [Batch vs. stream processing](batch-vs-stream-processing-windows-watermarks.md), [Apache Kafka architecture](apache-kafka-architecture.md)
