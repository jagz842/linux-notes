# The math you need for cryptography

Added: 2026-12-18
Topic: cryptography/01-foundations
Status: to-review

[Cryptography roadmap](../README.md)

## Reused once, broken forever

During the Cold War, Soviet agencies encrypted messages with one-time pads: random keys as long as the message, combined with the text. Used correctly, a one-time pad is mathematically unbreakable. Under wartime pressure, though, some pad pages were printed twice and reused.

The US Army's Venona project, started in 1943, exploited that reuse. Combining two messages encrypted with the same pad cancels the key out and leaves the two plaintexts mixed together, which analysts could then pick apart. Venona decrypted parts of about 3,000 messages and exposed spies including Klaus Fuchs. The mathematics that made the pad perfect is the same mathematics that broke it once a key was reused. That mathematics is mostly XOR and arithmetic with remainders.

## What I learned

You don't need a mathematics degree to use cryptography well. Five ideas cover most of it.

### 1. XOR

XOR (`^`) outputs 1 when its inputs differ. Two properties make it the core of stream ciphers and one-time pads:

| Property | Formula | Consequence |
| --- | --- | --- |
| Self-inverse | `(m ^ k) ^ k = m` | The same operation encrypts and decrypts |
| Key cancellation | `(m1 ^ k) ^ (m2 ^ k) = m1 ^ m2` | Reusing a key stream leaks the XOR of the plaintexts. This is the Venona break, and the reason GCM nonces must never repeat |

### 2. Modular arithmetic

`a mod n` is the remainder after dividing by `n`, like a clock with `n` hours. Arithmetic "wraps around". Public-key cryptography lives in this world.

| Operation | Example | Python |
| --- | --- | --- |
| Remainder | 17 mod 5 = 2 | `17 % 5` |
| Modular exponentiation | 3²⁰⁰ mod 7 = 2 | `pow(3, 200, 7)` |
| Modular inverse: find `d` with `e·d ≡ 1 (mod n)` | 17⁻¹ mod 3120 = 2753 | `pow(17, -1, 3120)` |

Modular exponentiation is fast even with 4,096-bit numbers. Reversing it is not, and that asymmetry is what public-key cryptography is built on.

### 3. Primes and factoring

| Problem | Easy direction | Hard direction | Used by |
| --- | --- | --- | --- |
| Factoring | Multiply two primes: 61 × 53 = 3233 | Find 61 and 53 from 3233, for 300-digit numbers | RSA |
| Discrete logarithm | Compute gˣ mod p | Find `x` from gˣ mod p | Diffie-Hellman, DSA |
| Elliptic-curve discrete log | Compute x·G on a curve | Find `x` from x·G | ECDH, Ed25519, ECDSA |
| Lattice problems (LWE) | Multiply a matrix and add small noise | Remove the noise and find the secret | ML-KEM, ML-DSA |

Shor's algorithm makes the first three easy on a large quantum computer. No known quantum algorithm makes lattice problems easy, which is why the post-quantum standards use them.

### 4. Key-space arithmetic

Each extra bit doubles the work for brute force.

| Key size | Possible keys | Time at 10¹⁸ guesses per second |
| --- | --- | --- |
| 40 bits (1990s export crypto) | 1.1 × 10¹² | About a microsecond |
| 56 bits (DES) | 7.2 × 10¹⁶ | 0.07 seconds |
| 80 bits | 1.2 × 10²⁴ | 14 days |
| 128 bits (AES-128) | 3.4 × 10³⁸ | 10¹³ years |
| 256 bits (AES-256) | 1.2 × 10⁷⁷ | 3.7 × 10⁵¹ years |

Public-key sizes are not comparable bit for bit. NIST rates RSA-3072 and the P-256 curve as roughly equal to AES-128.

### 5. Toy RSA

```python
p, q = 61, 53
n = p * q                  # 3233, the public modulus
phi = (p - 1) * (q - 1)    # 3120, kept secret
e = 17                     # public exponent
d = pow(e, -1, phi)        # 2753, the private exponent
m = 65                     # the message, as a number smaller than n
c = pow(m, e, n)           # encrypt: 2790
print(pow(c, d, n))        # decrypt: 65
```

Anyone who can factor `n` can compute `phi` and then `d`. With real 2048-bit primes, factoring is infeasible on classical computers. Real RSA also needs padding (OAEP or PSS); this "textbook RSA" is insecure. See Level 4.

## Why it matters

- Nonce-reuse, key-reuse, and padding bugs all make sense once XOR and modular arithmetic are familiar.
- Key-size tables make "is this key long enough?" a calculation instead of a guess.
- The hard-problems table explains which algorithms quantum computers threaten and which they don't.

## Example or commands

Tested with Python 3.12 on Ubuntu 24.04.5 LTS:

```python
m1, m2 = b"ATTACK AT DAWN", b"RETREAT AT TEN"
import os; key = os.urandom(14)
c1 = bytes(a ^ b for a, b in zip(m1, key))
c2 = bytes(a ^ b for a, b in zip(m2, key))
print(bytes(a ^ b for a, b in zip(c1, c2)) == bytes(a ^ b for a, b in zip(m1, m2)))   # True: key cancelled out
```

OpenSSL shows the RSA numbers in a real key:

```bash
openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out rsa.key
openssl pkey -in rsa.key -noout -text | head -20    # modulus (n), publicExponent (e), privateExponent (d), prime1 (p), prime2 (q)
```

## Verification

The XOR, `pow`, and toy RSA snippets were run on 2026-12-18 and printed the values shown (3233, 3120, 2753, 2790, 65, and `True`). Key-space times are computed from the stated guess rate.

## Gotchas and follow-up

- Python's `pow(a, -1, n)` needs Python 3.8 or later.
- Don't implement real cryptography from these examples. They have no padding and no side-channel protection.
- [ ] Do the Diffie-Hellman exercise in the [Level 4 project](../README.md#level-4-public-key-cryptography).
- [ ] Next: [Classical ciphers and frequency analysis](classical-ciphers-and-frequency-analysis.md).

## Sources and related notes

- NSA, *Venona* historical documents: <https://www.nsa.gov/Helpful-Links/NSA-FOIA/Declassification-Transparency-Initiatives/Historical-Releases/Venona/>
- NIST SP 800-57 Part 1, comparable security strengths: <https://csrc.nist.gov/pubs/sp/800/57/pt1/r5/final>
- Dan Boneh and Victor Shoup, *A Graduate Course in Applied Cryptography* (free): <https://toc.cryptobook.us/>
- Related: [How encryption works](how-encryption-works.md), [Randomness and entropy](randomness-and-entropy.md)
