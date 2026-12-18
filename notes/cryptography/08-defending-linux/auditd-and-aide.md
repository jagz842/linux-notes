# Auditing with auditd and file integrity with AIDE

Added: 2026-12-18
Topic: cryptography/08-defending-linux
Status: to-review

[Cryptography roadmap](../README.md)

## The rootkit on kernel.org

On 28 August 2011, administrators of kernel.org, the home of the Linux kernel source, noticed error messages about Xnest, a program that shouldn't have been running on their servers. Investigation found that attackers had gained root, possibly through a compromised user credential, modified OpenSSH programs, and installed a rootkit. They had been in for about two weeks.

The kernel source itself was safe, because Git's cryptographic hashes made unnoticed changes to the repositories impossible. The servers were rebuilt from scratch. Years later, in 2024, the security company ESET linked the intrusion to the **Ebury** botnet, which by then had compromised around 400,000 Linux servers. The two lessons: integrity checks on files catch tampering that nothing else does, and an audit trail is what tells you how the attacker got in.

## What I learned

| Tool | Watches | Answers | Mode |
| --- | --- | --- | --- |
| `auditd` (Linux Audit) | System calls and file access, as they happen, via the kernel | Who did what, when, with which program | Continuous, event log |
| AIDE (Advanced Intrusion Detection Environment) | File contents (hashes), permissions, owners, timestamps | What changed since the last known-good baseline | Periodic scan |
| `debsums` / `rpm -Va` | Installed package files compared with package checksums | Has a packaged file been modified? | On demand |

### auditd concepts

| Concept | Example | Notes |
| --- | --- | --- |
| Watch rule | `-w /etc/sudoers -p wa -k sudoers` | Log writes (`w`) and attribute changes (`a`) to a file |
| Syscall rule | `-a always,exit -F arch=b64 -S execve -F euid=0 -k root_cmds` | Log every program run as root |
| Key (`-k`) | `sudoers`, `root_cmds` | Tag for searching later |
| `auid` (audit UID) | The user who logged in | Survives `sudo` and `su`, so you see the human behind root |
| Immutable mode | `-e 2` as the last rule | Rules can't change until reboot, even by root |

### AIDE workflow

1. Install on a known-clean system and create the baseline database.
2. Store a copy of the database somewhere the server can't modify, such as read-only media or another host.
3. Run checks daily. Review reported changes.
4. After legitimate changes (updates), review and update the baseline.

An attacker with root can modify AIDE and its database on the same host. Off-host copies and remote log shipping are what make it trustworthy.

## Why it matters

- Compliance standards (PCI DSS, CIS, many government baselines) require file integrity monitoring and audit logs.
- After an incident, the audit log turns guesses into a timeline.
- Hashes are the cryptographic core of integrity monitoring, the same idea that protected the kernel source in 2011.

## Example or commands

Not tested on this machine: `auditd` and `aide` aren't installed and need root. Commands are for Ubuntu and Debian; package names are the same on RHEL.

### auditd

```bash
sudo apt install auditd audispd-plugins
sudo tee /etc/audit/rules.d/50-local.rules <<'EOF'
-w /etc/passwd -p wa -k identity
-w /etc/shadow -p wa -k identity
-w /etc/sudoers -p wa -k sudoers
-w /etc/sudoers.d/ -p wa -k sudoers
-w /etc/ssh/sshd_config -p wa -k sshd
-a always,exit -F arch=b64 -S execve -F euid=0 -F auid>=1000 -F auid!=unset -k root_cmds
EOF
sudo augenrules --load
sudo auditctl -l                                   # Active rules
```

Search and summarize:

```bash
sudo ausearch -k sudoers -i                        # Events with key "sudoers", interpreted
sudo ausearch -k root_cmds -ts today -i | grep -E 'type=EXECVE|auid='
sudo aureport --summary
sudo aureport -au                                  # Authentication attempts
```

An interpreted event looks like this (shortened):

```text
type=SYSCALL ... syscall=openat success=yes exe=/usr/bin/vim.basic auid=alice uid=root key=sudoers
type=PATH ... name=/etc/sudoers.d/90-admins nametype=CREATE
```

| Field | Meaning |
| --- | --- |
| `auid=alice` | The person who logged in |
| `uid=root` | Who the process ran as (after `sudo`) |
| `exe=` | Program that did it |
| `success=yes` | The syscall succeeded |
| `key=sudoers` | Rule that matched |

### AIDE

```bash
sudo apt install aide
sudo aideinit                                       # Builds /var/lib/aide/aide.db.new and copies it into place
sudo aide --config /etc/aide/aide.conf --check      # Compare with the baseline
sudo aide --config /etc/aide/aide.conf --update     # After reviewing legitimate changes
sudo cp /var/lib/aide/aide.db.new /var/lib/aide/aide.db
```

### Package file verification

```bash
sudo apt install debsums && sudo debsums -s          # Prints only modified package files
sudo rpm -Va                                         # RHEL family. '5' in the output means the checksum differs
```

## Verification

Not tested; `auditd` and `aide` aren't installed and installing them needs root. The sample event is illustrative, in the format documented in `ausearch(8)`. Test in a lab VM, then edit `/etc/sudoers.d/` and confirm the event appears.

## Gotchas and follow-up

- Broad syscall rules generate huge logs. Start with targeted watches and add more as needed.
- Audit logs on the same host can be deleted by an attacker with root. Forward them with `audisp-remote` or a log shipper.
- AIDE reports every package update as a change. Integrate `--update` into your patching routine or noise will bury real findings.
- [ ] Install `auditd` and AIDE in a VM, make an unauthorized change to `/usr/bin`, and confirm both tools report it.
- [ ] Next: [Secrets management](secrets-management.md).

## Sources and related notes

- kernel.org security incident notice (2011), archived: <https://web.archive.org/web/20110903002000/http://www.kernel.org/>
- ESET, *Ebury is alive and unseen* (2024): <https://www.welivesecurity.com/en/eset-research/ebury-alive-unseen-400k-linux-servers-compromised-cryptotheft-financial-gain/>
- Red Hat, *Defining audit rules*: <https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/9/html/security_hardening/auditing-the-system_security-hardening>
- AIDE manual: <https://aide.github.io/>
- Related: [Hash functions](../03-hashing/hash-functions.md), [Checksums](../../security/checksum/README.md), [Read systemd logs](../../systemd/systemd-logs.md)
