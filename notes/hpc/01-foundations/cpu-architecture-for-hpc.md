# CPU architecture for HPC: cores, sockets, caches, SIMD, and NUMA

Added: 2027-01-01
Topic: hpc/01-foundations
Status: to-review

[HPC roadmap](../README.md)

## Why the same job ran 35% slower on half a node

A user runs a memory-intensive OpenMP simulation using 32 threads on a 64-core dual-socket compute node. On Monday it finishes in 22 minutes. On Tuesday, with the exact same input, it takes 30 minutes.

The difference was placement. On Monday, the threads happened to stay on Socket 0 with their data in Socket 0's RAM. On Tuesday, the OS migrated threads across both sockets while most of the memory stayed on Socket 0, forcing half the threads to cross the inter-socket link on every cache miss. Understanding how a compute node's CPUs and memory are wired explains why placement matters so much in HPC.

## What I learned

A modern HPC compute node is not a flat pool of identical cores connected to one uniform block of RAM. It is a hierarchy of **sockets**, **NUMA domains**, **cores**, **hardware threads**, **caches**, and **vector units**.

### Hardware hierarchy from node down to instruction

| Layer | What it is | Typical HPC compute node | Why it matters for performance |
| --- | --- | --- | --- |
| **Socket** | A physical CPU package plugged into the motherboard | 1–2 sockets (sometimes 4 on bigmem nodes) | Each socket has its own memory controllers; crossing sockets adds latency and lowers bandwidth |
| **NUMA node (domain)** | A group of cores plus the RAM directly attached to them | 1 per socket, or 2–8 per socket on chiplet CPUs (e.g., AMD EPYC NPS4) | Accessing **local** RAM is fast; accessing **remote** RAM on another NUMA node is slower |
| **Core** | An independent physical execution engine | 16–192 cores per socket | True parallel compute capacity; request physical cores for heavy FP math |
| **Hardware thread (SMT / Hyper-Threading)** | Logical CPUs sharing one physical core's execution units | 1 or 2 threads per core | Helps hide latency in I/O or mixed workloads; often disabled or ignored for dense HPC compute |
| **L1 / L2 / L3 cache** | Fast SRAM close to the core holding recently used 64-byte **cache lines** | L1: 32–64 KiB/core; L2: 512 KiB–2 MiB/core; L3: 24–384+ MiB shared | Reading L1 takes ~1 ns vs. ~60–100 ns for RAM; memory access order (stride-1 vs. random) can change runtime by 10× |
| **SIMD / Vector units** | Wide registers that apply one instruction to multiple numbers at once | AVX2 (256-bit, 4× FP64), AVX-512 (512-bit, 8× FP64), ARM SVE | Unvectorized scalar code leaves up to 87.5% of AVX-512 floating-point throughput unused |

### Cache hierarchy and locality

CPUs never fetch a single 8-byte `double` from RAM; they fetch an entire **64-byte cache line** (8 `double`s at once).

- **Spatial locality:** Accessing consecutive array elements (`a[i]`, `a[i+1]`, ...) uses all 8 values in the cache line and lets the hardware prefetcher stream data ahead of time.
- **Temporal locality:** Reusing data while it is still in L1/L2 cache (for example, via loop tiling/blocking) avoids repeated trips to RAM.
- **Row-major vs. column-major:** C/C++/Python (NumPy default) store 2D arrays row by row; Fortran stores them column by column. Looping in the wrong order jumps across memory and causes a cache miss on every element.

### NUMA (Non-Uniform Memory Access)

On a multi-socket server (or a chiplet CPU split into multiple NUMA domains), Linux uses a **first-touch policy**: a memory page is allocated on the NUMA node of the thread that *first writes* to it—not the thread that called `malloc()`.

If thread 0 initializes a large array serially and then 64 OpenMP threads read it, **100% of the array lands on NUMA node 0**, starving the other NUMA nodes of bandwidth. Initializing arrays in parallel (in the same loop pattern used during computation) spreads pages across all NUMA nodes.

## Why it matters

- Reading `lscpu` and `numactl --hardware` is the first step to understanding any new cluster node before choosing `--cpus-per-task`, `--ntasks-per-node`, or thread-binding flags.
- Confusing **logical CPUs** (threads) with **physical cores** leads to oversubscribing floating-point units.
- Pinning processes and threads to cores/NUMA nodes (covered in Level 4) eliminates run-to-run jitter like the Monday/Tuesday example.

## Example or commands

### Level 1 project: inspecting a machine's CPU, memory, and NUMA layout

Run these three commands on any Linux host:

```bash
lscpu
numactl --hardware
free -h
```

#### Worked example: single-socket workstation (tested on Ubuntu 24.04.5 LTS)

Key lines from `lscpu`:

```text
Architecture:                x86_64
CPU(s):                      36
  On-line CPU(s) list:       0-35
Model name:                  Intel(R) Core(TM) i9-10980XE CPU @ 3.00GHz
  Thread(s) per core:        2
  Core(s) per socket:        18
  Socket(s):                 1
  CPU max MHz:               4800.0000
  CPU min MHz:               1200.0000
Flags:                       ... fma ... avx ... avx2 ... avx512f avx512dq avx512cd avx512bw avx512vl ...
Caches (sum of all):
  L1d:                       576 KiB (18 instances)
  L1i:                       576 KiB (18 instances)
  L2:                        18 MiB (18 instances)
  L3:                        24.8 MiB (1 instance)
NUMA:
  NUMA node(s):              1
  NUMA node0 CPU(s):         0-35
```

Output from `numactl --hardware`:

```text
available: 1 nodes (0)
node 0 cpus: 0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35
node 0 size: 63973 MB
node 0 free: 3511 MB
node distances:
node   0
  0:  10
```

Output from `free -h`:

```text
               total        used        free      shared  buff/cache   available
Mem:            62Gi        14Gi       3.4Gi       276Mi        45Gi        47Gi
Swap:          8.0Gi       432Ki       8.0Gi
```

#### How to read and summarize this like cluster documentation

| Field | Observed value | How to interpret it |
| --- | --- | --- |
| Physical cores | `18` (`1 socket × 18 cores`) | True compute capacity for dense FP64 jobs |
| Logical CPUs | `36` (`2 threads per core`) | SMT/Hyper-Threading is enabled; Linux numbers them `0–35` |
| SIMD flags | `avx2`, `avx512f`, `fma` | Supports 256-bit AVX2 and 512-bit AVX-512 fused multiply-add |
| Caches | 32 KiB L1d + 32 KiB L1i per core, 1 MiB L2 per core, 24.8 MiB shared L3 | `lscpu` shows the sum across instances (`576 KiB / 18 = 32 KiB`) |
| Memory | 62 GiB usable RAM (~3.4 GiB/core) | Look at `available` (47 GiB), not `free` (3.4 GiB); Linux uses free RAM for disk cache (`buff/cache`) |
| NUMA topology | 1 NUMA node (distance `10`) | Single-socket machine—all cores have uniform distance to all 62 GiB of RAM |

**Cluster-doc summary of this machine:** *1-socket Intel Core i9-10980XE node (18 physical cores / 36 hardware threads, 3.0 GHz base / 4.8 GHz max turbo, AVX-512 + FMA), 62 GiB RAM (3.4 GiB per physical core), 1 NUMA domain, 24.8 MiB shared L3 cache.*

#### What a dual-socket cluster node looks like in `numactl --hardware` (illustrative)

```text
available: 2 nodes (0-1)
node 0 cpus: 0-31
node 0 size: 128812 MB
node 1 cpus: 32-63
node 1 size: 128940 MB
node distances:
node   0   1
  0:  10  21
  1:  21  10
```

| Distance value | Meaning |
| --- | --- |
| `10` | Local memory access (same NUMA node; baseline cost) |
| `21` | Remote memory access (~2.1× relative latency penalty across the inter-socket link) |

## Verification

Tested `lscpu`, `numactl --hardware`, and `free -h` on Ubuntu 24.04.5 LTS (`x86_64`, Intel Core i9-10980XE, 62 GiB RAM). The dual-socket `numactl` snippet is illustrative to show a non-trivial NUMA distance matrix.

## Gotchas and follow-up

- **`free` vs. `available`:** In `free -h`, a small `free` column does **not** mean the node is out of memory. Linux aggressively caches files in `buff/cache` and reclaims it immediately when a job needs RAM. Always check `available`.
- **Cache sizes in `lscpu`:** Recent `util-linux` versions display the **sum** across all instances (e.g., `L1d: 576 KiB (18 instances)`), not the per-core size. Divide by the instance count to get the per-core cache.
- **Logical CPU numbering varies:** On some systems, sibling hyperthreads on Core 0 are `(0, 1)`; on others, they are `(0, 18)`. Check with `lscpu -e` or `lstopo` (`hwloc`) before hardcoding CPU lists.
- [ ] Run `lscpu -e` (and `lstopo-no-graphics` if `hwloc` is installed) to see which logical CPUs share a physical core.
- [ ] Level 1 complete! Next: [Connecting to a login node and transferring data](../02-using-a-cluster/connecting-and-transferring-data.md).

## Sources and related notes

- `lscpu(1)` and `numactl(8)` man pages
- Ulrich Drepper, *What Every Programmer Should Know About Memory*: <https://people.freebsd.org/~lstewart/articles/cpumemory.pdf>
- OpenMPI `hwloc` (Portable Hardware Locality): <https://www.open-mpi.org/projects/hwloc/>
- Related: [Measuring performance: FLOPS, bandwidth, latency, and the Top500 list](measuring-performance-flops-bandwidth-latency.md), [Anatomy of an HPC cluster](anatomy-of-an-hpc-cluster.md)
