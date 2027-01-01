# Hybrid MPI and OpenMP jobs

Added: 2027-01-01
Topic: hpc/03-parallel-programming
Status: to-review

[HPC roadmap](../README.md)

## When pure MPI ran out of memory at 128 cores per node

A finite-element simulation runs cleanly with 1 MPI rank per core on older 32-core nodes (128 GB RAM = 4 GB/rank). When moved to new 128-core nodes (256 GB RAM = 2 GB/rank), every job dies with `OUT_OF_MEMORY`. Each MPI rank replicated a 1.4 GB shared lookup table in its own private address space—consuming 179 GB before the actual mesh was even allocated.

Switching to a **hybrid MPI + OpenMP** layout—8 MPI ranks per node (one per NUMA domain) with 16 OpenMP threads per rank—cut the duplicated lookup tables from 128 copies to 8 copies (11.2 GB total) and reduced MPI collective traffic by 16×.

## What I learned

**Hybrid parallelism** combines **MPI** across nodes (and across sockets/NUMA domains) with **OpenMP** threads inside each MPI rank.

### Pure MPI vs. Hybrid MPI+OpenMP

| Dimension | Pure MPI (`1 rank / core`) | Hybrid MPI + OpenMP (e.g., `1 rank / NUMA domain`) |
| --- | --- | --- |
| **Memory footprint** | High if each rank duplicates metadata, halo buffers, or tables | Lower—threads within a rank share one copy of read-only data |
| **Communication overhead** | More ranks in `MPI_Allreduce` and more intra-node halo exchanges | Fewer MPI ranks, larger contiguous messages, less collective latency |
| **NUMA alignment** | Easy (each rank stays in its own core/NUMA node) | Strong when you place **1 MPI rank per NUMA domain** (or per L3 cache complex) |
| **Code complexity** | Simpler (single programming model) | Higher (must manage both MPI thread safety and OpenMP placement) |

### MPI thread-support levels

When an MPI program uses OpenMP threads, initialize MPI with `MPI_Init_thread()` instead of `MPI_Init()` and request the level your code actually needs:

| Level | Meaning | Typical use case |
| --- | --- | --- |
| `MPI_THREAD_SINGLE` | Only one thread exists | Pure MPI |
| `MPI_THREAD_FUNNELED` | Multiple threads exist, but **only the main thread** calls MPI | Most hybrid codes (MPI calls happen outside `#pragma omp parallel` or inside `#pragma omp master`) |
| `MPI_THREAD_SERIALIZED` | Any thread may call MPI, but only one at a time (user-locked) | Occasional MPI calls from worker threads |
| `MPI_THREAD_MULTIPLE` | Any thread may call MPI concurrently | Asynchronous task engines; highest internal locking overhead |

Always check the `provided` level returned by `MPI_Init_thread()`—if `provided < required`, abort with a clear error.

### Choosing the rank-to-thread ratio

A reliable starting heuristic on modern dual-socket / chiplet nodes (e.g., 128-core dual-socket AMD EPYC with 8 NUMA domains, 16 cores each):
- **1 MPI rank per NUMA domain** (`--ntasks-per-node=8`)
- **OpenMP threads = cores per NUMA domain** (`--cpus-per-task=16`, `OMP_NUM_THREADS=16`)
- Verify `ntasks-per-node × cpus-per-task == physical cores per node`.

## Why it matters

- Modern HPC nodes have 64–256 cores; pure MPI often hits memory-per-rank or collective-communication limits at that density.
- Misconfiguring Slurm's `--ntasks-per-node`, `--cpus-per-task`, and `OMP_NUM_THREADS` is the #1 cause of accidental **oversubscription** (e.g., 64 ranks × 64 threads = 4,096 threads fighting over 64 cores).

## Example or commands

### Minimal hybrid C program (`hybrid_check.c`)

```c
#include <mpi.h>
#include <omp.h>
#include <sched.h>
#include <stdio.h>

int main(int argc, char **argv) {
    int provided = 0;
    MPI_Init_thread(&argc, &argv, MPI_THREAD_FUNNELED, &provided);

    int rank = 0, size = 0;
    MPI_Comm_rank(MPI_COMM_WORLD, &rank);
    MPI_Comm_size(MPI_COMM_WORLD, &size);

    if (rank == 0 && provided < MPI_THREAD_FUNNELED) {
        fprintf(stderr, "MPI_THREAD_FUNNELED not supported!\n");
        MPI_Abort(MPI_COMM_WORLD, 1);
    }

    #pragma omp parallel
    {
        int tid = omp_get_thread_num();
        int nthreads = omp_get_num_threads();
        int cpu = sched_getcpu();
        #pragma omp critical
        printf("Rank %d/%d | Thread %d/%d | Core %d\n",
               rank, size, tid, nthreads, cpu);
    }

    MPI_Finalize();
    return 0;
}
```

### Slurm script for 2 nodes × 64 cores (4 ranks/node × 16 threads/rank)

```bash
#!/bin/bash
#SBATCH --job-name=hybrid_sim
#SBATCH --nodes=2
#SBATCH --ntasks-per-node=4
#SBATCH --cpus-per-task=16
#SBATCH --mem=0
#SBATCH --time=01:00:00

module load gcc openmpi

export OMP_NUM_THREADS=$SLURM_CPUS_PER_TASK
export OMP_PROC_BIND=close
export OMP_PLACES=cores

# --cpu-bind=cores ensures each MPI rank gets its own disjoint set of 16 cores
srun --cpu-bind=cores ./hybrid_check
```

## Verification

Not yet tested on a multi-node cluster; `MPI_Init_thread`, `sched_getcpu`, and `srun --cpu-bind=cores` are standard Linux/MPI/Slurm features. Run `hybrid_check` first on any new cluster to confirm every thread lands on a distinct core without overlap.

## Gotchas and follow-up

- **Never assume hybrid is automatically faster than pure MPI:** Benchmark 1×64, 4×16, 8×8, and 64×1 on your actual code—some codes with high OpenMP barrier overhead still run fastest in pure MPI.
- **Keep `OMP_NUM_THREADS=$SLURM_CPUS_PER_TASK` explicit:** In Slurm 22.05+, `srun` does not automatically inherit `--cpus-per-task` from `#SBATCH` unless `SRUN_CPUS_PER_TASK=$SLURM_CPUS_PER_TASK` is exported or `--cpus-per-task=$SLURM_CPUS_PER_TASK` is passed to `srun`.
- **Don't let a single rank span multiple NUMA domains** unless your OpenMP code is carefully NUMA-aware; otherwise remote memory traffic degrades scaling.
- [ ] Run `hybrid_check.c` with 2 ranks × 2 threads locally and verify each thread reports a distinct core ID.
- [ ] Next note: [GPU computing basics with CUDA](gpu-computing-basics-cuda.md).

## Sources and related notes

- Slurm CPU Management User and Administrator Guide: <https://slurm.schedmd.com/cpu_management.html>
- Related: [OpenMP basics](openmp-basics.md), [MPI basics with Open MPI and MPICH](mpi-basics-open-mpi-mpich.md), [Process binding, CPU affinity, and NUMA](../04-performance/process-binding-cpu-affinity-numa.md)
