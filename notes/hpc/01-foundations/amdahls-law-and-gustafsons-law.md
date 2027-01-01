# Amdahl's law and Gustafson's law

Added: 2027-01-01
Topic: hpc/01-foundations
Status: to-review

[HPC roadmap](../README.md)

## Why 64 cores only ran 8 times faster

A team profiles a finite-element solver and sees that 90% of its runtime is spent in a parallelizable matrix assembly and solve loop. They move the job from 1 core to 64 cores expecting close to a 64× speedup. Instead, the wall-clock time drops by less than 9×, and going to 128 cores barely changes anything.

The remaining 10%—reading the mesh file, partitioning it, and writing checkpoints—still ran on one core. Even if the parallel 90% became instantaneous, the serial 10% puts a hard ceiling of 10× on the speedup.

## What I learned

Two laws explain what happens when you add processors to a workload: **Amdahl's law** (fixed problem size) and **Gustafson's law** (scaled problem size). They are not contradictory; they answer different questions.

### Amdahl's law (fixed problem size / strong scaling)

If a fraction $p$ of a program's runtime can run in parallel across $N$ processors, and the remaining serial fraction $s = 1 - p$ cannot, the maximum speedup $S(N)$ for the **same problem size** is:

$$S_{\text{Amdahl}}(N) = \frac{1}{(1 - p) + \frac{p}{N}} = \frac{1}{s + \frac{1 - s}{N}}$$

As $N \to \infty$, speedup is bounded by $\frac{1}{s}$.

| Serial fraction ($s$) | Parallel fraction ($p$) | Speedup at $N=4$ | Speedup at $N=16$ | Speedup at $N=64$ | Speedup at $N=1024$ | Theoretical limit ($N \to \infty$) |
| --- | --- | --- | --- | --- | --- | --- |
| 25% (`0.25`) | 75% (`0.75`) | 2.29× | 3.37× | 3.82× | 3.99× | 4× |
| 10% (`0.10`) | 90% (`0.90`) | 3.08× | 6.40× | 8.77× | 9.91× | 10× |
| 5% (`0.05`) | 95% (`0.95`) | 3.48× | 9.14× | 15.42× | 19.64× | 20× |
| 1% (`0.01`) | 99% (`0.99`) | 3.88× | 13.91× | 39.26× | 91.18× | 100× |
| 0.1% (`0.001`) | 99.9% (`0.999`) | 3.99× | 15.76× | 60.21× | 506.19× | 1000× |

### Gustafson's law (fixed wall-clock time / weak scaling)

In practice, scientists rarely buy a 10,000-core cluster to run the exact same tiny problem in 0.1 seconds. Instead, they increase the resolution, mesh size, or number of particles so the job still runs in the same time budget (for example, 4 hours) while solving a much larger problem.

If $s$ is the fraction of runtime spent in the serial part **on the parallel run** (holding wall-clock time fixed while scaling the parallel work proportionally to $N$), the scaled speedup is:

$$S_{\text{Gustafson}}(N) = s + N(1 - s) = N - s(N - 1)$$

| Serial fraction on parallel run ($s$) | Scaled speedup at $N=4$ | Scaled speedup at $N=16$ | Scaled speedup at $N=64$ | Scaled speedup at $N=1024$ |
| --- | --- | --- | --- | --- |
| 10% (`0.10`) | 3.70× | 14.50× | 57.70× | 921.70× |
| 5% (`0.05`) | 3.85× | 15.25× | 60.85× | 972.85× |
| 1% (`0.01`) | 3.97× | 15.85× | 63.37× | 1013.77× |

### Side-by-side comparison

| Dimension | Amdahl's law | Gustafson's law |
| --- | --- | --- |
| What stays fixed | Total problem size | Total wall-clock time (work per processor) |
| Matching HPC study | **Strong scaling** (same dataset, more cores) | **Weak scaling** (dataset grows with core count) |
| Question answered | "How much faster can I finish this exact job?" | "How much bigger a problem can I solve in the same time?" |
| Key takeaway | Small serial bottlenecks cap speedup hard | Parallel clusters excel when problem size grows with core count |

### Parallel efficiency

Speedup alone hides wasted cores. **Parallel efficiency** measures how well you used the allocation:

$$E(N) = \frac{S(N)}{N} = \frac{T_1}{N \cdot T_N}$$

An efficiency of `0.80` (80%) means 80% of the billed core-hours went to useful work and 20% went to serial code, communication, or idle waiting. Many HPC centers ask users to stop adding nodes once efficiency drops below 50–70%.

## Why it matters

- **Choosing core counts:** Requesting 64 cores when 16 cores gives 85% of the speedup wastes allocation and increases queue wait time.
- **Prioritizing optimization:** Before tuning a parallel kernel by 10%, profile the serial I/O, startup, and post-processing stages. Cutting a 5% serial bottleneck in half can double your maximum scalable core count.
- **Justifying cluster purchases:** Amdahl's law makes massive clusters look pointless for fixed small jobs; Gustafson's law explains why exascale machines are built for higher-resolution science.

## Example or commands

Compute Amdahl's speedup, parallel efficiency, and Gustafson's scaled speedup for any serial fraction with a short Python one-liner:

```bash
python3 - <<'EOF'
for s in (0.10, 0.05, 0.01):
    print(f"Serial fraction s={s:.0%}:")
    for n in (4, 16, 64, 256):
        amdahl = 1.0 / (s + (1.0 - s) / n)
        eff = amdahl / n
        gustafson = s + n * (1.0 - s)
        print(f"  N={n:3d} | Amdahl={amdahl:6.2f}x (eff {eff:5.1%}) | Gustafson={gustafson:6.2f}x")
EOF
```

### Real-world ceiling: overhead is not zero

Both formulas are **optimistic upper bounds**. Neither includes communication time, synchronization barriers, load imbalance, or memory bandwidth contention. In real parallel programs, adding too many cores eventually makes the job **slower** (negative scaling) because communication outweighs computation.

## Verification

The formulas and table values follow Amdahl (1967) and Gustafson (1988). Run the Python snippet above to verify the numbers for your own workload's measured serial fraction.

## Gotchas and follow-up

- **Super-linear speedup ($S(N) > N$):** Occasionally a strong-scaling test runs *more* than $N$ times faster on $N$ nodes. This is usually a **cache effect**: splitting the dataset across $N$ nodes lets each slice fit inside fast L2/L3 cache instead of spilling to RAM or disk.
- **Hidden serial phases:** File staging, Python imports across a shared NFS filesystem, and single-rank checkpoint writes all count toward $s$.
- [ ] Time a real workload on 1, 2, 4, and 8 cores, calculate $S(N)$ and $E(N)$, and estimate its effective serial fraction $s$.
- [ ] Next: [Measuring performance: FLOPS, bandwidth, latency, and the Top500 list](measuring-performance-flops-bandwidth-latency.md).

## Sources and related notes

- Gene M. Amdahl, *Validity of the Single Processor Approach to Achieving Large Scale Computing Capabilities* (AFIPS 1967)
- John L. Gustafson, *Reevaluating Amdahl's Law* (Communications of the ACM, 1988)
- Related: [Types of parallelism](types-of-parallelism.md), [Measuring performance: FLOPS, bandwidth, latency, and the Top500 list](measuring-performance-flops-bandwidth-latency.md)
