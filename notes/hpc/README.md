# High-performance computing (HPC)

[Home](../../README.md) · [All topics](../../docs/topics.md) · [Reading queue](../../docs/LATEST.md)

A learning path from first contact with a cluster through to building and running one. Work through the levels in order. Each level ends with a small project to do in a lab.

## How this section is organized

- Notes for each level live in their own folder, such as `01-foundations/`. A folder appears when its first note is written.
- The roadmap below lists every planned topic. A plain-text item is not written yet; a link is a written note.
- Create a note with the helper, giving the level folder as the destination:

  ```bash
  python3 scripts/new_note.py hpc/02-using-a-cluster "Slurm job scripts"
  ```

  The helper adds the note to **New notes** at the bottom of this page and to the reading queue. Then turn the matching roadmap item into a link.
- Related notes stay in their existing topic folders and are linked from here.

## Roadmap

### Level 0: Prerequisites

The Linux skills HPC assumes. These are existing notes in other topics.

| Skill | Where to study it |
| --- | --- |
| Shell, environment variables, scripting | [Shell and scripting](../shell/README.md) |
| Remote login and keys | [SSH](../ssh/README.md) |
| Processes, signals, cgroups | [Processes and job control](../processes/README.md) |
| Services and logs | [systemd and services](../systemd/README.md) |
| IP, DNS, firewalls | [Networking](../networking/README.md) |
| Installing software | [Package management](../packages/README.md) |
| Building from source | [Build and compilation](../build/) |

### Level 1: Foundations

- [Anatomy of an HPC cluster](01-foundations/anatomy-of-an-hpc-cluster.md)
- [Types of parallelism: task, data, shared memory, and distributed memory](01-foundations/types-of-parallelism.md)
- [Amdahl's law and Gustafson's law](01-foundations/amdahls-law-and-gustafsons-law.md)
- [Measuring performance: FLOPS, bandwidth, latency, and the Top500 list](01-foundations/measuring-performance-flops-bandwidth-latency.md)
- [CPU architecture for HPC: cores, sockets, caches, SIMD, and NUMA](01-foundations/cpu-architecture-for-hpc.md)

**Level project:** Inspect a machine's CPUs, memory, and NUMA layout with `lscpu`, `numactl --hardware`, and `free`, and describe it the way a cluster's documentation would.

### Level 2: Using a cluster

- [Connecting to a login node and transferring data](02-using-a-cluster/connecting-and-transferring-data.md)
- [Environment modules and Lmod](02-using-a-cluster/environment-modules-and-lmod.md)
- [Introduction to Slurm: partitions, jobs, and states](02-using-a-cluster/introduction-to-slurm.md)
- [Slurm job scripts with `sbatch`](02-using-a-cluster/slurm-job-scripts-sbatch.md)
- [Interactive jobs with `srun` and `salloc`](02-using-a-cluster/interactive-jobs-srun-salloc.md)
- [Job arrays](02-using-a-cluster/job-arrays.md)
- [Monitoring and accounting with `squeue`, `sacct`, and `seff`](02-using-a-cluster/monitoring-and-accounting-squeue-sacct-seff.md)
- [Storage tiers: home, project, and scratch](02-using-a-cluster/storage-tiers-home-project-scratch.md)

**Level project:** Install Slurm on a single VM and run batch, interactive, and array jobs.

### Level 3: Parallel programming

- [Compilers and optimization flags for HPC](03-parallel-programming/compilers-and-optimization-flags.md)
- [OpenMP basics](03-parallel-programming/openmp-basics.md)
- [MPI basics with Open MPI and MPICH](03-parallel-programming/mpi-basics-open-mpi-mpich.md)
- [Hybrid MPI and OpenMP jobs](03-parallel-programming/hybrid-mpi-and-openmp-jobs.md)
- [GPU computing basics with CUDA](03-parallel-programming/gpu-computing-basics-cuda.md)
- [Building scientific software with Spack and EasyBuild](03-parallel-programming/building-scientific-software-spack-easybuild.md)

**Level project:** Run an MPI program across two or more VMs through Slurm.

### Level 4: Performance

- [Process binding, CPU affinity, and NUMA](04-performance/process-binding-cpu-affinity-numa.md)
- [Profiling with `perf` and NVIDIA Nsight](04-performance/profiling-perf-and-nvidia-nsight.md)
- [Strong and weak scaling studies](04-performance/strong-and-weak-scaling-studies.md)
- [Benchmarks: HPL, HPCG, STREAM, and the OSU micro-benchmarks](04-performance/benchmarks-hpl-hpcg-stream-osu.md)

**Level project:** Measure strong scaling of an MPI program and explain where it stops improving.

### Level 5: Cluster administration

- [Cluster provisioning with Warewulf or xCAT](05-cluster-administration/cluster-provisioning-warewulf-xcat.md)
- [Slurm administration: munge, slurmctld, slurmd, and slurmdbd](05-cluster-administration/slurm-administration-munge-daemons.md)
- [Slurm partitions, QOS, and fair-share scheduling](05-cluster-administration/slurm-partitions-qos-fair-share.md)
- [Shared storage with NFS](05-cluster-administration/shared-storage-with-nfs.md)
- [Parallel filesystems: Lustre, BeeGFS, and IBM Storage Scale (GPFS)](05-cluster-administration/parallel-filesystems-lustre-beegfs-gpfs.md)
- [High-speed networking: InfiniBand and RDMA](05-cluster-administration/high-speed-networking-infiniband-rdma.md)
- [Central identity with LDAP](05-cluster-administration/central-identity-with-ldap.md)
- [Time synchronization with chrony, and why Slurm depends on it](05-cluster-administration/time-synchronization-chrony-slurm.md)
- [Web access to the cluster with Open OnDemand](05-cluster-administration/web-access-open-ondemand.md)
- [Cluster monitoring with Prometheus and Grafana](05-cluster-administration/cluster-monitoring-prometheus-grafana.md)

**Level project:** Provision a head node and compute nodes, with shared storage and Slurm accounting.

### Level 6: Advanced

- Containers on clusters: see [Singularity containers](../virtualization/singularity/README.md) and [GPU in a Singularity container](../virtualization/singularity/gpu_in_singularity_container.md)
- GPU clusters and Multi-Instance GPU (MIG): see [NVIDIA A100](../kernel/gpu/Nvidia-A100.md) and [NVIDIA GPU brands](../kernel/gpu/NVIDIA_GPU_brands.md)
- [Workflow managers: Snakemake and Nextflow](06-advanced/workflow-managers-snakemake-nextflow.md)
- [HPC in the cloud](06-advanced/hpc-in-the-cloud.md)
- [Slurm compared with Kubernetes for batch workloads](06-advanced/slurm-vs-kubernetes-batch-workloads.md)
- Distributed Python and Big Data frameworks (Dask, Ray, Spark): see [Data engineering and distributed computing](../data-engineering/README.md) and [Big Data and AI frameworks vs. HPC](../data-engineering/01-foundations/big-data-vs-hpc-spark-dask-ray.md)
- [Securing a multi-user cluster](06-advanced/securing-a-multi-user-cluster.md)

**Level project:** Run a containerized GPU or MPI workload through Slurm.

## Case studies

Real projects, linked to the levels they draw on.

- [Case study: containerized simulation environments on a Slurm cluster](case-studies/containerized-simulation-environments.md): Apptainer, hybrid MPI, and Open OnDemand on a production cluster

## New notes

<!-- new-notes -->
- [Securing a multi-user cluster](06-advanced/securing-a-multi-user-cluster.md)
- [Slurm compared with Kubernetes for batch workloads](06-advanced/slurm-vs-kubernetes-batch-workloads.md)
- [HPC in the cloud](06-advanced/hpc-in-the-cloud.md)
- [Workflow managers: Snakemake and Nextflow](06-advanced/workflow-managers-snakemake-nextflow.md)
- [Cluster monitoring with Prometheus and Grafana](05-cluster-administration/cluster-monitoring-prometheus-grafana.md)
- [Web access to the cluster with Open OnDemand](05-cluster-administration/web-access-open-ondemand.md)
- [Time synchronization with chrony, and why Slurm depends on it](05-cluster-administration/time-synchronization-chrony-slurm.md)
- [Central identity with LDAP](05-cluster-administration/central-identity-with-ldap.md)
- [High-speed networking: InfiniBand and RDMA](05-cluster-administration/high-speed-networking-infiniband-rdma.md)
- [Parallel filesystems: Lustre, BeeGFS, and IBM Storage Scale (GPFS)](05-cluster-administration/parallel-filesystems-lustre-beegfs-gpfs.md)
- [Shared storage with NFS](05-cluster-administration/shared-storage-with-nfs.md)
- [Slurm partitions, QOS, and fair-share scheduling](05-cluster-administration/slurm-partitions-qos-fair-share.md)
- [Slurm administration: munge, slurmctld, slurmd, and slurmdbd](05-cluster-administration/slurm-administration-munge-daemons.md)
- [Cluster provisioning with Warewulf or xCAT](05-cluster-administration/cluster-provisioning-warewulf-xcat.md)
- [Benchmarks: HPL, HPCG, STREAM, and the OSU micro-benchmarks](04-performance/benchmarks-hpl-hpcg-stream-osu.md)
- [Strong and weak scaling studies](04-performance/strong-and-weak-scaling-studies.md)
- [Profiling with `perf` and NVIDIA Nsight](04-performance/profiling-perf-and-nvidia-nsight.md)
- [Process binding, CPU affinity, and NUMA](04-performance/process-binding-cpu-affinity-numa.md)
- [Building scientific software with Spack and EasyBuild](03-parallel-programming/building-scientific-software-spack-easybuild.md)
- [GPU computing basics with CUDA](03-parallel-programming/gpu-computing-basics-cuda.md)
- [Hybrid MPI and OpenMP jobs](03-parallel-programming/hybrid-mpi-and-openmp-jobs.md)
- [MPI basics with Open MPI and MPICH](03-parallel-programming/mpi-basics-open-mpi-mpich.md)
- [OpenMP basics](03-parallel-programming/openmp-basics.md)
- [Compilers and optimization flags for HPC](03-parallel-programming/compilers-and-optimization-flags.md)
- [Storage tiers: home, project, and scratch](02-using-a-cluster/storage-tiers-home-project-scratch.md)
- [Monitoring and accounting with `squeue`, `sacct`, and `seff`](02-using-a-cluster/monitoring-and-accounting-squeue-sacct-seff.md)
- [Job arrays](02-using-a-cluster/job-arrays.md)
- [Interactive jobs with `srun` and `salloc`](02-using-a-cluster/interactive-jobs-srun-salloc.md)
- [Slurm job scripts with `sbatch`](02-using-a-cluster/slurm-job-scripts-sbatch.md)
- [Introduction to Slurm: partitions, jobs, and states](02-using-a-cluster/introduction-to-slurm.md)
- [Environment modules and Lmod](02-using-a-cluster/environment-modules-and-lmod.md)
- [Connecting to a login node and transferring data](02-using-a-cluster/connecting-and-transferring-data.md)
- [CPU architecture for HPC: cores, sockets, caches, SIMD, and NUMA](01-foundations/cpu-architecture-for-hpc.md)
- [Measuring performance: FLOPS, bandwidth, latency, and the Top500 list](01-foundations/measuring-performance-flops-bandwidth-latency.md)
- [Amdahl's law and Gustafson's law](01-foundations/amdahls-law-and-gustafsons-law.md)
- [Types of parallelism: task, data, shared memory, and distributed memory](01-foundations/types-of-parallelism.md)
- [Case study: containerized simulation environments on a Slurm cluster](case-studies/containerized-simulation-environments.md)
- [Anatomy of an HPC cluster](01-foundations/anatomy-of-an-hpc-cluster.md)
