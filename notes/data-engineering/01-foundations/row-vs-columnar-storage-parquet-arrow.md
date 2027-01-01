# Row-oriented vs. columnar storage: CSV, JSON, Parquet, and Apache Arrow

Added: 2027-01-01
Topic: data-engineering/01-foundations
Status: to-review

[Data engineering roadmap](../README.md)

## Why querying two columns of a 120 GB CSV took 18 minutes

An analytics job needs the average `revenue` grouped by `country` from a 120 GB daily event export stored as gzipped CSV files with 85 columns. Even though the query only cares about 2 of the 85 columns, the engine has to decompress the entire 120 GB and parse every comma, quote, and timestamp across all 85 columns just to throw 83 of them away.

Converting the exact same dataset to **Apache Parquet** drops the file size to 19 GB and cuts the query time from 18 minutes to 4 seconds—because the engine only reads the two columns it actually needs.

## What I learned

Data formats fall into two main physical layouts: **row-oriented** (values of one record stored side by side) and **columnar** (values of one column stored side by side). Choosing the right layout is often the biggest single performance win in data engineering—bigger than adding more servers.

### Row-oriented vs. columnar layouts

| Dimension | Row-oriented (CSV, JSON, Avro, Postgres) | Columnar (Parquet, ORC, Apache Arrow) |
| --- | --- | --- |
| **Physical layout** | `[row1_colA, row1_colB, row1_colC], [row2_colA, ...]` | `[colA: r1, r2, r3...], [colB: r1, r2, r3...]` |
| **Best for** | Appending single records, point lookups (`WHERE id = 42`), streaming messages (Kafka) | Analytical queries (`SUM`, `AVG`, `GROUP BY`) over millions of rows and a subset of columns |
| **Column pruning** | Must scan every column of every row | Reads **only** the requested columns from disk |
| **Compression ratio** | Lower (mixed data types sit next to each other) | Much higher (similar values in one column compress cleanly with dictionary/RLE/delta encoding) |
| **Updating a single row** | Cheap | Expensive (files are immutable; updates rewrite a file or use a table format like Iceberg) |

### Common file and memory formats compared

| Format | Layout | Text or binary? | Schema embedded? | Splittable across workers? | Typical use |
| --- | --- | --- | --- | --- | --- |
| **CSV** | Row | Text | No (types guessed on read) | Yes (unless gzip-compressed) | Ad-hoc exports, human inspection, legacy feeds |
| **JSON / NDJSON** | Row | Text | No (repeated keys per row) | NDJSON yes; multi-line JSON no | APIs, web logs, semi-structured events |
| **Avro** | Row | Binary | Yes (JSON header) | Yes | Kafka messages, write-heavy ingestion, schema evolution |
| **Parquet** | Columnar | Binary | Yes (footer metadata) | Yes (by row group) | Analytical data lakes, Spark/DuckDB/Polars/Dask storage |
| **ORC** | Columnar | Binary | Yes (footer metadata) | Yes (by stripe) | Hive / Presto / Trino ecosystems |
| **Apache Arrow** | Columnar (**in-memory**) | Binary | Yes | Yes (record batches) | Zero-copy in-memory exchange between Python, DuckDB, Polars, Spark, and C++/Rust |

### How Apache Parquet works under the hood

Parquet is a **hybrid** format on disk:
1. Rows are split horizontally into **row groups** (typically 64–256 MB each).
2. Inside each row group, data is stored **column by column** in compressed **pages** (Snappy or Zstd).
3. The **file footer** stores the schema and min/max statistics for every column in every row group.

That footer enables two huge optimizations:
- **Column pruning (projection pushdown):** Skip reading any column not referenced in your query.
- **Row-group skipping (predicate pushdown):** If a query filters `WHERE date = '2026-12-01'` and a row group's footer says `min=2026-11-01, max=2026-11-30`, the engine skips the entire row group without even decompressing it.

### Parquet vs. Apache Arrow

People often confuse them because both are columnar:
- **Parquet** is for **storage on disk / S3** (heavily compressed, optimized for minimal bytes and I/O).
- **Apache Arrow** is for **in-memory processing** (uncompressed, CPU-cache- and SIMD-friendly). It lets DuckDB, Polars, PyArrow, and PySpark hand tables to each other with **zero serialization or copying**.

## Why it matters

- Converting raw CSV/JSON landing zones into Parquet immediately cuts storage costs by 3×–10× and query I/O by 10×–100×.
- Because CSV has no embedded schema, leading zeros in ZIP codes (`00421` -> `421`), nullable integers, and timestamps silently corrupt pipelines. Parquet locks down exact data types at write time.
- Gzipped CSV (`.csv.gz`) is **not splittable**: one single CPU core must decompress a 20 GB `.csv.gz` file from byte 0 to the end, even if you have 100 workers idle. Parquet row groups are natively splittable across workers.

## Example or commands

### Convert CSV to Zstd-compressed Parquet and inspect its metadata with PyArrow

```bash
python3 - <<'EOF'
import pyarrow.csv as pv
import pyarrow.parquet as pq

# Read CSV into an in-memory Arrow table
table = pv.read_csv("events.csv")

# Write as Parquet with Zstd compression and 100,000-row groups
pq.write_table(table, "events.parquet", compression="zstd", row_group_size=100_000)

# Inspect footer metadata without reading the data
meta = pq.read_metadata("events.parquet")
print(f"Rows: {meta.num_rows}, Row groups: {meta.num_row_groups}, Columns: {meta.num_columns}")
EOF
```

### Choosing Parquet compression codecs

| Codec | Compression speed | Decompression speed | File size | Best for |
| --- | --- | --- | --- | --- |
| **Snappy** | Very fast | Very fast | Larger | Hot scratch/intermediate data where CPU is tighter than disk |
| **Zstd** | Fast (tunable level 1–3) | Very fast | Smallest (great ratio) | Default choice for modern data lakes and S3 storage |
| **Gzip** | Slow | Slow | Small | Legacy systems only; usually replaced by Zstd |

## Verification

Concept reference; the PyArrow snippet uses standard `pyarrow.csv` and `pyarrow.parquet` APIs. Install `pyarrow` in a Python virtual environment (`python3 -m venv .venv && .venv/bin/pip install pyarrow`) to test converting a local CSV and comparing file sizes.

## Gotchas and follow-up

- **The "small files" problem:** Writing 50,000 tiny 200 KB Parquet files destroys predicate pushdown and overwhelms S3/filesystem listing calls. Aim for **128 MB – 1 GB per Parquet file**.
- **Row group size too small or too large:** Tiny row groups hurt compression and inflate footer metadata; huge multi-GB row groups reduce parallelism and increase worker memory usage.
- **Sorting before writing:** Sorting data by your most common filter column (e.g., `event_date` or `customer_id`) before writing Parquet makes min/max footer statistics tight, so predicate pushdown skips far more row groups.
- [ ] Convert a sample multi-hundred-MB CSV to Parquet (Snappy vs. Zstd) and compare file size and read speed for a 2-column query.
- [ ] Next: [Object storage (S3, MinIO) vs. HDFS vs. POSIX filesystems](object-storage-vs-hdfs-vs-posix.md).

## Sources and related notes

- Apache Parquet format specification: <https://parquet.apache.org/docs/file-format/>
- Apache Arrow documentation: <https://arrow.apache.org/docs/>
- Related: [Big Data and AI frameworks vs. HPC](big-data-vs-hpc-spark-dask-ray.md), [Storage tiers: home, project, and scratch](../../hpc/02-using-a-cluster/storage-tiers-home-project-scratch.md)
