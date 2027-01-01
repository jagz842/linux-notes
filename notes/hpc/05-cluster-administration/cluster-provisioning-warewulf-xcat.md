# Cluster provisioning with Warewulf or xCAT

Added: 2027-01-01
Topic: hpc/05-cluster-administration
Status: to-review

[HPC roadmap](../README.md)

## When a "quick hotfix" on 12 nodes created a snowflake cluster

After an emergency security patch, an admin SSHes into 64 compute nodes with a `for` loop to upgrade a library. Four nodes were powered off for maintenance and missed the update; two had full `/var` disks and failed mid-upgrade. Weeks later, MPI jobs crash randomly whenever Slurm schedules them onto those six drifted nodes.

On a cluster provisioned with **stateless PXE boot** (Warewulf or xCAT), compute nodes have no drifted local OS. You rebuild one golden image on the head node, reboot the compute nodes, and all 64 come back bit-for-bit identical in two minutes.

## What I learned

HPC compute nodes are treated as **cattle, not pets**. Instead of installing Linux manually on each server, a **provisioning server** (head/management node) boots compute nodes over the network using **PXE / iPXE**, DHCP, TFTP/HTTP, and an **OS image**.

### Stateless (diskless) vs. Stateful provisioning

| Model | How compute nodes boot | Pros | Cons |
| --- | --- | --- | --- |
| **Stateless (RAM-boot / diskless)** | Node PXE-boots kernel + compressed rootfs image directly into RAM | Zero configuration drift; instant clean recovery via reboot; no OS disk required | Uses ~1–3 GB of RAM for the OS; local NVMe is left purely for `$TMPDIR` scratch |
| **Stateful (diskful)** | Provisioner partitions local disk and writes the OS image to it | Preserves full RAM; survives head-node outage during reboot | Harder to keep identical across reboots; requires re-imaging to wipe drift |

### Warewulf 4 vs. xCAT (and OpenHPC)

| Tool | Architecture & style | Typical fit |
| --- | --- | --- |
| **Warewulf 4** | Modern, Go-based, stateless-first; builds node images directly from **OCI / Docker / Apptainer container images** and layers per-node **overlays** (`/etc/hosts`, `munge.key`, `slurm.conf`) | Small-to-large clusters, OpenHPC recipes, teams wanting Git-friendly container-based node images |
| **xCAT** | Mature, feature-rich, database-backed (`tabedit`); supports stateless, stateful, IPMI/BMC hardware control (`rpower`, `rcons`), and hierarchical service nodes | Very large enterprise/university clusters needing deep hardware lifecycle management (note: upstream xCAT development slowed; many sites pair Warewulf + Confluent/Ansible) |

### The network boot sequence

1. Compute node powers on with **PXE** enabled on its management NIC.
2. **DHCP** on the head node maps the node's MAC address to a fixed IP (e.g., `10.0.1.11` → `c01`) and points it to **iPXE**.
3. **iPXE** fetches the kernel, initramfs, and rootfs image over **HTTP** (much faster than legacy TFTP).
4. **Overlays** inject cluster-specific files (`/etc/munge/munge.key`, `/etc/slurm/slurm.conf`, `/etc/fstab`, SSH host keys) as the node boots.

## Why it matters

- Eliminates configuration drift across dozens or thousands of compute nodes.
- Upgrading a kernel, Slurm version, or InfiniBand driver becomes a repeatable image build + rolling drain/reboot rather than fragile live patching.

## Example or commands

### Typical Warewulf 4 workflow (illustrative)

```bash
# 1. Import an OCI container image as the compute node OS image
sudo wwctl container import docker://ghcr.io/warewulf/warewulf-rockylinux:9 rockylinux-9

# 2. Customize the image (install slurmd, munge, chrony, NFS client, etc.)
sudo wwctl container exec rockylinux-9 /bin/bash
# (inside container shell: dnf install -y slurm-slurmd munge chrony nfs-utils && exit)

# 3. Rebuild the compressed boot image
sudo wwctl container build rockylinux-9

# 4. Register a compute node and assign it the image + network config
sudo wwctl node add c01 --netdev eth0 --ipaddr 10.0.1.11 --hwaddr 52:54:00:12:34:01
sudo wwctl node set c01 --container rockylinux-9

# 5. Add cluster config files to the system overlay and rebuild overlays
sudo wwctl overlay import system /etc/munge/munge.key /etc/munge/munge.key
sudo wwctl overlay import system /etc/slurm/slurm.conf /etc/slurm/slurm.conf
sudo wwctl overlay build
```

### Managing node power and console via IPMI (out-of-band BMC)

```bash
# Check power state and force PXE boot on next reset via IPMI
ipmitool -I lanplus -H 10.0.2.11 -U admin -P "$BMC_PASS" chassis bootdev pxe
ipmitool -I lanplus -H 10.0.2.11 -U admin -P "$BMC_PASS" power cycle
```

## Verification

Not yet tested on bare-metal PXE hardware; `wwctl` commands follow Warewulf 4 documentation and `ipmitool` commands are standard IPMI v2.0 syntax.

## Gotchas and follow-up

- **Isolate the provisioning DHCP network:** Never run a cluster PXE/DHCP server on a shared campus or corporate VLAN—rogue DHCP leases will break workstations and trigger network security alerts.
- **Protect secrets in overlays:** Files like `/etc/munge/munge.key` served over HTTP overlays should only be reachable on the private management VLAN (and Warewulf 4 supports privileged-port/runtime overlay restrictions).
- **Use OpenHPC recipes as a reference:** OpenHPC publishes tested step-by-step installation guides combining Warewulf + Slurm + Lmod + InfiniBand on Rocky Linux / AlmaLinux / openSUSE.
- [ ] Review the OpenHPC Warewulf + Slurm install guide and test PXE booting a VM compute node in KVM/libvirt.
- [ ] Next note: [Slurm administration: munge, slurmctld, slurmd, and slurmdbd](slurm-administration-munge-daemons.md).

## Sources and related notes

- Warewulf 4 documentation: <https://warewulf.org/docs/>
- OpenHPC install guides: <https://openhpc.community/downloads/>
- Related: [Anatomy of an HPC cluster](../01-foundations/anatomy-of-an-hpc-cluster.md), [KVM](../../virtualization/KVM.md), [Ansible](../../ansible/readme.md)
