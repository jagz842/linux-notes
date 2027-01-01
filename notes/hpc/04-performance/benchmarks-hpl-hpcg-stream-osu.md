# Benchmarks: HPL, HPCG, STREAM, and the OSU micro-benchmarks

Added: 2027-01-01
Topic: hpc/04-performance
Status: to-review

[HPC roadmap](../README.md)

## When a "100 Gbps" cluster delivered only 9 Gbps on MPI tests

After a cluster upgrade, a user reports that multi-node MPI jobs are 4× slower than expected. Everything in `sinfo` looks healthy. The admin runs the **OSU Micro-Benchmarks** (`osu_bw` and `osu_latency`) between two compute nodes: instead of ~24 GB/s and ~1.5 µs over InfiniBand HDR, the test reports 1.1 GB/s and 45 µs.

MPI was silently falling back to TCP over the 10 GbE management network because the UCX transport library couldn't open the InfiniBand device. Running standard micro-benchmarks exposed the exact subsystem at fault in two minutes.

## What I learned

Standard HPC benchmarks isolate individual hardware ceilings—compute, memory bandwidth, sparse solvers, and interconnect—so you can verify a cluster is healthy and build a real **Roofline model** for your nodes.

### The four core HPC benchmarks

| Benchmark | What it measures | Key metric | Typical healthy ballpark (modern dual-socket node) |
| --- | --- | --- | --- |
| **HPL** (High-Performance Linpack) | Dense matrix factorization ($Ax=b$, FP64) — ranks the Top500 | TFLOP/s (compute ceiling) | 70%–90% of theoretical peak FP64 FLOPS |
| **HPCG** (High-Performance Conjugate Gradients) | Sparse matrix-vector multiply & stencil patterns (realistic scientific codes) | GFLOP/s | Often only **1%–5%** of HPL because it is memory-bandwidth-bound |
| **STREAM** | Sustainable main memory bandwidth (Copy, Scale, Add, Triad) | GB/s (RAM ceiling) | 75%–90% of theoretical DDR4/DDR5 channel bandwidth |
| **OSU Micro-Benchmarks (OMB)** | Point-to-point & collective MPI latency and bandwidth (`osu_latency`, `osu_bw`, `osu_allreduce`) | µs (small msg) and GB/s (large msg) | InfiniBand: ~1–2 µs, 12–48 GB/s; 10GbE TCP: ~25–50 µs, ~1.1 GB/s |

### Why STREAM + HPL = Your Node's Roofline

- **HPL** gives you the horizontal ceiling of the Roofline chart (peak sustained FLOP/s).
- **STREAM Triad** gives you the sloped memory-bandwidth ceiling (sustained GB/s).
- Dividing HPL FLOP/s by STREAM GB/s gives the **machine balance** (ridge point in FLOP/byte). Any kernel with lower arithmetic intensity than that ridge point is strictly **memory-bound**.

## Why it matters

- Admins run HPL, STREAM, and OSU during **cluster acceptance testing** and after BIOS, kernel, or fabric upgrades to catch regressions (bad DIMMs, thermal throttling, broken RDMA).
- Users run STREAM and OSU to confirm their Slurm binding and MPI fabric flags actually achieve full hardware speed before debugging application code.

## Example or commands

### Running the STREAM memory-bandwidth benchmark (single node)

```bash
# Download the official single-file C benchmark
curl -sLO https://www.cs.virginia.edu/stream/FTP/Code/stream.c

# Compile with a large array (>4x L3 cache so it measures RAM, not cache)
gcc -O3 -march=native -fopenmp -DSTREAM_ARRAY_SIZE=80000000 -DNTIMES=20 stream.c -o stream

# Run across all physical cores with spread binding
OMP_NUM_THREADS=$(nproc --all) OMP_PROC_BIND=spread OMP_PLACES=cores ./stream
```

Look at the **Triad** line (`a[i] = b[i] + scalar * c[i]`) in MB/s—that is your node's real-world sustainable memory bandwidth.

### Running OSU point-to-point latency and bandwidth across 2 nodes

```bash
# Inside a 2-node Slurm allocation (1 rank per node)
srun --nodes=2 --ntasks=2 --ntasks-per-node=1 ./osu_latency
srun --nodes=2 --ntasks=2 --ntasks-per-node=1 ./osu_bw
```

### Level 4 project: measure strong scaling of an MPI program and explain where it stops improving

To complete Level 4 hands-on before moving to Cluster Administration:
1. Run `STREAM` on your host or VM to measure its baseline memory bandwidth (GB/s).
2. Run a compute- or memory-bound MPI program (e.g., a 2D Jacobi stencil or parallel $\pi$/matrix workload) at `1, 2, 4, 8` ranks across your VMs (or cores) with explicit `--cpu-bind=cores`, repeating each run 3 times.
3. Build a Markdown table recording `Ranks`, `Median Time`, `Speedup`, and `Parallel Efficiency (%)`.
4. Run `perf stat` on the 1-rank and max-rank runs to measure IPC and cache misses, and write a short paragraph explaining **why** efficiency dropped (e.g., memory bandwidth saturation, VM network latency, or too little work per rank).

## Verification

Not yet executed on a cluster; `stream.c` compilation flags (`-DSTREAM_ARRAY_SIZE`, `-fopenmp`) and `osu_latency`/`osu_bw` invocations follow upstream STREAM and OSU Micro-Benchmarks documentation.

## Gotchas and follow-up

- **Make `STREAM_ARRAY_SIZE` at least 4× the total L3 cache:** If the three arrays fit in L3 cache, STREAM reports inflated cache bandwidth instead of DRAM bandwidth.
- **HPL tuning (`HPL.dat`) is sensitive to block size `NB` and process grid `P × Q`:** A poorly configured `HPL.dat` can score half of what the hardware can deliver.
- **For GPU-to-GPU interconnect benchmarking**, use **NCCL Tests** (`all_reduce_perf`) alongside CUDA-aware OSU benchmarks to verify NVLink and GPUDirect RDMA.
- [ ] Compile and run `stream.c` on your machine and compare the Triad GB/s against your CPU's rated memory bandwidth.
- [ ] Complete the Level 4 strong-scaling project.
- [ ] Level 4 complete! Next: [Level 5: Cluster administration](../README.md#level-5-cluster-administration).

## Sources and related notes

- STREAM Benchmark: <https://www.cs.virginia.edu/stream/>
- OSU Micro-Benchmarks: <https://mvapich.cse.ohio-state.edu/benchmarks/>
- Related: [Measuring performance: FLOPS, bandwidth, latency, and the Top500 list](../01-foundations/measuring-performance-flops-bandwidth-latency.md), [Strong and weak scaling studies](strong-and-weak-scaling-studies.md)
