# Stream ciphers and ChaCha20

Added: 2026-12-18
Topic: cryptography/02-symmetric
Status: to-review

[Cryptography roadmap](../README.md)

## A retail breach that started in the parking lot

The TJX breach, disclosed in 2007, exposed data from at least 45 million payment cards, one of the largest at the time. Investigators traced the entry point to a Marshalls store in Minnesota whose wireless network still used **WEP**. The attackers reportedly sat in the parking lot, cracked the WEP key, and moved from the store network into central systems.

WEP used the **RC4** stream cipher with a 24-bit IV prepended to the key. In 2001, Fluhrer, Mantin, and Shamir had shown that this construction leaks the key after enough packets; by 2007, tools recovered a WEP key in about a minute. RC4 itself was later found biased enough that TLS banned it in 2015 (RFC 7465). Its modern replacement in the stream-cipher role is **ChaCha20**.

## What I learned

### What a stream cipher is

A stream cipher turns a key and a nonce into a long pseudo-random **keystream**, then XORs it with the plaintext. Decryption is the same XOR.

```text
keystream = ChaCha20(key, nonce, counter)
ciphertext = plaintext XOR keystream
```

Because it's XOR, the rules from [The math you need](../01-foundations/math-for-cryptography.md#1-xor) apply:

| Rule | Why |
| --- | --- |
| Never reuse a key and nonce pair | Two ciphertexts with the same keystream XOR to the XOR of their plaintexts |
| Always add authentication | Flipping a ciphertext bit flips the same plaintext bit |
| Ciphertext length equals plaintext length | No padding, but the length itself is visible |

AES in CTR mode is also a stream cipher in this sense.

### RC4 compared with ChaCha20

| | RC4 | ChaCha20 |
| --- | --- | --- |
| Designed | 1987 (Ron Rivest) | 2008 (Daniel J. Bernstein), from Salsa20 |
| Key and nonce | Variable key, no built-in nonce | 256-bit key, 96-bit nonce (IETF variant), 32-bit block counter |
| Known weaknesses | Biased output bytes, weak key schedule | None practical |
| Status | Prohibited in TLS (RFC 7465) | Standard: RFC 8439. In TLS 1.3, SSH, WireGuard, and the Linux RNG |
| Speed without AES hardware | Fast | Fast, using only add, rotate, and XOR (ARX) |

### Why ChaCha20 exists alongside AES

AES is fastest with hardware support and is hard to implement in software without timing leaks, because table lookups depend on the key. ChaCha20 uses only additions, rotations, and XORs, which run in constant time on any CPU. In 2014, Google switched Chrome on Android to ChaCha20-Poly1305 because many phones lacked AES instructions and ran AES-GCM slowly.

| Situation | Usually faster |
| --- | --- |
| x86 or ARMv8 server with AES-NI or Crypto Extensions | AES-GCM |
| Older phones, small ARM boards, routers without AES instructions | ChaCha20-Poly1305 |

TLS libraries and OpenSSH pick between them automatically based on client and server preferences.

### XChaCha20

XChaCha20 extends the nonce to 192 bits, large enough to pick nonces at random without any realistic chance of collision. libsodium offers it as its default secret-box construction. Prefer it when you can't guarantee a counter-based unique nonce. (`age` takes a different route: it derives a fresh key for every file, so its per-chunk counter nonces can never repeat under one key.)

## Why it matters

- WireGuard uses only ChaCha20-Poly1305, so its speed on a router depends on ChaCha20 performance.
- In SSH, `chacha20-poly1305@openssh.com` is a common default cipher; the 2023 Terrapin attack targeted its interaction with the SSH protocol, not the cipher itself.
- Any configuration still offering RC4 (`arcfour` in old SSH, `RC4` in TLS) should be removed.

## Example or commands

Tested on Ubuntu 24.04.5 LTS with OpenSSL 3.0.13, OpenSSH 9.6p1, and Python 3.12 with `python3-cryptography` 41.0.7.

```bash
ssh -Q cipher                                       # Ciphers this SSH client supports
ssh -v user@host exit 2>&1 | grep 'cipher:'          # What a connection negotiated
openssl speed -evp chacha20-poly1305 -seconds 1 -bytes 16384
openssl ciphers -v 'TLSv1.3' | awk '{print $1}'      # TLS 1.3 suites include TLS_CHACHA20_POLY1305_SHA256
```

The same keystream reused leaks the second message to anyone who knows the first:

```python
import os
from cryptography.hazmat.primitives.ciphers.aead import ChaCha20Poly1305

key, nonce = ChaCha20Poly1305.generate_key(), os.urandom(12)
c = ChaCha20Poly1305(key)
m1, m2 = b"transfer 100 to alice", b"transfer 999 to mallo"
c1 = c.encrypt(nonce, m1, None)[:-16]     # Strip the 16-byte tag
c2 = c.encrypt(nonce, m2, None)[:-16]     # Same nonce: a mistake
print(bytes(a ^ b ^ p for a, b, p in zip(c1, c2, m1)))   # b'transfer 999 to mallo'
```

## Verification

`ssh -Q cipher` on OpenSSH 9.6p1 listed `chacha20-poly1305@openssh.com`, and `openssl speed` measured about 1.4 GB/s for ChaCha20-Poly1305 against 2.0 GB/s for AES-256-GCM on an Intel i5-4300U with AES-NI, on 2026-12-18. The same nonce-reuse recovery was confirmed with AES-GCM in the [AEAD note](authenticated-encryption-aead.md).

## Gotchas and follow-up

- "Stream cipher" does not mean "for streaming video". It means XOR with a keystream.
- ChaCha20 alone is malleable. Use ChaCha20-Poly1305, which adds the Poly1305 authenticator.
- [ ] Compare `openssl speed` for both AEADs on a Raspberry Pi or other ARM board.
- [ ] Next: [Authenticated encryption (AEAD)](authenticated-encryption-aead.md).

## Sources and related notes

- RFC 8439, ChaCha20 and Poly1305 for IETF protocols: <https://www.rfc-editor.org/rfc/rfc8439>
- RFC 7465, prohibiting RC4 cipher suites: <https://www.rfc-editor.org/rfc/rfc7465>
- Fluhrer, Mantin, and Shamir, *Weaknesses in the Key Scheduling Algorithm of RC4* (2001): <https://link.springer.com/chapter/10.1007/3-540-45537-X_1>
- Terrapin attack (2023): <https://terrapin-attack.com/>
- Related: [AES and block cipher modes](aes-and-block-cipher-modes.md), [SSH hardening](../../ssh/ssh-hardening.md)
