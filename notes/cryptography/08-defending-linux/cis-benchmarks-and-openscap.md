# CIS Benchmarks and OpenSCAP

Added: 2026-12-18
Topic: cryptography/08-defending-linux
Status: to-review

[Cryptography roadmap](../README.md)

## "Show me that every server is hardened"

A team runs forty Ubuntu servers, each set up by whoever was on call that month. A customer's security questionnaire asks for evidence that servers follow a recognized hardening baseline, with exceptions documented. Nobody can answer for all forty, because each server's configuration exists only on that server.

This is the gap security benchmarks fill. The **CIS Benchmarks**, published by the Center for Internet Security since 2000, and the US Defense Information Systems Agency's **STIGs** turn "harden the server" into hundreds of specific, checkable rules. **OpenSCAP** checks a machine against those rules automatically and produces a report, and some profiles can also fix what fails.

## What I learned

### Baselines

| Baseline | Published by | Notes |
| --- | --- | --- |
| CIS Benchmarks | Center for Internet Security | Per-OS and per-application. **Level 1**: practical, low impact. **Level 2**: stricter, for higher-security systems, may break functionality |
| DISA STIGs | US Department of Defense | Required for US defense systems. Stricter and more prescriptive |
| ANSSI BP-028 | French national cybersecurity agency | Linux hardening guide with minimal to high levels |
| PCI DSS, HIPAA profiles | Mapped from the above by SCAP content | Compliance-oriented selections |

### SCAP and OpenSCAP terms

| Term | Meaning |
| --- | --- |
| SCAP | Security Content Automation Protocol: NIST standards for machine-readable security checks |
| XCCDF | Format for checklists: rules, profiles, results |
| OVAL | Format for the actual tests ("is this package installed?") |
| Data stream (`*-ds.xml`) | One file bundling XCCDF, OVAL, and remediation for an OS |
| Profile | A selection of rules, such as `cis_level1_server` |
| `oscap` | The OpenSCAP command-line scanner |
| SCAP Security Guide (SSG / ComplianceAsCode) | Open-source content: data streams for RHEL, Fedora, Ubuntu, Debian, SUSE, and others |

### Reading results

| Result | Meaning | Action |
| --- | --- | --- |
| `pass` | Rule satisfied | None |
| `fail` | Rule not satisfied | Fix, or document an exception with a reason |
| `notapplicable` | Rule doesn't apply (package not installed) | None |
| `notchecked` | No automated check exists | Check manually |
| `error` | Scanner couldn't evaluate | Investigate; often permissions |

A good outcome isn't 100% pass. It's every `fail` either fixed or documented as an accepted exception.

## Why it matters

- It converts hardening from personal knowledge into a measurable, repeatable baseline.
- Reports serve as audit evidence for customers, ISO 27001, SOC 2, and PCI DSS.
- Running scans after every build catches configuration drift.

## Example or commands

Not tested here: OpenSCAP isn't installed and a full scan needs root. Commands for Ubuntu and RHEL.

### RHEL, Rocky, AlmaLinux, Fedora

```bash
sudo dnf install openscap-scanner scap-security-guide
oscap info /usr/share/xml/scap/ssg/content/ssg-rhel9-ds.xml | grep -A40 Profiles     # Available profiles
sudo oscap xccdf eval \
  --profile xccdf_org.ssgproject.content_profile_cis_server_l1 \
  --results results.xml --report report.html \
  /usr/share/xml/scap/ssg/content/ssg-rhel9-ds.xml
```

Open `report.html` in a browser: it lists each rule with its result, description, rationale, and the fix.

Generate remediation instead of applying it blindly:

```bash
oscap xccdf generate fix --fix-type ansible \
  --profile xccdf_org.ssgproject.content_profile_cis_server_l1 \
  --output cis-fix.yml /usr/share/xml/scap/ssg/content/ssg-rhel9-ds.xml
```

Review the playbook, then apply it to a lab VM first.

### Ubuntu

Ubuntu's own tool, the Ubuntu Security Guide (`usg`), is part of Ubuntu Pro (free for personal use on up to five machines):

```bash
sudo pro enable usg && sudo apt install usg
sudo usg audit cis_level1_server          # Writes an HTML report under /var/lib/usg/
sudo usg fix cis_level1_server            # Applies fixes. Test in a VM first
```

Without Pro, use the ComplianceAsCode Ubuntu data stream from the project's GitHub releases with `oscap` (`sudo apt install openscap-scanner`).

### Wazuh

Wazuh's **Security Configuration Assessment** runs CIS checks on every agent continuously. See [Intrusion detection with Suricata and Wazuh](intrusion-detection-suricata-wazuh.md).

## Verification

Not tested; OpenSCAP and `usg` aren't installed. Profile IDs differ between content versions: list them with `oscap info` on the data stream you have before running a scan.

## Gotchas and follow-up

- Level 2 and STIG profiles can break SSH access, logins, or applications. Apply them to a test VM and read each failure.
- Some rules expect separate partitions (`/var`, `/var/log`, `/tmp`) that can't be fixed after installation. Plan them at build time.
- A benchmark is a minimum. It doesn't cover your application's own security.
- [ ] Complete the [Level 8 project](../README.md#level-8-defending-linux-systems): scan a fresh VM, fix, rescan, and attack it from a second VM.
- [ ] Revisit the [roadmap](../README.md) and pick the weakest level to review.

## Sources and related notes

- CIS Benchmarks: <https://www.cisecurity.org/cis-benchmarks>
- OpenSCAP: <https://www.open-scap.org/>
- ComplianceAsCode content: <https://github.com/ComplianceAsCode/content>
- Ubuntu Security Guide: <https://ubuntu.com/security/certifications/docs/usg>
- Related: [Hardening a Linux server](hardening-a-linux-server.md), [SELinux](../../security/selinux/1.Introduction_selinux.md)
