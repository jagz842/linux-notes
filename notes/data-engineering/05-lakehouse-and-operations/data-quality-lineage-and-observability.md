# Data quality, lineage, and observability

Added: 2027-01-01
Topic: data-engineering/05-lakehouse-and-operations
Status: to-review

[Data engineering roadmap](../README.md) · [HPC roadmap](../../hpc/README.md)

## When a green pipeline fed NULL prices into a production ML pricing model

Every job in the orchestrator succeeded with exit code `0`. No Spark stage failed, no Kafka broker restarted, and no alert fired. Two days later, the pricing team noticed average order values had dropped 18%: an upstream microservice renamed the JSON field `unit_price_cents` to `unit_price`, so the ETL's permissive JSON parser silently filled `unit_price_cents` with `NULL` for 100% of new rows.

Infrastructure monitoring (CPU, RAM, exit codes) only tells you whether a **job ran**—not whether the **data is trustworthy**. That is the job of **data quality checks, lineage, and data observability**.

## What I learned

### The five pillars of data observability

Borrowed from SRE observability (metrics, logs, traces), data observability tracks five signals on every critical table:

| Pillar | Question it answers | Example failure caught |
| --- | --- | --- |
| **Freshness** | Did the table update on schedule? | Upstream Kafka connector stalled 4 hours ago |
| **Volume** | Is the row count / byte size within normal bounds? | Daily load dropped from 10M rows to 120 rows (partial extract) |
| **Schema** | Did columns get added, dropped, or change type? | `unit_price_cents` vanished or changed from `INT` to `STRING` |
| **Distribution** | Are null rates, min/max, and distinct counts normal? | `null_rate(price)` jumped from 0.1% to 100%, or negative ages appeared |
| **Lineage** | Which upstream jobs feed this table, and which downstream dashboards/models break if it changes? | Impact analysis before renaming a column, or root-cause triage during an incident |

### Preventive quality gates: the Write–Audit–Publish (WAP) pattern

Instead of discovering bad data *after* executives see a broken dashboard, enforce automated checks **before** publishing:

```text
1. WRITE   ──► Load batch into staging table / Iceberg branch (`audit_2027_01_01`)
2. AUDIT   ──► Run automated assertions (schema, nulls, uniqueness, volume, ranges)
                 ├─ FAIL ──► Block publish, alert Slack/PagerDuty, keep staging for debugging
                 └─ PASS ──► 3. PUBLISH (atomic fast-forward / swap into production table)
```

### Common data quality and lineage tools

| Category | Tools | Where they fit |
| --- | --- | --- |
| **SQL transformation tests** | **dbt tests** (`not_null`, `unique`, `accepted_values`, `relationships`), **Soda Core** | Fast, declarative YAML checks right inside SQL/lakehouse models |
| **Python DataFrame validation** | **Pandera**, **Great Expectations**, **Pydantic** | Validating Pandas/Polars/PySpark DataFrames inside Python pipelines |
| **Data contracts** | JSON Schema, Avro / Protobuf + **Kafka Schema Registry** | Blocking breaking schema changes at the *producer* before bad events even enter Kafka |
| **Lineage & metadata catalogs** | **OpenLineage** (open standard), **Marquez**, **DataHub**, **OpenMetadata**, **Unity Catalog** | Automatically capturing column- and table-level lineage from Spark, Airflow, dbt, and Flink |

### What a data contract looks like in practice

A **data contract** is an explicit, versioned agreement between a data producer (e.g., the checkout service) and downstream consumers:
- **Schema:** Exact column names, types, and nullability (enforced in CI or Kafka Schema Registry).
- **Semantics:** Units and conventions (`amount_cents` is always integer USD cents, timestamps are UTC ISO-8601).
- **SLAs:** Delivery freshness (e.g., `< 15 min` lag) and deprecation notice period (e.g., 30 days before removing a field).

## Verification

No external packages required—this pure-Python quality gate illustrates the core checks (schema, nulls, uniqueness, value ranges, and volume anomaly) that tools like Pandera, Great Expectations, or Soda automate:

```python
def audit_orders(rows: list[dict], min_expected_rows: int = 3) -> list[str]:
    errors = []
    required_cols = {"order_id", "customer_id", "amount_cents", "status"}
    allowed_status = {"paid", "pending", "refunded"}

    # 1. Volume check
    if len(rows) < min_expected_rows:
        errors.append(f"Volume too low: got {len(rows)}, expected >= {min_expected_rows}")

    seen_ids = set()
    for i, r in enumerate(rows):
        # 2. Schema check
        missing = required_cols - r.keys()
        if missing:
            errors.append(f"Row {i} missing columns: {sorted(missing)}")
            continue
        # 3. Uniqueness check
        if r["order_id"] in seen_ids:
            errors.append(f"Duplicate order_id: {r['order_id']}")
        seen_ids.add(r["order_id"])
        # 4. Null & range check
        if r["amount_cents"] is None or r["amount_cents"] < 0:
            errors.append(f"Invalid amount_cents on order {r['order_id']}: {r['amount_cents']}")
        # 5. Accepted values check
        if r["status"] not in allowed_status:
            errors.append(f"Unexpected status on order {r['order_id']}: {r['status']}")

    return errors

sample_batch = [
    {"order_id": 1, "customer_id": "c1", "amount_cents": 2500, "status": "paid"},
    {"order_id": 2, "customer_id": "c2", "amount_cents": -100, "status": "paid"},
    {"order_id": 2, "customer_id": "c3", "amount_cents": 1200, "status": "unknown"},
]

failures = audit_orders(sample_batch)
print("Audit passed!" if not failures else "Audit FAILED:\n - " + "\n - ".join(failures))
```

Expected output: Reports 3 failures (negative `amount_cents`, duplicate `order_id: 2`, and unexpected status `"unknown"`).

## Gotchas and follow-up

- **Alert fatigue kills data quality:** Start by gating only **Tier-1 tables** (billing, ML features, executive KPIs) with hard failures (`ERROR`), and route soft anomalies (e.g., unusual row-count swings) to warnings (`WARN`) until thresholds are calibrated.
- **Hard-fail vs. quarantine (dead-letter table):** For event streams, failing an entire 10M-row batch because 3 rows have malformed JSON blocks the whole company. Route bad rows into a `quarantine_orders` table with the failure reason, publish the clean rows, and alert if the quarantine rate exceeds a threshold (e.g., `> 0.5%`).
- **Lineage decays if maintained by hand:** Manually drawn diagrams go stale within weeks. Emit **OpenLineage** events automatically from Spark/Airflow/dbt so lineage stays accurate as code evolves.
- [ ] Run the `audit_orders` script above and extend it with a null-rate threshold (e.g., fail if `> 1%` of `customer_id` values are `None`).
- [ ] Next: [Deploying data platforms on Kubernetes vs. cloud managed services](data-platforms-kubernetes-vs-cloud-managed.md).

## Sources and related notes

- OpenLineage Specification: <https://openlineage.io/>
- dbt Data Tests: <https://docs.getdbt.com/docs/build/data-tests>
- Pandera Documentation: <https://pandera.readthedocs.io/>
- Related: [Open table formats: Iceberg and Delta Lake](open-table-formats-iceberg-and-delta.md), [Workflow orchestration: Airflow, Dagster, and Prefect](workflow-orchestration-airflow-dagster-prefect.md)
