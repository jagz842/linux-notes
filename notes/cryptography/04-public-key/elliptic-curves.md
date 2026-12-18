# Elliptic curves: P-256, X25519, and Ed25519

Added: 2026-12-18
Topic: cryptography/04-public-key
Status: to-review

[Cryptography roadmap](../README.md)

## CurveBall: trusting the curve you were given

In January 2020, the US National Security Agency reported a flaw in Windows to Microsoft: **CVE-2020-0601**, nicknamed CurveBall. Windows CryptoAPI checked that a certificate's public key matched a trusted root's public key, but it didn't check that both used the **same curve parameters**. An attacker could take a trusted root's public key, choose a different generator point for which they knew the private key, and produce certificates that Windows accepted as signed by that root.

The result was forged TLS certificates and forged code signatures that Windows trusted. The mathematics of elliptic curves was untouched. The implementation trusted parameters it should have fixed. Modern curves such as Curve25519 have no adjustable parameters for exactly this reason.

## What I learned

An **elliptic curve** over a finite field is a set of points satisfying an equation such as `y² = x³ + ax + b (mod p)`, with a rule for "adding" points. Multiplying a point `G` by a secret number `k` (adding `G` to itself `k` times) is fast. Recovering `k` from `k·G` is the **elliptic-curve discrete logarithm** problem, which is much harder per bit than factoring. That's why a 256-bit curve matches roughly 3072-bit RSA.

### Curves you'll meet

| Curve | Used for | Names in tools | Notes |
| --- | --- | --- | --- |
| P-256 (secp256r1, prime256v1) | ECDH, ECDSA | `ecdsa-sha2-nistp256` in SSH, `prime256v1` in OpenSSL | NIST standard. Required in FIPS environments. Needs careful implementation |
| P-384 (secp384r1) | ECDH, ECDSA | `ecdsa-sha2-nistp384` | Higher margin; required by NSA's older CNSA 1.0 suite |
| Curve25519 | X25519 key exchange | `curve25519-sha256` in SSH, `X25519` in TLS | Designed by Bernstein (2005) for fast, constant-time, safe implementations |
| Edwards25519 | Ed25519 signatures | `ssh-ed25519`, `ED25519` in OpenSSL | Same curve in another form; deterministic signatures |
| Curve448 / Ed448 | X448, Ed448 | `X448`, `ED448` | Higher security level (~224 bits); rarely needed |
| secp256k1 | ECDSA | — | Bitcoin and Ethereum. Not used for TLS or SSH |

### Why Curve25519 became the default

| Design choice | Benefit |
| --- | --- |
| Fixed, explained constants | No suspicion of hidden weaknesses in unexplained parameters |
| Any 32-byte string is a valid public key | Eliminates invalid-curve attacks; no point validation needed |
| Montgomery ladder for scalar multiplication | Naturally constant-time, resisting timing attacks |
| Deterministic Ed25519 signatures | No per-signature random number to get wrong |

The NIST curves' constants were generated from seeds whose origin was never explained. After the 2013 revelations that the NSA had promoted the backdoored Dual_EC_DRBG random number generator, which also used elliptic curves, many engineers preferred curves with fully explained parameters. No weakness has been found in P-256 itself.

## Why it matters

- `ssh-keygen -t ed25519` is the recommended SSH key type, and X25519 is the default key exchange in TLS 1.3 and SSH.
- FIPS-validated environments may require P-256 or P-384 instead of Curve25519. Check compliance requirements before choosing.
- All elliptic curves fall to Shor's algorithm, the same as RSA.

## Example or commands

Tested on Ubuntu 24.04.5 LTS with OpenSSL 3.0.13 and OpenSSH 9.6p1.

```bash
openssl ecparam -list_curves | grep -E 'prime256v1|secp384r1|secp256k1'
openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out p256.key
openssl genpkey -algorithm ED25519 -out ed.key
openssl pkey -in ed.key -noout -text           # 32-byte private and public keys
ssh-keygen -t ed25519 -C "laptop-2026" -f ~/.ssh/id_ed25519
ssh -Q key                                     # SSH key types supported
```

Performance on an Intel i5-4300U (`openssl speed ecdsap256 ed25519 ecdhx25519`):

| Operation | Per second |
| --- | --- |
| ECDSA P-256 sign | ~25,700 |
| ECDSA P-256 verify | ~8,000 |
| Ed25519 sign | ~15,600 |
| Ed25519 verify | ~5,650 |
| X25519 key agreement | ~15,500 |

## Verification

The key generation and `openssl speed` measurements were run on 2026-12-18. The CurveBall details come from Microsoft's advisory and the NSA's cybersecurity advisory.

## Gotchas and follow-up

- ECDSA (used with P-256) needs a unique, secret random nonce for every signature. Reuse reveals the private key. See [Digital signatures](digital-signatures.md).
- "ECC" in a product description doesn't say which curve. Ask.
- [ ] Generate an Ed25519 SSH key and compare its `~/.ssh/id_ed25519.pub` length with an RSA key's.
- [ ] Next: [Digital signatures](digital-signatures.md).

## Sources and related notes

- Microsoft, CVE-2020-0601: <https://msrc.microsoft.com/update-guide/vulnerability/CVE-2020-0601>
- Bernstein and Lange, *SafeCurves*: <https://safecurves.cr.yp.to/>
- RFC 8032, Ed25519 and Ed448: <https://www.rfc-editor.org/rfc/rfc8032>
- NIST SP 800-186, recommended elliptic curves: <https://csrc.nist.gov/pubs/sp/800/186/final>
- Related: [Diffie-Hellman and ECDH](diffie-hellman-and-ecdh.md), [Add an SSH key](../../ssh/add-ssh-key.md)
