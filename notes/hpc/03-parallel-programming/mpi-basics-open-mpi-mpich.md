# MPI basics with Open MPI and MPICH

Added: 2027-01-01
Topic: hpc/03-parallel-programming
Status: to-review

[HPC roadmap](../README.md)

## When two processes waited forever for each other to send first

A developer writes a 1D heat-equation solver in MPI where every rank calls `MPI_Send()` to pass its boundary to its right neighbor, followed by `MPI_Recv()` from its left neighbor. On small grids (1 KB messages) it finishes cleanly. When they increase the grid size so messages exceed 64 KB, the entire job hangs until Slurm kills it for hitting `--time`.

Small messages fit in MPI's eager buffer, so `MPI_Send()` returned immediately. Large messages switched to the **rendezvous protocol**, where `MPI_Send()` blocks until the receiver posts a matching `MPI_Recv()`. Because every rank called `MPI_Send()` first, every rank deadlocked waiting for someone else to call `MPI_Recv()`. Switching to `MPI_Sendrecv()` or non-blocking `MPI_Isend()`/`MPI_Irecv()` + `MPI_Waitall()` eliminated the deadlock.

## What I learned

**MPI** (Message Passing Interface) is the standard for **distributed-memory parallelism** across multiple compute nodes. Every MPI process (called a **rank**) has its own private memory space and exchanges data explicitly by sending and receiving messages over shared memory (within a node) or high-speed interconnects like InfiniBand (across nodes).

### Open MPI vs. MPICH (and derivatives)

MPI is a specification, not a single piece of software. Two open-source families dominate HPC:

| Family | Implementations / Derivatives | Notes |
| --- | --- | --- |
| **Open MPI** | Open MPI, HPC-X (NVIDIA/Mellanox) | Popular on academic clusters; uses UCX / PMIx; launched with `mpirun` or `srun --mpi=pmix` |
| **MPICH** | MPICH, Intel MPI, Cray MPICH, MVAPICH | ABI-compatible ecosystem (MPICH ABI); common on supercomputers; launched with `mpiexec` or `srun --mpi=pmi2` / `pmix` |

Always compile and run with the **same** MPI module (`mpicc` / `mpicxx` / `mpifort` are compiler wrappers that inject the right include paths and MPI libraries).

### Essential MPI concepts and calls

| Concept / Call | What it does |
| --- | --- |
| **Communicator (`MPI_COMM_WORLD`)** | The group of all MPI ranks launched in the job |
| `MPI_Init` / `MPI_Finalize` | Starts and cleanly shuts down the MPI runtime |
| `MPI_Comm_rank` / `MPI_Comm_size` | Returns this process's ID (`0 .. size-1`) and total rank count |
| **Point-to-point:** `MPI_Send`, `MPI_Recv`, `MPI_Sendrecv` | Blocking message exchange between two specific ranks |
| **Non-blocking:** `MPI_Isend`, `MPI_Irecv`, `MPI_Waitall` | Initiates transfer immediately so communication can overlap with computation and avoid deadlocks |
| **Collectives:** `MPI_Bcast`, `MPI_Scatter`, `MPI_Gather`, `MPI_Reduce`, `MPI_Allreduce`, `MPI_Barrier` | Operations involving *all* ranks in a communicator; internally tree-structured (`O(log P)`) |

### `srun` vs. `mpirun` on Slurm clusters

On a Slurm cluster, prefer **`srun`** (when Slurm is built with PMI2/PMIx support matching your MPI) because `srun` integrates directly with Slurm's process tracking, CPU binding, accounting, and signal handling. Check available PMI plugins on your cluster with `srun --mpi=list`.

## Why it matters

- MPI is what allows a simulation or distributed training job to scale beyond a single server's RAM and core count to hundreds or thousands of nodes.
- Understanding **collectives** vs. **point-to-point** and **blocking** vs. **non-blocking** communication prevents both deadlocks and `O(P)` serialization bottlenecks.

## Example or commands

### Ring/collective example in C (`mpi_hello_reduce.c`)

```c
#include <mpi.h>
#include <stdio.h>

int main(int argc, char **argv) {
    MPI_Init(&argc, &argv);

    int rank = 0, size = 0;
    char host[MPI_MAX_PROCESSOR_NAME];
    int host_len = 0;

    MPI_Comm_rank(MPI_COMM_WORLD, &rank);
    MPI_Comm_size(MPI_COMM_WORLD, &size);
    MPI_Get_processor_name(host, &host_len);

    printf("Rank %d of %d running on %s\n", rank, size, host);

    int local_val = rank + 1;
    int global_sum = 0;
    MPI_Reduce(&local_val, &global_sum, 1, MPI_INT, MPI_SUM, 0, MPI_COMM_WORLD);

    if (rank == 0) {
        printf("Sum of 1..%d = %d (expected %d)\n",
               size, global_sum, size * (size + 1) / 2);
    }

    MPI_Finalize();
    return 0;
}
```

### Compiling and running locally or under Slurm

```bash
# Compile with the MPI C wrapper
mpicc -O3 mpi_hello_reduce.c -o mpi_hello_reduce

# Local test with 4 ranks
mpirun -np 4 ./mpi_hello_reduce
```

Slurm batch script across 2 nodes (4 ranks per node = 8 total ranks):

```bash
#!/bin/bash
#SBATCH --job-name=mpi_reduce
#SBATCH --nodes=2
#SBATCH --ntasks-per-node=4
#SBATCH --cpus-per-task=1
#SBATCH --time=00:05:00

module load openmpi
srun ./mpi_hello_reduce
```

## Verification

Not yet tested across multi-node VMs; `mpi_hello_reduce.c` uses standard MPI-1/MPI-3 calls valid on both Open MPI and MPICH.

## Gotchas and follow-up

- **Never mix MPI implementations:** Compiling with Open MPI's `mpicc` and launching with MPICH's `mpiexec` (or vice versa) causes every rank to think it is `rank 0 of 1` (the "everyone is rank 0" bug).
- **Avoid unnecessary `MPI_Barrier()` calls:** Collectives like `MPI_Allreduce` already synchronize implicitly; extra barriers only add idle wait time.
- **Check `srun --mpi=list`:** If `srun ./app` prints `rank 0 of 1` on every process, you likely need `srun --mpi=pmix` (or `--mpi=pmi2`) or to load the cluster's Slurm-integrated MPI module.
- [ ] Install `openmpi-bin` and `libopenmpi-dev` on a Linux machine and run `mpi_hello_reduce.c` with 4 ranks.
- [ ] Next note: [Hybrid MPI and OpenMP jobs](hybrid-mpi-and-openmp-jobs.md).

## Sources and related notes

- Open MPI documentation: <https://docs.open-mpi.org/>
- MPICH documentation: <https://www.mpich.org/documentation/guides/>
- Related: [Types of parallelism](../01-foundations/types-of-parallelism.md), [Slurm job scripts with `sbatch`](../02-using-a-cluster/slurm-job-scripts-sbatch.md)
