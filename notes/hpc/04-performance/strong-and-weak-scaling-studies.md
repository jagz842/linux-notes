# Strong and weak scaling studies

Added: 2027-01-01
Topic: hpc/04-performance
Status: to-review

[HPC roadmap](../README.md)

## When requesting 16 nodes made a job slower than 4 nodes

A user has a 6-hour simulation on 1 node and wants it finished before a deadline, so they immediately submit it on 16 nodes (`1,024` cores). Not only does it sit in the Slurm queue for three hours waiting for 16 nodes, it actually runs *slower* than on 4 nodes—burning 16× the core-hours for zero gain.

Without a **scaling study**, the user didn't know that their grid was too small for 16 nodes: beyond 4 nodes, MPI halo exchanges and `MPI_Allreduce` collectives took longer than the actual math on each core.

## What I learned

Before running large production campaigns (or requesting a big HPC allocation), you run a **scaling study** to find the sweet spot where adding more cores or nodes still delivers useful efficiency.

### Strong scaling vs. weak scaling

| Study type | What stays fixed | What scales with $P$ | Ideal behavior | Efficiency formula |
| --- | --- | --- | --- | --- |
| **Strong scaling** (Amdahl) | **Total problem size** $N$ | Number of cores/nodes $P$ | Runtime $T(P) = T(1) / P$ (halves every time $P$ doubles) | $E_{\text{strong}}(P) = \frac{T(1)}{P \cdot T(P)}$ |
| **Weak scaling** (Gustafson) | **Work per core/node** $N/P$ | Both $P$ and total problem size $N \propto P$ | Runtime $T(P) = T(1)$ (stays constant as $P$ grows) | $E_{\text{weak}}(P) = \frac{T(1)}{T(P)}$ |

### Interpreting scaling curves (where scaling breaks down)

| Observed pattern | Likely root cause |
| --- | --- |
| **Efficiency drops sharply from 1 core to 1 full node** | Shared memory-bandwidth saturation, NUMA remote access, or OpenMP lock/barrier contention |
| **Efficiency drops sharply from 1 node to 2 nodes** | Inter-node network latency/bandwidth (e.g., Ethernet instead of InfiniBand, or unoptimized halo exchanges) |
| **Runtime flattens or turns *upward* at high node counts** | Communication-to-computation ratio exceeded (too little local work per rank) or `O(log P)` collective latency dominates |
| **Super-linear speedup ($E > 100\%$)** | Dividing the problem across more nodes lets each rank's slice fit entirely inside L3 cache |
| **Weak scaling degrades steadily with $P$** | Global collectives (`MPI_Allreduce`), serial I/O to a single file, or load imbalance |

### Rule of thumb for production runs

Most HPC centers treat **70%–80% parallel efficiency** as the practical cutoff for production jobs. Below 50% efficiency, you are burning more than half of your allocation (and other users' queue time) on overhead.

## Why it matters

- Scaling studies prevent wasting core-hour allocations and long Slurm queue waits on oversized node requests.
- Funding agencies and national supercomputing centers (ACCESS, EuroHPC, Compute Canada) **require** a scaling plot as part of every compute allocation proposal.

## Example or commands

### Automated strong-scaling sweep script

Run the same fixed-size problem across powers of 2 (`1, 2, 4, 8, 16` ranks) and record wall time, speedup, and efficiency:

```bash
#!/bin/bash
# strong_scaling.sh — run inside an interactive allocation or batch script
set -euo pipefail

BIN="./mpi_solver"
ARGS="--grid 4096 --steps 200"

printf "%-6s %-12s %-10s %-12s\n" "Ranks" "Time(s)" "Speedup" "Efficiency(%)"
T1=""

for P in 1 2 4 8 16; do
    # Time only the steady-state compute command (repeat 3x in real studies and take median)
    T=$(/usr/bin/time -f "%e" mpirun -np "$P" "$BIN" $ARGS 2>&1 >/dev/null | tail -n 1)
    if [[ -z "$T1" ]]; then
        T1="$T"
    fi
    awk -v p="$P" -v t1="$T1" -v t="$T" \
        'BEGIN { sp = t1 / t; eff = (sp / p) * 100; printf "%-6d %-12.3f %-10.2f %-11.1f%%\n", p, t, sp, eff }'
done
```

### Example strong-scaling results table (illustrative)

| Nodes | Cores ($P$) | Wall time $T(P)$ | Speedup $S(P)$ | Efficiency $E(P)$ | Decision |
| --- | --- | --- | --- | --- | --- |
| 1 | 64 | 600 s | 1.00× | 100.0% | Baseline |
| 2 | 128 | 312 s | 1.92× | 96.2% | Excellent |
| 4 | 256 | 168 s | 3.57× | 89.3% | Good production choice |
| 8 | 512 | 102 s | 5.88× | 73.5% | Acceptable cutoff (~70%) |
| 16 | 1024 | 89 s | 6.74× | 42.1% | **Do not use** — communication bound |

## Verification

Not yet tested against a live multi-node solver; the `strong_scaling.sh` loop uses standard `/usr/bin/time` and `awk` arithmetic.

## Gotchas and follow-up

- **Time the solver loop, not initialization/I/O:** Separately log setup time, compute time, communication time, and output I/O time—otherwise a 10-second serial file read makes a 5-second compute kernel look like it doesn't scale.
- **Run at least 3 trials per point:** Network congestion or OS jitter can skew a single run; report the median (and min/max).
- **Use a realistic baseline:** If a problem doesn't fit in 1 core's RAM, start your strong-scaling baseline at **1 full node** ($P_0 = 1\text{ node}$) and measure $E(N) = \frac{T(1\text{ node})}{N \cdot T(N\text{ nodes})}$.
- [ ] Run a 1→2→4→8 core strong-scaling sweep on `omp_pi` or an MPI solver and plot Speedup vs. Cores.
- [ ] Next note: [Benchmarks: HPL, HPCG, STREAM, and the OSU micro-benchmarks](benchmarks-hpl-hpcg-stream-osu.md).

## Sources and related notes

- Related: [Amdahl's law and Gustafson's law](../01-foundations/amdahls-law-and-gustafsons-law.md), [Monitoring and accounting with `squeue`, `sacct`, and `seff`](../02-using-a-cluster/monitoring-and-accounting-squeue-sacct-seff.md), [Benchmarks: HPL, HPCG, STREAM, and the OSU micro-benchmarks](benchmarks-hpl-hpcg-stream-osu.md)
