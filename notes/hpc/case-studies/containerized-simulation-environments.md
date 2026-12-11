# Case study: containerized simulation environments on a Slurm cluster

Added: 2026-12-11
Topic: hpc/case-studies
Status: to-review

[HPC roadmap](../README.md)

A real college project I am helping mentor. It deploys open-source alternatives to MATLAB, ANSYS, and CST on an existing production HPC cluster. The student is new to HPC. This note records the project's state on 2026-12-11, taken from our session summary. Hostnames and partition names are changed to generic ones, and I have not run the reported tests myself.

## The goal

Build at least three reproducible, containerized HPC environments, such as MPI solvers, radar and electromagnetic simulation, and distributed AI. Users must reach every application through the Open OnDemand web portal, and the applications must use MPI across nodes.

## The cluster

| Item | Detail |
| --- | --- |
| Head node | `head01`. Little system-disk space, and a rule of "nothing new on the head node" |
| Compute nodes available | Six: `node-a[02-04]` and `node-b[05-07]`. Each has 16 cores, 30 GB RAM, and one NVIDIA RTX A4000 |
| Slurm partitions | `ai_a`, `ai_b`, and `ai_c`. In production and must not be changed. `ai_c` is down for 1–2 weeks |
| Operating system | Ubuntu 24.04 |
| Host MPI | Open MPI 4.1.6 |
| Storage | `/home` on NFS, 85% full. `/data` is a separate 1.8 TB DRBD-mirrored disk with 1.5 TB free. Local NVMe on each node |
| Internet | None. The campus uses a captive portal and a firewall |
| Interconnect | Not yet confirmed: Ethernet or InfiniBand |
| Authentication | LDAP, also used by Open OnDemand |

## How the constraints shaped the design

This is the most useful part to study. Every design choice traces back to a constraint.

| Constraint | Design decision |
| --- | --- |
| Users have no root, and the cluster is shared | Apptainer images (`.sif`), which run as the calling user. Builds use `--fakeroot` |
| Partitions are in production and can't be changed | Each application is tied to a partition through its portal form and where its image is placed, not through Slurm changes |
| `/home` is nearly full and the head node must stay untouched | Master images and results live on `/data`. Images are copied to each node's NVMe |
| Shared filesystems are slow for heavy I/O | Each solve runs in node-local scratch, and only results are copied back to `/data` |
| No internet on the cluster | Builds reach package mirrors through a temporary, approved reverse SOCKS tunnel via the admin workstation. It is removed after each build |
| MPI must work across nodes from inside containers | Hybrid model: host Open MPI starts the ranks through Slurm, and the same Open MPI version is inside each image |
| Results must be reproducible | Immutable image tags (`v1`, `v2`, ...), a build record, and a test suite |

## Technology stack

| Area | Technology | How it is used |
| --- | --- | --- |
| Containers | Apptainer 1.6.0 | One `.sif` image per application, built with fakeroot on a build node's local disk |
| MPI | Open MPI 4.1.6, hybrid model | A wrapper script launches MPI jobs |
| Scheduler | Slurm | Unchanged |
| Web portal | Open OnDemand Batch Connect (VNC) | Each application opens a desktop with its GUI on the first node, plus an "MPI terminal". Needed a VNC wrapper and the node reverse proxy (`host_regex` and `rnode_uri` in `ood_portal.yml`) |
| Image distribution | A sync script | The master copy on `/data` is copied to each node's NVMe and checked with `sha256sum` |
| Results | Per-user folder on `/data` | Results are copied there from node-local scratch |
| Reproducibility | Build record and tests T1–T6 | The record holds the recipe hash, the image SHA-256, and the full package list. Test results go in a test-matrix file |
| Time sync | chrony | Clock drift broke Slurm job credentials. A resync fixed it for now, but the root cause is still unknown |

### The hybrid MPI model in practice

The pattern looks like this generic example. It is not the project's actual wrapper.

```bash
#!/bin/bash
#SBATCH --partition=ai_a
#SBATCH --nodes=3
#SBATCH --ntasks-per-node=1
#SBATCH --cpus-per-task=16

export OMP_NUM_THREADS=$SLURM_CPUS_PER_TASK
# Host Open MPI starts one rank per node. Each rank runs inside the container.
mpirun apptainer exec /local/nvme/images/app_v3.sif python3 task_farm.py
```

The host and container Open MPI versions must match, because the host launcher and the MPI library inside the image talk to each other directly. If the interconnect is InfiniBand, the image also needs matching UCX and verbs libraries, or MPI falls back to slower TCP.

## Environment 1: CalculiX FEA (replacing ANSYS), done

| Item | Detail |
| --- | --- |
| Partition | `ai_a` |
| Image contents | `ccx` solver, `cgx` GUI, `mpi4py` |
| Multi-node approach | An `mpi4py` task farm. Many independent solves are spread across nodes, with OpenMP threads inside each solve. CalculiX itself has no native MPI |
| Versions | `v1` demo beam sweep. `v2` lets users run their own model with `{placeholders}`. `v3` adds node-local scratch |
| Accuracy | Within 0.28% of beam theory |

### Task farm compared with domain decomposition

| Approach | How work is split | Communication | Example |
| --- | --- | --- | --- |
| Task farm (embarrassingly parallel) | Many independent runs, one or more per rank | Almost none. Only handing out tasks and collecting results | Parameter sweeps and Monte Carlo with CalculiX or Octave |
| Domain decomposition | One problem's mesh or grid is split across ranks | Constant exchange of boundary data between neighbours | OpenFOAM, MEEP, Code_Aster |

A task farm proves the multi-node plumbing works, but it doesn't exercise the interconnect. That is why the next step recommends a domain-decomposition solver.

### Scaling result

| Nodes | Time (rotor-dynamics case) | Speedup | Parallel efficiency |
| --- | --- | --- | --- |
| 1 | 15.5 s | 1.00× | 100% |
| 3 | 9.4 s | 1.65× | 55% |

Speedup is `T1 / TN`, and efficiency is `speedup / N`. At 15 seconds, start-up costs such as launching containers and copying files are a large share of the run time. Longer runs at 1, 2, and 3 nodes would show the real scaling curve.

## Planned environments

| Environment | Replaces | Partition | Status |
| --- | --- | --- | --- |
| GNU Octave radar Monte Carlo | MATLAB | `ai_a` | Planned |
| OpenVSP and VSPAERO | Aerodynamics tools | `ai_b` | Planned. Needs the OpenVSP `.deb` |
| OpenFOAM (CFD) | ANSYS Fluent | `ai_c` | Later |
| MEEP (electromagnetics) | CST | `ai_c` | Later |
| Code_Aster or Elmer (native-MPI FEA) | ANSYS Mechanical | Undecided | Possible |

## Recommendations sent on 2026-12-10

- [ ] Build OpenFOAM or MEEP now and test on `ai_a`, so at least one environment uses true domain-decomposition MPI. Alternatively, add distributed AI with PyTorch DDP and `apptainer --nv` on the A4000s.
- [ ] Make the head node the local NTP server for chrony on every node.
- [ ] Pin package versions, or build from `snapshot.ubuntu.com`, so rebuilds are repeatable.
- [ ] Build images off-cluster and copy the `.sif` in, removing the need for the tunnel.
- [ ] Run longer scaling tests on 1, 2, and 3 nodes and plot the speedup.
- [ ] Check whether `/data` is backed up (DRBD mirroring is not a backup), and set a quota on results.
- [ ] Restrict write access to the master images to an admin group.
- [ ] Keep the GUI session small and send heavy solves as batch jobs.
- [ ] Ask the admin to use LDAPS between Open OnDemand and the directory, and to lock down `ood_portal.yml`.

## Open questions

- [ ] Does using `/data` break the "nothing new on the head node" rule?
- [ ] Is the interconnect Ethernet or InfiniBand? InfiniBand means adding UCX to the images.
- [ ] Is `/data` backed up anywhere?
- [ ] Why does chrony fail at boot?

## What this project teaches, by roadmap level

| Concept seen here | Roadmap level |
| --- | --- |
| Partitions, job credentials, storage tiers | [Level 2: Using a cluster](../README.md#level-2-using-a-cluster) |
| Hybrid MPI, OpenMP threads, task farms with `mpi4py` | [Level 3: Parallel programming](../README.md#level-3-parallel-programming) |
| Speedup, efficiency, start-up overhead | [Level 4: Performance](../README.md#level-4-performance) |
| Time sync, LDAP, shared storage, backups, Open OnDemand | [Level 5: Cluster administration](../README.md#level-5-cluster-administration) |
| Apptainer images, GPU containers, reproducible builds | [Level 6: Advanced](../README.md#level-6-advanced) |

## Verification

The results, versions, and timings above are reported from the project session. I have not reproduced them. The job script is a generic illustration of the hybrid model.

## Gotchas and follow-up

- Slurm authenticates jobs with munge credentials that expire after a few minutes. Clock skew between nodes makes valid credentials look expired or invalid, so jobs fail to start.
- DRBD keeps two disks identical in real time. An accidental deletion or corruption is mirrored too, so it doesn't replace backups.
- An image built from unpinned packages can differ on every rebuild, even with the same recipe.
- [ ] Update this note as each environment is finished.

## Sources and related notes

- Apptainer and MPI (hybrid and bind models): <https://apptainer.org/docs/user/main/mpi.html>
- Apptainer GPU support (`--nv`): <https://apptainer.org/docs/user/main/gpu.html>
- Slurm MPI user guide: <https://slurm.schedmd.com/mpi_guide.html>
- Open OnDemand documentation: <https://osc.github.io/ood-documentation/latest/>
- CalculiX: <http://www.calculix.de/>
- Ubuntu snapshot service: <https://snapshot.ubuntu.com/>
- Related: [Anatomy of an HPC cluster](../01-foundations/anatomy-of-an-hpc-cluster.md), [Singularity containers](../../virtualization/singularity/README.md), [GPU in a Singularity container](../../virtualization/singularity/gpu_in_singularity_container.md)
