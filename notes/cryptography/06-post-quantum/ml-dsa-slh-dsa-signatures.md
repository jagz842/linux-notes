# ML-DSA, SLH-DSA, and post-quantum signatures

Added: 2026-12-18
Topic: cryptography/06-post-quantum
Status: to-review

[Cryptography roadmap](../README.md)

## A finalist broken over a weekend

In 2022, the NIST post-quantum competition was down to its last round. One of three signature finalists was **Rainbow**, a multivariate scheme with small signatures and years of analysis behind it. In February, Ward Beullens of IBM Research published an attack that recovered a Rainbow private key at its lowest security level in about 53 hours on an ordinary laptop. NIST did not standardize it.

NIST's chosen signatures are deliberately spread across different mathematics, so that one break doesn't remove every option: **ML-DSA** on lattices, **SLH-DSA** on nothing but hash functions, and **FN-DSA** on a different kind of lattice. A sign of how this reaches ordinary systems: Ubuntu 24.04's firmware updater, fwupd, already ships a firmware-signing root certificate, `LVFS-CA-2025PQ`, with an ML-DSA-87 key.

## What I learned

### The standards

| Scheme | Standard | Based on | Strengths | Weaknesses |
| --- | --- | --- | --- | --- |
| ML-DSA (Dilithium) | FIPS 204 (2024) | Module lattices | Fast signing and verifying; moderate sizes | Signatures 15–70× larger than Ed25519 |
| SLH-DSA (SPHINCS+) | FIPS 205 (2024) | Hash functions only | Most conservative security assumption | Large signatures, slow signing |
| FN-DSA (Falcon) | FIPS 206 (in progress) | NTRU lattices | Smallest PQ signatures | Floating-point arithmetic, hard to implement in constant time |
| LMS, XMSS | NIST SP 800-208, RFC 8554 / 8391 | Hash functions, **stateful** | Small, very conservative; approved now | Signer must never reuse a one-time key: state must be tracked perfectly |

### Sizes compared

| Algorithm | Public key | Signature | Security category |
| --- | --- | --- | --- |
| Ed25519 (classical) | 32 B | 64 B | ≈ 1 |
| RSA-3072 (classical) | 384 B | 384 B | ≈ 1 |
| ML-DSA-44 | 1,312 B | 2,420 B | 2 |
| ML-DSA-65 | 1,952 B | 3,309 B | 3 |
| ML-DSA-87 | 2,592 B | 4,627 B | 5 |
| FN-DSA-512 (Falcon-512) | 897 B | ~666 B | 1 |
| SLH-DSA-SHA2-128s | 32 B | 7,856 B | 1 |
| SLH-DSA-SHA2-128f | 32 B | 17,088 B | 1 |
| SLH-DSA-SHA2-256f | 64 B | 49,856 B | 5 |

`s` variants of SLH-DSA are small but slow to sign; `f` variants are fast but larger.

### Where each fits

| Use | Likely choice | Why |
| --- | --- | --- |
| TLS server certificates | ML-DSA, possibly FN-DSA later | Verification speed; chain size matters, so smaller is better |
| Firmware and software signing | LMS/XMSS now (CNSA 2.0), ML-DSA or SLH-DSA | Long-lived roots; signing is rare and controlled |
| Code signing roots, root CAs | SLH-DSA or ML-DSA-87 | Conservative; size matters less |
| SSH user and host keys | ML-DSA, once OpenSSH supports it | Not yet in OpenSSH releases as of this note |

### Composite and hybrid signatures

During the transition, some protocols attach both a classical and a PQ signature (**composite** certificates, being standardized in the IETF LAMPS group). The signature is valid only if both verify. This keeps security if either algorithm turns out weak, at the cost of size.

## Why it matters

- Signatures protect the update chain: packages, firmware, boot loaders. Those trust anchors last for years, so they're being replaced first, as the fwupd example shows.
- Public PKI moves slowly. Browsers and public CAs don't yet accept ML-DSA certificates; plan for private PKI and firmware first.
- Bigger signatures change certificate chains, DNSSEC responses, and storage for signed logs.

## Example or commands

### Inspect a post-quantum certificate on Ubuntu 24.04

```bash
ls /etc/pki/fwupd/
openssl x509 -in /etc/pki/fwupd/LVFS-CA-2025PQ.pem -noout -text | grep -E 'Signature Algorithm|Public Key Algorithm|Not Before'
```

```text
        Signature Algorithm: 2.16.840.1.101.3.4.3.19
            Not Before: Jan 16 00:00:00 2025 GMT
            Public Key Algorithm: 2.16.840.1.101.3.4.3.19
```

OpenSSL 3.0 doesn't know the algorithm and prints the raw OID.

| OID | Algorithm |
| --- | --- |
| `2.16.840.1.101.3.4.3.17` | ML-DSA-44 |
| `2.16.840.1.101.3.4.3.18` | ML-DSA-65 |
| `2.16.840.1.101.3.4.3.19` | ML-DSA-87 |
| `2.16.840.1.101.3.4.3.20` – `.31` | SLH-DSA parameter sets |

### Sign with ML-DSA on OpenSSL 3.5 or later

```bash
openssl genpkey -algorithm ML-DSA-65 -out mldsa.key
openssl pkey -in mldsa.key -pubout -out mldsa.pub
openssl pkeyutl -sign -inkey mldsa.key -rawin -in release.tar.gz -out release.sig
openssl pkeyutl -verify -pubin -inkey mldsa.pub -rawin -in release.tar.gz -sigfile release.sig
wc -c release.sig                                    # 3309 bytes

openssl req -x509 -new -key mldsa.key -out mldsa-ca.crt -days 365 -subj "/CN=PQ Lab CA"   # A PQ lab CA
openssl genpkey -algorithm SLH-DSA-SHA2-128s -out slh.key
```

## Verification

The fwupd certificate inspection was run on 2026-12-18 on Ubuntu 24.04.5 LTS with fwupd 2.0.20 and OpenSSL 3.0.13, giving the output shown. The OID mapping is from the NIST Computer Security Objects Register. The OpenSSL 3.5 commands were not run here.

## Gotchas and follow-up

- Stateful hash-based signatures (LMS, XMSS) fail catastrophically if state is lost or a VM snapshot is restored. Use them only with hardware or processes designed for it.
- Pure ML-DSA signs the message itself; HashML-DSA signs a hash. They produce different signatures. Match what the verifier expects.
- [ ] On an OpenSSL 3.5+ VM, build a small PQ CA and issue a server certificate, then check which clients accept it.
- [ ] Next: [Hybrid key exchange in TLS and SSH](hybrid-key-exchange-tls-ssh.md).

## Sources and related notes

- FIPS 204, ML-DSA: <https://csrc.nist.gov/pubs/fips/204/final>
- FIPS 205, SLH-DSA: <https://csrc.nist.gov/pubs/fips/205/final>
- NIST SP 800-208, stateful hash-based signatures: <https://csrc.nist.gov/pubs/sp/800/208/final>
- Beullens, *Breaking Rainbow Takes a Weekend on a Laptop* (2022): <https://eprint.iacr.org/2022/214>
- NIST Computer Security Objects Register (algorithm OIDs): <https://csrc.nist.gov/projects/computer-security-objects-register/algorithm-registration>
- Related: [Digital signatures](../04-public-key/digital-signatures.md), [ML-KEM](ml-kem-lattice-key-exchange.md)
