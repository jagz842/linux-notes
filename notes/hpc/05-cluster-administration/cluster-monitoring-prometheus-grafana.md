# Cluster monitoring with Prometheus and Grafana

Added: 2027-01-01
Topic: hpc/05-cluster-administration
Status: to-review

[HPC roadmap](../README.md)

## When a single overheating GPU node silently slowed down every job that landed on it

Users complain that identical PyTorch training jobs occasionally run 2× slower for no apparent reason. `sinfo` reports all nodes `IDLE` or `ALLOC`, and no jobs are crashing.

Checking the cluster's **Grafana** dashboard (fed by **Prometheus** + **DCGM Exporter**) immediately revealed the culprit: GPU 2 on `gpu04` had a failing fan, hitting 87 °C and thermal-throttling its clock speed to 700 MHz under load. Adding a Prometheus alert for GPU temperature > 82 °C and thermal throttling caught hardware degradation before users ever noticed.

## What I learned

`sinfo` and `squeue` only tell you what Slurm *thinks* is happening right now. A production HPC cluster needs continuous **time-series metrics**, **dashboards**, and **alerting** across OS health, Slurm queues, GPUs, filesystems, and interconnects.

### The HPC Prometheus + Grafana monitoring stack

| Component | Where it runs | What it collects / does |
| --- | --- | --- |
| **`node_exporter`** | Every head, login, storage, and compute node (`:9100`) | CPU utilization, RAM, swap, load, disk I/O, network errors, InfiniBand counters, filesystem fullness |
| **NVIDIA `dcgm-exporter`** | Every GPU compute node (`:9400`) | GPU utilization, HBM memory used, temperature, power draw, ECC memory errors, Xid errors, NVLink throughput |
| **Slurm exporter** (e.g., `prometheus-slurm-exporter`) | Head / controller node (`:8080`) | Pending/running jobs per partition, idle/allocated/drained/down nodes, queue wait times |
| **Prometheus** | Dedicated monitoring / head node (`:9090`) | Periodically scrapes `/metrics` from all exporters, stores time-series data, evaluates alert rules |
| **Alertmanager** | Monitoring node (`:9093`) | Routes firing alerts to Slack, email, or PagerDuty (e.g., node down, `/scratch` > 85%, ECC double-bit error) |
| **Grafana** | Monitoring node (`:3000`) | Visual dashboards for admins (cluster health) and optionally users (per-job CPU/GPU efficiency) |

### High-value HPC alerts to configure first

| Alert condition | Why it matters |
| --- | --- |
| Node unreachable (`up == 0` for 2m) | Hardware crash, kernel panic, or network outage |
| `/home` or `/scratch` disk or inode usage > 85% | Prevents cluster-wide job failures before filesystems hit 100% |
| GPU uncorrected ECC errors > 0 or temp > 82 °C | Catches dying GPUs and thermal throttling before silent corruption |
| InfiniBand port symbol/link errors rising | Catches dirty fiber transceivers or failing cables degrading MPI |
| `slurmctld` / `slurmdbd` down or `chrony` offset > 1s | Prevents cluster-wide scheduling and MUNGE outages |

## Why it matters

- Turns reactive firefighting ("why is the cluster slow?") into proactive maintenance (draining a node with rising ECC errors before it crashes a 48-hour job).
- Historical utilization charts justify hardware budgets and show whether users are actually saturating expensive GPUs.

## Example or commands

### Minimal Prometheus scrape config (`/etc/prometheus/prometheus.yml`)

```yaml
global:
  scrape_interval: 15s

scrape_configs:
  - job_name: "hpc_nodes"
    static_configs:
      - targets:
          - "head01:9100"
          - "c01:9100"
          - "c02:9100"

  - job_name: "hpc_gpus"
    static_configs:
      - targets:
          - "gpu01:9400"

  - job_name: "slurm"
    static_configs:
      - targets:
          - "head01:8080"
```

### Useful PromQL queries for HPC dashboards

```promql
# Cluster-wide CPU utilization (%) across compute nodes
100 - (avg by (instance) (rate(node_cpu_seconds_total{mode="idle",job="hpc_nodes"}[5m])) * 100)

# Nodes with less than 15% free space on /scratch
(node_filesystem_avail_bytes{mountpoint="/scratch"} / node_filesystem_size_bytes{mountpoint="/scratch"}) < 0.15

# GPUs running hotter than 80°C
DCGM_FI_DEV_GPU_TEMP > 80
```

### Level 5 project: provision a head node and compute nodes, with shared storage and Slurm accounting

To complete Level 5 hands-on, build a 3-VM mini-cluster (`head01`, `c01`, `c02`) using KVM/libvirt or Vagrant:
1. **Network & time:** Put all 3 VMs on a private virtual subnet (`10.0.1.0/24`), configure `chrony` on `head01` as the cluster NTP server and `c01`/`c02` as clients, and verify `chronyc tracking`.
2. **Identity & storage:** Ensure matching UIDs/GIDs across all 3 VMs (via LDAP/SSSD or synced test accounts) and export `/export/home` from `head01` over NFSv4.2 mounted at `/home` on `c01` and `c02`.
3. **Slurm + accounting:** Install `munge`, `mariadb-server`, `slurmdbd`, and `slurmctld` on `head01`, and `munge` + `slurmd` on `c01`/`c02` using the same `/etc/munge/munge.key` and `/etc/slurm/slurm.conf`. Register the cluster and an account with `sacctmgr`.
4. **Monitoring & verification:** Install `prometheus-node-exporter` on all 3 VMs and `prometheus` on `head01`. Submit a 2-node MPI job from `head01`, verify `sacct` records its CPU/memory usage, and confirm all 3 nodes show `UP` in Prometheus.

## Verification

Not yet deployed in a live multi-node cluster; Prometheus scrape config, `node_exporter` (`:9100`), `dcgm-exporter` (`:9400`), and PromQL queries follow standard Prometheus and NVIDIA DCGM conventions.

## Gotchas and follow-up

- **Keep scrape intervals reasonable (15s–30s):** Scraping 1,000 compute nodes every 1 second creates unnecessary OS jitter on compute nodes (bad for tightly coupled MPI jobs) and bloats Prometheus storage.
- **Keep monitoring endpoints on the private management VLAN:** Never expose `:9100` or `:9090` directly to the public internet without authentication/TLS.
- **Combine metrics with centralized logs (Loki / rsyslog):** Metrics tell you *when* `c04` spiked or went down; centralized `journald`/`slurm` logs tell you *why* (e.g., an OOM kill or Xid 79 GPU fall-off-the-bus error).
- [ ] Complete the Level 5 3-VM mini-cluster project.
- [ ] Level 5 complete! Next: [Level 6: Advanced](../README.md#level-6-advanced).

## Sources and related notes

- Prometheus documentation: <https://prometheus.io/docs/introduction/overview/>
- NVIDIA DCGM Exporter: <https://github.com/NVIDIA/dcgm-exporter>
- Related: [Monitoring and troubleshooting](../../monitoring/README.md), [Slurm administration](slurm-administration-munge-daemons.md), [Shared storage with NFS](shared-storage-with-nfs.md)
