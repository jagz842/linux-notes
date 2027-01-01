# Deploying data platforms on Kubernetes vs. cloud managed services

Added: 2027-01-01
Topic: data-engineering/05-lakehouse-and-operations
Status: to-review

[Data engineering roadmap](../README.md) · [HPC roadmap](../../hpc/README.md)

## When a 4-person data team spent 70% of their sprint babysitting self-hosted Kafka and Spark on Kubernetes

A startup builds its entire data platform self-hosted on Kubernetes—Strimzi Kafka, Kubeflow Spark Operator, Airflow Helm chart, MinIO, and Trino—to "avoid cloud vendor lock-in." Six months later, their four data engineers spend most of their week debugging Kafka broker upgrades, Kubernetes CNI timeouts, and Airflow scheduler OOMs instead of shipping analytics or ML features. A year later, they move storage to S3, tables to Iceberg, orchestration to a managed control plane, and keep only custom Spark/Ray jobs on Kubernetes—cutting operational toil by 80% while keeping data in open formats.

Choosing between **self-hosted Kubernetes** and **cloud managed services** is rarely all-or-nothing; the real engineering skill is knowing **which layers to buy, which to run yourself, and how to stay portable**.

## What I learned

### Self-hosted Kubernetes vs. Cloud Managed Services

| Dimension | **Self-hosted on Kubernetes** | **Cloud Managed Services** (AWS EMR/Glue/MSK, GCP Dataproc/BigQuery, Databricks, Snowflake, Confluent) |
| --- | --- | --- |
| **Upfront engineering & ops** | High (Helm charts, Operators, upgrades, RBAC, storage classes, monitoring, on-call) | Low (control plane, patching, HA, and scaling handled by vendor) |
| **Raw infrastructure cost** | Lower at large steady scale (no SaaS markup; full use of Spot/reserved nodes) | Higher per-compute-hour, but often **cheaper total cost of ownership (TCO)** for small teams once engineer salaries are counted |
| **Portability & lock-in** | Highest (runs on-prem, bare metal, or any cloud) | Moderate to high—**unless** you store data in open formats (Parquet + Iceberg/Delta) |
| **Data residency / air-gapped** | Required for strict on-prem, defense, healthcare, or sovereign environments | Limited to supported cloud regions |
| **Team size sweet spot** | Dedicated platform/SRE team (10+ platform/data engineers) or on-prem requirement | Small-to-mid data teams (1–10 engineers) who want to focus on pipelines, not infra |

### The modern hybrid blueprint (portable without the ops pain)

Most mature teams avoid both extremes by keeping **open standards at the storage and table layer** while mixing managed and Kubernetes compute:

| Platform layer | Portable / Open standard | Self-hosted K8s option | Cloud managed option |
| --- | --- | --- | --- |
| **Object storage** | S3 API | MinIO / Ceph RGW | AWS S3 / GCS / Azure Blob |
| **Table format** | **Apache Iceberg** or **Delta Lake** | Project Nessie / Polaris REST Catalog | AWS Glue / Unity Catalog / BigLake |
| **Streaming** | Kafka protocol | Strimzi Kafka Operator / Redpanda | Confluent Cloud / AWS MSK |
| **Batch & AI compute** | Spark, Ray, Dask, DuckDB | Spark Operator, KubeRay | EMR Serverless, Dataproc, Databricks, Anyscale |
| **Orchestration** | Airflow / Dagster / Prefect | Official Helm charts | MWAA, Cloud Composer, Astronomer, Dagster+, Prefect Cloud |
| **SQL serving / BI** | ANSI SQL | Trino / ClickHouse / DuckDB | Snowflake, BigQuery, Athena, Databricks SQL |

### Cost and operations levers that matter most

1. **Separate storage from compute:** Never keep an idle cluster running just to hold data. Scale Spark/Ray worker pools to zero between batch runs.
2. **Use Spot / Preemptible instances for stateless workers:** Spark executors and Ray Data workers tolerate preemption via lineage/checkpointing; keep drivers, Kafka brokers, and metadata DBs on On-Demand nodes.
3. **Avoid cross-AZ and egress data transfer traps:** Reading terabytes of S3/Kafka across availability zones or out of a cloud provider can exceed your compute bill. Pin compute and storage to the **same region and AZ** when possible.

## Verification — Level 5 project: orchestrated lakehouse pipeline with quality checks

This self-contained project combines **Prefect** (orchestration + retries), **Delta Lake** (`deltalake` — ACID lakehouse table with schema/time travel), and an **automated Write–Audit–Publish quality gate**—running completely locally with zero JVM or cloud account required.

Untested on this host (`prefect`, `deltalake`, and `pyarrow` are not installed globally). Install them in a virtual environment and run `lakehouse_pipeline.py`:

```bash
python3 -m venv .venv-level5 && source .venv-level5/bin/activate
pip install prefect deltalake pyarrow
```

```python
# lakehouse_pipeline.py
import pyarrow as pa
from deltalake import DeltaTable, write_deltalake
from prefect import flow, task, get_run_logger

TABLE_PATH = "/tmp/level5_curated_orders"

@task(retries=2, retry_delay_seconds=2)
def extract_raw(run_date: str) -> list[dict]:
    """Simulate extracting daily orders for a given logical date."""
    return [
        {"order_id": 101, "event_date": run_date, "amount_cents": 4900, "status": "paid"},
        {"order_id": 102, "event_date": run_date, "amount_cents": 1250, "status": "paid"},
        {"order_id": 103, "event_date": run_date, "amount_cents": 8900, "status": "refunded"},
    ]

@task
def audit_quality(rows: list[dict]) -> list[dict]:
    """Automated quality gate: volume, uniqueness, non-negative amounts, valid status."""
    logger = get_run_logger()
    assert len(rows) > 0, "Volume check failed: empty batch"
    ids = [r["order_id"] for r in rows]
    assert len(ids) == len(set(ids)), "Uniqueness check failed: duplicate order_id"
    for r in rows:
        assert r["amount_cents"] >= 0, f"Range check failed: {r}"
        assert r["status"] in {"paid", "pending", "refunded"}, f"Status check failed: {r}"
    logger.info(f"Quality audit PASSED for {len(rows)} rows.")
    return rows

@task
def load_delta_idempotent(rows: list[dict], run_date: str) -> int:
    """Idempotently overwrite only this run_date's partition in Delta Lake."""
    logger = get_run_logger()
    table = pa.Table.from_pylist(rows)
    write_deltalake(
        TABLE_PATH,
        table,
        mode="overwrite",
        partition_by=["event_date"],
        predicate=f"event_date = '{run_date}'",
    )
    dt = DeltaTable(TABLE_PATH)
    logger.info(f"Committed Delta version {dt.version()} ({dt.to_pyarrow_table().num_rows} total rows).")
    return dt.version()

@flow(name="level5-lakehouse-etl")
def lakehouse_etl(run_date: str = "2027-01-01") -> None:
    raw = extract_raw(run_date)
    clean = audit_quality(raw)
    version = load_delta_idempotent(clean, run_date)
    print(f"Pipeline succeeded for {run_date} -> Delta table version {version}")

if __name__ == "__main__":
    lakehouse_etl("2027-01-01")
    lakehouse_etl("2027-01-02")
    # Re-run 2027-01-01 to prove idempotency (total rows stays 6, not 9!)
    lakehouse_etl("2027-01-01")
    print(DeltaTable(TABLE_PATH).to_pyarrow_table())
```

Expected behavior:
- `2027-01-01` commits Version `0` (3 rows); `2027-01-02` commits Version `1` (6 rows).
- Re-running `2027-01-01` replaces *only* the `event_date='2027-01-01'` partition (Version `2`)—total row count remains **6** (idempotent!), while Version `0` and `1` remain inspectable via time travel.
- Introducing a negative `amount_cents` causes `audit_quality` to fail and blocks `load_delta_idempotent` from running.

## Gotchas and follow-up

- **Kubernetes StatefulSets for Kafka/MinIO require real SRE expertise:** Running stateless compute (Spark, Ray, Airflow workers) on Kubernetes is straightforward; running stateful storage/brokers (Kafka, ClickHouse, MinIO) on Kubernetes is where most outages happen. Start by using managed storage/streaming and self-host stateless compute only if needed.
- **Hidden cloud costs (NAT Gateway, API requests, idle clusters):** Millions of tiny S3 `PUT`/`LIST` requests or routing S3 traffic through a VPC NAT Gateway instead of a free S3 Gateway Endpoint can quietly cost thousands of dollars a month.
- **Open table formats are your best insurance against lock-in:** If your data sits in Iceberg or Delta on S3, you can switch query engines (Spark ↔ DuckDB ↔ Trino ↔ Snowflake) without migrating a single terabyte of data.
- [ ] Run `lakehouse_pipeline.py` above, verify idempotency across the re-run, and test intentionally failing `audit_quality` with a negative amount.
- [ ] Data engineering roadmap complete! Revisit [Data engineering and distributed computing](../README.md) or cross over to [High-performance computing (HPC)](../../hpc/README.md).

## Sources and related notes

- Kubeflow Spark Operator: <https://www.kubeflow.org/docs/components/spark-operator/>
- Strimzi Kafka on Kubernetes: <https://strimzi.io/>
- Delta-rs (`deltalake`) Python docs: <https://delta-io.github.io/delta-rs/>
- Related: [Open table formats: Iceberg and Delta Lake](open-table-formats-iceberg-and-delta.md), [Workflow orchestration: Airflow, Dagster, and Prefect](workflow-orchestration-airflow-dagster-prefect.md), [Data quality, lineage, and observability](data-quality-lineage-and-observability.md), [Slurm compared with Kubernetes for batch workloads](../../hpc/06-advanced/slurm-vs-kubernetes-batch-workloads.md)
