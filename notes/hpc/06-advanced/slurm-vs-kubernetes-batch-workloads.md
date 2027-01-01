# Slurm compared with Kubernetes for batch workloads

Added: 2027-01-01
Topic: hpc/06-advanced
Status: to-review

[HPC roadmap](../README.md)

## When a 16-GPU distributed training job deadlocked inside Kubernetes

An AI platform team migrates a 16-GPU PyTorch DDP job from Slurm to a standard Kubernetes cluster. When 8 GPUs are free, Kubernetes schedules 2 of the 4 pods immediately—and leaves the other 2 pods `Pending` waiting for GPUs. Meanwhile, another user submits a 16-GPU job and grabs the other 8 GPUs. Both jobs sit half-allocated forever, holding all 16 GPUs at 0% utilization in a classic **gang-scheduling deadlock**.

Slurm natively **gang-schedules** multi-node jobs (all-or-nothing allocation) with fair-share and backfill out of the box. Kubernetes was originally built for stateless microservices; running HPC/AI batch cleanly on Kubernetes requires add-on batch schedulers like **Kueue**, **Volcano**, or **YuniKorn** plus operators like **Kubeflow Training Operator** or **KubeRay**.

## What I learned

Both **Slurm** and **Kubernetes** schedule compute onto clusters of Linux machines, but they were engineered for fundamentally different primary workloads.

### Slurm vs. Kubernetes side-by-side

| Dimension | Slurm | Kubernetes (with batch add-ons like Kueue / Volcano) |
| --- | --- | --- |
| **Native workload** | Tightly coupled MPI, multi-node GPU training, large job arrays | Long-running services, APIs, inference serving (vLLM, Ray Serve), cloud-native pipelines |
| **Gang scheduling** | Built-in (`--nodes=16` waits until all 16 nodes are simultaneously free) | Requires add-on scheduler (**Kueue**, **Volcano**, or **Coscheduling**) |
| **Fair-share & backfill** | Built-in, battle-tested for decades (`PriorityWeightFairshare`, `sched/backfill`) | Emerging via **Kueue** (ClusterQueues, cohorts, preemption) |
| **Bare-metal overhead** | Minimal (~0% virtualization/overlay overhead; native InfiniBand/RDMA & Lustre) | Container runtime + CNI + device plugins (RDMA/InfiniBand needs SR-IOV / NVIDIA Network Operator) |
| **Multi-tenancy & isolation** | Shared POSIX UID/GID + cgroups; assumes trusted/semi-trusted academic users | Strong namespace, RBAC, network-policy, and container isolation |
| **Auto-healing / resilience** | Batch job fails or requeues if a node dies | Automatically restarts crashed pods and reschedules onto healthy nodes |
| **Operational model** | `sbatch` / `srun` / SSH / shared POSIX `/home` & `/scratch` | Declarative YAML (`Job`, `PyTorchJob`, `RayJob`), `kubectl`, GitOps, OCI registries |

### Convergence: Slurm on Kubernetes and Kubernetes alongside Slurm

Modern AI/HPC centers increasingly avoid an "all-or-nothing" choice:
- **Use Slurm** when your cluster is dominated by tightly coupled multi-node MPI simulations, massive PyTorch/Megatron pre-training runs, and researchers who expect SSH + shared Lustre + Lmod/Apptainer.
- **Use Kubernetes** when you need elastic **model serving / inference**, microservices, CI/CD, multi-tenant web apps, or unified cloud-native MLOps alongside moderate batch workloads (via **Kueue** + **KubeRay**).
- **Hybrid approaches:** Projects like **Slinky** (SchedMD's Slurm-on-Kubernetes integration) let organizations manage bare-metal nodes with Kubernetes while still presenting Slurm partitions to HPC researchers.

## Why it matters

- Choosing the wrong orchestrator creates months of friction—trying to run low-latency inference APIs on Slurm is painful, and trying to run 128-node InfiniBand MPI on vanilla Kubernetes without gang scheduling and RDMA operators leads to deadlocks and poor scaling.
- Knowing **Kueue** and **Volcano** bridges the vocabulary gap between HPC sysadmins and cloud-native platform engineers.

## Example or commands

### Same 4-task parallel batch job: Slurm vs. Kubernetes

**In Slurm (`job.slurm`):**

```bash
#!/bin/bash
#SBATCH --job-name=sim-sweep
#SBATCH --array=0-3
#SBATCH --cpus-per-task=4
#SBATCH --mem=8G
#SBATCH --time=01:00:00

apptainer exec sim.sif ./run_sim --index "$SLURM_ARRAY_TASK_ID"
```

**In Kubernetes (`job.yaml` — indexed parallel Job):**

```yaml
apiVersion: batch/v1
kind: Job
metadata:
  name: sim-sweep
spec:
  completions: 4
  parallelism: 4
  completionMode: Indexed
  template:
    spec:
      restartPolicy: Never
      containers:
        - name: sim
          image: ghcr.io/org/sim:v1.2
          command: ["./run_sim", "--index", "$(JOB_COMPLETION_INDEX)"]
          resources:
            requests: { cpu: "4", memory: "8Gi" }
            limits: { cpu: "4", memory: "8Gi" }
```

*(Notice that Kubernetes `Job` handles independent indexed tasks natively, whereas a tightly coupled multi-node MPI/PyTorch job needs a `PyTorchJob` or `MPIJob` plus Kueue/Volcano for gang scheduling.)*

## Verification

Conceptual comparison and manifest syntax verified against Kubernetes `batch/v1` `Job` and Slurm `sbatch` specifications; not benchmarked head-to-head on bare metal.

## Gotchas and follow-up

- **Don't underestimate InfiniBand + GPUDirect on Kubernetes:** Getting full NDR InfiniBand RDMA bandwidth inside Kubernetes pods requires configuring the NVIDIA GPU Operator + Network Operator (SR-IOV / `rdma-shared-device-plugin`) and `IPC_LOCK` capabilities—something Slurm clusters get natively out of the box.
- **Storage expectations differ:** Slurm users expect every job to see `/home` and `/scratch` automatically; Kubernetes pods are ephemeral unless you explicitly mount PersistentVolumeClaims (`ReadWriteMany` via NFS/Lustre CSI drivers) or stream from S3.
- [ ] Read [Running Ray across multi-node GPU allocations on Slurm or Kubernetes](../../data-engineering/02-distributed-python/ray-on-slurm-and-kubernetes.md) for a concrete side-by-side deployment example.
- [ ] Next note: [Securing a multi-user cluster](securing-a-multi-user-cluster.md).

## Sources and related notes

- Kubernetes Batch & Kueue documentation: <https://kueue.sigs.k8s.io/>
- SchedMD Slinky (Slurm + Kubernetes): <https://github.com/SlinkyProject>
- Related: [Big Data and AI frameworks vs. HPC](../../data-engineering/01-foundations/big-data-vs-hpc-spark-dask-ray.md), [Introduction to Slurm](../02-using-a-cluster/introduction-to-slurm.md)
