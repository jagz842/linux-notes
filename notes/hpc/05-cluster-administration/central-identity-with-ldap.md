# Central identity with LDAP

Added: 2027-01-01
Topic: hpc/05-cluster-administration
Status: to-review

[HPC roadmap](../README.md)

## When a Slurm job couldn't read its own files on compute node `c07`

A user `alice` submits a job from the login node where her UID is `1005`. The job lands on compute node `c07` and immediately fails with `Permission denied` when opening `/home/alice/input.dat`. Running `id alice` on `c07` shows UID `1006`—a local user had been created manually on `c07` in a different order than on the login node.

Because NFSv4 (`sec=sys`) and MUNGE both authorize by **numeric UID and GID**, not by username string, inconsistent local `/etc/passwd` files break shared storage and Slurm authentication. Centralizing accounts in **LDAP** (or **FreeIPA**) with **SSSD** on every node guarantees every user has the exact same UID, GID, and group memberships cluster-wide.

## What I learned

An HPC cluster needs a single source of truth for user accounts, numeric UIDs/GIDs, home directories, login shells, and SSH public keys.

### Core components of Linux central identity

| Component | Role |
| --- | --- |
| **Directory server** (OpenLDAP, 389 Directory Server, FreeIPA, or campus Active Directory) | Central database storing POSIX user entries (`uid`, `uidNumber`, `gidNumber`, `homeDirectory`, `loginShell`) and groups |
| **SSSD** (System Security Services Daemon) | Client daemon running on every login and compute node; queries LDAP over TLS (`ldaps://` or `StartTLS`) and **caches** entries locally so compute nodes don't flood the LDAP server |
| **NSS** (`/etc/nsswitch.conf`) | Tells Linux `glibc` (`id`, `ls`, `chown`, `slurmd`) to check local `files` first, then `sss` (SSSD) |
| **PAM** (`/etc/pam.d/`) | Handles password/SSH authentication and access control (e.g., `pam_slurm_adopt` or `pam_access` to block direct SSH to compute nodes) |

### Why SSSD caching is critical in HPC

If 500 compute nodes launch a 32,000-rank MPI job simultaneously and every process calls `getpwuid()`, uncached LDAP queries will DDoS the directory server and stall job startup. SSSD caches lookups in local memory/LMDB (`/var/lib/sss/db/`) so lookups complete in microseconds.

### FreeIPA vs. plain OpenLDAP

- **FreeIPA** (Identity, Policy, Audit) bundles 389-DS (LDAP) + Kerberos + DNS + Dogtag CA + HBAC (host-based access control) + SSH public key storage + a web UI into one turnkey server. Most modern academic and lab clusters prefer FreeIPA over hand-configuring raw OpenLDAP.
- **Plain OpenLDAP** is lighter when you only need a minimal POSIX directory in a small lab or are syncing from an existing institutional LDAP.

## Why it matters

- Guarantees identical numeric UIDs/GIDs across login nodes, compute nodes, Slurm (`munged`), and NFS/Lustre storage.
- Lets you onboard or offboard a user in **one place**—disabling a departed user in LDAP immediately revokes login access across every node.

## Example or commands

### Checking NSS lookup order (`/etc/nsswitch.conf`)

```text
passwd:         files sss
group:          files sss
shadow:         files sss
```

Keep **system/service accounts** (`root`, `slurm`, `munge`, `chrony`) in local `/etc/passwd` (with identical UIDs baked into your node image), and keep **human users** in LDAP (`sss`).

### Minimal SSSD client configuration (`/etc/sssd/sssd.conf`, `chmod 600`)

```ini
[sssd]
services = nss, pam
domains = cluster.local

[domain/cluster.local]
id_provider = ldap
auth_provider = ldap
ldap_uri = ldaps://ldap.cluster.local
ldap_search_base = dc=cluster,dc=local
ldap_tls_reqcert = demand
ldap_tls_cacert = /etc/ssl/certs/cluster-ca.crt
cache_credentials = true
enumerate = false
```

*(Never set `enumerate = true` on a large directory—it forces every compute node to download the entire user database periodically.)*

### Verifying central identity from a compute node

```bash
# Confirm user resolves from SSSD/LDAP with matching UID/GID
getent passwd alice
id alice

# Test LDAP connectivity and TLS directly
ldapsearch -x -H ldaps://ldap.cluster.local -b "dc=cluster,dc=local" "(uid=alice)" uidNumber gidNumber

# Clear SSSD cache if a newly added group membership hasn't appeared yet
sudo sss_cache -E
```

## Verification

Not yet tested against a live OpenLDAP/FreeIPA server; `/etc/nsswitch.conf`, `/etc/sssd/sssd.conf`, `getent`, `ldapsearch`, and `sss_cache` are standard Linux SSSD/OpenLDAP administrative commands.

## Gotchas and follow-up

- **Always encrypt LDAP traffic (`ldaps://` or `StartTLS`):** Plaintext `ldap://` (port 389) sends bind passwords in the clear across the network.
- **Keep `slurm` and `munge` as local accounts with fixed UIDs:** If the LDAP server restarts while `slurmd` is starting, compute nodes must still resolve `slurm` and `munge` locally.
- **Use `pam_slurm_adopt` on compute nodes:** Restrict SSH to compute nodes so users can only log into a compute node where they currently have an active Slurm job.
- [ ] Review [Name Service Switch (NSS)](../../user-and-group/Name_Service_Switch_NSS.md) and [getent](../../user-and-group/getent.md), and inspect `/etc/nsswitch.conf` on your Linux machine.
- [ ] Next note: [Time synchronization with chrony, and why Slurm depends on it](time-synchronization-chrony-slurm.md).

## Sources and related notes

- SSSD documentation: <https://sssd.io/docs/>
- FreeIPA documentation: <https://www.freeipa.org/page/Documentation>
- Related: [Users and groups](../../user-and-group/README.md), [Slurm administration](slurm-administration-munge-daemons.md), [Securing a multi-user cluster](../06-advanced/securing-a-multi-user-cluster.md)
