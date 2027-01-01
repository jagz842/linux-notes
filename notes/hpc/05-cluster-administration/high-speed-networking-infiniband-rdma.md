# High-speed networking: InfiniBand and RDMA

Added: 2027-01-01
Topic: hpc/05-cluster-administration
Status: to-review

[HPC roadmap](../README.md)

## When a missing Subnet Manager left 32 InfiniBand nodes stuck in `Initializing`

After cabling a new 32-node InfiniBand HDR rack, every node's HCA shows up in `lspci` and the switch LEDs are green—yet `ibstat` reports `State: Initializing` instead of `Active`, and no MPI or Lustre traffic can pass.

Unlike Ethernet switches that forward packets out of the box, an InfiniBand fabric requires a **Subnet Manager (`opensm`)** running on a switch or head node to discover the topology, assign Local IDs (LIDs), and program routing tables. Starting `opensm` transitioned all 32 ports to `State: Active` in two seconds.

## What I learned

Standard TCP/IP over Ethernet was designed for unreliable WANs: every packet triggers kernel interrupts, buffer copies between user space and kernel space, and CPU-heavy protocol processing (~20–50 µs latency). HPC interconnects use **RDMA (Remote Direct Memory Access)** to bypass the OS kernel completely.

### How RDMA works (kernel bypass + zero copy)

With RDMA, a Host Channel Adapter (**HCA**) on Node A reads or writes memory directly in Node B's RAM (or even GPU HBM via **GPUDirect RDMA**) without involving the Linux kernel or interrupting Node B's CPU.

| Interconnect | Typical link speed | MPI latency (small msg) | Fabric notes |
| --- | --- | --- | --- |
| **10 / 25 GbE TCP/IP** | 10–25 Gbps (~1–3 GB/s) | 20–50 µs | Management network, SSH, NFS; too slow for tight multi-node MPI |
| **RoCE v2** (RDMA over Converged Ethernet) | 100–400 Gbps | ~2–4 µs | Runs RDMA over standard Ethernet switches; requires lossless tuning (PFC / ECN) |
| **InfiniBand (HDR / NDR)** | 200 Gbps (HDR) / 400 Gbps (NDR) | **~1–1.5 µs** | Native credit-based lossless flow control; requires a Subnet Manager (`opensm`) |
| **HPE Slingshot / Omni-Path** | 100–400 Gbps | ~1–2 µs | Specialized HPC fabrics used on large national supercomputers |

### Key HPC networking concepts

- **HCA (Host Channel Adapter):** The InfiniBand equivalent of a NIC (e.g., NVIDIA/Mellanox ConnectX-6 / ConnectX-7).
- **Subnet Manager (`opensm`):** Mandatory fabric controller that assigns LIDs and builds deadlock-free routing tables (run primary + standby for HA).
- **Fat-tree topology:** Non-blocking (or 2:1 oversubscribed) leaf-spine switch layout so any pair of nodes can talk at full line rate simultaneously.
- **UCX / libfabric:** Middleware transport libraries used by Open MPI, MPICH, NCCL, and Dask/Ray to automatically pick the fastest hardware transport (shared memory inside a node, RDMA across nodes).
- **IPoIB (`ib0`):** Runs standard IP packets over InfiniBand for management/NFS, but MPI and Lustre use native **verbs / RDMA** directly—not IPoIB.

## Why it matters

- Multi-node strong scaling and distributed GPU training (AllReduce) are directly governed by interconnect latency and bisection bandwidth.
- Knowing basic InfiniBand diagnostic commands (`ibstat`, `iblinkinfo`, `ib_write_bw`) lets you verify whether jobs are actually using RDMA or silently falling back to slow TCP.

## Example or commands

### Inspecting InfiniBand hardware and link health

```bash
# Check HCA port state (must be State: Active, Physical state: LinkUp) and negotiated rate
ibstat

# Verify RDMA devices visible to user space (verbs / UCX)
ibv_devinfo

# Discover all switches, links, and degraded ports across the entire fabric (admin)
sudo iblinkinfo

# Check which transports UCX sees (look for rc_verbs / dc_mlx5 / cuda_ipc)
ucx_info -d | grep -E 'Transport:|Device:'
```

### Testing raw RDMA bandwidth and latency between two nodes (`perftest`)

```bash
# On node c01 (server)
ib_write_bw -d mlx5_0

# On node c02 (client)
ib_write_bw -d mlx5_0 c01

# Same for latency
# c01: ib_write_lat -d mlx5_0
# c02: ib_write_lat -d mlx5_0 c01
```

## Verification

Not yet tested on bare-metal InfiniBand hardware; `ibstat`, `ibv_devinfo`, `iblinkinfo`, `ucx_info`, and `ib_write_bw` are standard `infiniband-diags`, `rdma-core`, `ucx`, and `perftest` commands.

## Gotchas and follow-up

- **Locked memory (`ulimit -l`):** RDMA requires pinning memory pages so the HCA can DMA them. If `ulimit -l` is capped at 64 KB instead of `unlimited` (in `/etc/security/limits.conf` and Slurm's `PropagateResourceLimits`), MPI/RDMA jobs fail immediately with `Cannot register memory`.
- **Keep management traffic separate from fabric traffic:** Clusters normally have at least two networks: a 1/10GbE management/PXE network (`eth0`), an out-of-band IPMI/BMC network, and the InfiniBand/RoCE compute & storage fabric (`ib0` / `mlx5_0`).
- **Don't benchmark MPI using `ping` or `iperf3` on `ib0`:** Those test IPoIB (kernel TCP/IP stack), which is much slower than native RDMA verbs. Use `ib_write_bw` and `osu_bw`.
- [ ] On any cluster with InfiniBand or RoCE, run `ibstat` and `ucx_info -d` to see your active transports.
- [ ] Next note: [Central identity with LDAP](central-identity-with-ldap.md).

## Sources and related notes

- Linux RDMA (`rdma-core`) & OpenUCX docs: <https://openucx.readthedocs.io/>
- Related: [Benchmarks: HPL, HPCG, STREAM, and the OSU micro-benchmarks](../04-performance/benchmarks-hpl-hpcg-stream-osu.md), [Networking](../../networking/README.md)
