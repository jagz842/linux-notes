# Incident response on Linux: triage, evidence, and recovery

Added: 2026-12-18
Topic: cryptography/08-defending-linux
Status: to-review

[Cryptography roadmap](../README.md)

## Fifteen years undetected

In May 2024, the security company ESET published research on **Ebury**, an OpenSSH backdoor and credential stealer first seen in 2009. Ebury replaced or injected into SSH components, collected the passwords and keys of everyone who logged in, and used them to spread to more servers. It hid well: by ESET's count, about 400,000 Linux servers had been compromised since 2009, including hosting providers' infrastructure, where a single compromise exposed thousands of customer servers. Some victims were reinfected after cleanup because the stolen credentials were never rotated.

Ebury's history shows the two most common incident-response mistakes: destroying evidence by cleaning first and investigating later, and "fixing" a host without assuming every credential that touched it is compromised.

## What I learned

### The phases (NIST SP 800-61)

| Phase | Goal | Linux examples |
| --- | --- | --- |
| Preparation | Be ready before anything happens | Central logging; time sync; known-good baselines (AIDE); a response kit; contact list |
| Detection and analysis | Confirm the incident and its scope | Alerts, odd processes, unknown SSH keys, outbound connections |
| Containment | Stop the spread, keep evidence | Isolate the network (firewall or VLAN), don't power off; snapshot VMs |
| Eradication | Remove the attacker's access | Rebuild from trusted media; rotate all credentials and keys |
| Recovery | Return to service safely | Restore data from known-good backups; monitor closely |
| Lessons learned | Prevent recurrence | Timeline, root cause, actions with owners |

### Order of volatility

Collect the most short-lived evidence first. Powering off destroys memory and network state.

| Order | Evidence | Lost when |
| --- | --- | --- |
| 1 | CPU registers, memory | Power off |
| 2 | Network connections, routing, ARP | Seconds to minutes |
| 3 | Running processes, open files | Process exit, reboot |
| 4 | Temporary files (`/tmp`, `/dev/shm`) | Reboot or cleanup |
| 5 | Disk contents | Overwrite |
| 6 | Remote logs, backups | Retention period |

### Where attackers persist on Linux

| Location | Check |
| --- | --- |
| SSH keys | `~/.ssh/authorized_keys` for every user, including root and service accounts |
| Accounts | New users, UID 0 accounts, changed `sudoers` |
| Scheduled jobs | User crontabs, `/etc/cron.*`, `systemd` timers |
| Services | New or modified units in `/etc/systemd/system/` and `~/.config/systemd/user/` |
| Shell startup | `.bashrc`, `.profile`, `/etc/profile.d/` |
| Libraries | `/etc/ld.so.preload`, modified `libkeyutils` or OpenSSH binaries (Ebury) |
| Kernel | Unknown modules in `lsmod` |
| Web roots | Web shells in upload directories |

## Why it matters

- The first hour decides whether the cause is ever found.
- A compromised host can't be trusted to report on itself. Rootkits hide processes and files from `ps` and `ls`. Compare with outside views (network captures, a mounted disk image) where it matters.
- Credentials and keys used on a compromised host must be rotated, or the attacker comes back.

## Example or commands

### A read-only triage script

Run from a trusted shell; save output to external storage or pipe it over SSH. Prefer statically linked tools from a response USB if you suspect binaries were replaced.

```bash
OUT=/mnt/evidence/$(hostname)-$(date -u +%Y%m%dT%H%M%SZ); mkdir -p "$OUT"
date -u > "$OUT/time.txt"; uptime >> "$OUT/time.txt"
ss -tunap        > "$OUT/sockets.txt"         # Connections and listeners with processes
ip addr; ip route; ip neigh > "$OUT/network.txt" 2>&1
ps auxwwf        > "$OUT/processes.txt"       # Full command lines, as a tree
ls -l /proc/*/exe 2>/dev/null | grep deleted > "$OUT/deleted-exe.txt"   # Programs running from deleted files
who; last -F -n 50; lastb -F -n 50 > "$OUT/logins.txt" 2>&1
lsmod            > "$OUT/modules.txt"
cat /etc/ld.so.preload > "$OUT/preload.txt" 2>&1
systemctl list-timers --all --no-pager > "$OUT/timers.txt"
for u in $(cut -d: -f1 /etc/passwd); do crontab -l -u "$u" 2>/dev/null | sed "s/^/$u: /"; done > "$OUT/crontabs.txt"
find / -xdev -name authorized_keys -exec ls -l {} \; -exec cat {} \; > "$OUT/authorized_keys.txt" 2>/dev/null
find / -xdev -newermt "$(date -d '7 days ago' +%F)" -type f \( -path '/etc/*' -o -path '/usr/*' -o -path '/root/*' \) > "$OUT/recent-changes.txt" 2>/dev/null
journalctl --since "7 days ago" -o short-iso > "$OUT/journal.txt"
sha256sum "$OUT"/* > "$OUT/SHA256SUMS"        # Hash the evidence for integrity
```

| Finding | Why it's suspicious |
| --- | --- |
| A process whose `/proc/<pid>/exe` points to `(deleted)` | Malware often deletes its binary after starting. Also normal after package upgrades: compare with recent updates |
| Executables in `/tmp`, `/var/tmp`, `/dev/shm` | Common drop locations |
| Outbound connections to unusual ports or countries | Command and control |
| Anything in `/etc/ld.so.preload` | Rarely legitimate; a classic userland rootkit technique |
| `authorized_keys` entries nobody recognizes | Persistence |
| Package files failing `debsums -s` or `rpm -Va` | Replaced binaries |

### Preserve evidence for deeper analysis

```bash
sudo virsh snapshot-create-as vm01 ir-$(date +%F) --disk-only   # KVM: snapshot before changes
sudo dd if=/dev/sda bs=4M status=progress | ssh analyst@forensics "cat > /cases/vm01-sda.img"
sudo avml /mnt/evidence/memory.lime                               # Memory capture (Microsoft AVML), if prepared
```

### Containment without destroying evidence

```bash
sudo nft add table inet ir
sudo nft add chain inet ir in '{ type filter hook input priority -100; policy drop; }'
sudo nft add rule inet ir in ip saddr 192.0.2.10 tcp dport 22 accept      # Keep only the responder's SSH
sudo nft add chain inet ir out '{ type filter hook output priority -100; policy drop; }'
sudo nft add rule inet ir out ip daddr 192.0.2.10 accept
```

## Verification

On 2026-12-18 on Ubuntu 24.04.5 LTS, the non-root parts of the triage (`ss`, `ps`, `who`, `last`, `systemctl list-timers`, `ls -l /proc/*/exe`, the cron directory listing) ran without errors. The full script, imaging, memory capture, and `nft` containment need root and were not run here. The `/proc/*/exe` check found 4 `(deleted)` executables on this desktop. On a desktop, that usually means long-running programs were updated by a package upgrade, which is a reminder to check each finding's context before calling it malware.

## Gotchas and follow-up

- Don't log in to a suspected host with a privileged password or a forwarded SSH agent. The attacker may capture them, as Ebury did.
- Record every command you run and when. Your actions are part of the timeline.
- Rebuild rather than clean whenever root was compromised.
- [ ] Write a one-page incident response plan for the lab, including who to call and where evidence goes.
- [ ] Next: [CIS Benchmarks and OpenSCAP](cis-benchmarks-and-openscap.md).

## Sources and related notes

- NIST SP 800-61 Rev. 3, incident response recommendations: <https://csrc.nist.gov/pubs/sp/800/61/r3/final>
- ESET, *Ebury is alive and unseen* (2024): <https://www.welivesecurity.com/en/eset-research/ebury-alive-unseen-400k-linux-servers-compromised-cryptotheft-financial-gain/>
- RFC 3227, guidelines for evidence collection and archiving: <https://www.rfc-editor.org/rfc/rfc3227>
- Related: [auditd and AIDE](auditd-and-aide.md), [Find deleted open files with lsof](../../file-system/disk/deleted-open-files.md), [Backup tools](../../backups/backup-tools-quick-reference.md)
