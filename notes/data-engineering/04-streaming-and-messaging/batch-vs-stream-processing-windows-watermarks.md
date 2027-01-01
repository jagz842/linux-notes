# Batch vs. stream processing: event time, watermarks, and windows

Added: 2027-01-01
Topic: data-engineering/04-streaming-and-messaging
Status: to-review

[Data engineering roadmap](../README.md) · [HPC roadmap](../../hpc/README.md)

## When mobile phones coming out of a subway tunnel corrupted hourly revenue dashboards

A streaming pipeline aggregates mobile checkout events into 1-hour revenue buckets using the server's clock (`processing time`). Whenever commuters lose cellular signal on a train and reconnect 15 minutes later, their queued events arrive late and get counted in the *next* hour's bucket. Finance compares the live dashboard against the nightly batch warehouse report and finds every single hour off by 2–8%.

Fixing that mismatch requires separating **when an event happened** from **when your pipeline saw it**, and using **watermarks** and **windows** to bound late data.

## What I learned

### Batch vs. stream processing

| Dimension | Batch processing | Stream processing |
| --- | --- | --- |
| **Data model** | Bounded dataset (fixed set of files/partitions, e.g., yesterday's Parquet) | Unbounded sequence of events arriving continuously |
| **Latency** | Minutes to hours | Milliseconds to seconds |
| **State management** | Ephemeral per job run | Long-lived stateful operators (running sums, session windows, deduplication) |
| **Failure recovery** | Re-run the whole job or failed partition | Checkpointing operator state + replaying offsets from a durable log (Kafka) |
| **Best fit** | Nightly warehouse ETL, ML training, historical backfills | Fraud detection, real-time alerting, live telemetry/IoT, CDC (Change Data Capture) |

### Event time vs. processing time

Every streaming event carries at least two timestamps:

| Timestamp | Definition | Trade-off |
| --- | --- | --- |
| **Event time** | When the event actually occurred on the source device/service (embedded in the payload) | **Accurate and deterministic** (replaying yesterday's log produces the exact same result), but events can arrive out of order |
| **Processing time** | Wall-clock time on the worker machine executing the operator | Simple and zero-latency, but **non-deterministic** (network delays, backpressure, or replays shift results into the wrong windows) |
| **Ingestion time** | When the broker (e.g., Kafka) appended the message | Compromise when source clocks cannot be trusted |

**Rule of thumb:** Always aggregate by **event time** when business metrics must match batch reports or survive replays.

### Window types

Because a stream never ends, aggregations (`COUNT`, `AVG`, `SUM`) are computed over finite **windows**:

```text
Tumbling (fixed, non-overlapping, 5 min):
  [00:00──00:05) [00:05──00:10) [00:10──00:15)

Hopping / Sliding (5 min size, 1 min slide — overlapping):
  [00:00──00:05)
     [00:01──00:06)
        [00:02──00:07)

Session (dynamic gap, e.g., 10 min inactivity):
  [e1  e2  e3] ──15 min gap──► [e4  e5]
```

| Window type | Parameters | Typical use case |
| --- | --- | --- |
| **Tumbling** | `size` (e.g., 1 minute) | Non-overlapping metrics: requests per minute, hourly billing totals |
| **Sliding / Hopping** | `size` + `slide` (e.g., 5-min window every 1 min) | Rolling averages, anomaly detection ("error rate over the last 5 minutes, updated every minute") |
| **Session** | `inactivity gap` (e.g., 30 minutes) | User clickstream sessions, grouping bursts of IoT alerts |

### Watermarks: handling late data without running out of RAM

If you aggregate by event time, how long must your streaming engine keep the `10:00–10:05` window open in memory waiting for late events? Forever would leak memory until the cluster OOMs.

A **watermark** is a moving event-time threshold:

```text
watermark = max_event_time_seen - allowed_lateness
```

For example, with a **10-minute watermark**:
- When the engine sees an event with timestamp `10:15`, the watermark advances to `10:05`.
- Any window ending at or before `10:05` can now be finalized and evicted from state memory.
- An event for `10:02` arriving *after* the watermark passes `10:05` is considered **late** and is either dropped or routed to a dead-letter/side-output stream.

### Delivery semantics: at-most-once, at-least-once, exactly-once

| Guarantee | Behavior on failure/retry | Typical mechanism |
| --- | --- | --- |
| **At-most-once** | Events may be lost, never duplicated | Commit offsets *before* processing ("fire and forget") |
| **At-least-once** | No events lost, but duplicates can occur after a crash | Commit offsets *after* processing; **downstream sink must be idempotent** (e.g., `UPSERT` by `event_id`) |
| **Exactly-once** | Each event affects state/sink exactly once | Distributed snapshots/checkpoints + transactional sinks (Kafka transactions, Iceberg/Delta commits) |

## Verification

No external services required—run this pure-Python simulation to see how a 10-second watermark handles out-of-order events vs. late events in 1-minute tumbling windows.

```python
from collections import defaultdict

# (event_time_sec, value) arriving out of order
events = [
    (10, 100),   # window [0, 60)
    (55, 200),   # window [0, 60)
    (65, 50),    # window [60, 120) -> max_ts=65, watermark=55 (window [0,60) still open)
    (58, 300),   # out-of-order, still before watermark -> accepted into [0, 60)
    (75, 40),    # max_ts=75, watermark=65 -> closes window [0, 60)
    (45, 999),   # arrives AFTER watermark 65 -> dropped as late!
]

ALLOWED_LATENESS = 10
WINDOW_SIZE = 60

max_ts = 0
windows = defaultdict(list)
closed = set()

for ts, val in events:
    win_start = (ts // WINDOW_SIZE) * WINDOW_SIZE
    win_end = win_start + WINDOW_SIZE
    watermark = max_ts - ALLOWED_LATENESS

    if win_end <= watermark or win_start in closed:
        print(f"LATE DROP: ts={ts}, val={val} (watermark={watermark})")
        continue

    windows[win_start].append(val)
    max_ts = max(max_ts, ts)
    new_watermark = max_ts - ALLOWED_LATENESS

    for w in list(windows.keys()):
        if w + WINDOW_SIZE <= new_watermark:
            print(f"EMIT window [{w}, {w + WINDOW_SIZE}): sum={sum(windows[w])}, count={len(windows[w])}")
            closed.add(w)
            del windows[w]
```

Expected output:
- `ts=58` is accepted into `[0, 60)` even though `ts=65` arrived before it.
- Once `ts=75` advances the watermark to `65`, window `[0, 60)` emits `sum=600, count=3`.
- `ts=45, val=999` is logged as `LATE DROP`.

## Gotchas and follow-up

- **Idle partitions stall watermarks:** Watermarks are typically computed as the *minimum* watermark across all input partitions. If one Kafka partition receives zero traffic, it can freeze the global watermark and block window emission—configure idle-source timeouts (e.g., Flink `withIdleness()`).
- **Watermark is a latency vs. completeness knob:** A longer allowed lateness catches more delayed mobile/IoT events, but holds more state in memory and delays final results.
- **"Exactly-once" does not survive non-idempotent side effects:** Calling an external REST API (sending an email or charging a credit card) inside a stream operator still requires an idempotency key on the receiving API.
- [ ] Run the Python simulation above and test changing `ALLOWED_LATENESS` from `10` to `30` to see how it changes late drops and emission timing.
- [ ] Next: [Apache Kafka architecture: topics, partitions, consumer groups, and offsets](apache-kafka-architecture.md).

## Sources and related notes

- Tyler Akidau, *The World Beyond Batch: Streaming 101*: <https://www.oreilly.com/radar/the-world-beyond-batch-streaming-101/>
- Apache Flink Timely Stream Processing: <https://nightlies.apache.org/flink/flink-docs-stable/docs/concepts/time/>
- Related: [Partitioning, shuffling, and data skew](../01-foundations/partitioning-shuffling-and-data-skew.md)
