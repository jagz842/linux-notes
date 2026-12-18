# The Cryptopals challenges and CTF cryptography

Added: 2026-12-18
Topic: cryptography/07-cryptanalysis
Status: to-review

[Cryptography roadmap](../README.md)

## Learning to break things on purpose

In 2013, the security consultancy Matasano released a set of cryptography exercises by email, to anyone who asked. They became the **Cryptopals challenges**, and their premise was unusual: instead of teaching how to use cryptography, they taught how to break it, by having you implement real attacks such as padding oracles, ECB decryption, and length extension against code you write yourself.

The challenges spread because they changed how people wrote code. Developers who had broken ECB with their own hands stopped using it. Capture-the-flag (CTF) competitions such as DEF CON CTF, picoCTF, and the CryptoHack platform now carry the same idea further, with crypto challenges in nearly every event.

## What I learned

### Cryptopals sets

| Set | Topics | Related notes |
| --- | --- | --- |
| 1. Basics | Hex and Base64, XOR, single-byte and repeating-key XOR, AES-ECB detection | [Classical ciphers](../01-foundations/classical-ciphers-and-frequency-analysis.md), [The math you need](../01-foundations/math-for-cryptography.md) |
| 2. Block crypto | PKCS#7, CBC by hand, ECB byte-at-a-time decryption, ECB cut-and-paste, CBC bit-flipping | [AES and modes](../02-symmetric/aes-and-block-cipher-modes.md) |
| 3. Block and stream crypto | CBC padding oracle, CTR, fixed-nonce CTR, Mersenne Twister cloning | [Padding oracles](padding-oracles.md), [Randomness](../01-foundations/randomness-and-entropy.md) |
| 4. Stream crypto and randomness | CTR bit-flipping, SHA-1 and MD4 length extension, HMAC timing leaks | [HMAC](../03-hashing/hmac-message-authentication.md), [Side channels](side-channel-attacks.md) |
| 5. Diffie-Hellman and friends | DH, MITM key-fixing, SRP, RSA, e=3 broadcast attack | [Diffie-Hellman](../04-public-key/diffie-hellman-and-ecdh.md), [RSA](../04-public-key/rsa.md) |
| 6. RSA and DSA | Unpadded RSA, Bleichenbacher e=3 signature forgery, DSA nonce recovery, RSA parity and PKCS#1 v1.5 oracles | [Digital signatures](../04-public-key/digital-signatures.md) |
| 7. Hashes | CBC-MAC forgery, compression ratio side channel, Joux multicollisions, Kelsey-Schneier, MD4 collisions, GCM nonce reuse | [Hash collisions](hash-collisions-md5-to-shattered.md) |
| 8. Abstract algebra | Subgroup confinement, invalid-curve attacks, biased-nonce DSA, GCM tag forgery | [Elliptic curves](../04-public-key/elliptic-curves.md) |

### Where to practice

| Platform | Style | Good for |
| --- | --- | --- |
| Cryptopals | Self-paced, implement attacks yourself | Building understanding from scratch |
| CryptoHack | Interactive challenges with a points system | Number theory, RSA, elliptic curves, lattices |
| picoCTF | Beginner-friendly CTF, always online | First CTF experience |
| CTFtime.org | Calendar of live competitions and write-ups | Team competitions; reading others' solutions |
| OverTheWire | Wargames, including Krypton | Classical ciphers |

### Common CTF crypto patterns

| You see | Try |
| --- | --- |
| Small RSA `e` and short message | Integer `e`-th root (no modular reduction happened) |
| Two RSA moduli sharing a factor | `gcd(n1, n2)` |
| `n` with close primes | Fermat factorization |
| Repeated ECB blocks | Byte-at-a-time or cut-and-paste |
| Same nonce reused in CTR, GCM, or a stream cipher | XOR ciphertexts; crib-dragging |
| Python `random` used for keys | Clone the Mersenne Twister from 624 outputs |
| ECDSA signatures with a repeated `r` | Nonce reuse: recover the private key |
| Base64, hex, ROT13 layers | CyberChef's "Magic" operation |

Useful tools: Python with `pycryptodome` and `gmpy2`, SageMath for number theory and lattices, CyberChef, RsaCtfTool, and `factordb.com` for known factorizations.

## Why it matters

- Implementing an attack once makes the related misuse obvious forever after, in code review and in configuration audits.
- Crypto CTF skills transfer directly to penetration testing of custom tokens, API signatures, and homemade encryption.
- Only practice on these platforms, lab systems, and systems you're authorized to test.

## Example or commands

The first three Cryptopals challenges in Python. Tested with Python 3.12 on 2026-12-18.

```python
import base64

# Challenge 1: hex to Base64
h = "49276d206b696c6c696e6720796f757220627261696e206c696b65206120706f69736f6e6f7573206d757368726f6f6d"
print(base64.b64encode(bytes.fromhex(h)).decode())

# Challenge 2: fixed XOR
a = bytes.fromhex("1c0111001f010100061a024b53535009181c")
b = bytes.fromhex("686974207468652062756c6c277320657965")
print(bytes(x ^ y for x, y in zip(a, b)).hex())

# Challenge 3: single-byte XOR, scored by common English letters
c = bytes.fromhex("1b37373331363f78151b7f2b783431333d78397828372d363c78373e783a393b3736")
score = lambda p: sum(ch in b"etaoin shrdluETAOIN SHRDLU" for ch in p)
k = max(range(256), key=lambda k: score(bytes(x ^ k for x in c)))
print(chr(k), bytes(x ^ k for x in c))
```

```text
SSdtIGtpbGxpbmcgeW91ciBicmFpbiBsaWtlIGEgcG9pc29ub3VzIG11c2hyb29t
746865206b696420646f6e277420706c6179
X b"Cooking MC's like a pound of bacon"
```

### Set up a CTF workspace

```bash
python3 -m venv ~/ctf && source ~/ctf/bin/activate
pip install pycryptodome gmpy2 sympy pwntools
```

## Verification

The three challenges were run on 2026-12-18 and produced the expected answers given in the Cryptopals challenge text. The CTF workspace packages were not installed here.

## Gotchas and follow-up

- Don't read write-ups before trying for a while. The struggle is where the learning happens.
- Keep your solutions in a private repository. Publishing Cryptopals solutions is common, but CTF organizers often ask that write-ups wait until an event ends.
- [ ] Complete Cryptopals sets 1 and 2 (the [Level 7 project](../README.md#level-7-cryptanalysis-and-attacks)).
- [ ] Next: [Hardening a server](../08-defending-linux/hardening-a-linux-server.md).

## Sources and related notes

- The Cryptopals crypto challenges: <https://cryptopals.com/>
- CryptoHack: <https://cryptohack.org/>
- picoCTF: <https://picoctf.org/>
- CTFtime: <https://ctftime.org/>
- CyberChef: <https://gchq.github.io/CyberChef/>
- Related: [Padding oracles](padding-oracles.md), [Classical ciphers](../01-foundations/classical-ciphers-and-frequency-analysis.md)
