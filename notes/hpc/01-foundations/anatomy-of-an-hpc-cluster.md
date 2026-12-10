# Anatomy of an HPC cluster

Added: 2026-12-10
Topic: hpc/01-foundations
Status: to-review

[HPC roadmap](../README.md)

## A common first-day mistake

A new user logs in to a university cluster over SSH, copies their analysis script across, and runs it straight away. The script uses every core it can find. Within minutes the terminal is slow for everyone else logged in, and an automated watchdog kills the process. The administrators then email to say the user ran a heavy job "on the login node".

The script was fine. The user just didn't know they had landed on a shared front door rather than on the machines meant for computing. Understanding a cluster's layout prevents this mistake.

## What I learned

An HPC cluster is many ordinary servers (**nodes**) linked by a fast network, sharing storage, and controlled by a **scheduler**. You don't pick a machine and run your program on it. You describe the resources you need, and the scheduler starts your job on suitable compute nodes when they are free.

### Node roles

| Node type | What it does | What you do there |
| --- | --- | --- |
| Login node | Entry point reached over SSH. Shared by every logged-in user | Edit files, compile small programs, submit and monitor jobs. **Never** run heavy computation |
| Head (management) node | Runs the scheduler controller and cluster services. Often hidden from users | Nothing as a user. Administrators manage the cluster from here |
| Compute node | Runs jobs. Usually many identical nodes, with lots of cores and memory | Nothing directly. The scheduler places your jobs here |
| GPU node | A compute node with accelerators such as NVIDIA A100 or H100 | Request it explicitly when the job needs GPUs |
| Large-memory node | A compute node with far more RAM, such as 1–4 TB | Request it for jobs that don't fit in normal memory |
| Storage node | Serves the shared filesystems | Nothing directly. You see it as mounted paths |
| Data-transfer node | A login-like node with fast external links | Copy large datasets in and out of the cluster |

Small clusters often combine roles, for example one machine acting as login, head, and storage node.

### The other building blocks

| Component | Purpose | Common examples |
| --- | --- | --- |
| Scheduler and resource manager | Queues jobs, decides when and where they run, and enforces limits | Slurm, PBS Pro and OpenPBS, IBM Spectrum LSF, HTCondor |
| Interconnect | Network between nodes. Parallel jobs need low latency and high bandwidth | InfiniBand, high-speed Ethernet with RoCE, HPE Slingshot |
| Shared storage | The same files visible from every node | NFS for home directories; Lustre, BeeGFS, or IBM Storage Scale (GPFS) for fast scratch |
| Software environment | Many versions of compilers and libraries installed side by side | Environment modules and Lmod, Spack, EasyBuild, Apptainer containers |
| Management network | A separate network for provisioning and hardware control | Ethernet with IPMI or Redfish |

### How a job flows through the cluster

1. You SSH to a login node.
2. You write a job script that states the resources needed, such as 2 nodes, 32 cores each, 64 GB memory, and 4 hours.
3. You submit it, for example with `sbatch job.sh` on Slurm. The job enters a queue.
4. The scheduler weighs priority, fair share, and free resources, then allocates compute nodes.
5. The job runs on those nodes. It reads and writes the shared filesystem, and parallel jobs talk over the interconnect.
6. The job ends. Its output files appear in your directory, and its usage is recorded for accounting.

### Storage areas you will usually see

| Area | Typical path | Characteristics |
| --- | --- | --- |
| Home | `/home/$USER` | Small quota, backed up, slower. Keep scripts and configuration here |
| Project or work | `/project/<group>` | Larger, shared with your group, sometimes backed up |
| Scratch | `/scratch/$USER` | Large and fast, **not** backed up, and old files are often purged automatically |
| Node-local disk | `/tmp` or `$TMPDIR` on the compute node | Fastest for temporary files, erased when the job ends |

Paths and policies differ between sites. Check your cluster's documentation.

## Why it matters

- Running work in the right place keeps the login node usable for everyone and avoids having your processes killed.
- Requesting resources accurately gets jobs started sooner. Over-requesting leaves you waiting longer in the queue.
- Putting data on the right storage tier avoids lost results, from scratch purges, and slow jobs, from heavy I/O on home directories.

## Example or commands

Run these on a login node to learn the cluster's layout. The commands are standard Slurm and Linux tools. Their output depends entirely on the site.

```bash
hostname                     # Which node am I on? Login nodes are often named login01 and so on
sinfo                        # Partitions and the state of their nodes
sinfo -N -l                  # One line per node, with CPUs, memory, and state
scontrol show node <node>    # Full details of one node: CPUs, memory, GPUs (GRES), features
scontrol show partition      # Limits for each partition, such as maximum run time
nproc; lscpu; free -h        # Resources of the node you are on
df -h /home /scratch         # Shared filesystems and their sizes
module avail                 # Software provided through environment modules
```

### Reading `sinfo` output

Illustrative output from a small cluster:

```text
PARTITION AVAIL  TIMELIMIT  NODES  STATE NODELIST
compute*     up 2-00:00:00      6  alloc node[01-06]
compute*     up 2-00:00:00      2   idle node[07-08]
gpu          up 1-00:00:00      1    mix gpu01
bigmem       up 7-00:00:00      1  drain mem01
```

| Column | Meaning |
| --- | --- |
| `PARTITION` | A named group of nodes, like a queue. `*` marks the default partition used when you don't name one |
| `AVAIL` | Whether the partition accepts jobs (`up`) or not (`down`) |
| `TIMELIMIT` | The longest run time a job may request, as `days-hours:minutes:seconds` |
| `NODES` | Number of nodes in this partition that are in this state |
| `STATE` | Node state (see below). Nodes in different states are listed on separate lines |
| `NODELIST` | The nodes, in compact form. `node[01-06]` means `node01` to `node06` |

| State | Meaning |
| --- | --- |
| `idle` | Free. A job could start here now |
| `alloc` | Fully allocated to jobs |
| `mix` | Partly allocated. Some CPUs or GPUs are still free |
| `drain` / `drng` | Taken out of service by an administrator. `drng` (draining) still has jobs running that are allowed to finish |
| `down` | Not responding or failed |

In the example, a short CPU job would start right away on `node07` or `node08`. A job asking for the `bigmem` partition would wait until `mem01` is returned to service.

## Verification

Not yet tested on a real cluster. The commands and the `sinfo` column meanings come from the Slurm documentation, and the sample output is illustrative. Check them against a Slurm VM in the Level 2 lab.

## Gotchas and follow-up

- Login nodes look exactly like normal servers. Use `hostname` and the site documentation to check where you are.
- Compiling large projects on a login node can also be restricted. Some sites ask you to use an interactive job instead.
- Scratch is not backed up. Copy results you need to keep to project or home storage.
- [ ] Find out which scheduler and storage layout a real cluster you can access uses, and record it.
- [ ] Next: [Types of parallelism](../README.md#level-1-foundations).

## Sources and related notes

- Slurm quick start user guide: <https://slurm.schedmd.com/quickstart.html>
- `sinfo` manual, including node states: <https://slurm.schedmd.com/sinfo.html>
- `scontrol` manual: <https://slurm.schedmd.com/scontrol.html>
- Top500, a list of the fastest supercomputers: <https://www.top500.org/>
- Related: [Singularity containers](../../virtualization/singularity/README.md), [NVIDIA A100](../../kernel/gpu/Nvidia-A100.md), [SSH](../../ssh/README.md)
