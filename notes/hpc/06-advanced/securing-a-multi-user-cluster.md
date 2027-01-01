# Securing a multi-user cluster

Added: 2027-01-01
Topic: hpc/06-advanced
Status: to-review

[HPC roadmap](../README.md)

## When one compromised student SSH key turned 64 GPU nodes into a cryptominer

A graduate student reuses a weak password on a public-facing login node without MFA. An attacker logs in, drops a disguised binary named `python3` in `/tmp`, and submits a 200-task Slurm job array across the GPU partition. Because compute nodes had unrestricted outbound internet access, the jobs connect to a mining pool and burn $15,000 of electricity before anyone notices the spike in `squeue`.

Hardening the cluster with **SSH key + MFA on login nodes**, **no outbound internet from compute nodes**, **`pam_slurm_adopt`** (blocking idle SSH to compute nodes), **strict cgroups**, and **Apptainer instead of rootful Docker** closed the entire attack chain.

## What I learned

HPC clusters are unusually sensitive security targets: hundreds of untrusted users share the same login nodes, parallel filesystems, and high-value GPU compute nodes. Security in HPC is about **defense in depth** without crippling scientific productivity.

### Core security layers of a multi-user HPC cluster

| Layer | Controls & best practices | Threat mitigated |
| --- | --- | --- |
| **Perimeter & Access** | SSH keys + **MFA** (Duo/OIDC/TOTP) on login nodes; disable password auth and root SSH; put management/IPMI/BMC interfaces on an isolated, firewalled VLAN | Credential stuffing, brute force, BMC/IPMI takeover |
| **Network segmentation** | Compute nodes have **no direct inbound or outbound internet** (route approved package pulls through a logged proxy or mirror on the head/DTN node) | Cryptomining pools, reverse shells, silent data exfiltration |
| **Compute-node access** | Use **`pam_slurm_adopt`** (or `pam_access`) so users can only SSH into a compute node where they currently own a running Slurm job, and their SSH session is placed inside that job's cgroup | Users bypassing Slurm to run hidden jobs on compute nodes |
| **Containers** | Use **Apptainer (Singularity)** or rootless Podman—**never** grant users `docker` group access | Adding a user to the `docker` group is equivalent to giving them cluster-wide `root` |
| **Secrets & Auth** | Protect `/etc/munge/munge.key` (`0400 munge:munge`), `slurmdbd.conf` (`0600 slurm:slurm`), TLS for LDAP (`ldaps://`) and Open OnDemand; use `root_squash` on NFS | Forged Slurm credentials (impersonating any user, including `root`), credential sniffing |
| **Job isolation & cleanup** | Slurm `task/cgroup` + `proctrack/cgroup` + `job_container/tmpfs` (private `/tmp` per job); Slurm **Prolog/Epilog** scripts to wipe stray processes and scratch `$TMPDIR` | Cross-job data leaks in `/tmp`, runaway memory/CPU DoS |
| **Patching & Auditing** | Stateless image rebuilds for fast kernel/OpenSSH/Slurm CVE patching; `auditd` + centralized immutable logging (`rsyslog`/Loki) | Local privilege escalation (e.g., kernel CVEs) and log tampering |

### Why rootful Docker is forbidden on shared HPC clusters

If a user belongs to the `docker` group on a shared node, they can run:
```bash
docker run -v /:/host -it alpine chroot /host sh
```
and instantly gain `root` on the node—where they can steal `/etc/munge/munge.key` and impersonate any user on the entire cluster. **Apptainer** runs containers strictly as the calling user's own unprivileged UID/GID, so a user inside a container has the exact same permissions as outside.

## Why it matters

- A single stolen `/etc/munge/munge.key` or `docker` group membership compromises the entire cluster, not just one node.
- Simple controls—MFA, egress filtering on compute nodes, `pam_slurm_adopt`, and Apptainer—prevent 95% of real-world HPC security incidents.

## Example or commands

### Quick read-only security audit on a cluster node

```bash
# 1. Verify MUNGE key and Slurm DB config permissions
ls -l /etc/munge/munge.key /etc/slurm/slurmdbd.conf

# 2. Check that no unprivileged users are in the docker group
getent group docker

# 3. Verify SSH hardening on login nodes (PasswordAuthentication no, PermitRootLogin no)
sudo sshd -T | grep -E '^(passwordauthentication|permitrootlogin|pubkeyauthentication|authenticationmethods)'

# 4. Verify NFS exports enforce root_squash
sudo exportfs -v | grep -E 'root_squash|no_root_squash'
```

### Enabling `pam_slurm_adopt` on compute nodes (conceptual)

In `/etc/pam.d/sshd` on compute nodes, placing `pam_slurm_adopt.so` in the `account` stack denies SSH login to any non-root user who does not have an active Slurm allocation on that node, and automatically moves permitted SSH sessions into the job's Slurm cgroup.

### Level 6 project: run a containerized GPU or MPI workload through Slurm

To complete Level 6 (and the entire HPC roadmap) hands-on:
1. Pull or build an **Apptainer** `.sif` image containing Open MPI (or a CUDA/PyTorch runtime if you have a GPU node):
   ```bash
   apptainer pull ubuntu-mpi.sif docker://ubuntu:24.04
   ```
   *(Or build from a `.def` file matching the host's MPI ABI for hybrid MPI.)*
2. Verify that inside the container, `id` shows your **exact unprivileged UID/GID** (never `root`).
3. Submit a Slurm batch job that runs the workload inside the `.sif` container (`srun apptainer exec --nv ...` for GPUs, or `srun apptainer exec ...` for MPI) with private `$TMPDIR` staging and verify the job completes cleanly in `sacct` and `seff`.

## Verification

Not yet audited on a live multi-user production cluster; `sshd -T`, `getent group`, `exportfs -v`, and Apptainer UID preservation behavior are standard Linux/OpenSSH/Apptainer practices.

## Gotchas and follow-up

- **Never allow `root` to submit Slurm jobs unnecessarily, and monitor `slurm.conf` `SlurmUser`:** Run `slurmctld` as an unprivileged `slurm` user (`SlurmUser=slurm`), not `root`.
- **Disable user namespaces only if you understand the trade-off:** Unprivileged Linux user namespaces are a frequent kernel CVE surface, yet Apptainer/Podman rely on them when running rootless; keep compute-node kernels patched promptly via stateless image rebuilds.
- **Keep `/tmp` private per job (`job_container/tmpfs`):** Prevents one user on a shared compute node from reading temporary files or Unix sockets created by another user's job.
- [ ] Run the read-only security audit commands above on your lab VMs.
- [ ] Complete the Level 6 containerized Slurm project.
- [ ] Full HPC roadmap complete! Review unchecked entries in [Latest learning](../../../docs/LATEST.md) as you work through the labs.

## Sources and related notes

- Slurm `pam_slurm_adopt` documentation: <https://slurm.schedmd.com/pam_slurm_adopt.html>
- Apptainer Security Guide: <https://apptainer.org/docs/user/latest/security.html>
- Related: [SSH hardening](../../ssh/ssh-hardening.md), [Hardening a Linux server](../../cryptography/08-defending-linux/hardening-a-linux-server.md), [Singularity containers](../../virtualization/singularity/README.md), [Case study: containerized simulation environments on a Slurm cluster](../case-studies/containerized-simulation-environments.md)
