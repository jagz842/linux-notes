# Measuring performance: FLOPS, bandwidth, latency, and the Top500 list

Added: 2027-01-01
Topic: hpc/01-foundations
Status: to-review

[HPC roadmap](../README.md)

## When a "10× faster" node only runs 1.4× faster

A lab upgrades from an older server cluster to new nodes with twice the cores and wider AVX-512 vector units, giving nearly 4× the theoretical peak GFLOPS per node. When they run their sparse-matrix fluid solver, runtime improves by only 1.4×.

Nothing was misconfigured. The solver spent most of its time waiting for numbers to arrive from RAM, not waiting for the CPU to multiply them. Peak FLOPS only matters when your code can keep the arithmetic units fed.

## What I learned

HPC performance is governed by three fundamental metrics: **compute throughput (FLOPS)**, **bandwidth**, and **latency**. Which one bottlenecks your job depends on the algorithm.

### The three core metrics

| Metric | What it measures | Typical unit | What it limits |
| --- | --- | --- | --- |
| **FLOPS** | Floating-point operations per second (usually 64-bit double precision, `FP64`, in traditional HPC; `FP16`/`BF16`/`FP8` in AI) | GFLOPS, TFLOPS, PFLOPS, EFLOPS | Compute-bound math (dense matrix multiply, FFTs, deep learning) |
| **Bandwidth** | Sustained rate of data movement (RAM to CPU, node to node, or disk to node) | GB/s, TB/s | Memory-bound or I/O-bound workloads (sparse matrices, stencil codes, streaming analytics) |
| **Latency** | Time for a single operation or small message to complete from start to finish | ns (RAM/cache), µs (InfiniBand/MPI), ms (disk/WAN) | Fine-grained synchronization, many small MPI messages, pointer chasing |

### Metric prefixes you will see in HPC

| Prefix | Value | Example scale |
| --- | --- | --- |
| **Giga (G)** | $10^9$ | Single modern CPU core (~50–150 GFLOPS FP64) |
| **Tera (T)** | $10^{12}$ | Single high-end CPU node or GPU (1–60+ TFLOPS FP64) |
| **Peta (P)** | $10^{15}$ | University or national cluster (1–100 PFLOPS) |
| **Exa (E)** | $10^{18}$ | Top national supercomputers (>1 EFLOPS, e.g., Frontier, El Capitan, Aurora) |

### Theoretical peak FLOPS of a CPU

A CPU's theoretical peak double-precision (`FP64`) FLOPS is:

$$\text{Peak FLOPS} = \text{cores} \times \text{clock (Hz)} \times \text{FMA units per core} \times \text{vector width (FP64 lanes)} \times 2\text{ (ops per FMA)}$$

- **FMA (Fused Multiply-Add)** performs `a * b + c` in one instruction, counting as **2** floating-point operations.
- **Vector width (SIMD)** for 64-bit floats: AVX2 (256-bit) holds **4** `FP64` values; AVX-512 (512-bit) holds **8** `FP64` values.
- Real sustained performance is always lower than theoretical peak because of turbo-frequency throttling under AVX-512, memory stalls, and branches.

### The Roofline model: compute-bound vs. memory-bound

**Arithmetic intensity (operational intensity)** is the ratio of floating-point work to bytes moved from main memory:

$$\text{Arithmetic Intensity} = \frac{\text{FLOPs performed}}{\text{Bytes transferred from RAM}} \quad \left[\frac{\text{FLOP}}{\text{Byte}}\right]$$

The **Roofline model** plots achievable performance against arithmetic intensity:

$$\text{Attainable FLOPS} \le \min\big(\text{Peak FLOPS},\; \text{Memory Bandwidth} \times \text{Arithmetic Intensity}\big)$$

| Workload type | Arithmetic intensity | Bottleneck | What speeds it up |
| --- | --- | --- | --- |
| **Memory-bound** (e.g., vector addition `c[i] = a[i] + b[i]`, sparse matrix-vector multiply) | Low (~0.1–2 FLOP/byte) | Memory bandwidth | Better cache reuse (blocking/tiling), lower precision, faster RAM/HBM, more memory channels |
| **Compute-bound** (e.g., dense matrix multiply `DGEMM`, large convolutions) | High (>10–50 FLOP/byte) | Peak FLOPS | SIMD vectorization, FMA instructions, more cores, GPUs |

### The Top500 list and what it actually measures

The **Top500** list (published twice a year, in June and November) ranks the 500 fastest supercomputers in the world using the **HPL (High-Performance Linpack)** benchmark.

| Benchmark | What it solves | Bottleneck tested | Why it exists |
| --- | --- | --- | --- |
| **HPL (Top500)** | Dense system of linear equations ($Ax = b$) in FP64 | Peak compute (dense matrix math) | Historical standard since 1993; reports **Rmax** (achieved) vs. **Rpeak** (theoretical) |
| **HPCG** | Sparse conjugate gradient solver | Memory bandwidth and network latency | Complements HPL; reflects real-world PDE/engineering codes that often get only 1–5% of Rpeak |
| **Green500** | Same HPL run divided by power draw | Energy efficiency (GFLOPS/watt) | Tracks power limits of modern clusters |
| **IO500** | Parallel filesystem throughput and metadata ops | Storage bandwidth and metadata latency | Measures whether storage can keep compute nodes fed |

## Why it matters

- Reading a cluster's spec sheet requires looking past peak TFLOPS: check **memory bandwidth per node**, **interconnect bandwidth and latency**, and **HPCG efficiency** for your workload class.
- Knowing whether your code is compute-bound or memory-bound tells you whether to invest in compiler vectorization or data-layout/cache blocking.
- Understanding **Rmax vs. Rpeak** keeps expectations realistic—even HPL on a well-tuned cluster typically reaches 60–85% of Rpeak, while real sparse codes run much lower.

## Example or commands

Calculate the theoretical FP64 peak GFLOPS and the Roofline ridge point (the arithmetic intensity where a CPU transitions from memory-bound to compute-bound) for a workstation or compute node:

```bash
python3 - <<'EOF'
# Example: 18-core Intel Cascade Lake-X (i9-10980XE) at 3.0 GHz base clock
# 2 AVX-512 FMA units/core, 8 FP64 lanes per 512-bit register, 2 ops per FMA
cores = 18
clock_ghz = 3.0
fma_units = 2
fp64_lanes = 8
ops_per_fma = 2

peak_gflops = cores * clock_ghz * fma_units * fp64_lanes * ops_per_fma
# Quad-channel DDR4-2933 theoretical peak bandwidth: ~93.9 GB/s
mem_bw_gbs = 93.9
ridge_point = peak_gflops / mem_bw_gbs

print(f"Theoretical FP64 peak: {peak_gflops:.1f} GFLOPS ({peak_gflops/1000:.2f} TFLOPS)")
print(f"Roofline ridge point:  {ridge_point:.1f} FLOP/byte")
EOF
```

Expected output:

```text
Theoretical FP64 peak: 1728.0 GFLOPS (1.73 TFLOPS)
Roofline ridge point:  18.4 FLOP/byte
```

A ridge point of **18.4 FLOP/byte** means any kernel doing fewer than ~18 floating-point operations per byte fetched from RAM cannot reach peak CPU compute—it is memory-bandwidth bound.

## Verification

Arithmetic and Roofline formulas follow Williams, Waterman, and Patterson (2009) and standard x86 AVX-512 throughput definitions. The Python calculation matches the hardware specs of the local Intel Core i9-10980XE (`lscpu` shows 18 cores, 3.00 GHz base, `avx512f`, `fma`). Actual sustained GFLOPS and RAM bandwidth should be measured with STREAM and HPL in Level 4.

## Gotchas and follow-up

- **Marketing FLOPS vs. FP64 FLOPS:** GPU spec sheets often headline sparse FP8 or FP16 Tensor Core TFLOPS. Scientific simulations requiring 64-bit accuracy (`FP64`) run at a much smaller fraction of that number.
- **Bytes vs. bits:** Network specs use **bits** per second (e.g., 200 Gb/s HDR InfiniBand $\approx$ 25 GB/s raw), while memory and storage use **bytes** per second (GB/s). Always divide Gb/s by 8 (and account for protocol overhead) before comparing.
- **AVX-512 frequency downclocking:** Many Intel CPUs lower their clock speed when executing heavy AVX-512 instructions across all cores, so real peak FLOPS uses the all-core AVX-512 turbo frequency rather than single-core max turbo.
- [ ] Look up the current #1 system on [top500.org](https://www.top500.org/) and compare its HPL Rmax against its HPCG score.
- [ ] Next: [CPU architecture for HPC: cores, sockets, caches, SIMD, and NUMA](cpu-architecture-for-hpc.md).

## Sources and related notes

- Top500 list: <https://www.top500.org/>
- HPCG benchmark: <https://www.hpcg-benchmark.org/>
- Williams, Waterman, Patterson, *Roofline: An Insightful Visual Performance Model for Multicore Architectures* (CACM, 2009)
- Related: [Amdahl's law and Gustafson's law](amdahls-law-and-gustafsons-law.md), [CPU architecture for HPC](cpu-architecture-for-hpc.md)
