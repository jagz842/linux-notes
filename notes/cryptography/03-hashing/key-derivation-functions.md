# Key derivation: PBKDF2, HKDF, scrypt, and Argon2

Added: 2026-12-18
Topic: cryptography/03-hashing
Status: to-review

[Cryptography roadmap](../README.md)

## Encrypted vaults, unevenly protected

In late 2022, attackers stole backups of LastPass customer vaults. The vaults were encrypted with keys derived from each user's master password using **PBKDF2**. LastPass's default had risen over the years to 100,100 iterations, but older accounts had never been updated, and some were reported to use 5,000 or even a single iteration.

The encryption itself was AES-256. What protected each vault in practice was how expensive it was to test one password guess, and that depended on a number many users had never seen. Security researchers later linked thefts of cryptocurrency to vaults believed to have been cracked offline.

## What I learned

A **key derivation function (KDF)** turns some input into one or more cryptographic keys. There are two different jobs, and they need different tools.

| Job | Input | Goal | Use |
| --- | --- | --- | --- |
| Stretch a password | Low-entropy, guessable password | Make each guess **slow** and memory-hungry | Argon2id, scrypt, yescrypt, PBKDF2 |
| Expand a key | High-entropy secret, such as a Diffie-Hellman output | Derive several independent keys **fast** | HKDF |

Using HKDF on a password is a vulnerability. Using Argon2 on a Diffie-Hellman output is just slow.

### Password-based KDFs

All take a **salt**: a unique random value stored with the result, so the same password gives different outputs for different users and precomputed tables (rainbow tables) don't work.

| KDF | Cost parameters | Memory-hard | Notes |
| --- | --- | --- | --- |
| PBKDF2-HMAC-SHA256 | Iterations | No | FIPS-approved, everywhere. GPUs attack it efficiently. OWASP: at least 600,000 iterations |
| bcrypt | Cost factor (2^cost rounds) | Slightly | 72-byte password limit. Common in web apps |
| scrypt | N (CPU and memory), r, p | Yes | Used by some disk-encryption and cryptocurrency tools |
| yescrypt | Built on scrypt | Yes | Default for `/etc/shadow` on current Debian, Ubuntu, and Fedora |
| Argon2id | Time, memory, parallelism | Yes | Winner of the 2015 Password Hashing Competition. LUKS2 default. OWASP's first choice |

**Memory-hard** means each guess needs a lot of RAM. GPUs and custom chips have huge compute but limited memory per core, so memory-hardness removes most of their advantage.

### HKDF

HKDF (RFC 5869) has two steps:

1. **Extract**: `PRK = HMAC(salt, input key material)` concentrates the entropy.
2. **Expand**: `OKM = HMAC(PRK, info || counter)` produces as many bytes as needed. A different `info` label ("client key", "server key") gives independent keys.

TLS 1.3, WireGuard, Signal, and `age` all derive their working keys this way.

## Why it matters

- If attackers steal encrypted data or a password database, the KDF parameters decide how quickly they can test guesses.
- Parameters must be raised over time as hardware gets faster, and old hashes need re-hashing on the next login.
- LUKS, password managers, backup tools, and `/etc/shadow` all use password KDFs. Know which one and its cost.

## Example or commands

Tested on Ubuntu 24.04.5 LTS, Python 3.12, Intel Core i5-4300U.

```python
import hashlib, time

pw, salt = b"Summer2024!", b"saltsalt"          # Use os.urandom(16) for a real salt
for iterations in (1, 600_000):
    t = time.time(); hashlib.pbkdf2_hmac("sha256", pw, salt, iterations)
    print("PBKDF2", iterations, round((time.time() - t) * 1000, 1), "ms")

t = time.time(); hashlib.scrypt(pw, salt=salt, n=2**17, r=8, p=1, maxmem=2**28)
print("scrypt N=2^17", round((time.time() - t) * 1000), "ms")      # Also uses 128 MiB of RAM
```

| Setting | Time per guess (measured) | Guesses per second, one core |
| --- | --- | --- |
| Plain SHA-256 | About 1.1 µs | About 900,000 |
| PBKDF2-SHA256, 1 iteration | 0.3 ms (mostly Python overhead) | Thousands |
| PBKDF2-SHA256, 600,000 iterations | 502 ms | 2 |
| scrypt, N = 2¹⁷, r = 8 | 488 ms, plus 128 MiB RAM | 2 |

On GPUs, the gap between plain SHA-256 and the memory-hard options grows much larger.

### HKDF with Python

```python
from cryptography.hazmat.primitives.kdf.hkdf import HKDF
from cryptography.hazmat.primitives import hashes
import os

shared_secret = os.urandom(32)                 # For example, an X25519 output
for label in (b"client->server", b"server->client"):
    key = HKDF(hashes.SHA256(), 32, salt=None, info=label).derive(shared_secret)
    print(label, key.hex()[:16])               # Two independent keys
```

### See the KDF used by LUKS

```bash
sudo cryptsetup luksDump /dev/sdX2 | grep -A5 Keyslots      # PBKDF: argon2id, Time cost, Memory, Threads
sudo cryptsetup luksConvertKey --pbkdf argon2id /dev/sdX2   # Upgrade an old PBKDF2 keyslot
```

## Verification

The PBKDF2, scrypt, and SHA-256 timings were measured on 2026-12-18 on an Intel i5-4300U. The HKDF snippet uses the `python3-cryptography` 41 API. The `cryptsetup` commands were not run because there is no LUKS volume on this machine.

## Gotchas and follow-up

- Never invent a scheme such as `sha256(password + salt)` repeated a few times. Use a named KDF with published parameters.
- A pepper (a secret added to all passwords, stored outside the database) helps if only the database leaks. It complements the salt; it doesn't replace it.
- Too-high memory settings can let attackers cause denial of service on login endpoints. Rate-limit logins.
- [ ] Check the iteration count or KDF of a password manager you use.
- [ ] Next: [How Linux stores passwords](linux-password-storage.md).

## Sources and related notes

- OWASP Password Storage Cheat Sheet: <https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html>
- RFC 9106, Argon2: <https://www.rfc-editor.org/rfc/rfc9106>
- RFC 5869, HKDF: <https://www.rfc-editor.org/rfc/rfc5869>
- LastPass, notice of security incident (2022–2023): <https://blog.lastpass.com/posts/notice-of-recent-security-incident>
- Related: [HMAC](hmac-message-authentication.md), [LUKS encryption](../../security/encryption/luks-encryption.md)
