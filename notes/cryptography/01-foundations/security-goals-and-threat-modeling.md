# Security goals and threat modeling

Added: 2026-12-18
Topic: cryptography/01-foundations
Status: to-review

[Cryptography roadmap](../README.md)

## Strong encryption, wrong threat

In July 2020, attackers took over high-profile Twitter accounts, including those of Barack Obama, Elon Musk, and Apple, and used them to run a Bitcoin scam. They broke no encryption. They phoned Twitter employees, posed as internal IT staff, collected their credentials, and used an internal administration tool that could reset any account's email address.

Every connection in that attack was properly encrypted with TLS. Encryption protected the channel perfectly. It did not matter, because the threat was a legitimate tool used by the wrong person. A threat model would have asked "who can use the admin tool, and how do we know it's them?" long before it asked about cipher strength.

## What I learned

**Threat modeling** is answering four questions before choosing defenses:

1. What are we protecting? (assets)
2. What can go wrong? (threats)
3. What are we going to do about it? (controls)
4. Did we do a good job? (verification)

Cryptography is one set of controls. It answers some threats completely and others not at all.

### The CIA triad and its extensions

| Goal | Violated when | Example on Linux | Typical control |
| --- | --- | --- | --- |
| Confidentiality | Someone reads data they shouldn't | A world-readable backup of `/etc/shadow` | Permissions, encryption |
| Integrity | Data or code is changed without detection | A trojaned binary in `/usr/bin` | Hashes, signatures, AIDE, package verification |
| Availability | Legitimate users can't get service | A full `/var` stops logging and the database | Quotas, monitoring, redundancy, backups |
| Authenticity | You can't tell who you are talking to | An SSH host-key warning that someone clicks past | Host keys, certificates, MFA |
| Accountability | You can't tell who did what | Shared `root` password, no audit log | Individual accounts, `sudo` logs, `auditd` |

### STRIDE: a checklist of what can go wrong

| Threat | Violates | Question to ask | Example control |
| --- | --- | --- | --- |
| **S**poofing | Authenticity | Can someone pretend to be a user or server? | SSH keys, MFA, TLS certificates |
| **T**ampering | Integrity | Can someone change data in transit or at rest? | AEAD, signatures, read-only mounts |
| **R**epudiation | Accountability | Can someone deny an action? | Signed commits, central logs |
| **I**nformation disclosure | Confidentiality | Can someone read what they shouldn't? | Encryption, least privilege |
| **D**enial of service | Availability | Can someone stop the service? | Rate limits, quotas, firewalls |
| **E**levation of privilege | All | Can a user become root? | Patching, SELinux, `sudo` rules |

### Who is the attacker?

| Attacker | Capabilities | Realistic defense |
| --- | --- | --- |
| Opportunistic scanner | Automated scans, known exploits, password guessing | Patching, keys instead of passwords, firewall |
| Thief with physical access | Steals a laptop or disk | Full-disk encryption (LUKS) |
| Malicious insider | Legitimate access, knows the systems | Least privilege, logging, separation of duties |
| Network eavesdropper | Sees and records traffic | TLS, SSH, VPN |
| Organized criminal group | Phishing, ransomware, purchased exploits | Backups that can't be deleted, MFA, segmentation |
| Nation-state | Zero-days, supply-chain attacks, long-term recording | Defense in depth, post-quantum migration for long-lived secrets |

You can't defend against everyone equally. Name the attackers you care about and spend accordingly.

## Why it matters

- It stops you from adding encryption where it doesn't help and missing the control that would.
- It gives a reason for each security setting, which makes audits and later changes easier.
- Post-quantum migration is a threat-model decision: data that must stay secret for 10+ years faces an attacker who records traffic now and decrypts later. See [Post-quantum cryptography and the AI question](../06-post-quantum/post-quantum-cryptography-and-ai.md).

## Example or commands

### A one-page threat model for a backup server

| Item | Answer |
| --- | --- |
| Asset | Nightly backups of the file server and database; the backup encryption key |
| Entry points | SSH from the admin subnet; the backup agent port; physical console; the cloud copy |
| Main threats | Ransomware deletes backups (D, T); stolen disk exposes data (I); compromised admin account (S, E) |
| Controls | Append-only repository and an offline copy; encrypted repository; SSH keys plus MFA; key stored separately from the backups |
| Residual risk | An attacker with both the key and the offsite credentials. Accepted, reviewed yearly |
| Verification | Quarterly restore test; check that the backup user can't delete old snapshots |

### Find the attack surface of a Linux host

```bash
ss -tlnp                            # Listening TCP ports and the processes behind them (needs sudo for all processes)
ss -ulnp                            # Listening UDP ports
systemctl list-units --type=service --state=running
getent passwd | awk -F: '$7 !~ /(nologin|false)$/ {print $1, $7}'   # Accounts with a login shell
sudo -l -U someuser                 # What a user can run as root
find / -xdev -perm -4000 -type f 2>/dev/null                         # SUID binaries
last -n 20                          # Recent logins
```

Reading `ss -tln`:

| Local address | Exposure |
| --- | --- |
| `127.0.0.1:631` or `[::1]:631` | Loopback only. Not reachable from the network |
| `127.0.0.53%lo:53` | systemd-resolved stub resolver, loopback only |
| `0.0.0.0:22` or `[::]:22` | All interfaces. Reachable unless a firewall blocks it |
| `192.168.1.10:5432` | One interface. Reachable from that network |

## Verification

`ss -tln` was run on Ubuntu 24.04.5 LTS on 2026-12-18; the loopback-only services matched the table. The other commands are standard and were not run with root privileges here. The 2020 Twitter incident details come from the New York State Department of Financial Services investigation report, published in October 2020.

## Gotchas and follow-up

- A threat model is never finished. Revisit it when the system, the data, or the attackers change.
- "Encrypted" is not a security property by itself. Ask: encrypted against whom, with which key, stored where?
- Availability is often forgotten. Ransomware is primarily an integrity and availability attack.
- [ ] Write a one-page threat model for one real server.
- [ ] Next: [Randomness and entropy](randomness-and-entropy.md).

## Sources and related notes

- Threat Modeling Manifesto: <https://www.threatmodelingmanifesto.org/>
- OWASP Threat Modeling Cheat Sheet: <https://cheatsheetseries.owasp.org/cheatsheets/Threat_Modeling_Cheat_Sheet.html>
- 2020 Twitter account hijacking, with links to the NYDFS investigation report: <https://en.wikipedia.org/wiki/2020_Twitter_account_hijacking>
- Related: [How encryption works](how-encryption-works.md), [SSH hardening](../../ssh/ssh-hardening.md)
