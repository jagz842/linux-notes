# Apache Kafka architecture: topics, partitions, consumer groups, and offsets

Added: 2027-01-01
Topic: data-engineering/04-streaming-and-messaging
Status: to-review

[Data engineering roadmap](../README.md) · [HPC roadmap](../../hpc/README.md)

## When scaling a consumer deployment from 6 pods to 12 left 6 pods completely idle

During a traffic spike, consumer lag on the `orders` Kafka topic climbs to 2 million messages. An on-call engineer doubles the consumer Kubernetes deployment from 6 pods to 12 pods—yet throughput does not budge, and 6 of the 12 pods sit at 0% CPU. The topic only had **6 partitions**.

In Kafka, **partitions are the unit of parallelism and ordering**. Understanding how topics, partitions, consumer groups, offsets, and replication work explains both scaling limits and durability guarantees.

## What I learned

Apache Kafka is a **distributed, append-only commit log**—not a traditional queue like RabbitMQ where messages are deleted the moment a consumer reads them. Consumers read sequentially from disk (leveraging Linux page cache and zero-copy `sendfile`) and track their own position via an **offset**, allowing multiple independent teams to read the same stream at different speeds or replay historical data.

```text
Topic: "sensor-readings" (3 partitions, retention = 7 days)

  Partition 0:  [0] [1] [2] [3] [4] [5] ──► (append only)
                                 ▲
                                 │ offset=4 (Consumer Group A - Worker 1)
  Partition 1:  [0] [1] [2] [3] ──►
                             ▲
                             │ offset=3 (Consumer Group A - Worker 2)
  Partition 2:  [0] [1] [2] [3] [4] ──►
                                 ▲
                                 │ offset=4 (Consumer Group A - Worker 3)

  (Consumer Group B — e.g., S3 archival — independently tracks its own offsets!)
```

### Core Kafka concepts

| Concept | What it is | Key rule to remember |
| --- | --- | --- |
| **Broker** | A Kafka server storing partition logs on disk | Modern Kafka (3.3+ / 4.0) uses **KRaft** (built-in Raft consensus) instead of ZooKeeper for cluster metadata |
| **Topic** | Logical feed name (e.g., `clickstream`, `sensor-readings`) | Split into 1 or more **partitions** across brokers |
| **Partition** | Ordered, immutable append-only log file | **Ordering is guaranteed ONLY within a single partition**, never across the whole topic |
| **Message Key** | Optional key (e.g., `user_id`, `device_id`) hashed to pick a partition | All messages with the same key land in the same partition (preserves per-entity order, but can cause **hot partitions** if one key dominates) |
| **Offset** | Monotonically increasing 64-bit integer per partition (`0, 1, 2, ...`) | Consumers commit their latest processed offset to the internal `__consumer_offsets` topic |
| **Consumer Group** | Logical group of consumer instances sharing the work of a topic | Each partition is assigned to **at most one consumer** in a group. Extra consumers beyond the partition count sit **idle**. |

### Replication, ISR, and durability (`acks`)

For fault tolerance, each partition has a **replication factor** (typically `3` in production): one **Leader** broker handles all reads/writes, and two **Followers** replicate the log. Brokers caught up with the leader form the **ISR (In-Sync Replicas)**.

| Producer `acks` setting | Behavior | Durability vs. latency |
| --- | --- | --- |
| `acks=0` | Producer does not wait for broker reply | Lowest latency; data loss on any network/broker blip |
| `acks=1` | Leader writes to its local log and replies before followers copy it | Medium latency; can lose messages if the leader dies before followers replicate |
| `acks=all` (`-1`) | Leader waits until **all ISR brokers** (at least `min.insync.replicas`, e.g., `2`) write the record | **Production standard** for no data loss; pair with `enable.idempotence=true` to prevent duplicates on retry |

### Consumer lag and rebalancing

- **Consumer lag** = `latest_partition_offset - consumer_group_committed_offset`. Sustained rising lag means consumers are slower than producers.
- **Rebalancing:** When a consumer joins, leaves, or misses its heartbeat (`max.poll.interval.ms`), Kafka reassigns partitions across the group. Classic eager rebalancing pauses *all* consumers ("stop-the-world"); use **Cooperative Sticky Assignor** (`CooperativeStickyAssignor`) to move only the affected partitions incrementally.

### Retention vs. compaction

| Cleanup policy | How Kafka frees disk space | Use case |
| --- | --- | --- |
| `delete` (default) | Drops old log segments past `retention.ms` (default 7 days) or `retention.bytes` | Event logs, telemetry, clickstreams |
| `compact` | Keeps at least the **latest value for each message key** forever | Changelog / CDC tables (e.g., latest user profile state) |

## Verification

Docker is installed on this host (`/usr/bin/docker`). The commands below spin up a single-node **KRaft** Kafka container (no ZooKeeper needed), create a 3-partition topic, produce keyed messages, and inspect consumer group offsets and lag. Untested on this host (requires pulling the `apache/kafka` image).

```bash
# 1. Start a single-node Kafka broker (KRaft mode)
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

# 2. Create a topic with 3 partitions
docker exec -it kafka-lab /opt/kafka/bin/kafka-topics.sh \
  --bootstrap-server localhost:9092 \
  --create --topic sensor-readings --partitions 3 --replication-factor 1

# 3. Produce keyed messages (format: key:value)
docker exec -i kafka-lab /opt/kafka/bin/kafka-console-producer.sh \
  --bootstrap-server localhost:9092 \
  --topic sensor-readings \
  --property parse.key=true --property key.separator=: <<'EOF'
sensor-1:{"temp":22.4}
sensor-2:{"temp":25.1}
sensor-1:{"temp":22.9}
EOF

# 4. Read from beginning in a consumer group and inspect lag
docker exec -it kafka-lab /opt/kafka/bin/kafka-console-consumer.sh \
  --bootstrap-server localhost:9092 \
  --topic sensor-readings --group lab-readers \
  --from-beginning --max-messages 3 --property print.partition=true --property print.key=true

docker exec -it kafka-lab /opt/kafka/bin/kafka-consumer-groups.sh \
  --bootstrap-server localhost:9092 --describe --group lab-readers

# 5. Clean up when finished
docker rm -f kafka-lab
```

Expected behavior:
- Both `sensor-1` messages land on the **exact same partition** because they share the same key.
- `kafka-consumer-groups.sh --describe` prints `CURRENT-OFFSET`, `LOG-END-OFFSET`, and `LAG = 0` per partition.

## Gotchas and follow-up

- **Changing partition count breaks key hashing:** Increasing partitions from 6 to 12 changes `hash(key) % N`, so future messages for `user_42` land on a different partition than older ones. Over-provision partitions modestly upfront (e.g., 12 or 24) rather than starting with 1.
- **Auto-commit (`enable.auto.commit=true`) causes data loss on crash:** If Kafka commits offsets on a timer *before* your consumer finishes writing to the database and the pod crashes, those messages are skipped on restart. Disable auto-commit and commit offsets manually after writing.
- **Kafka is not a blob store:** Default `max.message.bytes` is ~1 MB. Never push 50 MB images or Parquet files through Kafka—write the blob to S3/MinIO and publish its URI as a small Kafka event.
- [ ] Run the Docker KRaft lab above and confirm that identical keys always route to the same partition.
- [ ] Next: [Spark Structured Streaming and Apache Flink basics](spark-structured-streaming-and-flink.md).

## Sources and related notes

- Apache Kafka Documentation: <https://kafka.apache.org/documentation/>
- Related: [Batch vs. stream processing](batch-vs-stream-processing-windows-watermarks.md), [Object storage vs. HDFS vs. POSIX](../01-foundations/object-storage-vs-hdfs-vs-posix.md)
