# Diffie-Hellman and ECDH key exchange

Added: 2026-12-18
Topic: cryptography/04-public-key
Status: to-review

[Cryptography roadmap](../README.md)

## Logjam: a 1990s export rule comes back

In May 2015, a team of researchers published **Logjam**. In the 1990s, US export rules limited cryptography sold abroad to 512-bit Diffie-Hellman. The rules were dropped long ago, but many servers still accepted "export-grade" DH, and a man-in-the-middle could trick browsers into using it. About 8% of the top million HTTPS sites were vulnerable.

Worse, most servers used the **same few standard primes**. The expensive part of breaking DH is a precomputation that depends only on the prime, not on any session. The team broke a common 512-bit prime with a week of precomputation, after which each connection took about a minute. They estimated that a nation-state could do the same for a common 1024-bit prime, which would expose a large share of VPN and SSH traffic. Browsers raised minimum DH sizes, and the industry moved to elliptic-curve Diffie-Hellman.

## What I learned

Diffie-Hellman (1976) lets two parties agree on a shared secret over a channel that everyone can read. Nothing secret is ever sent.

### The idea with small numbers

Public parameters: a prime `p = 23` and a generator `g = 5`.

| Step | Alice | Public channel | Bob |
| --- | --- | --- | --- |
| 1. Pick a secret | `a = 6` | | `b = 15` |
| 2. Compute and send | `A = 5⁶ mod 23 = 8` | `A = 8`, `B = 19` | `B = 5¹⁵ mod 23 = 19` |
| 3. Combine | `B^a = 19⁶ mod 23 = 2` | | `A^b = 8¹⁵ mod 23 = 2` |

Both get `2`. An eavesdropper sees 23, 5, 8, and 19, and must solve the **discrete logarithm** problem to find `a` or `b`. With 2048-bit primes, that's infeasible classically.

### ECDH

Elliptic-curve Diffie-Hellman does the same with points on a curve instead of numbers modulo a prime. Its keys are much smaller for the same security.

| Exchange | Public key size | Security (bits) | Notes |
| --- | --- | --- | --- |
| Finite-field DH, 2048-bit (`ffdhe2048`) | 256 bytes | ~112 | Still acceptable; avoid custom or 1024-bit groups |
| ECDH P-256 (`secp256r1`) | 65 bytes | ~128 | NIST curve, widely required by FIPS environments |
| X25519 | 32 bytes | ~128 | Default in TLS 1.3, SSH, WireGuard. Hard to misuse |
| X25519MLKEM768 (hybrid) | 1,216 bytes | ~128 classical plus post-quantum | See [Post-quantum cryptography](../06-post-quantum/post-quantum-cryptography-and-ai.md) |

### Ephemeral keys and forward secrecy

If each session uses fresh, **ephemeral** DH keys that are deleted afterwards, stealing the server's long-term key later can't decrypt recorded sessions. This is **forward secrecy**. TLS 1.3 requires it. Older TLS with RSA key transport did not have it: one stolen private key decrypted every recorded session.

### Key exchange alone isn't enough

Plain DH has no authentication. A man in the middle can run one exchange with Alice and another with Bob. Protocols bind the exchange to an identity by signing it with a long-term key (TLS certificates, SSH host keys) or by mixing in static keys (WireGuard).

## Why it matters

- Every TLS, SSH, and WireGuard connection starts with this. Its strength decides whether recorded traffic stays secret.
- Shor's algorithm breaks both DH and ECDH, which is why key exchange is the first thing to migrate to post-quantum hybrids.
- Old configurations may still allow 1024-bit DH or `diffie-hellman-group1-sha1` in SSH. Remove them.

## Example or commands

Tested on Ubuntu 24.04.5 LTS with OpenSSL 3.0.13 and Python 3.12.

### By hand in Python

```python
p, g = 23, 5
a, b = 6, 15
A, B = pow(g, a, p), pow(g, b, p)
print(A, B, pow(B, a, p), pow(A, b, p))      # 8 19 2 2
```

### X25519 with OpenSSL

```bash
openssl genpkey -algorithm X25519 -out alice.key && openssl pkey -in alice.key -pubout -out alice.pub
openssl genpkey -algorithm X25519 -out bob.key   && openssl pkey -in bob.key   -pubout -out bob.pub
openssl pkeyutl -derive -inkey alice.key -peerkey bob.pub | xxd -p -c64
openssl pkeyutl -derive -inkey bob.key   -peerkey alice.pub | xxd -p -c64
```

Both commands print the same 32-byte secret, such as `8b4e19c2...37263054`. In a real protocol, that output goes through HKDF before use. See [Key derivation](../03-hashing/key-derivation-functions.md).

### Check what servers use

```bash
ssh -Q kex                                                         # Client-supported key exchanges
sudo sshd -T | grep -i kexalgorithms                               # Server offer
openssl s_client -connect example.com:443 </dev/null 2>/dev/null | grep -E 'Server Temp Key|Negotiated'
```

| `Server Temp Key` | Meaning |
| --- | --- |
| `X25519, 253 bits` | ECDH over Curve25519. Good |
| `ECDH, prime256v1, 256 bits` | ECDH over P-256. Good |
| `DH, 2048 bits` | Finite-field DH. Acceptable |
| `DH, 1024 bits` or smaller | Weak. Logjam territory |

## Verification

The Python and OpenSSL X25519 examples were run on 2026-12-18; both parties derived the same secret. `openssl speed` measured about 15,500 X25519 operations per second on an Intel i5-4300U.

## Gotchas and follow-up

- Validate received public keys. Some curves and DH groups are vulnerable to invalid-curve or small-subgroup attacks if inputs aren't checked. X25519 is designed to be safe here.
- A static (non-ephemeral) DH key loses forward secrecy.
- [ ] Capture a TLS 1.3 handshake in Wireshark and find the `key_share` extension.
- [ ] Next: [RSA](rsa.md).

## Sources and related notes

- Logjam, *Imperfect Forward Secrecy* (2015): <https://weakdh.org/>
- RFC 7748, X25519 and X448: <https://www.rfc-editor.org/rfc/rfc7748>
- RFC 7919, standard finite-field DH groups for TLS: <https://www.rfc-editor.org/rfc/rfc7919>
- Related: [The math you need](../01-foundations/math-for-cryptography.md), [The TLS 1.3 handshake](../05-protocols-pki/tls-1-3-handshake.md)
