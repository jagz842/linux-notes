# Post-quantum cryptography and the AI question

Added: 2026-12-18
Topic: cryptography/06-post-quantum
Status: to-review

[Cryptography roadmap](../README.md)

## The headline and the server

A manager forwards a headline: advanced AI models are speeding up cryptanalysis, and agencies are pushing everyone to move to post-quantum cryptography sooner. The question that follows is practical: *is our encryption broken, and what do we change on Monday?*

On a stock Ubuntu 24.04 LTS server, the answer starts with one command:

```bash
ssh -Q kex | grep -E 'mlkem|sntrup'
```

```text
sntrup761x25519-sha512@openssh.com
```

The SSH client already supports one hybrid post-quantum key exchange, but OpenSSL 3.0 on the same machine has no post-quantum algorithms at all, so its HTTPS services can't offer one. That gap, between what the headlines say and what the servers actually run, is what this note is about.

## What I learned

### Two separate threats

| | Quantum computers | AI-assisted cryptanalysis |
| --- | --- | --- |
| What it attacks | The **mathematics** of RSA, Diffie-Hellman, and elliptic curves | Mostly **implementations**, configurations, and protocols. Also speeds up mathematical research |
| Status | No machine large enough exists yet. Estimates keep falling: Gidney (2025) estimated RSA-2048 could be factored in under a week with under a million noisy qubits, down from about 20 million in 2019 | Real and present. Models already find memory-safety and logic bugs; Google's AI-generated fuzz targets found CVE-2024-9143 in OpenSSL in 2024 |
| What breaks | All classical public-key exchange and signatures | Whatever has a bug: a timing leak, a parser flaw, a misconfigured mode, a weak random source |
| Fix | Migrate to post-quantum algorithms | Patch quickly, use well-reviewed libraries, remove legacy options, and make crypto easy to swap |

No public result shows AI, or anything else, breaking AES-256, SHA-256, or ML-KEM mathematically. Track claims that it has with suspicion until they come with a paper or an advisory. The realistic effect of AI is that bugs get found faster, by defenders and attackers alike, so the time between a flaw existing and being exploited shrinks.

### What quantum computers break

| Algorithm type | Examples | Quantum attack | Effect | Action |
| --- | --- | --- | --- | --- |
| Public-key exchange | RSA key transport, DH, ECDH, X25519 | Shor's algorithm | **Broken** | Replace with ML-KEM, using hybrids during transition |
| Signatures | RSA, ECDSA, Ed25519 | Shor's algorithm | **Broken** | Replace with ML-DSA or SLH-DSA |
| Symmetric ciphers | AES-128, AES-256, ChaCha20 | Grover's algorithm | Security roughly halved in theory; Grover parallelizes poorly | Prefer AES-256 for long-lived secrets |
| Hashes | SHA-256, SHA-384, SHA-3 | Grover and collision search | Modest reduction | SHA-256 and up are fine; SHA-384 for high assurance |

### Why act before a quantum computer exists

- **Harvest now, decrypt later.** An attacker can record encrypted traffic today and decrypt it when a quantum computer arrives. Data that must stay secret for 10 or more years is already exposed if its key exchange is classical. This is why **key exchange is migrated first**.
- Signatures are less urgent, because a forged signature only matters once a quantum computer exists. Long-lived roots of trust, such as firmware signing keys and root CAs, still need planning now because they take years to replace.
- Migrations are slow. Finding every place that uses RSA or elliptic curves is often the hardest part.

### The new standards

| Standard | Algorithm | Replaces | Based on | Notes |
| --- | --- | --- | --- | --- |
| FIPS 203 (Aug 2024) | ML-KEM (from CRYSTALS-Kyber) | ECDH, RSA key transport | Module lattices | The main key-exchange algorithm. ML-KEM-768 is the common choice |
| FIPS 204 (Aug 2024) | ML-DSA (from CRYSTALS-Dilithium) | RSA and ECDSA signatures | Module lattices | General-purpose signatures |
| FIPS 205 (Aug 2024) | SLH-DSA (from SPHINCS+) | Signatures | Hash functions only | Conservative backup. Large, slow signatures |
| FIPS 206 (in progress) | FN-DSA (from FALCON) | Signatures | NTRU lattices | Smaller signatures, harder to implement safely |
| Selected March 2025 | HQC | Backup to ML-KEM | Error-correcting codes | Different math, in case lattices fall |

Post-quantum keys and messages are bigger. An X25519 public key is 32 bytes; an ML-KEM-768 encapsulation key is 1,184 bytes and its ciphertext 1,088 bytes. An ML-DSA-65 signature is 3,309 bytes against 64 for Ed25519. This rarely matters for SSH but matters for TLS handshakes, certificates, and small devices.

### Why hybrids

New algorithms can fail. **SIKE**, a NIST round-4 candidate, was broken in 2022 by Castryck and Decru using an ordinary computer in about an hour. **Rainbow**, a round-3 signature finalist, fell the same year. **KyberSlash** (2024) showed timing leaks in several Kyber implementations even though the algorithm was sound.

A **hybrid** key exchange runs a classical algorithm and a post-quantum one together and combines both secrets. An attacker must break both. Current deployments use hybrids:

| Where | Hybrid name | Available since |
| --- | --- | --- |
| OpenSSH | `sntrup761x25519-sha512@openssh.com` | OpenSSH 9.0 (2022), the default from then |
| OpenSSH | `mlkem768x25519-sha256` | OpenSSH 9.9 (2024); the default from OpenSSH 10.0 (2025) |
| TLS 1.3 | `X25519MLKEM768` | OpenSSL 3.5 (2025), Chrome 131 and Firefox (2024–2025), Cloudflare |

### Migration timelines

| Body | Document | Key dates |
| --- | --- | --- |
| NIST (US) | IR 8547, draft November 2024 | Quantum-vulnerable public-key algorithms deprecated after 2030 and disallowed after 2035 |
| NSA (US) | CNSA 2.0 | National security systems complete the transition by 2035, with software signing, networking equipment, and web services expected earlier |
| UK NCSC | PQC migration guidance, 2025 | Discovery and planning by 2028, priority migrations by 2031, complete by 2035 |

Check the current versions of these documents. Deadlines have moved earlier, not later, since they were first published.

## Why it matters

- Anything you deploy now with a 10-year lifetime, such as a VPN appliance, an embedded device, or an archive, will still be running when these deadlines arrive.
- Most of the work is ordinary system administration: inventory, upgrades, configuration, and testing. It is not mathematics.
- Upgrading OpenSSH and OpenSSL gets you most of the way for SSH and TLS key exchange. Certificates and signatures are the slow part.

## Example or commands

### 1. Inventory what you have

```bash
openssl version                                    # 3.5 or later has ML-KEM, ML-DSA, SLH-DSA
ssh -V                                             # 9.9 or later has ML-KEM hybrid
ssh -Q kex | grep -E 'mlkem|sntrup'                # PQ key exchanges the client supports
sudo sshd -T | grep -i kexalgorithms               # What the server offers
for f in /etc/ssh/ssh_host_*_key.pub; do ssh-keygen -lf "$f"; done   # Host key types and sizes
openssl x509 -in /etc/ssl/certs/server.pem -noout -text | grep -E 'Public Key Algorithm|Signature Algorithm|Not After'
```

Record the results in a table: system, component, algorithm, key size, data lifetime, and owner. That table is the start of a **cryptographic inventory**.

### 2. Check what SSH negotiated

```bash
ssh -v user@host exit 2>&1 | grep 'kex: algorithm'
```

| Output contains | Meaning |
| --- | --- |
| `mlkem768x25519-sha256` | Hybrid ML-KEM. Protected against harvest-now, decrypt-later |
| `sntrup761x25519-sha512@openssh.com` | Hybrid NTRU Prime. Also protected |
| `curve25519-sha256` | Classical only. Upgrade the older side |

To prefer post-quantum exchanges on a server running OpenSSH 9.9 or later, add to `/etc/ssh/sshd_config.d/50-pq.conf`:

```text
KexAlgorithms mlkem768x25519-sha256,sntrup761x25519-sha512@openssh.com,curve25519-sha256
```

Check the syntax with `sudo sshd -t`, then reload with `sudo systemctl reload ssh`. Keep the session open and test a new login before logging out. Leaving `curve25519-sha256` in the list keeps older clients working.

### 3. TLS with OpenSSL 3.5 or later

```bash
openssl list -kem-algorithms | grep -i ml-kem
openssl s_client -connect example.com:443 -groups X25519MLKEM768 </dev/null 2>/dev/null | grep -i 'group'
openssl genpkey -algorithm ML-DSA-65 -out mldsa.key           # Post-quantum signing key
openssl genpkey -algorithm ML-KEM-768 -out mlkem.key          # Post-quantum KEM key
```

If the server supports the hybrid group, `s_client` reports `X25519MLKEM768` as the negotiated group. With OpenSSL 3.5 or later, nginx and other servers linked against it offer `X25519MLKEM768` by default. Browsers and public CAs do not accept ML-DSA certificates yet, so keep classical certificates for public sites.

### Migration checklist

| Step | Action |
| --- | --- |
| 1. Inventory | List every protocol, key, certificate, and library, including inside appliances and vendor software |
| 2. Rank by data lifetime | Long-lived secrets on public networks first: VPNs, backups in transit, inter-site links |
| 3. Upgrade key exchange | OpenSSH 10+, OpenSSL 3.5+, and current VPN software; enable hybrid groups |
| 4. Remove legacy | Disable RSA key transport, SHA-1, 3DES, TLS 1.0–1.1, and short RSA keys |
| 5. Plan signatures | Ask vendors for PQ roadmaps for code signing, firmware, and PKI |
| 6. Build crypto-agility | Keep algorithm choices in configuration, not code, so they can be changed quickly |
| 7. Patch faster | Shorten patch windows for crypto libraries, given AI-accelerated bug discovery |

## Verification

On Ubuntu 24.04.5 LTS (OpenSSH 9.6p1, OpenSSL 3.0.13), checked on 2026-12-18:

- `ssh -Q kex` listed `sntrup761x25519-sha512@openssh.com` and no ML-KEM exchange, as expected for OpenSSH 9.6.
- `openssl list -kem-algorithms` listed only RSA, confirming no post-quantum KEM in OpenSSL 3.0.

The ML-KEM SSH configuration and the OpenSSL 3.5 commands are not tested yet; they come from the OpenSSH release notes and OpenSSL 3.5 documentation. Test them on a VM with a newer release.

Statements about AI and cryptanalysis reflect public research up to mid-2026. Check recent advisories before relying on them.

## Gotchas and follow-up

- "Quantum-safe" products that only use AES-256 are not addressing the main problem. Ask what they use for key exchange.
- Larger post-quantum handshakes can exceed one network packet. Old middleboxes and firewalls have dropped such TLS handshakes; test through your real network path.
- Do not switch to post-quantum-only key exchange yet. Hybrids protect against both quantum attacks and immature new code.
- Pre-shared symmetric keys, such as WireGuard's optional `PresharedKey`, add quantum resistance to protocols that lack a PQ exchange.
- [ ] Build a VM with OpenSSL 3.5+ and OpenSSH 10+, and confirm both negotiate ML-KEM hybrids.
- [ ] Write the Level 6 inventory of a real server.

## Sources and related notes

- NIST post-quantum cryptography project: <https://csrc.nist.gov/projects/post-quantum-cryptography>
- FIPS 203 (ML-KEM): <https://csrc.nist.gov/pubs/fips/203/final>
- FIPS 204 (ML-DSA): <https://csrc.nist.gov/pubs/fips/204/final>
- FIPS 205 (SLH-DSA): <https://csrc.nist.gov/pubs/fips/205/final>
- NIST IR 8547, transition to PQC standards: <https://csrc.nist.gov/pubs/ir/8547/ipd>
- NSA CNSA 2.0: <https://media.defense.gov/2022/Sep/07/2003071834/-1/-1/0/CSA_CNSA_2.0_ALGORITHMS_.PDF>
- UK NCSC, timelines for migration to PQC: <https://www.ncsc.gov.uk/guidance/pqc-migration-timelines>
- OpenSSH release notes: <https://www.openssh.com/releasenotes.html>
- OpenSSL 3.5 release: <https://openssl-library.org/news/openssl-3.5-notes/>
- Gidney, "How to factor 2048 bit RSA integers with less than a million noisy qubits" (2025): <https://arxiv.org/abs/2505.15917>
- Castryck and Decru, attack on SIDH/SIKE (2022): <https://eprint.iacr.org/2022/975>
- KyberSlash: <https://kyberslash.cr.yp.to/>
- Google Security Blog, AI-found OpenSSL bug (November 2024): <https://security.googleblog.com/2024/11/leveling-up-fuzzing-finding-more.html>
- Related: [How encryption works](../01-foundations/how-encryption-works.md), [SSH hardening](../../ssh/ssh-hardening.md), [OpenSSL introduction](../../security/encryption/1.openssl-introduction.md)
