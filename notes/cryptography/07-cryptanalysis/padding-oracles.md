# Padding oracles and chosen-ciphertext attacks

Added: 2026-12-18
Topic: cryptography/07-cryptanalysis
Status: to-review

[Cryptography roadmap](../README.md)

## ASP.NET hands over its keys

In September 2010, Juliano Rizzo and Thai Duong demonstrated a **padding-oracle** attack on Microsoft's ASP.NET. The framework encrypted data it gave to browsers, such as view state and authentication tickets, with AES-CBC, and returned a different error when padding was invalid than when the data was otherwise wrong. By sending altered ciphertexts and watching for that difference, an attacker could decrypt the data and then forge encrypted requests, including one that made the server return its own `web.config` file with its keys.

Microsoft released an out-of-band patch, MS10-070, within weeks. The weakness had been described in theory by Serge Vaudenay in 2002. It showed up again in TLS as POODLE (2014) and Lucky 13 (2013), and in RSA as Bleichenbacher's attack and ROBOT.

## What I learned

### What an oracle is

An **oracle** is any behavior that answers a yes-or-no question about decrypted data: a distinct error message, HTTP status, log entry, or response time. A **chosen-ciphertext attack** sends modified ciphertexts and learns from those answers.

### Why CBC padding leaks

In CBC decryption, each plaintext block is `P[i] = Decrypt(C[i]) XOR C[i-1]`. The attacker controls `C[i-1]`.

1. Take a target block `C[i]` and put a forged block `C'` in front of it.
2. Change the last byte of `C'` through all 256 values. For exactly one, the decrypted last byte becomes `0x01`, which is valid padding, and the oracle says yes.
3. That reveals the last byte of `Decrypt(C[i])` (the intermediate value): `guess XOR 0x01`.
4. Set the last byte to produce `0x02`, and attack the second-to-last byte the same way, and so on.
5. XOR the recovered intermediate values with the real previous block to get the plaintext.

At most 256 queries per byte, about 4,096 per 16-byte block, without ever touching the key.

### The same pattern elsewhere

| Attack | Year | Oracle | Target |
| --- | --- | --- | --- |
| Vaudenay | 2002 | CBC padding errors | Generic CBC |
| Bleichenbacher | 1998 | RSA PKCS#1 v1.5 padding errors | SSL/TLS RSA key exchange |
| ASP.NET (MS10-070) | 2010 | Error page differences | Web framework encrypted tokens |
| Lucky 13 | 2013 | MAC-check timing | TLS CBC suites |
| POODLE | 2014 | SSL 3.0's unchecked padding | SSL 3.0 |
| ROBOT | 2017 | Error and timing differences | TLS RSA key exchange in many products |
| Efail | 2018 | Mail clients exfiltrating decrypted content | OpenPGP and S/MIME email |

### The fix

| Fix | Why it works |
| --- | --- |
| Use an AEAD (AES-GCM, ChaCha20-Poly1305) | Any modified ciphertext fails the tag check before decryption is used. No padding oracle exists |
| Encrypt-then-MAC, verifying the MAC first | Same: reject before decrypting |
| Uniform errors and constant-time handling | Removes the oracle, but is hard to get completely right |
| Remove RSA key transport and CBC suites in TLS | TLS 1.3 does both |

## Why it matters

- Any service that decrypts data it receives back from users (cookies, tokens, hidden fields) and handles errors differently is a candidate.
- It's the clearest demonstration that confidentiality needs integrity.
- Penetration tests still find padding oracles in custom web applications and old Java and .NET code.

## Example or commands

[`padding_oracle.py`](padding_oracle.py) simulates a server that encrypts a session string with AES-128-CBC and an oracle that reports only whether padding was valid. The attack recovers the plaintext using nothing else. Tested with Python 3.12 and `python3-cryptography` 41.0.7.

```bash
python3 notes/cryptography/07-cryptanalysis/padding_oracle.py
```

```text
Recovered: b'user=alice;role=admin;session=7f3a9c'
Oracle queries: 6775
```

| Number | Meaning |
| --- | --- |
| 3 ciphertext blocks (48 bytes) | 36 bytes of plaintext plus 12 bytes of padding |
| 6,775 queries | About 2,260 per block, well under the 4,096 maximum, because on average a byte is found halfway through the 256 guesses |

Changing the script to use `AESGCM` makes `oracle()` fail for every forged ciphertext, and the attack learns nothing.

### Check a TLS server

```bash
nmap --script ssl-enum-ciphers -p 443 host       # Look for CBC suites and TLS_RSA_* key exchange
testssl.sh --robot --lucky13 --poodle host:443   # Specific checks, if testssl.sh is installed
```

## Verification

`padding_oracle.py` was run on 2026-12-18 and recovered the full plaintext with 6,775 oracle queries. The `nmap` and `testssl.sh` commands were not run.

## Gotchas and follow-up

- An oracle can be very subtle: a log line, a slightly slower response, or a retry. Fixing error messages alone is rarely enough.
- The script's extra check for `pad == 1` handles a false positive where the byte before also happens to form valid padding.
- [ ] Complete Cryptopals challenge 17, the CBC padding oracle, without looking at this script.
- [ ] Next: [Hash collisions: from MD5 to SHAttered](hash-collisions-md5-to-shattered.md).

## Sources and related notes

- Vaudenay, *Security Flaws Induced by CBC Padding* (2002): <https://www.iacr.org/archive/eurocrypt2002/23320530/cbc02_e02d.pdf>
- Microsoft Security Bulletin MS10-070: <https://learn.microsoft.com/en-us/security-updates/securitybulletins/2010/ms10-070>
- Cryptopals challenge 17: <https://cryptopals.com/sets/3/challenges/17>
- Related: [AES and block cipher modes](../02-symmetric/aes-and-block-cipher-modes.md), [Authenticated encryption](../02-symmetric/authenticated-encryption-aead.md), [RSA](../04-public-key/rsa.md)
