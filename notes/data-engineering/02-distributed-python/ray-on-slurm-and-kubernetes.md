# Running Ray across multi-node GPU allocations on Slurm or Kubernetes

Added: 2027-01-01
Topic: data-engineering/02-distributed-python
Status: to-review

[Data engineering roadmap](../README.md) · [HPC roadmap](../../hpc/README.md)

## When two Ray jobs on the same shared node crashed each other

Two researchers submit Ray jobs to the same Slurm cluster and land on the same multi-GPU compute node. Both scripts run `ray start --head --port=6379`. The second job either fails to bind port `6379` or accidentally connects its workers to the *other* user's Ray head node, mixing workloads and crashing both runs.

Deploying Ray reliably in production means handling **isolation, port selection, networking, and lifecycle**—which works differently on **Slurm (HPC)** than on **Kubernetes (cloud/on-prem)**.

## What I learned

Ray needs a **head node** and one or more **worker nodes** that can reach each other over TCP. How you start, isolate, and tear down that cluster depends on whether your infrastructure is **Slurm** or **Kubernetes**.

### Slurm vs. Kubernetes (KubeRay) for Ray

| Dimension | Ray on **Slurm** (HPC) | Ray on **Kubernetes (KubeRay)** |
| --- | --- | --- |
| **Cluster lifetime** | Ephemeral: created at `sbatch` job start, destroyed when job ends | Long-lived (`RayCluster` / `RayService`) or per-job (`RayJob`) |
| **Best workload** | Batch multi-node GPU training (`Ray Train`), hyperparameter sweeps (`Ray Tune`), offline batch inference (`Ray Data`) | Online LLM/model serving (`Ray Serve`), elastic autoscaling, multi-tenant platforms |
| **Node isolation** | Shared OS unless `--exclusive` is requested; must pick unique ports and temp dirs | Each pod has its own isolated network IP, filesystem, and `/dev/shm` |
| **Autoscaling** | Fixed node count for the duration of the `sbatch` job | Native pod autoscaling (add/remove GPU worker pods dynamically) |
| **GPU interconnect** | Usually InfiniBand / RoCE + NVLink (NCCL tuned out of the box) | Cloud EFA/InfiniBand or standard VPC networking (requires extra device plugins) |

### Key things to get right on Slurm

1. **Request exclusive nodes (`--exclusive`) when possible** for multi-node GPU jobs so ports (`6379`, dashboard `8265`) and `/dev/shm` don't collide with other users.
2. **Pick a dynamic port** (e.g., derived from `$SLURM_JOB_ID`) and a per-job `--temp-dir` (in `$SLURM_TMPDIR`) if nodes are shared.
3. **Pass `--num-cpus` and `--num-gpus` explicitly** to `ray start` matching your `#SBATCH` flags—otherwise Ray detects *all* CPUs/GPUs on the physical host and oversubscribes the node.
4. **Use `srun --nodes=1 --ntasks=1 -w "$node"`** to place the head on node 0 and one worker daemon on each remaining node.

### How KubeRay works on Kubernetes

Instead of writing bash loops around `ray start`, **KubeRay** is a Kubernetes Operator that introduces three Custom Resource Definitions (CRDs):

| CRD | Purpose |
| --- | --- |
| **`RayCluster`** | Manages a head pod + autoscaling worker pod groups (CPU and GPU pools) |
| **`RayJob`** | Automatically spins up a `RayCluster`, submits your Python entrypoint, and tears the cluster down when finished |
| **`RayService`** | Zero-downtime rolling upgrades and high availability for `Ray Serve` endpoints |

## Why it matters

- Running Ray on Slurm unlocks multi-node GPU supercomputers for modern Python AI frameworks without waiting for a separate Kubernetes cluster.
- Running KubeRay on Kubernetes is the standard way to serve models (`Ray Serve` / `vLLM`) with 24/7 uptime, health checks, and autoscaling—things Slurm is not designed for.
- Explicitly setting `--num-cpus`, `--num-gpus`, and `--temp-dir` prevents the most common multi-user collisions on HPC clusters.

## Example or commands

### Production-safe multi-node GPU Ray script on Slurm (`ray_slurm.sh`)

```bash
#!/bin/bash
#SBATCH --job-name=ray_train_2node
#SBATCH --partition=gpu
#SBATCH --nodes=2
#SBATCH --ntasks-per-node=1
#SBATCH --cpus-per-task=16
#SBATCH --gpus-per-node=4
#SBATCH --mem=128G
#SBATCH --exclusive
#SBATCH --time=04:00:00
#SBATCH --output=logs/%x-%j.out

set -euo pipefail

module purge
module load cuda/12.4 python/3.11.6
source /project/lab/venvs/ray-env/bin/activate

# Derive a unique port from SLURM_JOB_ID to avoid collisions on shared nodes
port=$(( 6379 + (SLURM_JOB_ID % 1000) ))
ray_tmp="${SLURM_TMPDIR:-/tmp}/ray_${SLURM_JOB_ID}"

# Resolve allocated nodes and head node IP
nodes=$(scontrol show hostnames "$SLURM_JOB_NODELIST")
nodes_array=($nodes)
head_node=${nodes_array[0]}
head_ip=$(srun --nodes=1 --ntasks=1 -w "$head_node" hostname --ip-address | awk '{print $1}')
ip_head="${head_ip}:${port}"

echo "Starting Ray head on $head_node ($ip_head)"
srun --nodes=1 --ntasks=1 -w "$head_node" \
    ray start --head --node-ip-address="$head_ip" --port="$port" \
    --temp-dir="$ray_tmp" \
    --num-cpus="$SLURM_CPUS_PER_TASK" --num-gpus="$SLURM_GPUS_PER_NODE" \
    --block &
sleep 10

# Start workers on remaining nodes
worker_num=$((SLURM_JOB_NUM_NODES - 1))
for ((i = 1; i <= worker_num; i++)); do
    node_i=${nodes_array[$i]}
    echo "Starting Ray worker $i on $node_i"
    srun --nodes=1 --ntasks=1 -w "$node_i" \
        ray start --address="$ip_head" \
        --temp-dir="$ray_tmp" \
        --num-cpus="$SLURM_CPUS_PER_TASK" --num-gpus="$SLURM_GPUS_PER_NODE" \
        --block &
    sleep 5
done

# Run the driver script against the cluster
export RAY_ADDRESS="$ip_head"
python3 -u train_distributed.py
```

### Minimal KubeRay `RayJob` manifest snippet (Kubernetes)

```yaml
apiVersion: ray.io/v1
kind: RayJob
metadata:
  name: ray-tune-job
spec:
  entrypoint: python3 tune_lab.py
  shutdownAfterJobFinishes: true
  rayClusterSpec:
    rayVersion: "2.40.0"
    headGroupSpec:
      rayStartParams: {}
      template:
        spec:
          containers:
            - name: ray-head
              image: rayproject/ray:2.40.0-py311
              resources:
                limits: { cpu: "4", memory: "8Gi" }
    workerGroupSpecs:
      - replicas: 2
        groupName: gpu-workers
        rayStartParams: {}
        template:
          spec:
            containers:
              - name: ray-worker
                image: rayproject/ray-ml:2.40.0-py311-gpu
                resources:
                  limits: { cpu: "8", memory: "32Gi", nvidia.com/gpu: "1" }
```

## Verification

Not yet tested on a live multi-node Slurm GPU cluster or KubeRay cluster. The Slurm launch script and KubeRay `RayJob` spec follow the official Ray on Slurm and KubeRay v1 documentation. Verify `hostname --ip-address` returns the cluster's internal interconnect IP (not `127.0.0.1` or an IPv6 address) on your target site.

## Gotchas and follow-up

- **`ray_tmp` path length limit (107 bytes):** Ray creates Unix domain sockets inside `--temp-dir`. Deep paths like `/scratch/department/group/username/project/run_2027_01_01/ray_tmp` exceed Linux's 107-byte socket path limit and crash `ray start`. Keep `--temp-dir` short (e.g., `/tmp/ray_$SLURM_JOB_ID`).
- **Multiple IPs on compute nodes:** `hostname --ip-address` can print both IPv4 and IPv6 addresses (or Ethernet + InfiniBand). Pick the specific cluster fabric IPv4 address (e.g., `ip -4 -o addr show ib0 | awk '{print $4}' | cut -d/ -f1`).
- **NCCL over InfiniBand inside Ray Train:** For multi-node GPU training, ensure `NCCL_SOCKET_IFNAME` points at the fast fabric interface (e.g., `ib0`), just as you would for raw PyTorch DDP on Slurm.
- [ ] On a Slurm VM or cluster, test the head-node startup (`ray start --head --block &` + `ray status`) and confirm `ray status` reports the exact allocated CPU/GPU count.
- [ ] Level 2 complete! Next: [Spark architecture: driver, executors, DAGs, stages, and tasks](../03-apache-spark/spark-architecture-driver-executors-dags.md).

## Sources and related notes

- Ray on Slurm guide: <https://docs.ray.io/en/latest/cluster/vms/user-guides/community/slurm.html>
- KubeRay documentation: <https://docs.ray.io/en/latest/cluster/kubernetes/index.html>
- Related: [Ray for AI/ML](ray-for-ai-ml.md), [Running Dask on a Slurm cluster](dask-on-slurm.md), [Slurm job scripts with `sbatch`](../../hpc/02-using-a-cluster/slurm-job-scripts-sbatch.md)
