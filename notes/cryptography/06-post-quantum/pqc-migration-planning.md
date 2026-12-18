# PQC migration planning: NIST IR 8547 and CNSA 2.0

Added: 2026-12-18
Topic: cryptography/06-post-quantum
Status: to-review

[Cryptography roadmap](../README.md)

## Deadlines arrive before the threat does

In November 2024, NIST published a draft, NIST IR 8547, setting end dates for the public-key algorithms almost everything relies on. RSA and elliptic-curve algorithms at the 112-bit security level would be **deprecated after 2030**, and all quantum-vulnerable public-key algorithms **disallowed after 2035**. The NSA had already set earlier dates for US national security systems in CNSA 2.0, in 2022. The UK NCSC followed in March 2025 with a 2028–2031–2035 plan, and the EU published a coordinated roadmap in June 2025.

None of these dates depends on a quantum computer actually existing by then. For anyone who sells to governments, follows NIST or FIPS requirements, or keeps data for a decade, compliance deadlines will arrive whatever happens in quantum hardware.

## What I learned

### Published timelines

Check the current versions; these are the dates as published up to mid-2026.

| Source | Scope | Key dates |
| --- | --- | --- |
| NIST IR 8547 (draft, Nov 2024) | US federal, and in practice FIPS-aligned industry | 112-bit RSA/ECC deprecated after 2030; all quantum-vulnerable public-key algorithms disallowed after 2035 |
| NSA CNSA 2.0 (2022, updated) | US national security systems and their vendors | See the table below; full transition by 2035 |
| UK NCSC (March 2025) | UK organizations | Discovery and plan by 2028; priority migrations by 2031; complete by 2035 |
| EU coordinated roadmap (June 2025) | EU member states and critical sectors | Start by end of 2026; high-risk systems by 2030; as much as feasible by 2035 |
| US NSM-10 and OMB M-23-02 (2022) | US federal agencies | Annual inventories of quantum-vulnerable systems |

### CNSA 2.0 by category

| Category | Support and prefer CNSA 2.0 by | Use exclusively by |
| --- | --- | --- |
| Software and firmware signing | 2025 | 2030 |
| Web browsers, servers, cloud services | 2025 | 2033 |
| Traditional networking equipment (VPNs, routers) | 2026 | 2030 |
| Operating systems | 2027 | 2033 |
| Niche equipment | 2030 | 2033 |
| Custom and legacy applications | Update or replace by 2033 | — |

CNSA 2.0 algorithms: ML-KEM-1024, ML-DSA-87, LMS or XMSS for firmware, AES-256, SHA-384 or SHA-512.

### A migration plan in phases

| Phase | Work | Output |
| --- | --- | --- |
| 1. Governance | Name an owner; set scope; add PQC to procurement requirements | Sponsor, budget, vendor questionnaire |
| 2. Discovery | Inventory cryptography and data lifetimes | Inventory or CBOM. See [Cryptographic inventory](cryptographic-inventory-and-agility.md) |
| 3. Prioritization | Rank by data lifetime, exposure, and difficulty of change | Ordered backlog |
| 4. Quick wins | Upgrade OpenSSL and OpenSSH; enable hybrid key exchange; remove legacy algorithms | Most network traffic protected against harvest-now attacks |
| 5. Vendor and PKI work | Collect vendor roadmaps; plan PQ or composite internal PKI; firmware signing | Dated commitments |
| 6. Long tail | Replace or isolate systems that can't change | Exceptions register with compensating controls |
| 7. Verify continuously | Re-run inventories; test in CI; monitor negotiated algorithms | Metrics: share of connections using hybrid key exchange |

### Prioritizing

| Higher priority | Lower priority |
| --- | --- |
| Long-lived confidential data over public networks (VPNs, inter-site links, backups in transit) | Short-lived data (session cookies, real-time telemetry) |
| Roots of trust that take years to replace (firmware, root CAs, code signing) | Short-lived certificates renewed automatically |
| Systems sold or deployed for 10+ years (embedded, industrial, medical) | Systems due for replacement soon |
| Systems handling regulated data | Internal test systems |

## Why it matters

- It turns a vague future threat into a project with phases, owners, and dates.
- Procurement is the cheapest lever: requiring PQC roadmaps in contracts now avoids replacing equipment early later.
- Phase 4 is achievable on Linux today with distribution upgrades, and the earlier notes in this level cover it.

## Example or commands

### Vendor questions

| Question | A good answer includes |
| --- | --- |
| Which public-key algorithms does the product use, and where? | A list per function: key exchange, signatures, storage |
| When will hybrid ML-KEM key exchange be supported? | A version number and date, or "already, enable with..." |
| How are firmware and updates signed? What's the PQ plan for that key? | LMS/XMSS or ML-DSA timeline |
| Can algorithms be changed by configuration or update? | Yes, without hardware replacement |
| Which cryptographic library and version is used? | Named library and an update policy |

### Track progress with metrics

```bash
# Share of SSH logins using a PQ key exchange (OpenSSH logs the kex at LogLevel VERBOSE or DEBUG)
sudo journalctl -u ssh --since "7 days ago" | grep -oE 'kex: algorithm: [^ ]+' | sort | uniq -c

# nginx: log the negotiated group ($ssl_curve, nginx 1.21.5+; hybrid names need OpenSSL 3.5+)
# log_format tls '$remote_addr $ssl_protocol $ssl_cipher $ssl_curve';
awk '{print $4}' /var/log/nginx/tls.log | sort | uniq -c
```

## Verification

This note is a planning summary. The dates come from the cited documents as published by mid-2026; CNSA 2.0 dates are from the NSA's CNSA 2.0 FAQ and advisory. The metric commands were not run; the SSH log message format depends on `LogLevel`, and how `$ssl_curve` prints hybrid groups depends on the nginx and OpenSSL versions.

## Gotchas and follow-up

- "Deprecated" in NIST terms means allowed with accepted risk; "disallowed" means not allowed. Plan for the earlier date.
- Compliance dates are minimums. Data that must stay secret past 2040 needs protection now.
- Don't wait for perfect standards for every component. Hybrid key exchange is ready today.
- [ ] Write a one-page migration plan for the lab, using the phases above.
- [ ] Next: [Brute force and key-space arithmetic](../07-cryptanalysis/brute-force-and-key-space.md).

## Sources and related notes

- NIST IR 8547 (initial public draft): <https://csrc.nist.gov/pubs/ir/8547/ipd>
- NSA, CNSA 2.0 FAQ: <https://media.defense.gov/2022/Sep/07/2003071836/-1/-1/0/CSI_CNSA_2.0_FAQ_.PDF>
- UK NCSC, *Timelines for migration to post-quantum cryptography*: <https://www.ncsc.gov.uk/guidance/pqc-migration-timelines>
- EU, *Coordinated Implementation Roadmap for the transition to PQC* (2025): <https://digital-strategy.ec.europa.eu/en/library/coordinated-implementation-roadmap-transition-post-quantum-cryptography>
- Related: [Post-quantum cryptography and the AI question](post-quantum-cryptography-and-ai.md), [Cryptographic inventory](cryptographic-inventory-and-agility.md)
