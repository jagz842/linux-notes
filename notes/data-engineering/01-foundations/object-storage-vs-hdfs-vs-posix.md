# Object storage (S3, MinIO) vs. HDFS vs. POSIX filesystems

Added: 2027-01-01
Topic: data-engineering/01-foundations
Status: to-review

[Data engineering roadmap](../README.md)

## Why renaming a folder in S3 took 45 minutes and broke downstream jobs

A data pipeline migrated from an on-premise Hadoop cluster to AWS S3. At the end of each hourly batch job, the script wrote output to `_staging/` and ran a directory rename to `final/`—a pattern that took 5 milliseconds on POSIX and HDFS. On S3, the "rename" silently triggered 40,000 individual HTTP copy-and-delete requests, took 45 minutes, and left downstream readers seeing a half-copied directory.

Object storage looks like folders and files in a web UI, but it is **not** a filesystem. Understanding how **object storage**, **HDFS**, and **POSIX filesystems** differ avoids painful bugs when designing pipelines.

## What I learned

Distributed data systems sit on one of three storage architectures. Each makes different trade-offs between **latency**, **scalability**, **mutability**, and **coupling between compute and storage**.

### Comparing the three storage models

| Dimension | POSIX filesystem (ext4, XFS, NFS, Lustre, GPFS) | HDFS (Hadoop Distributed File System) | Object storage (AWS S3, GCS, Azure Blob, MinIO) |
| --- | --- | --- | --- |
| **Access protocol** | Kernel syscalls (`open`, `read`, `write`, `rename`) | Hadoop RPC / WebHDFS | HTTP REST API (`GET`, `PUT`, `DELETE`, `LIST`) |
| **Namespace** | Real hierarchical directory tree (inodes) | Hierarchical directory tree (NameNode in RAM) | **Flat key-value store** (`bucket` + `key`; `/` is just a character in the key name) |
| **In-place edits / appends** | Yes (byte-level random writes) | Append-only (immutable blocks) | **No**—objects are immutable; changing 1 byte means re-uploading the entire object |
| **Atomic directory rename** | Yes (instant metadata update) | Yes (instant NameNode update) | **No** (copy every object + delete old keys; non-atomic) |
| **Compute & storage coupling** | Separate (SAN/NAS/Lustre) or local disk | **Coupled** (data lives on the same servers that run compute) | **Decoupled** (scale storage to petabytes independently of compute nodes) |
| **Latency for first byte** | Microseconds (local NVMe / Lustre) | Low milliseconds | Tens of milliseconds (HTTP overhead) |
| **Throughput at scale** | Very high on Lustre/GPFS; limited on single NFS | High across DataNodes | Virtually unlimited aggregate throughput with parallel HTTP range requests |

### Why object storage replaced HDFS in modern data engineering

In the 2000s, networks were slow (1 GbE), so Hadoop invented **HDFS** to move computation *to* the data (data locality): every server held both disks and Spark/MapReduce workers.

Today, cloud and datacenter networks are 25–400 GbE, and teams want to shut down expensive compute clusters at night without deleting their data. **Decoupled object storage (S3 / MinIO)** won because:
- Storage is cheap, durable (11 nines in cloud S3), and scales to exabytes without managing a single NameNode.
- Compute clusters (Spark, DuckDB, Ray, Kubernetes pods) can spin up on demand, read only the needed Parquet byte ranges via HTTP `Range` requests, and shut down when done.
- Open table formats (**Apache Iceberg** and **Delta Lake**) solve S3's lack of atomic directory renames by tracking active Parquet files in a versioned metadata manifest.

### Where POSIX parallel filesystems (Lustre / GPFS) still rule

Traditional HPC clusters still use **POSIX parallel filesystems** (Lustre, BeeGFS, GPFS) because scientific C/Fortran/MPI codes call standard Linux `open()`/`read()`/`write()` APIs and need microsecond latency for checkpointing and shared binary libraries. Object storage is increasingly added *alongside* Lustre for archival datasets and AI training corpora, not as a drop-in replacement for `/home` or `/scratch`.

## Why it matters

- **Never rely on directory renames on S3:** Use atomic table formats (Iceberg/Delta) or write-new-prefix + update-pointer patterns instead of `mv staging/ final/`.
- **Avoid mounting S3 as a POSIX drive (`s3fs`) for heavy analytics:** FUSE mounts hide S3's HTTP latency and immutability behind fake POSIX calls, leading to terrible performance and subtle errors. Let DuckDB, Polars, Spark, or PyArrow talk to S3 natively via its HTTP API.
- **Self-hosted S3 with MinIO:** On a homelab, single VM, or on-premise Kubernetes/HPC cluster, **MinIO** gives you an S3-compatible API so the exact same code works locally and in the cloud.

## Example or commands

### Inspecting and syncing objects with `aws` CLI (works with AWS S3 or local MinIO)

```bash
# List prefixes in a bucket (note: "directories" are just common key prefixes)
aws s3 ls s3://my-data-lake/raw/events/

# Upload a local Parquet directory using parallel multipart uploads
aws s3 sync ./parquet_out/ s3://my-data-lake/curated/events/

# Point the exact same CLI at a local MinIO server
aws --endpoint-url http://localhost:9000 s3 ls s3://local-lake/
```

### Querying Parquet directly on S3 without downloading the whole file (DuckDB)

Because Parquet stores metadata in its footer and S3 supports HTTP `Range` requests, DuckDB fetches **only** the footer and the needed column chunks:

```sql
INSTALL httpfs;
LOAD httpfs;
SET s3_region = 'us-east-1';

SELECT country, AVG(revenue)
FROM read_parquet('s3://my-data-lake/curated/events/*.parquet')
WHERE event_date = '2026-12-01'
GROUP BY country;
```

## Verification

Concept reference; the `aws s3` and DuckDB `httpfs` commands follow standard AWS CLI and DuckDB documentation. Test locally by running a MinIO Docker container (`docker run -p 9000:9000 -p 9001:9001 minio/minio server /data --console-address ":9001"`) and pointing DuckDB or `aws --endpoint-url` at it.

## Gotchas and follow-up

- **Listing millions of objects is slow and costs money:** `LIST` requests on S3 return at most 1,000 keys per HTTP call. Deeply fragmented buckets with millions of tiny files slow down job startup before a single byte of data is read.
- **No empty directories in S3:** Because folders are just `/` characters in key names, deleting the last object under `raw/2026-12-01/` makes the "folder" vanish automatically.
- **Egress and API request costs:** Cloud object storage is cheap per GB stored, but scanning millions of tiny files (`GET`/`LIST` requests) or pulling terabytes out of a cloud region (egress fees) can dwarf storage costs.
- [ ] Spin up a local MinIO container, upload a Parquet file with `aws --endpoint-url` or `rclone`, and query it directly over HTTP with DuckDB.
- [ ] Next: [Partitioning, shuffling, and data skew](partitioning-shuffling-and-data-skew.md).

## Sources and related notes

- AWS S3 performance guidelines: <https://docs.aws.amazon.com/AmazonS3/latest/userguide/optimizing-performance.html>
- MinIO documentation: <https://min.io/docs/minio/linux/index.html>
- Related: [Row-oriented vs. columnar storage: CSV, JSON, Parquet, and Apache Arrow](row-vs-columnar-storage-parquet-arrow.md), [Storage tiers: home, project, and scratch](../../hpc/02-using-a-cluster/storage-tiers-home-project-scratch.md)
