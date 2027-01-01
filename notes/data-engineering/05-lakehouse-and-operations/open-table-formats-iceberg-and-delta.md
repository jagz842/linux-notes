# Open table formats: Apache Iceberg and Delta Lake (ACID, time travel, schema evolution)

Added: 2027-01-01
Topic: data-engineering/05-lakehouse-and-operations
Status: to-review

[Data engineering roadmap](../README.md) · [HPC roadmap](../../hpc/README.md)

## When a failed Spark job left a production S3 Parquet folder half-overwritten

A nightly job runs `df.write.mode("overwrite").parquet("s3://analytics/orders/date=2027-01-01/")`. Halfway through writing 200 new Parquet files, a spot instance is reclaimed and the job crashes. Because S3 has no atomic multi-file transactions, the folder now holds 94 new files and 0 old files. BI dashboards query the folder the next morning and report a 53% revenue drop, while GDPR delete requests require rewriting entire partitions by hand.

Raw Parquet files on S3 are just files—they have no **transactions, row-level updates, or snapshots**. **Open table formats** (Apache Iceberg and Delta Lake) add a lightweight metadata layer on top of Parquet so object storage behaves like a reliable database (**a lakehouse**).

## What I learned

### Why raw Parquet on S3 breaks down at scale

| Problem with raw Parquet on S3 | How Iceberg / Delta Lake fixes it |
| --- | --- |
| **Partial writes on crash** | Writers stage new Parquet files, then commit a single atomic metadata pointer/log entry. Readers either see the old snapshot or the complete new snapshot (**ACID**). |
| **No `UPDATE` / `DELETE` / `MERGE`** | Supports SQL `MERGE INTO`, `UPDATE`, and `DELETE` via Copy-on-Write (rewrite affected files) or Merge-on-Read (write small delete files). |
| **Accidental bad deploys** | Every commit creates an immutable **snapshot**—query yesterday's state or roll back instantaneously (**Time Travel**). |
| **Slow `LIST` calls on millions of S3 files** | Metadata manifests list exact file paths and min/max column stats, eliminating expensive S3 directory listings. |
| **Schema changes break readers** | Safe **schema evolution** (add, rename, widen, reorder columns) tracked by column IDs rather than fragile column positions. |

### How the metadata layer works

Both formats store your actual data as standard **Parquet** files on S3/MinIO/HDFS, and add a commit log / snapshot tree alongside them:

```text
Apache Iceberg (Snapshot Tree)               Delta Lake (Transaction Log)
─────────────────────────────────              ─────────────────────────────────
Catalog (REST / Glue / Nessie)                 _delta_log/
  └─► metadata.json (v2)                         ├─ 00000000000000000000.json
        └─► manifest-list.avro                   ├─ 00000000000000000001.json
              └─► manifest-1.avro                ├─ 00000000000000000002.json
                    ├─ data-001.parquet          └─ 00000000000000000010.checkpoint.parquet
                    └─ data-002.parquet        data-001.parquet, data-002.parquet
```

### Apache Iceberg vs. Delta Lake

| Feature | **Apache Iceberg** | **Delta Lake** |
| --- | --- | --- |
| **Governance** | Apache Software Foundation (vendor-neutral, broad multi-engine adoption) | Linux Foundation (originally created by Databricks; Delta 3.0 adds UniForm for Iceberg/Hudi metadata compatibility) |
| **Engine support** | First-class across Spark, Trino, Flink, DuckDB, Snowflake, BigQuery, AWS Athena | Strongest in Spark/Databricks, plus Polars, DuckDB, Trino, Flink (`delta-rs` in Rust/Python) |
| **Hidden partitioning** | **Yes**—users query `WHERE ts >= '2027-01-01'` and Iceberg applies the `days(ts)` partition transform automatically | Liquid Clustering (replaces rigid directory partitioning with automatic Z-order-like clustering) |
| **Partition evolution** | Change partitioning (e.g., `month` → `day`) without rewriting historical data | Liquid Clustering handles layout changes incrementally |
| **Catalog requirement** | Requires a **Catalog** (REST Catalog, AWS Glue, Hive Metastore, Nessie, Polaris) for atomic pointer swaps | Can work directly on an object store path (with lock/log store) or via Unity Catalog / Glue |
| **Lightweight Python use (no JVM)** | `pyiceberg` (reads/writes via Arrow + DuckDB/Polars) | `deltalake` (`delta-rs` — zero-JVM ACID writes directly from Python/Polars/Pandas) |

### Day-2 table maintenance (critical in production)

ACID tables are not "set and forget"—frequent micro-batch or streaming writes accumulate small files and old snapshots:

| Maintenance job | What it does | Iceberg / Delta command |
| --- | --- | --- |
| **Compaction (bin-packing)** | Merges thousands of tiny Parquet files into optimal 128–512 MB files | Iceberg: `rewrite_data_files` / Delta: `OPTIMIZE` |
| **Data clustering / Z-ordering** | Co-locates rows with similar filter keys (`customer_id`, `event_time`) so row-group skipping skips >90% of files | Iceberg: sort order + rewrite / Delta: `OPTIMIZE ... ZORDER BY` or Liquid Clustering |
| **Expire snapshots / Vacuum** | Deletes old snapshots and unreferenced Parquet files to control S3 storage bills | Iceberg: `expire_snapshots` + `remove_orphan_files` / Delta: `VACUUM` |

## Verification

Untested on this host (`deltalake` and `pyarrow` are not installed globally). Because `deltalake` (`delta-rs`) is written in Rust, you can test ACID commits, schema evolution, and **time travel** locally in Python with **no JVM or Spark cluster**:

```bash
python3 -m venv .venv-lakehouse && source .venv-lakehouse/bin/activate
pip install deltalake pyarrow
```

```python
import pyarrow as pa
from deltalake import DeltaTable, write_deltalake

table_path = "/tmp/delta_orders_lab"

# Version 0: initial load
batch_v0 = pa.table({"order_id": [1, 2, 3], "amount": [10.0, 25.5, 40.0]})
write_deltalake(table_path, batch_v0, mode="overwrite")

# Version 1: append with schema evolution (new column `currency`)
batch_v1 = pa.table({"order_id": [4, 5], "amount": [15.0, 99.0], "currency": ["USD", "EUR"]})
write_deltalake(table_path, batch_v1, mode="append", schema_mode="merge")

# Time travel: read Version 0 vs. latest (Version 1)
print("=== Version 0 (before schema change) ===")
print(DeltaTable(table_path, version=0).to_pyarrow_table())

print("=== Latest (Version 1) ===")
dt = DeltaTable(table_path)
print(dt.to_pyarrow_table())
print("History:", [h["operation"] for h in dt.history()])
```

Expected output:
- Version 0 returns 3 rows with columns `order_id`, `amount`.
- Latest (Version 1) returns 5 rows with `currency = null` for orders 1–3 and `"USD"` / `"EUR"` for orders 4–5.

## Gotchas and follow-up

- **Vacuuming too aggressively breaks active readers and time travel:** Running `VACUUM` with a 0-hour retention deletes files that a long-running query or time-travel audit might still be reading. Keep at least 7 days of snapshot retention by default.
- **Copy-on-Write (CoW) vs. Merge-on-Read (MoR):** CoW makes reads fast and writes slow (rewrites whole 256 MB Parquet files even to update 1 row). MoR makes frequent streaming updates/deletes fast by writing tiny delta/delete files, at the cost of slightly slower reads until compaction runs.
- **Never manually delete files inside an Iceberg/Delta table directory:** Always use table maintenance procedures (`expire_snapshots` / `VACUUM`), or you will corrupt metadata pointers.
- [ ] Run the `deltalake` time-travel script above and inspect the generated JSON files inside `/tmp/delta_orders_lab/_delta_log/`.
- [ ] Next: [Workflow orchestration: Apache Airflow, Dagster, and Prefect](workflow-orchestration-airflow-dagster-prefect.md).

## Sources and related notes

- Apache Iceberg Documentation: <https://iceberg.apache.org/docs/latest/>
- Delta Lake Documentation: <https://docs.delta.io/latest/index.html>
- Related: [Row-oriented vs. columnar storage](../01-foundations/row-vs-columnar-storage-parquet-arrow.md), [Object storage vs. HDFS vs. POSIX](../01-foundations/object-storage-vs-hdfs-vs-posix.md)
