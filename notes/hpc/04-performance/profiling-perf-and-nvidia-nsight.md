# Profiling with `perf` and NVIDIA Nsight

Added: 2027-01-01
Topic: hpc/04-performance
Status: to-review

[HPC roadmap](../README.md)

## When a developer optimized the wrong 2% of the code for a week

A team spends five days rewriting a matrix setup function in C++ with manual AVX intrinsics, cutting that function's runtime by 4×. When they re-run the full simulation, total wall time drops by only 1.5%.

A 60-second `perf record` profile immediately showed why: 78% of total runtime was spent inside an unvectorized neighbor-search loop—and 65% of its cycles were stalled waiting on L3 cache misses. Rule #1 of HPC optimization: **always profile before optimizing.**

## What I learned

Profiling identifies *where* time is spent (hotspots) and *why* the hardware is stalled (cache misses, branch mispredictions, PCIe transfers, MPI waits, or low GPU occupancy).

### Choosing the right profiler

| Tool | Target | What it shows best |
| --- | --- | --- |
| **`perf stat`** | Linux CPU (hardware counters) | High-level summary: IPC (instructions per cycle), cache miss rates, branch misses, page faults |
| **`perf record` / `perf report`** | Linux CPU (sampling profiler) | Function- and line-level CPU hotspots and call graphs (flame graphs) |
| **NVIDIA Nsight Systems (`nsys`)** | CPU + GPU + MPI system timeline | Big-picture timeline: host-device copies, kernel launch gaps, CPU bottlenecks, NCCL/MPI overlap |
| **NVIDIA Nsight Compute (`ncu`)** | Individual CUDA kernels | Deep GPU microarchitecture: roofline position, HBM bandwidth %, warp stall reasons, occupancy |

### Reading `perf stat` hardware counters

| Metric | Healthy sign (compute-heavy) | Warning sign |
| --- | --- | --- |
| **IPC** (`insn per cycle`) | `> 1.5 – 3.0+` | `< 0.5 – 0.8` usually means the CPU is stalled waiting on RAM (memory-bound) |
| **LLC-load-misses** | Low (`< 5%`) | High (`> 20%`) indicates poor spatial/temporal locality or pointer chasing |
| **branch-misses** | Low (`< 1–2%`) | High (`> 5%`) indicates unpredictable `if` branches inside hot loops |
| **context-switches / cpu-migrations** | Very low | High values indicate oversubscription or missing CPU binding |

### Nsight workflow: `nsys` first, `ncu` second

1. **Start with `nsys profile` (Nsight Systems):** Look at the timeline. Are there huge white gaps between CUDA kernels (CPU bottleneck or too many small launches)? Are `cudaMemcpy` calls serializing execution? Fix system-level gaps first.
2. **Zoom in with `ncu` (Nsight Compute):** Once a single slow kernel dominates the timeline, profile *only* that kernel (`--kernel-name` and `--launch-count`) to check whether it is memory-bandwidth-bound or compute-bound on the GPU roofline.

## Why it matters

- Guessing where bottlenecks live wastes days; sampling profilers (`perf`, `nsys`) add only 1%–5% overhead and point straight to the true hotspot.
- Always compile with `-O3 -g` (optimized code **with** debug symbols) so profilers show real production timing mapped to readable function names and source lines.

## Example or commands

### CPU profiling with `perf`

```bash
# 1. Quick hardware counter summary (IPC, cache misses, migrations)
perf stat -e cycles,instructions,cache-references,cache-misses,LLC-load-misses,branch-misses,cpu-migrations ./my_solver

# 2. Sample call graphs at 999 Hz (compile binary with -O3 -g -fno-omit-frame-pointer)
perf record -F 999 -g -- ./my_solver

# 3. View interactive hotspot breakdown in the terminal
perf report --stdio | head -n 40
```

### GPU timeline and kernel profiling with Nsight CLI (headless on a cluster)

```bash
# System-wide CPU + GPU + CUDA API timeline (produces report.nsys-rep to open locally in Nsight GUI)
nsys profile --stats=true -o report ./vec_add

# Deep kernel analysis on a single CUDA kernel (limit launch count to keep overhead low)
ncu --set full --kernel-name vec_add --launch-count 3 -o kernel_report ./vec_add
```

You can copy `.nsys-rep` and `.ncu-rep` files back to your laptop with `rsync` and inspect them interactively in the free Nsight Systems / Nsight Compute desktop GUIs.

## Verification

Not yet tested on a GPU cluster node; `perf stat`/`perf record`, `nsys profile`, and `ncu` flags follow current Linux `perf` and NVIDIA Nsight documentation.

## Gotchas and follow-up

- **`perf_event_paranoid` on shared clusters:** Many clusters set `/proc/sys/kernel/perf_event_paranoid` to `2` or `3`, which blocks hardware counter profiling for unprivileged users. Check with `cat /proc/sys/kernel/perf_event_paranoid` (value `<= 1` allows user-space CPU events) or ask admins about cluster-approved profilers (Score-P, Scalasca, VTune, HPCToolkit).
- **Never run `ncu --set full` on a whole training epoch:** Nsight Compute replays every kernel launch dozens of times to collect all hardware counters, which can slow execution by 50×–200×. Always filter with `--kernel-name` and `--launch-count`.
- **Profile representative workloads, not tiny toy inputs:** Startup and I/O dominate a 2-second test run and hide the real steady-state compute bottleneck.
- [ ] Run `perf stat` and `perf record` on the `saxpy` or `omp_pi` binary from Level 3 and inspect the IPC and top functions.
- [ ] Next note: [Strong and weak scaling studies](strong-and-weak-scaling-studies.md).

## Sources and related notes

- Linux `perf` wiki: <https://perf.wiki.kernel.org/>
- NVIDIA Nsight Systems & Compute docs: <https://docs.nvidia.com/nsight-systems/>
- Related: [Measuring performance: FLOPS, bandwidth, latency, and the Top500 list](../01-foundations/measuring-performance-flops-bandwidth-latency.md), [Compilers and optimization flags for HPC](../03-parallel-programming/compilers-and-optimization-flags.md)
