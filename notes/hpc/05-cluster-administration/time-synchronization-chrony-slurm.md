# Time synchronization with chrony, and why Slurm depends on it

Added: 2027-01-01
Topic: hpc/05-cluster-administration
Status: to-review

[HPC roadmap](../README.md)

## When a 6-minute clock drift kicked three compute nodes out of the cluster

After a weekend power maintenance event, three compute nodes rebooted with dead CMOS batteries and came up with clocks 6 minutes behind the head node. Within seconds, `sinfo` marked all three nodes `DOWN`, and `/var/log/slurm/slurmctld.log` logged `Munge decode failed: Rewound credential` and `Expired credential`.

MUNGE embeds a timestamp inside every authentication token and rejects any token whose timestamp differs from the receiver's clock by more than its TTL (default **300 seconds / 5 minutes**). Pointing every compute node's `chrony` daemon at the head node as an internal NTP server kept all node clocks within 1 millisecond of each other and brought the nodes straight back to `IDLE`.

## What I learned

In a distributed HPC cluster, accurate, synchronized clocks are a hard operational requirement—not a cosmetic detail.

### Why HPC clusters depend on tight time sync

| Subsystem | What breaks when clocks drift |
| --- | --- |
| **MUNGE & Slurm** | MUNGE tokens expire or look "rewound" (>300s drift) → `slurmctld` and `slurmd` cannot authenticate; nodes drop `DOWN` and `sbatch`/`squeue` fail |
| **Kerberos / FreeIPA / TLS** | Kerberos rejects tickets with >5 minutes of skew; TLS certificates can appear "not yet valid" |
| **Parallel & shared filesystems** | NFS/Lustre file timestamps (`mtime`) go out of order, breaking `make`, CMake, and Snakemake dependency checks |
| **Distributed logs & Prometheus** | Correlating a crash across `slurmctld.log`, `slurmd.log`, and Grafana dashboards becomes impossible if timestamps don't align |

### Cluster NTP architecture with `chrony`

Compute nodes usually sit on a private VLAN with **no direct internet access**. The standard HPC design is a two-tier hierarchy:
1. **Head node (or dedicated management nodes):** Syncs to upstream campus/enterprise NTP servers (or `pool.ntp.org`), and serves time to the private cluster subnet (`allow 10.0.1.0/24`).
2. **Compute and login nodes:** Sync exclusively from the head node (`server 10.0.1.1 iburst`). Even if the upstream internet link drops, the head node (`local stratum 10`) keeps every cluster node tightly synchronized *to each other*.

### Why `chrony` replaced legacy `ntpd`

- Converges much faster after boot or VM suspend/resume.
- Handles intermittent networks and virtualized clocks gracefully.
- Default NTP implementation on RHEL 8/9, Rocky/AlmaLinux, and Ubuntu 24.04 servers.

## Why it matters

- A 20-line `/etc/chrony/chrony.conf` prevents mysterious MUNGE authentication failures, broken `make` builds on NFS, and unreadable incident timelines.
- Always check `chronyc tracking` whenever you see `Rewound credential` or `Expired credential` in Slurm logs.

## Example or commands

### Head node `/etc/chrony/chrony.conf` (NTP server for the private cluster)

```conf
# Upstream NTP sources (replace with campus/internal NTP servers if available)
pool 2.ubuntu.pool.ntp.org iburst

# Allow private cluster subnet to sync from this head node
allow 10.0.1.0/24

# Keep serving consistent cluster time even if upstream NTP is unreachable
local stratum 10

driftfile /var/lib/chrony/chrony.drift
makestep 1.0 3
rtcsync
```

### Compute node `/etc/chrony/chrony.conf` (NTP client)

```conf
server 10.0.1.1 iburst
driftfile /var/lib/chrony/chrony.drift
makestep 1.0 3
rtcsync
```

### Verifying time sync across the cluster

```bash
# Check local sync status, stratum, and offset from reference clock
chronyc tracking

# List configured NTP sources (* = current synced source, ? = unreachable)
chronyc sources -v

# On the head node, verify which compute nodes are actively syncing from it
sudo chronyc clients

# Force an immediate clock step during recovery (never do this blindly on live DBs)
sudo chronyc makestep
```

## Verification

Not yet tested on a multi-node cluster; `chrony.conf` directives (`allow`, `local stratum 10`, `iburst`, `makestep`) and `chronyc tracking`/`sources`/`clients` are standard Chrony 4.x syntax on Ubuntu and RHEL-based systems.

## Gotchas and follow-up

- **Open UDP port `123` on the head node firewall** for the private cluster subnet (`10.0.1.0/24`), and block it on the public interface so your head node doesn't become an open NTP amplification reflector.
- **Avoid running `systemd-timesyncd` and `chronyd` at the same time:** Disable `systemd-timesyncd` when installing `chrony` so two daemons don't fight over the system clock.
- **Use UTC everywhere on servers:** Keep `/etc/localtime` set to `UTC` on every head, login, and compute node so daylight-saving transitions never cause 1-hour jumps in Slurm logs or accounting records.
- [ ] Run `chronyc tracking` and `chronyc sources -v` on your Linux machine (or VM) and verify `System time` offset is within milliseconds.
- [ ] Next note: [Web access to the cluster with Open OnDemand](web-access-open-ondemand.md).

## Sources and related notes

- Chrony documentation: <https://chrony-project.org/documentation.html>
- Related: [Time and locale](../../time/timedatectl.md), [Slurm administration](slurm-administration-munge-daemons.md)
