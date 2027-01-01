# Web access to the cluster with Open OnDemand

Added: 2027-01-01
Topic: hpc/05-cluster-administration
Status: to-review

[HPC roadmap](../README.md)

## When biology researchers stopped abandoning the cluster over SSH and X11

A university deploys a 40-node GPU cluster, but half the biology and social-science labs still run notebooks on their laptops because SSH key setup, `sbatch` scripts, and X11 forwarding for RStudio or ParaView are too steep a barrier.

Deploying **Open OnDemand (OOD)** on a dedicated web portal node gave users a browser-based login (backed by institutional SSO/OIDC) with a file browser, visual job composer, and one-click **JupyterLab**, **RStudio Server**, **VS Code**, and **Remote Desktop** sessions—all scheduled transparently as normal Slurm jobs on compute nodes.

## What I learned

**Open OnDemand** (developed by the Ohio Supercomputer Center) is the standard open-source web portal for HPC clusters. It does **not** replace Slurm—it wraps Slurm, SSH, and your shared filesystems in an authenticated HTTPS interface.

### How Open OnDemand works under the hood

| Component | Role |
| --- | --- |
| **Apache HTTPD + OIDC / LDAP / PAM auth** | Terminates HTTPS and authenticates the user via campus SSO (Shibboleth, Keycloak, Entra ID) or LDAP |
| **Per-user NGINX (PUN)** | Once authenticated, OOD spawns a lightweight NGINX process running **as that user's own Linux UID/GID**, enforcing normal POSIX filesystem and Slurm permissions |
| **Cluster config (`/etc/ood/config/clusters.d/*.yml`)** | Tells OOD how to submit and query jobs via Slurm (`sbatch`, `squeue`, `scancel`) and where login nodes live |
| **Interactive Apps** | Web forms (partitions, hours, CPUs, GPUs, module/container) that generate a Slurm batch script, launch Jupyter/RStudio/VNC on a **compute node**, and reverse-proxy the compute node's port safely back to the user's browser |

### Built-in features users get out of the box

- **Files app:** Upload, download, edit, and view files in `/home`, `/project`, and `/scratch` directly in the browser.
- **Jobs app:** Visual Job Composer and Active Jobs monitor (wrapping `squeue` / `sacct`).
- **Shell access:** Browser-based SSH terminal to login nodes (no PuTTY/OpenSSH setup needed).
- **Interactive Apps:** JupyterLab, RStudio, MATLAB, VS Code Server, and GPU-accelerated Virtual Desktops (noVNC + TurboVNC) running on compute nodes—never overloading login nodes.

## Why it matters

- Lowers the barrier to HPC for researchers who live in Jupyter, RStudio, or GUI visualization tools without sacrificing Slurm resource accounting or cgroup isolation.
- Eliminates unsafe workarounds like users running Jupyter directly on login nodes or opening raw unauthenticated ports on compute nodes.

## Example or commands

### Minimal Slurm cluster definition (`/etc/ood/config/clusters.d/labcluster.yml`)

```yaml
---
v2:
  metadata:
    title: "Lab HPC Cluster"
  login:
    host: "login01.cluster.local"
  job:
    adapter: "slurm"
    cluster: "labcluster"
    bin: "/usr/bin"
    conf: "/etc/slurm/slurm.conf"
```

### Portal configuration essentials (`/etc/ood/config/ood_portal.yml`)

```yaml
servername: ondemand.cluster.local
ssl:
  - 'SSLCertificateFile "/etc/pki/tls/certs/ondemand.crt"'
  - 'SSLCertificateKeyFile "/etc/pki/tls/private/ondemand.key"'
host_regex: 'c[0-9]+\.cluster\.local'
node_uri: '/node'
rnode_uri: '/rnode'
```

After editing `ood_portal.yml`, regenerate the Apache config and reload:

```bash
sudo /opt/ood/ood-portal-generator/sbin/update_ood_portal
sudo systemctl reload httpd
```

### How an Interactive App connects safely

1. User clicks **Launch** on the JupyterLab form (e.g., 4 CPUs, 16 GB RAM, 2 hours).
2. OOD submits a Slurm job that starts `jupyter lab` on compute node `c03` on a random high port with a one-time password/token.
3. Compute node `c03` writes `connection.yml` (host, port, password) to the user's shared `/home/$USER/ondemand/data/sys/dashboard/batch_connect/...` directory.
4. OOD reads `connection.yml` and proxies `https://ondemand.cluster.local/node/c03/<port>/` directly to the user's browser.

## Verification

Not yet deployed on a live portal VM; YAML schemas (`clusters.d/*.yml`, `ood_portal.yml`) and `update_ood_portal` follow official Open OnDemand 3.x documentation.

## Gotchas and follow-up

- **Restrict `host_regex` strictly to compute nodes:** Never set `host_regex: '.*'`—that would turn the OOD reverse proxy into an open SSRF proxy into your internal management and IPMI networks.
- **Put OOD on its own node (not the Slurm controller):** Running Apache + dozens of per-user NGINX processes can consume significant RAM and CPU; keep it isolated from `slurmctld`.
- **Pair Interactive Apps with Apptainer containers:** Shipping JupyterLab or RStudio inside a tested `.sif` container avoids broken user `~/.local` Python environments.
- [ ] Read the [Containerized simulation environments case study](../case-studies/containerized-simulation-environments.md) to see how Open OnDemand pairs with Apptainer and Slurm in production.
- [ ] Next note: [Cluster monitoring with Prometheus and Grafana](cluster-monitoring-prometheus-grafana.md).

## Sources and related notes

- Open OnDemand documentation: <https://osc.github.io/ood-documentation/latest/>
- Related: [Case study: containerized simulation environments on a Slurm cluster](../case-studies/containerized-simulation-environments.md), [Interactive jobs with `srun` and `salloc`](../02-using-a-cluster/interactive-jobs-srun-salloc.md)
