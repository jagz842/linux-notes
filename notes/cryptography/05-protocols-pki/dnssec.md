# DNSSEC

Added: 2026-12-18
Topic: cryptography/05-protocols-pki
Status: to-review

[Cryptography roadmap](../README.md)

## Poisoning, then an outage

In July 2008, Dan Kaminsky revealed a flaw that let an attacker poison almost any DNS resolver's cache in seconds, by racing forged answers against queries for random nonexistent subdomains. Vendors shipped a coordinated emergency patch that randomized source ports, making the race much harder but not impossible. The lasting fix was cryptographic: **DNSSEC**, which signs DNS records so resolvers can reject forgeries. The DNS root zone was signed in 2010.

DNSSEC's own risk showed in September 2021. Slack enabled it on `slack.com`, hit a problem with how a provider served signed negative answers, and rolled back. Some resolvers had cached records that the rollback had invalidated, and for those users Slack disappeared for up to a day. DNSSEC protects integrity; mistakes in it cost availability.

## What I learned

DNSSEC adds signatures to DNS answers and a chain of trust from the root zone down. It provides **authenticity and integrity**, not confidentiality: queries and answers are still visible. (DNS over TLS and DNS over HTTPS encrypt them; they're a separate feature.)

### Record types

| Record | Contains | Purpose |
| --- | --- | --- |
| `RRSIG` | Signature over a set of records | Proves the records came from the zone's key |
| `DNSKEY` | Zone's public keys: KSK (flag 257) and ZSK (flag 256) | Verifies RRSIGs |
| `DS` | Hash of the child zone's KSK, stored in the **parent** zone | Links child to parent in the chain of trust |
| `NSEC` / `NSEC3` | Signed proof that a name doesn't exist | Authenticated "no such domain" |

### The chain of trust

```text
Root zone (trust anchor built into resolvers)
  └─ DS for .org, signed by root
       └─ .org DNSKEY, signed RRSIGs
            └─ DS for isc.org, signed by .org
                 └─ isc.org DNSKEY → RRSIG over isc.org A records
```

A **validating resolver** checks this chain. If it validates, the resolver sets the **AD** (Authenticated Data) flag. If validation fails, it returns **SERVFAIL** rather than a possibly forged answer.

### Algorithms

| Number | Algorithm | Status |
| --- | --- | --- |
| 8 | RSA/SHA-256 | Common, larger responses |
| 13 | ECDSA P-256/SHA-256 | Most common recommended choice |
| 15 | Ed25519 | Recommended, growing support |
| 5, 7 | RSA/SHA-1 | Deprecated |

Post-quantum DNSSEC is an open problem: PQ signatures are much larger than DNS packets comfortably carry.

## Why it matters

- It protects against cache poisoning and on-path forgery of DNS answers, which can redirect email, updates, and certificate validation (ACME DNS challenges).
- It enables records that depend on trusted DNS: SSHFP for SSH host keys, TLSA (DANE) for mail server certificates, and CAA for limiting which CAs may issue.
- A broken signature or an expired key takes a domain offline for validating resolvers. Monitor it.

## Example or commands

Tested on Ubuntu 24.04.5 LTS with BIND `dig` 9.18. The local systemd-resolved stub doesn't pass DNSSEC data, so queries go directly to a public validating resolver (Quad9, `9.9.9.9`) over TCP.

```bash
dig +tcp @9.9.9.9 isc.org A +dnssec          # Look for the "ad" flag and RRSIG records
dig +tcp @9.9.9.9 isc.org DS +short          # Parent's hash of the child's key
dig +tcp @9.9.9.9 isc.org DNSKEY +short      # Zone keys
dig +tcp @9.9.9.9 dnssec-failed.org A        # Deliberately broken test domain
dig +tcp @9.9.9.9 dnssec-failed.org A +cd    # +cd disables checking: the answer comes back
```

| Query | Result | Meaning |
| --- | --- | --- |
| `isc.org A +dnssec` | `flags: qr rd ra ad`, with `RRSIG` records | Validated by the resolver |
| `isc.org DS +short` | `7250 13 2 A30B3F78...` | Key tag 7250, algorithm 13 (ECDSA P-256), digest type 2 (SHA-256) |
| `dnssec-failed.org A` | `status: SERVFAIL` | Validation failed; resolver withheld the answer |
| `dnssec-failed.org A +cd` | An IP address | The forged-looking data exists; validation is what blocked it |

### Check your own resolver

```bash
resolvectl status | grep -i dnssec            # Ubuntu default: DNSSEC=no/unsupported
```

To validate locally, set `DNSSEC=allow-downgrade` or `DNSSEC=yes` in `/etc/systemd/resolved.conf` and restart `systemd-resolved`, or run a validating resolver such as Unbound. Test first: some networks' resolvers break DNSSEC, and `yes` then breaks name resolution.

## Verification

The `dig` queries were run on 2026-12-18 against Quad9 over TCP, with the results in the table. UDP queries to public resolvers timed out on this network. `delv` reported `broken trust chain` both through the local stub and through Quad9 on this network, so it is not shown; retry it on a network that allows direct DNS. `resolvectl` showed `DNSSEC=no/unsupported`.

## Gotchas and follow-up

- DNSSEC doesn't encrypt anything. Use DNS over TLS for privacy.
- The KeyTrap attack (CVE-2023-50387, 2024) let one crafted response tie up validating resolvers for hours. Keep resolver software patched.
- Key rollovers need the DS record at the registrar updated at the right time. A wrong DS record breaks the domain.
- [ ] Sign a lab zone with BIND or Knot DNS and validate it with Unbound.
- [ ] Next: [Quantum computing for administrators](../06-post-quantum/quantum-computing-for-administrators.md).

## Sources and related notes

- RFC 4033, DNS security introduction and requirements: <https://www.rfc-editor.org/rfc/rfc4033>
- Slack engineering, *What happened during Slack's DNSSEC rollout* (2021): <https://slack.engineering/what-happened-during-slacks-dnssec-rollout/>
- CERT VU#800113, Kaminsky DNS cache poisoning (2008): <https://www.kb.cert.org/vuls/id/800113>
- DNSViz, DNSSEC chain visualizer: <https://dnsviz.net/>
- Related: [Networking DNS notes](../../networking/dns/dns_solutions.md), [ACME protocol](../../security/encryption/ACME-Protocol.md)
