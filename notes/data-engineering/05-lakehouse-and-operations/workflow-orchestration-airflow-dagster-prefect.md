# Workflow orchestration: Apache Airflow, Dagster, and Prefect

Added: 2027-01-01
Topic: data-engineering/05-lakehouse-and-operations
Status: to-review

[Data engineering roadmap](../README.md) · [HPC roadmap](../../hpc/README.md)

## When a 2:00 AM cron chain silently published yesterday's stale revenue table

A team schedules four Python/Spark scripts in `crontab`: ingest at `01:00`, clean at `01:30`, aggregate at `02:00`, and publish to the warehouse at `02:30`. One night, an upstream API slows down and the `01:00` ingest takes 45 minutes. The `01:30` clean script fires on time anyway, processes yesterday's leftover staging files, and the `02:30` publish job marks itself green—silently duplicating yesterday's numbers into today's report.

Cron only knows **time**, not **dependencies, retries, backfills, or data lineage**. Workflow orchestrators (**Airflow, Dagster, and Prefect**) turn fragile timed scripts into observable, retryable DAGs.

## What I learned

### What an orchestrator does (and does NOT do)

An orchestrator is the **control plane**, not the compute engine:
- **It owns:** Scheduling, dependency graphs (DAGs), retries with backoff, alerting on SLA misses, parameterizing backfills (`--date 2027-01-01`), and tracking run history.
- **It delegates:** Heavy data crunching to external engines (Spark, DuckDB, Snowflake, Ray, Kubernetes pods, or Slurm). **Anti-pattern:** running 50 GB Pandas transforms inside the Airflow scheduler/worker process.

### Apache Airflow vs. Dagster vs. Prefect

| Dimension | **Apache Airflow** | **Dagster** | **Prefect** |
| --- | --- | --- | --- |
| **Core mental model** | **Task-centric DAGs** ("Run Task A, then Task B") | **Asset-centric** ("This Iceberg table depends on these upstream tables") | **Python-native flows** (decorate normal Python functions with `@flow` and `@task`) |
| **Strengths** | Massive ecosystem of providers/operators, industry standard, every cloud has a managed version (MWAA, Cloud Composer, Astronomer) | Built-in data lineage, native local testing, partition-aware backfills, strong dbt/lakehouse integration | Lowest friction to adopt (minimal boilerplate, dynamic Python control flow, great for Python/ML/Ray/Dask pipelines) |
| **Weaknesses** | Heavy infra (scheduler, webserver, metadata DB, executor), awkward local dev, passing data between tasks requires external storage | Smaller hiring pool than Airflow; steeper initial learning curve for asset abstractions | Less built-in asset-partition modeling than Dagster |
| **Best fit** | Large enterprise data teams standardizing on battle-tested operators | Modern lakehouse/analytics teams prioritizing data lineage, testing, and partitioned assets | Fast-moving Python/ML engineering teams wanting clean retries & observability without heavy DAG DSLs |

*(On HPC clusters, scientific pipelines often use [Snakemake or Nextflow](../../hpc/06-advanced/workflow-managers-snakemake-nextflow.md) instead, which integrate natively with Slurm and file-based rules.)*

### Four golden rules of production pipelines

1. **Idempotency:** Running the pipeline twice for `2027-01-01` must produce the exact same table state—never duplicate rows. Use partition overwrites (`WHERE event_date = '2027-01-01'`) or `MERGE INTO`.
2. **Logical date, never `datetime.now()`:** Always accept the run date as an explicit parameter (`logical_date` / `ds`) so you can backfill last month's data without editing code.
3. **Separate control plane from compute:** Keep orchestrator tasks thin—launch a Spark job, Kubernetes pod (`KubernetesPodOperator`), or SQL query rather than doing heavy compute inside the orchestrator container.
4. **Atomic staging → validate → publish (Write-Audit-Publish):** Write to a staging branch/table, run automated quality checks, and only then promote to production.

### Comparing the same 3-step pipeline in Airflow vs. Prefect

**Airflow (TaskFlow API):**

```python
from datetime import datetime
from airflow.decorators import dag, task

@dag(schedule="@daily", start_date=datetime(2027, 1, 1), catchup=False)
def daily_orders_etl():
    @task
    def extract(ds=None):
        return f"s3://raw/orders/date={ds}/"

    @task
    def transform(raw_path: str):
        return raw_path.replace("raw", "curated")

    @task
    def validate(curated_path: str):
        print(f"Validated {curated_path}")

    validate(transform(extract()))

daily_orders_etl()
```

**Prefect (Python-native):**

```python
from prefect import flow, task

@task(retries=2, retry_delay_seconds=10)
def extract(run_date: str) -> str:
    return f"s3://raw/orders/date={run_date}/"

@task
def transform(raw_path: str) -> str:
    return raw_path.replace("raw", "curated")

@task
def validate(curated_path: str) -> None:
    print(f"Validated {curated_path}")

@flow(name="daily-orders-etl")
def daily_orders_etl(run_date: str = "2027-01-01"):
    validate(transform(extract(run_date)))
```

## Verification

Untested on this host (`prefect` is not installed globally). You can run the Prefect flow above locally with zero server setup (ephemeral SQLite backend):

```bash
python3 -m venv .venv-orch && source .venv-orch/bin/activate
pip install prefect
python3 -c '
from prefect import flow, task

@task(retries=2, retry_delay_seconds=1)
def step_a(x: int) -> int:
    return x * 2

@task
def step_b(y: int) -> int:
    return y + 10

@flow
def demo_flow(x: int = 5):
    res = step_b(step_a(x))
    print(f"Final result: {res}")

demo_flow()
'
```

Expected output: Prefect logs the flow run ID, executes `step_a` then `step_b`, prints `Final result: 20`, and finishes with state `Completed`.

## Gotchas and follow-up

- **Airflow `catchup=True` surprise:** Airflow's legacy default (`catchup=True`) immediately triggers a backfill for every missed interval since `start_date`. Setting `start_date=datetime(2020, 1, 1)` without `catchup=False` can launch 2,500 simultaneous DAG runs and crash your cluster.
- **Passing DataFrames via Airflow XCom:** XCom stores task return values in Airflow's metadata Postgres database. Only pass small metadata (file paths, row counts, snapshot IDs)—never DataFrames.
- **Dynamic task mapping vs. huge static DAGs:** Generating 10,000 tasks in a Python `for` loop at Airflow DAG parse time freezes the scheduler. Use dynamic task mapping (`expand()`) or batch the work inside Spark/Dask/Ray.
- [ ] Run the Prefect verification snippet above and test raising a temporary exception in `step_a` to watch automatic retries fire.
- [ ] Next: [Data quality, lineage, and observability](data-quality-lineage-and-observability.md).

## Sources and related notes

- Apache Airflow Documentation: <https://airflow.apache.org/docs/>
- Dagster Documentation: <https://docs.dagster.io/>
- Prefect Documentation: <https://docs.prefect.io/>
- Related: [Open table formats: Iceberg and Delta Lake](open-table-formats-iceberg-and-delta.md), [Workflow managers: Snakemake and Nextflow](../../hpc/06-advanced/workflow-managers-snakemake-nextflow.md)
