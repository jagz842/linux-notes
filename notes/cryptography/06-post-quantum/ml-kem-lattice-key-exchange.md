# ML-KEM (FIPS 203) and lattice-based key exchange

Added: 2026-12-18
Topic: cryptography/06-post-quantum
Status: to-review

[Cryptography roadmap](../README.md)

## The standard was fine; the code leaked

In July 2022, NIST selected CRYSTALS-Kyber as its post-quantum key-encapsulation standard. Over the following year, many libraries added Kyber implementations. In December 2023, researchers published **KyberSlash**: several of those implementations divided secret-dependent values by the modulus `q`. On many CPUs, division takes a variable number of cycles depending on its input, so timing the decapsulation leaked information about the secret key. The researchers demonstrated full key recovery against vulnerable implementations.

Kyber's mathematics wasn't affected; the fix was to replace division with constant-time multiplication. Kyber was published as **ML-KEM** in FIPS 203 in August 2024, and Chrome, Cloudflare, OpenSSH, and OpenSSL now use it. The episode shows why new cryptography is deployed in hybrids and why constant-time implementation is part of the algorithm's security.

## What I learned

### A KEM is not Diffie-Hellman

A **key-encapsulation mechanism (KEM)** has three operations:

| Operation | Who | Input | Output |
| --- | --- | --- | --- |
| `KeyGen()` | Receiver | Randomness | Encapsulation key `ek` (public), decapsulation key `dk` (private) |
| `Encaps(ek)` | Sender | Receiver's `ek` | Shared secret `K` (32 bytes) and ciphertext `c` |
| `Decaps(dk, c)` | Receiver | Own `dk`, the ciphertext | The same `K` |

In Diffie-Hellman both sides contribute key shares symmetrically. In a KEM, the sender creates the secret and sends it encrypted. TLS fits this: the client sends `ek` in its ClientHello, and the server answers with `c` in its ServerHello.

### Learning with errors, in one paragraph

Given a random matrix `A` and `b = A·s` (mod q), finding the secret vector `s` is easy with Gaussian elimination. Add a small random error, `b = A·s + e`, and it becomes the **Learning With Errors (LWE)** problem, believed hard for both classical and quantum computers. ML-KEM uses a structured variant, Module-LWE, over polynomial rings, which makes keys smaller and operations faster.

To encrypt a bit, the sender combines a random subset of the public rows and adds `q/2` for a 1. The receiver, knowing `s`, removes the `A·s` part. What's left is the bit times `q/2` plus a small amount of noise, close to 0 or close to `q/2`, so the bit can be read off. Without `s`, the noise hides everything.

### Parameter sets

| | ML-KEM-512 | ML-KEM-768 | ML-KEM-1024 |
| --- | --- | --- | --- |
| NIST security category | 1 (≈ AES-128) | 3 (≈ AES-192) | 5 (≈ AES-256) |
| Module rank `k` | 2 | 3 | 4 |
| Encapsulation key | 800 bytes | 1,184 bytes | 1,568 bytes |
| Ciphertext | 768 bytes | 1,088 bytes | 1,568 bytes |
| Shared secret | 32 bytes | 32 bytes | 32 bytes |
| Common use | Constrained devices | **Default** in TLS and SSH hybrids | CNSA 2.0 (US national security systems) |

All use polynomials of degree 256 with modulus `q = 3329`. ML-KEM is fast, often faster than X25519; its cost is size.

### Safety features

| Feature | Purpose |
| --- | --- |
| Fujisaki–Okamoto transform | Turns the basic encryption into a KEM secure against chosen-ciphertext attacks |
| Implicit rejection | An invalid ciphertext yields a pseudo-random secret instead of an error, so attackers get no oracle |
| Input checks on `ek` | FIPS 203 requires validating the encapsulation key's encoding |

## Why it matters

- ML-KEM is what protects your TLS and SSH sessions against "harvest now, decrypt later" when hybrid key exchange is on.
- Its larger messages matter for networks, embedded devices, and protocols with small packets.
- Only use it through vetted libraries (OpenSSL 3.5+, BoringSSL, AWS-LC, liboqs, OpenSSH). Writing it yourself repeats KyberSlash.

## Example or commands

### Toy LWE in Python

[`toy_lwe.py`](toy_lwe.py) implements bit encryption with plain LWE using ML-KEM's modulus. It is insecure (tiny dimension, no structure, no CCA protection) and exists only to make the idea concrete. Tested with Python 3.12:

```bash
python3 notes/cryptography/06-post-quantum/toy_lwe.py
```

```text
1000/1000 bits decrypted correctly
Without noise, b - A·s would be all zeros. With noise: [1, 2, 0, -1, 0, -2, 2, 2]
```

| Part of the script | ML-KEM equivalent |
| --- | --- |
| `s`, a random vector mod 3329 | Secret polynomial vector (with small coefficients in ML-KEM) |
| `A`, a random public matrix | Matrix of polynomials generated from a 32-byte seed |
| `small()`, noise in −2..2 | Centered binomial noise |
| `bit * (q // 2)` | Message bits encoded the same way, 256 at a time |
| Decrypt by checking if the result is near `q/2` | Compression and decoding |

### ML-KEM with OpenSSL 3.5 or later

```bash
openssl genpkey -algorithm ML-KEM-768 -out mlkem.key
openssl pkey -in mlkem.key -pubout -out mlkem.pub
openssl pkeyutl -encap -inkey mlkem.pub -pubin -out ct.bin -secret ss-sender.bin
openssl pkeyutl -decap -inkey mlkem.key -in ct.bin -secret ss-receiver.bin
cmp ss-sender.bin ss-receiver.bin && echo "shared secrets match"
wc -c mlkem.pub ct.bin
```

## Verification

`toy_lwe.py` was run on 2026-12-18 with the output shown. The OpenSSL commands need OpenSSL 3.5 or later and were not run: this machine has OpenSSL 3.0.13, where `openssl list -kem-algorithms` lists only RSA. Check the `-encap` and `-decap` option names against `openssl pkeyutl -help` on your version.

## Gotchas and follow-up

- "Kyber" and "ML-KEM" aren't interchangeable on the wire. Final ML-KEM differs from draft Kyber, so `X25519Kyber768Draft00` and `X25519MLKEM768` don't interoperate.
- The encapsulation key is public but not reusable forever in every protocol design. In TLS, a fresh key pair is generated per handshake.
- [ ] On a VM with OpenSSL 3.5+, run the commands above and record key and ciphertext sizes.
- [ ] Next: [ML-DSA, SLH-DSA, and post-quantum signatures](ml-dsa-slh-dsa-signatures.md).

## Sources and related notes

- FIPS 203, ML-KEM: <https://csrc.nist.gov/pubs/fips/203/final>
- KyberSlash: <https://kyberslash.cr.yp.to/>
- Regev, *On lattices, learning with errors* (2005), the original LWE paper: <https://cims.nyu.edu/~regev/papers/qcrypto.pdf>
- OpenSSL `EVP_PKEY-ML-KEM` documentation: <https://docs.openssl.org/3.5/man7/EVP_PKEY-ML-KEM/>
- Related: [Quantum computing for administrators](quantum-computing-for-administrators.md), [Hybrid key exchange](hybrid-key-exchange-tls-ssh.md), [Diffie-Hellman and ECDH](../04-public-key/diffie-hellman-and-ecdh.md)
