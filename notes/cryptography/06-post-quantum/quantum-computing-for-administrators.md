# Quantum computing for administrators

Added: 2026-12-18
Topic: cryptography/06-post-quantum
Status: to-review

[Cryptography roadmap](../README.md)

## "RSA-2048 broken with 372 qubits"

In December 2022, a team of Chinese researchers posted a paper claiming that RSA-2048 could be broken with a quantum computer of only 372 qubits, a size that already existed. Headlines followed. Within days, cryptographers including Scott Aaronson pointed out that the method relied on a classical algorithm (Schnorr's) whose speed-up had never been shown to work at scale, and that the paper provided no evidence that it would. The claim was not accepted, and RSA-2048 remained unbroken.

The lesson for administrators isn't that quantum threats are hype. In May 2025, Craig Gidney of Google Quantum AI published a careful estimate that RSA-2048 could be factored in under a week by a machine with fewer than a million noisy qubits, a twentyfold drop from his 2019 estimate. The lesson is to know enough to tell the difference between those two papers.

## What I learned

### The pieces, in plain terms

| Term | Meaning | Why it matters |
| --- | --- | --- |
| Qubit | Unit of quantum information; can be in a superposition of 0 and 1 | Many qubits together represent many values at once, but measuring returns only one |
| Interference | Quantum algorithms arrange for wrong answers to cancel and right ones to reinforce | This is where speed-ups come from; it only works for problems with special structure |
| Physical qubit | A real, noisy device (superconducting circuit, trapped ion, neutral atom, photon) | Errors occur constantly |
| Logical qubit | Many physical qubits combined with error correction to act as one reliable qubit | Breaking RSA needs thousands of logical qubits, which means hundreds of thousands to millions of physical ones |
| CRQC | Cryptographically relevant quantum computer: one able to break RSA-2048 or P-256 | Doesn't exist yet. The planning target |

### What the algorithms do

| Algorithm | Year | Speed-up | Effect on cryptography |
| --- | --- | --- | --- |
| Shor's | 1994 | Exponential for factoring and discrete logarithms | **Breaks** RSA, DH, ECDH, ECDSA, Ed25519, and the curves under DNSSEC, TLS, SSH, and GPG |
| Grover's | 1996 | Square-root speed-up for unstructured search | Brute force on a 128-bit key takes about 2⁶⁴ quantum steps, but they're sequential and very slow. AES-128 is still considered adequate; AES-256 leaves a wide margin |
| Brassard–Høyer–Tapp | 1998 | Faster collision search in theory | Little practical effect on SHA-256 and SHA-384 |

Shor's algorithm is not a faster version of brute force. It exploits the mathematical structure of factoring and discrete logs. The post-quantum algorithms are built on problems where no such structure is known.

### Reading progress claims

| Claim | Question to ask |
| --- | --- |
| "N qubits" | Physical or logical? What error rate? |
| "Quantum supremacy" or "advantage" | On a useful problem, or a sampling benchmark designed for the hardware? (Google's 2019 Sycamore and 2024 Willow results were sampling benchmarks.) |
| "Factored a number with a quantum computer" | How large? Did it use Shor's algorithm, or a shortcut that only works because the answer was known? |
| "RSA broken" | Is there a peer-reviewed paper, and do cryptographers agree? |

### When to worry: Mosca's inequality

Michele Mosca's rule of thumb compares three durations:

```text
X = how long your data must stay secret
Y = how long your migration will take
Z = how long until a CRQC exists

If X + Y > Z, you are already late.
```

For data that must stay confidential for 15 years, with a 5-year migration, you are at risk if a CRQC arrives within 20 years. Most expert surveys put a meaningful probability inside that window.

## Why it matters

- It explains why public-key algorithms are being replaced while AES and SHA-2 are only being sized up.
- It gives a framework for prioritizing: long-lived secrets and slow-to-change systems first.
- It helps you assess vendor and news claims without overreacting or dismissing them.

## Example or commands

No quantum hardware is needed. These commands show where quantum-vulnerable algorithms sit on a Linux host.

```bash
for f in /etc/ssh/ssh_host_*_key.pub; do ssh-keygen -lf "$f"; done      # RSA, ECDSA, Ed25519: all Shor-vulnerable
ssh -Q kex | grep -E 'mlkem|sntrup'                                      # PQ key exchanges already available
openssl x509 -in /etc/ssl/certs/ISRG_Root_X1.pem -noout -text | grep 'Public Key Algorithm'   # rsaEncryption
```

| Found | Quantum status | Action |
| --- | --- | --- |
| RSA, ECDSA, Ed25519 host keys and certificates | Broken by Shor | Plan replacement with ML-DSA when tools support it |
| X25519 or ECDH key exchange alone | Broken by Shor; recorded traffic at risk now | Enable hybrid PQ key exchange |
| AES-128-GCM | Weakened by Grover, still adequate | Prefer AES-256 for long-term secrets |
| AES-256, ChaCha20, SHA-256 and up | Fine | None |

## Verification

On Ubuntu 24.04.5 LTS (2026-12-18), the host keys were ECDSA, Ed25519, and RSA-3072, all quantum-vulnerable, and `ssh -Q kex` listed `sntrup761x25519-sha512@openssh.com`. The ISRG Root X1 certificate showed `rsaEncryption`.

## Gotchas and follow-up

- Quantum key distribution (QKD) is a different technology from post-quantum cryptography. It needs special hardware and links; NSA and NCSC don't recommend it for general use.
- Quantum computers won't speed up most everyday computing. The threat is specific to certain mathematical problems.
- [ ] Apply Mosca's inequality to one dataset you manage and record the result.
- [ ] Next: [ML-KEM and lattice-based key exchange](ml-kem-lattice-key-exchange.md).

## Sources and related notes

- Gidney, *How to factor 2048 bit RSA integers with less than a million noisy qubits* (2025): <https://arxiv.org/abs/2505.15917>
- Scott Aaronson on the 2022 372-qubit claim: <https://scottaaronson.blog/?p=6957>
- Global Risk Institute, *Quantum Threat Timeline Report*: <https://globalriskinstitute.org/publication/2024-quantum-threat-timeline-report/>
- NCSC, *Quantum security technologies* (on QKD): <https://www.ncsc.gov.uk/whitepaper/quantum-security-technologies>
- Related: [Post-quantum cryptography and the AI question](post-quantum-cryptography-and-ai.md), [The math you need](../01-foundations/math-for-cryptography.md)
