# Process binding, CPU affinity, and NUMA

Added: 2027-01-01
Topic: hpc/04-performance
Status: to-review

[HPC roadmap](../README.md)

## When pinning threads cut runtime by 28% without changing a line of code

A 32-thread molecular dynamics job runs on a dual-socket 64-core node. `htop` shows 32 cores busy, yet the wall time fluctuates wildly between 41 and 56 minutes across identical runs. Running `numastat -p <pid>` reveals that 40% of memory allocations are served from the remote socket because Linux's CFS scheduler periodically migrates threads across sockets.

Adding `OMP_PROC_BIND=close`, `OMP_PLACES=cores`, and `srun --cpu-bind=cores` locked every thread to its own physical core and local NUMA domain. Runtime dropped to a consistent 39 minutes with less than 1% variance.

## What I learned

By default, the Linux kernel scheduler migrates processes and threads across cores to balance general-purpose workloads. In HPC, migration destroys **L1/L2 cache warmth** and breaks **NUMA memory locality**. **CPU affinity (binding)** pins processes and threads to specific cores and NUMA domains.

### Binding layers in an HPC job

| Layer | Controlled by | What it pins |
| --- | --- | --- |
| **Job allocation (cgroup)** | Slurm (`--nodes`, `--ntasks`, `--cpus-per-task`) | Restricts the entire job to a subset of cores and NUMA memory |
| **MPI rank binding** | `srun --cpu-bind=...` or `mpirun --bind-to ...` | Pins each MPI rank to a core, socket, or NUMA domain (`ldom`) |
| **OpenMP thread binding** | `OMP_PLACES` + `OMP_PROC_BIND` | Pins each OpenMP thread inside its rank's allowed cores |
| **Manual / single-process** | `taskset` and `numactl` | Pins standalone binaries or scripts to specific CPUs and memory nodes |

### `OMP_PROC_BIND` strategies (`close` vs. `spread`)

| Policy | Placement behavior | Best for |
| --- | --- | --- |
| `OMP_PROC_BIND=close` | Packs threads onto adjacent cores sharing the same L3 cache and NUMA node | Compute-bound jobs with shared read-mostly data, or when using fewer threads than one socket |
| `OMP_PROC_BIND=spread` | Distributes threads evenly across sockets / NUMA domains | Memory-bandwidth-bound jobs (like STREAM or CFD stencils) that need aggregate bandwidth from all memory controllers |

### `numactl` memory policies

| Option | Behavior | When to use |
| --- | --- | --- |
| `--localalloc` (default) | Allocates pages on the NUMA node of the thread that first touches them | Standard NUMA-aware parallel codes with parallel first-touch |
| `--membind=0` | Strictly allocates only on NUMA node 0 (OOM if node 0 fills) | Hard isolation of a process to one socket |
| `--interleave=all` | Stripes pages round-robin across all NUMA nodes | Legacy codes where thread 0 initializes all memory serially and you cannot rewrite the initialization loop |

## Why it matters

- On dual-socket and chiplet CPUs (AMD EPYC NPS4, Intel Xeon SNC), remote NUMA access can be 1.5×–2.5× slower in latency and halve effective memory bandwidth.
- Always verify actual placement rather than assuming Slurm or MPI did what you expected—silent binding conflicts (e.g., two ranks pinned to the same cores) are a classic source of 2× slowdowns.

## Example or commands

### Inspecting topology visually with `hwloc` (`lstopo`)

```bash
# Text-mode hardware topology showing sockets, NUMA nodes, L3 caches, and cores
lstopo-no-graphics --of ascii
```

### Checking NUMA memory locality of a running process

```bash
# Show per-NUMA-node memory usage (in MB) for a PID
numastat -p <pid>

# Check which CPUs a process is allowed to run on
taskset -cp <pid>
```

### Testing `srun` binding before launching a large job

```bash
# Print Slurm's exact CPU mask for each task without changing your application
srun --nodes=1 --ntasks=4 --cpus-per-task=4 --cpu-bind=verbose,cores hostname
```

### Pinning a standalone benchmark with `numactl`

```bash
# Pin both CPU execution and memory allocation to NUMA node 0
numactl --cpunodebind=0 --membind=0 ./my_solver

# Mitigate serial first-touch in a legacy code by interleaving pages across all nodes
numactl --interleave=all ./legacy_solver
```

## Verification

Not yet tested on a multi-socket cluster node; `lstopo-no-graphics`, `numastat -p`, `taskset -cp`, `numactl`, and `srun --cpu-bind=verbose,cores` are standard Linux/hwloc/Slurm utilities.

## Gotchas and follow-up

- **Do not double-bind with conflicting tools:** If Slurm pins an MPI rank to cores `0-3` via `--cpu-bind=cores` and you also pass conflicting `numactl --physcpubind=4-7`, the process will fail or land on unexpected cores.
- **Avoid SMT/Hyper-Threading siblings for dense FP math:** Verify your binding uses physical cores (`OMP_PLACES=cores`), not two hardware threads on the same physical core.
- **Check GPU-to-NUMA affinity on GPU nodes:** Run `nvidia-smi topo -m` so each MPI rank talking to GPU `k` is bound to the CPU NUMA node directly attached to GPU `k`'s PCIe root complex.
- [ ] Run `lstopo-no-graphics` and `numastat -p $$` on your Linux machine to inspect its topology.
- [ ] Next note: [Profiling with `perf` and NVIDIA Nsight](profiling-perf-and-nvidia-nsight.md).

## Sources and related notes

- Portable Hardware Locality (`hwloc`): <https://www.open-mpi.org/projects/hwloc/>
- Related: [CPU architecture for HPC](../01-foundations/cpu-architecture-for-hpc.md), [Hybrid MPI and OpenMP jobs](../03-parallel-programming/hybrid-mpi-and-openmp-jobs.md)
