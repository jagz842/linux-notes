# HPC in the cloud

Added: 2027-01-01
Topic: hpc/06-advanced
Status: to-review

[HPC roadmap](../README.md)

## When "bursting to the cloud" cost 3× more than expected because of data egress

An engineering team spins up an elastic 64-node Slurm cluster in the cloud to finish a 48-hour CFD sprint ahead of a deadline. Compute costs come in right on budget (~$4,200). At the end of the month, the cloud bill is $11,800: they had left a 50 TB managed Lustre filesystem running idle for three weeks after the jobs finished, and downloaded 25 TB of raw simulation frames back to their on-prem NAS—paying ~$0.09/GB in **data egress** fees.

Cloud HPC is powerful for bursty workloads and instant access to the latest GPUs, but only when you design around **elastic scale-to-zero compute**, **ephemeral scratch**, and **in-cloud post-processing**.

## What I learned

Major cloud providers now offer true HPC-grade building blocks—RDMA interconnects, managed parallel filesystems, and Slurm cluster orchestrators—so you can spin up a Slurm cluster in 15 minutes and tear it down when the project ends.

### Cloud HPC vs. On-Premises HPC

| Dimension | On-Premises Cluster | Cloud HPC (AWS / Azure / GCP) |
| --- | --- | --- |
| **Economics** | High upfront CapEx; cheapest per core-hour when utilization is sustained (>70%) | Pay-as-you-go OpEx; cheapest for spiky/bursty deadlines or short experiments |
| **Queue wait time** | Minutes to days during peak periods | Near-zero (nodes auto-scale on demand via Slurm, subject to regional quota/capacity) |
| **Hardware freshness** | Fixed for 4–6 year refresh cycle | Instant access to newest CPUs/GPUs (H100/H200/B200) per job |
| **Interconnect** | Native InfiniBand / Slingshot | Cloud RDMA: AWS **EFA** (~10–15 µs), Azure **InfiniBand** (native NDR/HDR on HB/ND VMs), GCP **gVNIC/RDMA** |
| **Biggest hidden cost** | Power, cooling, and sysadmin staff | **Idle parallel storage** (FSx/Managed Lustre) and **data egress** charges |

### Major cloud HPC stacks

| Provider | Slurm cluster deployer | High-speed interconnect | Managed parallel storage |
| --- | --- | --- | --- |
| **AWS** | **AWS ParallelCluster** | Elastic Fabric Adapter (**EFA**, libfabric/SRD) | Amazon FSx for Lustre (linked to S3) |
| **Azure** | **Azure CycleCloud** | Native **InfiniBand** (HBv4, ND H100 v5) | Azure Managed Lustre / Azure NetApp Files |
| **Google Cloud** | **Cluster Toolkit** (`gcluster`) | Tier-1 / gVNIC + GPUDirect-TCPX / RDMA | Managed Lustre / Cloud Storage FUSE |

### How elastic Slurm works in the cloud

1. Only a tiny, cheap **head node** runs 24/7 (costing pennies/hour).
2. All compute partitions start at **0 running VMs** (`IDLE~` / powered-down state in Slurm).
3. When a user runs `sbatch -N 8`, Slurm's **ResumeProgram** calls the cloud API to boot 8 HPC instances in the same placement group, mounts Lustre/NFS, and starts the job (~2–4 minutes boot time).
4. After `SuspendTime` (e.g., 10 minutes idle), Slurm's **SuspendProgram** terminates the VMs automatically—bringing compute cost back to **$0**.

## Why it matters

- Lets small teams run 1,000-core or 32-GPU sprints without buying a data center.
- Knowing how to pair **object storage (S3/GCS/Blob)** for long-term data with **ephemeral Lustre** only during active runs prevents runaway cloud bills.

## Example or commands

### Minimal AWS ParallelCluster YAML skeleton (`cluster-config.yaml`)

```yaml
Region: us-east-1
Image:
  Os: ubuntu2204
HeadNode:
  InstanceType: c6i.large
  Networking:
    SubnetId: subnet-xxxxxxxx
  Ssh:
    KeyName: my-hpc-key
Scheduling:
  Scheduler: slurm
  SlurmQueues:
    - Name: compute
      ComputeResources:
        - Name: hpc-nodes
          InstanceType: hpc7a.96xlarge   # 192-core AMD EPYC + EFA
          MinCount: 0                    # Scale to zero when idle
          MaxCount: 16
          Efa:
            Enabled: true
      Networking:
        SubnetIds: [subnet-xxxxxxxx]
        PlacementGroup:
          Enabled: true                  # Keep MPI nodes physically close
SharedStorage:
  - MountDir: /scratch
    Name: scratch-fsx
    StorageType: FsxLustre
    FsxLustreSettings:
      StorageCapacity: 1200
      ImportPath: s3://my-hpc-bucket/inputs
      ExportPath: s3://my-hpc-bucket/outputs
```

Deploying and tearing down:

```bash
# Create the cluster
pcluster create-cluster --cluster-name cfd-sprint --cluster-configuration cluster-config.yaml

# SSH into head node and use standard sbatch/squeue
pcluster ssh --cluster-name cfd-sprint -i ~/.ssh/my-hpc-key.pem

# Destroy everything (including Lustre!) when the sprint finishes
pcluster delete-cluster --cluster-name cfd-sprint
```

## Verification

Not yet deployed on a live cloud account; `pcluster` commands and YAML schema follow AWS ParallelCluster 3.x documentation.

## Gotchas and follow-up

- **Use Spot / Preemptible VMs only for fault-tolerant or checkpointed jobs:** Spot instances save 60%–80%, which is great for embarrassingly parallel job arrays or checkpointed ML runs, but terrible for tightly coupled 32-node MPI jobs (if 1 node is reclaimed, the entire MPI job aborts).
- **Visualize and reduce data *in* the cloud:** Run ParaView, Jupyter, or summary scripts inside the cloud and download only the final 50 MB plots/tables—never pull 20 TB of raw frames over the internet.
- **Set hard billing alarms and `MaxCount` caps:** A typo in `--array=1-10000` on an auto-scaling cloud cluster can spin up hundreds of expensive GPU instances in minutes if `MaxCount` and Slurm QOS limits aren't capped.
- [ ] Compare the cost of running a 16-node, 24-hour job on AWS/Azure/GCP pricing calculators (including 10 TB of Lustre and 5 TB of egress).
- [ ] Next note: [Slurm compared with Kubernetes for batch workloads](slurm-vs-kubernetes-batch-workloads.md).

## Sources and related notes

- AWS ParallelCluster docs: <https://docs.aws.amazon.com/parallelcluster/>
- Azure CycleCloud docs: <https://learn.microsoft.com/en-us/azure/cyclecloud/>
- Related: [Object storage (S3, MinIO) vs. HDFS vs. POSIX](../../data-engineering/01-foundations/object-storage-vs-hdfs-vs-posix.md), [Parallel filesystems](../05-cluster-administration/parallel-filesystems-lustre-beegfs-gpfs.md)
