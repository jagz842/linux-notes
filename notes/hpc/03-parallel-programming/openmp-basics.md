# OpenMP basics

Added: 2027-01-01
Topic: hpc/03-parallel-programming
Status: to-review

[HPC roadmap](../README.md)

## When adding one `#pragma` made a sum return a different answer every run

A student parallelizes a numerical integration loop in C by placing `#pragma omp parallel for` directly above `for (int i = 0; i < N; i++) sum += f(x);`. The program runs 8× faster—and prints a slightly different, wrong value of `sum` on every execution.

All 8 threads were reading, incrementing, and writing the same shared variable `sum` simultaneously without synchronization—a classic **data race**. Adding `reduction(+:sum)` gave each thread a private partial sum and combined them safely at the end of the loop, restoring both the exact answer and the speedup.

## What I learned

**OpenMP** (Open Multi-Processing) is the standard API for **shared-memory parallelism** in C, C++, and Fortran. It uses compiler directives (`#pragma omp ...` in C/C++, `!$omp ...` in Fortran) to fork a team of threads within a single process on a single compute node.

### The fork-join execution model

1. The program starts as a single **primary thread**.
2. When it enters a `#pragma omp parallel` region, it **forks** a team of `OMP_NUM_THREADS` threads that all share the same address space.
3. Work-sharing constructs (such as `for`) split loop iterations across the team.
4. At the end of the parallel region, threads synchronize at an implicit **barrier** and **join** back into the single primary thread.

### Core OpenMP directives and clauses

| Construct / Clause | Purpose | Common pitfall |
| --- | --- | --- |
| `#pragma omp parallel` | Spawns a team of threads executing the block | Every thread runs the whole block unless paired with a work-sharing directive |
| `#pragma omp parallel for` | Forks threads and divides loop iterations among them | Loop bounds must be canonical (`i < N`), no `break` out of the loop |
| `private(x)` / `firstprivate(x)` | Gives each thread its own copy of `x` (`firstprivate` copies initial value) | `private(x)` leaves `x` uninitialized inside the parallel region |
| `shared(arr)` | All threads see the same memory address (default for variables declared outside) | Concurrent writes without synchronization cause data races |
| `reduction(+:sum)` | Gives each thread a private accumulator and merges them safely at the end | Forgetting `reduction` on a shared accumulator causes silent race conditions |
| `#pragma omp critical` | Only one thread executes the block at a time | Putting `critical` inside a tight loop serializes the entire loop |
| `#pragma omp atomic` | Lightweight hardware-atomic update (e.g., `count++`) | Faster than `critical`, but still slow if heavily contended |
| `schedule(static \| dynamic \| guided, chunk)` | Controls how iterations are assigned to threads | Default `static` is fast for uniform work; use `dynamic` or `guided` when iterations have uneven cost |

### Essential OpenMP environment variables

| Variable | Example | Effect |
| --- | --- | --- |
| `OMP_NUM_THREADS` | `export OMP_NUM_THREADS=$SLURM_CPUS_PER_TASK` | Sets the number of threads (always match Slurm's `--cpus-per-task`) |
| `OMP_PROC_BIND` | `close` or `spread` | Pins threads to cores to prevent OS migration |
| `OMP_PLACES` | `cores` | Defines placement units (`threads`, `cores`, `sockets`) |

## Why it matters

- OpenMP lets you parallelize compute-heavy loops incrementally without rewriting data structures for message passing.
- Because OpenMP threads share one node's memory, it pairs directly with single-node Slurm jobs (`--nodes=1 --ntasks=1 --cpus-per-task=N`) and forms the intra-node half of hybrid MPI+OpenMP jobs.
- Recognizing **data races**, **false sharing**, and **NUMA first-touch** issues is essential before scaling to 32–128 cores on a single node.

## Example or commands

### Parallel numerical integration of $\pi$ with `reduction`

Save as `omp_pi.c`:

```c
#include <omp.h>
#include <stdio.h>

int main(void) {
    const long n = 200000000;
    const double step = 1.0 / (double)n;
    double sum = 0.0;

    double t0 = omp_get_wtime();

    #pragma omp parallel for reduction(+:sum) schedule(static)
    for (long i = 0; i < n; i++) {
        double x = (i + 0.5) * step;
        sum += 4.0 / (1.0 + x * x);
    }

    double pi = step * sum;
    double t1 = omp_get_wtime();

    printf("pi = %.12f | threads = %d | time = %.3fs\n",
           pi, omp_get_max_threads(), t1 - t0);
    return 0;
}
```

Compile with `-fopenmp` (GCC/Clang) and test across thread counts:

```bash
gcc -O3 -fopenmp omp_pi.c -o omp_pi

for t in 1 2 4 8; do
    OMP_NUM_THREADS=$t OMP_PROC_BIND=close OMP_PLACES=cores ./omp_pi
done
```

### Submitting an OpenMP job to Slurm

```bash
#!/bin/bash
#SBATCH --job-name=omp_pi
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=16
#SBATCH --time=00:10:00

export OMP_NUM_THREADS=$SLURM_CPUS_PER_TASK
export OMP_PROC_BIND=close
export OMP_PLACES=cores

./omp_pi
```

### Measured results on an 18-core / 36-thread CPU

Tested with **GCC 13.3.0** (`-fopenmp`) on an **Intel Core i9-10980XE** (1 socket, 18 physical cores, 36 logical threads with SMT).

#### 1. Data race without `reduction` (8 threads, 3 consecutive runs)

Omitting `reduction(+:sum)` produces corrupted, non-deterministic answers (`expected 3.141592653590`):

```text
racy pi = 0.455168028575
racy pi = 0.266272655103
racy pi = 0.266272655103
```

#### 2. Thread scaling with `reduction(+:sum)` (`N = 200M`, `OMP_PROC_BIND=close OMP_PLACES=cores`)

| `OMP_NUM_THREADS` | Wall time | Speedup vs. 1 thread | Notes |
| --- | --- | --- | --- |
| `1` | `0.2437 s` | `1.00×` | Single-core peak turbo frequency |
| `2` | `0.1344 s` | `1.81×` | Near-linear scaling |
| `4` | `0.0842 s` | `2.89×` | — |
| `8` | `0.0480 s` | `5.08×` | All-core turbo frequency steps down as more cores activate |
| `18` | `0.0325 s` | `7.50×` | All 18 physical cores active |
| `36` | `0.0224 s` | `10.88×` | SMT (2 threads/core) hides floating-point division latency in `4.0 / (1.0 + x*x)` |

#### 3. False sharing vs. 64-byte cache-line padding

When each thread accumulates directly into an adjacent array slot (`double unpadded[tid]`), up to 8 `double`s share one 64-byte cache line and bounce between cores. Padding each slot to 64 bytes (`struct { double val; char pad[56]; }`) eliminates the contention (compiled at `-O1` so the store is not hoisted to a register; in real code, pointer aliasing or indirect writes trigger the same effect even at `-O3`):

| `OMP_NUM_THREADS` | Unpadded (false sharing) | 64-byte padded | Slowdown |
| --- | --- | --- | --- |
| `4` | `0.0604 s` | `0.0572 s` | `1.06×` |
| `8` | `0.0489 s` | `0.0377 s` | `1.30×` |
| `18` | `0.0320 s` | `0.0209 s` | `1.53×` |

#### 4. Loop scheduling on an imbalanced triangular loop (18 threads)

When iteration `i` performs `4 * i` `sin()` evaluations (`N = 4,000`), `schedule(static)` gives the last thread the heaviest block while early threads finish and sit idle:

| Schedule clause | Wall time (18 threads) | Speedup vs. `static` |
| --- | --- | --- |
| `schedule(static)` | `0.0378 s` | `1.00×` |
| `schedule(dynamic, 16)` | `0.0275 s` | `1.37×` |
| `schedule(guided)` | `0.0202 s` | `1.87×` |

`guided` won here because it hands out large chunks early (low scheduling overhead) and shrinks chunk size near the end (tight load balance).

## Verification

Compiled and benchmarked locally with `gcc 13.3.0 -fopenmp` on an 18-core / 36-thread Intel Core i9-10980XE (Ubuntu 24.04): verified the data-race failure mode, `omp_pi.c` scaling from 1 to 36 threads, false-sharing cache-line padding, and `static` vs. `dynamic,16` vs. `guided` scheduling.

## Gotchas and follow-up

- **Always set `OMP_NUM_THREADS=$SLURM_CPUS_PER_TASK`:** If unset, OpenMP defaults to all logical CPUs on the node, oversubscribing your Slurm cgroup allocation and wrecking performance.
- **Watch out for false sharing:** If thread `t` writes to `partial[t]` where `partial` is an array of `double`s, adjacent elements sit on the same 64-byte cache line and bounce between CPU cores. Use `reduction` or pad per-thread accumulators to 64 bytes.
- **NUMA first-touch:** Initialize large arrays inside an `#pragma omp parallel for` loop with the same `schedule(static)` used during computation so pages land on the NUMA node of the thread that uses them.
- [x] Compile and run `omp_pi.c` with 1, 2, 4, and 8 threads and observe the speedup.
- [ ] Next note: [MPI basics with Open MPI and MPICH](mpi-basics-open-mpi-mpich.md).

## Sources and related notes

- OpenMP Specifications: <https://www.openmp.org/specifications/>
- Related: [Types of parallelism](../01-foundations/types-of-parallelism.md), [CPU architecture for HPC](../01-foundations/cpu-architecture-for-hpc.md), [Slurm job scripts with `sbatch`](../02-using-a-cluster/slurm-job-scripts-sbatch.md)
