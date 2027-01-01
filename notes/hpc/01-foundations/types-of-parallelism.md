# Types of parallelism: task, data, shared memory, and distributed memory

Added: 2027-01-01
Topic: hpc/01-foundations
Status: to-review

[HPC roadmap](../README.md)

## When asking for more nodes makes nothing faster

A researcher has a Python data-cleaning script that takes 14 hours on a single compute node. Hoping to finish before a deadline, they change the Slurm script from `--nodes=1` to `--nodes=4` and resubmit. The job allocates four nodes, runs for 14 hours anyway, and bills four times the CPU hours.

Nothing in the script knew how to talk across nodes—or even across cores. Adding hardware only speeds up a program when the workload is structured to run in parallel and uses a programming model that matches the hardware.

## What I learned

Parallelism in HPC is usually described along two axes: **how the work is split** (task vs. data parallelism) and **how memory is organized** (shared vs. distributed memory). Choosing the wrong combination wastes cluster allocation or makes a program hard to scale.

### How work is split

| Pattern | How it divides work | Typical HPC example | Communication pattern |
| --- | --- | --- | --- |
| **Embarrassingly parallel** (pleasingly parallel) | Independent runs with different inputs or random seeds | Parameter sweeps, Monte Carlo trials, processing 10,000 independent satellite tiles | None during execution; results gathered at the end |
| **Data parallelism** | The same operation applied to different slices of a large dataset or grid | Weather grid divided into geographic tiles, matrix multiplication, GPU kernels | Periodic boundary ("halo") exchanges or global reductions (sum, max) |
| **Task parallelism** | Different functions or pipeline stages run concurrently on the same or different data | Simulation step running on compute ranks while dedicated I/O ranks compress and write checkpoints | Producer-consumer queues, task graphs, or stage barriers |

Most large scientific codes combine these: a parameter sweep (embarrassingly parallel via a Slurm job array) where each run uses data parallelism across a grid.

### How memory is organized

| Model | Hardware scope | How workers share data | Primary tools | Main scaling limit |
| --- | --- | --- | --- | --- |
| **Shared memory** | Cores within a single node | All threads read and write the same RAM address space | OpenMP, POSIX threads (`pthreads`), C++ threads | Single-node core count, memory bandwidth, lock contention, false sharing |
| **Distributed memory** | Multiple nodes over an interconnect | Each process has private RAM and exchanges explicit messages over the network | MPI (Open MPI, MPICH, Intel MPI) | Network latency, bandwidth, synchronization overhead, load imbalance |
| **Hybrid (distributed + shared)** | Multiple nodes, many cores per node | MPI across nodes (or NUMA domains) and OpenMP threads inside each rank | MPI + OpenMP, MPI + CUDA | Complexity of tuning rank/thread placement and NUMA affinity |
| **Accelerator (heterogeneous)** | Host CPU + GPU(s) | Host copies data to device memory (or uses GPU-direct RDMA across nodes) and launches thousands of lightweight threads | CUDA, HIP, SYCL, OpenACC, OpenMP target offload | Host-to-device PCIe/NVLink transfer cost and memory capacity |

### Flynn's taxonomy (terms you will see in docs)

| Acronym | Meaning | Where it shows up in HPC |
| --- | --- | --- |
| **SISD** | Single Instruction, Single Data | Classic single-core sequential code |
| **SIMD** | Single Instruction, Multiple Data | CPU vector registers (AVX2, AVX-512) and GPU warps/wavefronts |
| **MISD** | Multiple Instruction, Single Data | Rare; mostly fault-tolerant redundant systems |
| **MIMD** | Multiple Instruction, Multiple Data | Modern multi-core CPUs and multi-node HPC clusters |

### Concurrency vs. parallelism

- **Concurrency** means structuring a program to handle multiple tasks whose lifetimes overlap (for example, overlapping network I/O with computation on one core).
- **Parallelism** means executing multiple computations at the exact same instant on multiple cores, vector lanes, or nodes.

## Why it matters

- Asking Slurm for `--nodes=4` only helps if the program uses distributed-memory communication (such as MPI) or if the job script explicitly launches independent tasks across nodes.
- Shared-memory tools like OpenMP cannot cross a node boundary; a single OpenMP process is capped at one compute node's cores.
- Recognizing an embarrassingly parallel workload early saves weeks of engineering: a Slurm job array or GNU Parallel beats rewriting a serial code in MPI.

## Example or commands

A quick way to see the difference between serial execution and process-level data parallelism on a single Linux machine is running a CPU-bound loop with `xargs -P` (one process per worker, separate memory spaces—conceptually like distributed memory on one box).

```bash
# Check how many logical CPUs are available
nproc

# Run 8 independent CPU-bound tasks sequentially (-P 1)
time seq 1 8 | xargs -n 1 -P 1 -I {} python3 -c "sum(i*i for i in range(5_000_000))"

# Run the same 8 tasks in parallel across 4 processes (-P 4)
time seq 1 8 | xargs -n 1 -P 4 -I {} python3 -c "sum(i*i for i in range(5_000_000))"
```

| Flag | Meaning |
| --- | --- |
| `-n 1` | Pass one item from `seq` to each command invocation |
| `-P 1` / `-P 4` | Maximum number of worker processes running at the same time |
| `-I {}` | Placeholder for the input item |

For Python specifically, CPU-bound threads share memory but are serialized by the Global Interpreter Lock (GIL) in standard CPython builds, so Python parallelism relies on `multiprocessing`, native C/Fortran extensions (NumPy, SciPy), or MPI (`mpi4py`).

## Verification

Concept reference; the `xargs -P` pattern is standard GNU `findutils` and Python 3 syntax. Run the two `time` commands on a local Linux host or VM and compare `real` (wall-clock) time against `user` (total CPU) time—parallel execution reduces `real` time while `user` time stays roughly the same.

## Gotchas and follow-up

- **Oversubscription:** Launching more compute threads or MPI ranks than physical cores causes constant context switching and slows the job down.
- **False sharing:** In shared-memory code, two threads updating different variables that sit on the same 64-byte CPU cache line bounce that line between cores and destroy scaling.
- **Implicit threading:** Libraries like OpenBLAS, MKL, and NumPy often spawn threads automatically. Running 16 MPI ranks where each rank spawns 16 BLAS threads creates 256 threads on a 16-core node unless you set `OMP_NUM_THREADS=1` or `OPENBLAS_NUM_THREADS=1`.
- [ ] Run the `xargs -P` timing comparison with `-P 1`, `-P 2`, `-P 4`, and `-P $(nproc)` and note where wall-clock speedup flattens out.
- [ ] Next: [Amdahl's law and Gustafson's law](amdahls-law-and-gustafsons-law.md).

## Sources and related notes

- Lawrence Livermore National Laboratory, *Introduction to Parallel Computing*: <https://hpc.llnl.gov/documentation/tutorials/introduction-parallel-computing-tutorial>
- Related: [Anatomy of an HPC cluster](anatomy-of-an-hpc-cluster.md), [Processes and job control](../../processes/README.md)
