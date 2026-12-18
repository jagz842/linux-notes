# Intrusion detection with Suricata and Wazuh

Added: 2026-12-18
Topic: cryptography/08-defending-linux
Status: to-review

[Cryptography roadmap](../README.md)

## The alerts that fired and were ignored

In late November 2013, attackers installed malware on point-of-sale terminals at the US retailer Target, having first entered through credentials stolen from a heating and ventilation contractor. Target had recently deployed a FireEye malware-detection system. It detected the malware and raised alerts, which were passed to Target's security team in Minneapolis. The alerts weren't acted on.

Over the next weeks, data from about 40 million payment cards was stolen, and personal information of up to 70 million customers. Target's detection worked. Its response process didn't. Intrusion detection is only useful if alerts are tuned to be believable and someone is responsible for acting on them.

## What I learned

### Types of detection

| Type | Watches | Example tools | Detects |
| --- | --- | --- | --- |
| Network IDS/IPS (NIDS) | Packets on the wire | Suricata, Snort, Zeek | Exploit attempts, scans, command-and-control traffic, known-bad domains |
| Host IDS (HIDS) | Logs, files, processes on each host | Wazuh, OSSEC, auditd, AIDE | Logins, privilege escalation, file changes, rootkits |
| SIEM | Events from many sources, correlated | Wazuh dashboard, Elastic Security, Splunk | Patterns across hosts and time |
| EDR | Detailed process behavior on endpoints | Wazuh (partly), commercial EDRs | Malicious process chains, in-memory attacks |

An **IDS** alerts. An **IPS** sits inline and blocks. Start in IDS mode until rules are tuned, or you'll block legitimate traffic.

### Suricata

Suricata inspects traffic using signature rules (Emerging Threats Open is the common free set), protocol parsers for HTTP, TLS, DNS, SSH, and more, and writes JSON events to `eve.json`. With encrypted traffic, it still sees metadata: TLS SNI, certificate details, JA3/JA4 fingerprints of the client, DNS queries, and flow sizes.

### Wazuh

Wazuh is an open-source security platform built from OSSEC. Agents on each host collect logs, check file integrity, assess configuration against CIS benchmarks, and inventory vulnerable packages. A central manager applies rules and sends alerts to an indexer and dashboard.

| Component | Role |
| --- | --- |
| Wazuh agent | Runs on each monitored host |
| Wazuh manager | Receives agent data, runs rules and decoders |
| Wazuh indexer | Stores events (OpenSearch-based) |
| Wazuh dashboard | Search, alerts, compliance views |

### Making alerts usable

| Practice | Why |
| --- | --- |
| Start with a small, high-confidence rule set | Floods of false positives train people to ignore alerts, as at Target |
| Name an owner and response time for each alert severity | Alerts without owners aren't detection |
| Tune with allow lists for known-good behavior | Backup jobs and scanners look like attacks |
| Test detections | Run the attack in a lab and confirm the alert fires |

## Why it matters

- Prevention fails eventually. Detection limits how long an attacker stays.
- TLS everywhere means network IDS sees less payload. Host-based detection and TLS metadata fill the gap.
- Wazuh gives a small team file integrity, log analysis, vulnerability detection, and CIS checks in one free tool.

## Example or commands

Not tested here; Suricata and Wazuh aren't installed. Commands are from their documentation for Ubuntu.

### Suricata in IDS mode

```bash
sudo add-apt-repository ppa:oisf/suricata-stable && sudo apt install suricata jq
sudo suricata-update                                   # Downloads Emerging Threats Open rules
sudo sed -i 's/^\(\s*- interface:\).*/\1 eth0/' /etc/suricata/suricata.yaml   # Set the capture interface
sudo systemctl restart suricata
curl -s http://testmynids.org/uid/index.html           # Triggers a test signature
sudo tail -n1 /var/log/suricata/fast.log
sudo jq -c 'select(.event_type=="alert") | {ts:.timestamp, src:.src_ip, dst:.dest_ip, sig:.alert.signature}' /var/log/suricata/eve.json | tail
```

Expected alert for the test: `GPL ATTACK_RESPONSE id check returned root`.

| `eve.json` field | Meaning |
| --- | --- |
| `event_type` | `alert`, `dns`, `tls`, `http`, `flow`, and others |
| `alert.signature` | Rule that matched |
| `alert.severity` | 1 is highest |
| `tls.sni`, `tls.ja3.hash` | Server name and client fingerprint for TLS, without decryption |

### A local Suricata rule

```text
alert ssh any any -> $HOME_NET 22 (msg:"LOCAL Outdated SSH client"; ssh.software; content:"OpenSSH_7"; sid:1000001; rev:1;)
```

Add it to `/etc/suricata/rules/local.rules`, list that file under `rule-files` in `suricata.yaml`, and reload with `sudo suricatasc -c reload-rules`.

### Wazuh (all-in-one lab install)

```bash
curl -sO https://packages.wazuh.com/4.x/wazuh-install.sh && sudo bash ./wazuh-install.sh -a
# Then install an agent on each host from the dashboard's "Deploy new agent" page
```

Read the install script before running it, and use a dedicated VM with at least 4 CPUs and 8 GB of RAM.

## Verification

Not tested; neither tool is installed on this machine. The test URL and expected signature are from Suricata's quick-start guide. Run them in a lab and record the real output.

## Gotchas and follow-up

- Suricata on a host sees only that host's traffic. To see a network, use a SPAN port or network tap.
- Keep rules updated with `suricata-update` on a timer, or detection silently decays.
- [ ] As the [Level 8 project](../README.md#level-8-defending-linux-systems), attack a hardened VM with `nmap` and SSH brute force from a second VM, and confirm Suricata and Wazuh alerts.
- [ ] Next: [Incident response on Linux](incident-response-on-linux.md).

## Sources and related notes

- US Senate Commerce Committee, *A "Kill Chain" Analysis of the 2013 Target Data Breach* (2014): <https://www.commerce.senate.gov/services/files/24d3c229-4f2f-405d-b8db-a3a67f183883>
- Suricata quick start: <https://docs.suricata.io/en/latest/quickstart.html>
- Wazuh documentation: <https://documentation.wazuh.com/current/>
- Related: [auditd and AIDE](auditd-and-aide.md), [nmap](../../networking/nmap.md), [Network monitoring](../../monitoring/2.network-monitoring.md)
