# Hardening a Linux server

Added: 2026-12-18
Topic: cryptography/08-defending-linux
Status: to-review

[Cryptography roadmap](../README.md)

## 600,000 devices, one list of default passwords

In 2016, the **Mirai** malware spread across hundreds of thousands of Linux-based cameras, video recorders, and routers. It didn't exploit a single software vulnerability. It scanned the internet for Telnet, tried a list of about 60 factory-default usernames and passwords, and installed itself. In October 2016, a Mirai botnet flooded the DNS provider Dyn, and sites including Twitter, Netflix, Reddit, and GitHub became unreachable for millions of users for much of a day.

Every one of those devices ran an unneeded network service with a known password. Hardening is mostly about removing exactly that kind of exposure: fewer services, no defaults, least privilege, and current patches. It's dull work, and it prevents most real compromises.

## What I learned

### Layers of hardening

| Layer | Goal | Key actions | Related notes |
| --- | --- | --- | --- |
| Accounts | Only needed users; strong authentication | Remove unused accounts; no shared root; `sudo` with individual accounts; MFA for SSH where possible | [Users and groups](../../user-and-group/README.md) |
| SSH | Key-only access from known places | `PasswordAuthentication no`, `PermitRootLogin no`, `AllowUsers`/`AllowGroups`, modern algorithms | [SSH hardening](../../ssh/ssh-hardening.md), [SSH transport](../05-protocols-pki/ssh-transport-and-host-keys.md) |
| Services | Smallest attack surface | Disable what isn't needed; bind internal services to `127.0.0.1` | [Threat modeling](../01-foundations/security-goals-and-threat-modeling.md) |
| Network | Only needed ports reachable | Host firewall default-deny inbound | [firewalld](../../networking/firewall/firewalld.md) |
| Patching | Close known holes quickly | Automatic security updates; reboot policy for kernels | [APT unattended updates](../../packages/apt/unattended-updates.md) |
| Mandatory access control | Contain compromised services | AppArmor (Ubuntu, Debian, SUSE) or SELinux (RHEL family) in enforcing mode | [SELinux](../../security/selinux/1.Introduction_selinux.md) |
| Kernel | Reduce kernel attack surface and info leaks | `sysctl` settings below; disable unused modules | [Disable USB storage](../../kernel/devices/disable-usb-storage-on-ubuntu.md) |
| Filesystem | Limit damage and execution | `nodev,nosuid,noexec` on `/tmp` and removable media; review SUID files | [Filesystems](../../file-system/README.md) |
| Logging | Detect and investigate | Persistent journal; ship logs off the host; `auditd` | [auditd and AIDE](auditd-and-aide.md) |
| Encryption | Protect data at rest and in transit | LUKS; TLS everywhere; no plaintext protocols | [LUKS](../../security/encryption/luks-encryption.md) |

### Kernel settings worth checking

| Setting | Hardened value | Effect |
| --- | --- | --- |
| `kernel.randomize_va_space` | `2` | Full address space layout randomization |
| `kernel.kptr_restrict` | `1` or `2` | Hide kernel addresses from unprivileged users |
| `kernel.dmesg_restrict` | `1` | Only root reads the kernel log |
| `kernel.yama.ptrace_scope` | `1` or higher | Processes can't trace unrelated processes |
| `kernel.unprivileged_bpf_disabled` | `1` or `2` | Block unprivileged eBPF, a frequent exploit path |
| `fs.protected_symlinks`, `fs.protected_hardlinks` | `1` | Prevent `/tmp` link attacks |
| `net.ipv4.tcp_syncookies` | `1` | Resist SYN floods |
| `net.ipv4.conf.all.accept_redirects` | `0` on servers | Ignore ICMP redirects that can reroute traffic |
| `net.ipv4.conf.all.rp_filter` | `1` or `2` | Drop spoofed source addresses |

## Why it matters

- Most compromises use default credentials, exposed services, or known unpatched vulnerabilities, not novel attacks.
- Hardening reduces the impact of the bugs you don't know about yet, including ones AI-assisted tools find faster.
- A documented baseline makes audits and new-server builds repeatable. See [CIS Benchmarks and OpenSCAP](cis-benchmarks-and-openscap.md).

## Example or commands

### Audit without changing anything

Tested on Ubuntu 24.04.5 LTS as a normal user.

```bash
sysctl kernel.randomize_va_space kernel.kptr_restrict kernel.dmesg_restrict kernel.yama.ptrace_scope \
       kernel.unprivileged_bpf_disabled fs.protected_symlinks net.ipv4.tcp_syncookies net.ipv4.conf.all.accept_redirects
ss -tlnp                                                       # Listening services
systemctl list-unit-files --state=enabled --type=service      # Services started at boot
find / -xdev -perm -4000 -type f 2>/dev/null                   # SUID programs
systemctl is-active apparmor ufw auditd
sudo aa-status | head -5                                       # AppArmor profiles in enforce mode
grep -r . /sys/devices/system/cpu/vulnerabilities/
```

Results on this desktop machine:

| Check | Result | Assessment |
| --- | --- | --- |
| `randomize_va_space` | `2` | Good |
| `kptr_restrict`, `dmesg_restrict` | `1`, `1` | Good |
| `ptrace_scope` | `1` | Good |
| `unprivileged_bpf_disabled` | `2` | Good |
| `accept_redirects` | `1` | Change to `0` on a server |
| SUID files under `/usr/bin` and `/usr/sbin` | 12 | Review each; expected for `sudo`, `passwd`, `mount`, and similar |
| `apparmor`, `ufw`, `auditd` | active, active, inactive | Install `auditd` on servers |

### Apply kernel settings

```bash
sudo tee /etc/sysctl.d/90-hardening.conf <<'EOF'
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.default.accept_redirects = 0
net.ipv6.conf.all.accept_redirects = 0
net.ipv4.conf.all.send_redirects = 0
net.ipv4.conf.all.rp_filter = 1
kernel.kptr_restrict = 2
EOF
sudo sysctl --system
```

### Firewall: default deny inbound (Ubuntu)

```bash
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow from 192.0.2.0/24 to any port 22 proto tcp     # SSH only from the admin network
sudo ufw enable
sudo ufw status verbose
```

### Remove what isn't needed

```bash
sudo systemctl disable --now cups avahi-daemon       # Printing and mDNS, rarely needed on servers
sudo apt purge telnetd rsh-server                     # Plaintext remote-login daemons, if present
```

## Verification

The read-only audit commands were run on 2026-12-18 with the results in the table. The `sysctl` file, `ufw` rules, and service removal change system state and were not applied here; test them in a VM first, and keep a console session open when changing firewall or SSH settings.

## Gotchas and follow-up

- Hardening a desktop and a server differ. Disabling `avahi-daemon` breaks network printer discovery on a desktop.
- `ufw enable` over SSH without an SSH allow rule locks you out.
- [ ] Harden a fresh lab VM with this note and record every change in a script or Ansible playbook.
- [ ] Next: [Auditing with auditd and file integrity with AIDE](auditd-and-aide.md).

## Sources and related notes

- US-CERT alert on Mirai and IoT botnets (TA16-288A): <https://www.cisa.gov/news-events/alerts/2016/10/14/heightened-ddos-threat-posed-mirai-and-other-botnets>
- Linux kernel `sysctl` documentation: <https://docs.kernel.org/admin-guide/sysctl/kernel.html>
- Ubuntu Server security documentation: <https://documentation.ubuntu.com/server/explanation/security/>
- Related: [SSH hardening](../../ssh/ssh-hardening.md), [Disable USB storage](../../kernel/devices/disable-usb-storage-on-ubuntu.md), [APT unattended updates](../../packages/apt/unattended-updates.md)
