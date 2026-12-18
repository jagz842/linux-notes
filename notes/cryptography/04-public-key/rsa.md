# RSA: keys, encryption, signatures, and padding

Added: 2026-12-18
Topic: cryptography/04-public-key
Status: to-review

[Cryptography roadmap](../README.md)

## A 1998 attack returns in 2017

In 1998, Daniel Bleichenbacher showed that if a server reveals whether a decrypted RSA message has valid **PKCS#1 v1.5 padding**, an attacker can use that yes-or-no answer as an oracle. Sending carefully altered ciphertexts and watching the responses, the attacker eventually decrypts a target ciphertext, such as a recorded TLS session key, without the private key. TLS added countermeasures instead of removing the padding.

In 2017, the **ROBOT** attack (Return Of Bleichenbacher's Oracle Threat) found that the countermeasures had failed in many products. Servers and appliances from F5, Citrix, Cisco, and others, and sites including Facebook and PayPal, still leaked the oracle through different error messages, timing, or connection behavior. TLS 1.3 removed RSA key transport entirely.

## What I learned

RSA (Rivest, Shamir, Adleman, 1977) is based on the difficulty of factoring the product of two large primes. See the toy example in [The math you need](../01-foundations/math-for-cryptography.md#5-toy-rsa).

| Part | Public or private | Typical value |
| --- | --- | --- |
| Modulus `n = p × q` | Public | 2048, 3072, or 4096 bits |
| Public exponent `e` | Public | 65537 |
| Private exponent `d` | Private | Computed from `e`, `p`, and `q` |
| Primes `p`, `q`, and CRT values | Private | Stored in the key file for faster operations |

### RSA does two different things

| Use | Operation | Safe padding | Legacy padding | Where |
| --- | --- | --- | --- | --- |
| Encryption (key transport) | Encrypt with public key, decrypt with private | **OAEP** | PKCS#1 v1.5: Bleichenbacher-prone | TLS 1.2 RSA suites (removed in 1.3), some S/MIME |
| Signatures | Sign with private key, verify with public | **PSS** | PKCS#1 v1.5: still acceptable for signatures | Certificates, code signing, SSH `rsa-sha2-256/512`, GPG |

**Never use "textbook" RSA** (plain `m^e mod n`). It is deterministic, malleable, and leaks information. Padding adds randomness and structure.

### Key sizes

| Modulus | Security (bits) | Status |
| --- | --- | --- |
| 1024 | ~80 | Broken in practice for well-funded attackers. Disallowed |
| 2048 | ~112 | Minimum today. NIST deprecates it after 2030 |
| 3072 | ~128 | Recommended for new keys |
| 4096 | ~140 | Slower; little practical gain over 3072 |

All RSA sizes fall to Shor's algorithm. Larger keys don't fix the quantum problem.

### RSA compared with elliptic curves

| | RSA-3072 | Ed25519 / X25519 |
| --- | --- | --- |
| Public key | 384 bytes | 32 bytes |
| Signature | 384 bytes | 64 bytes |
| Key generation | About 1 second | Instant |
| Signing speed (i5-4300U) | ~1,200/s at 2048 bits | ~15,600/s |
| Verifying speed | ~28,000/s at 2048 bits (very fast) | ~5,700/s |

RSA verification is fast, which is why it persists for certificates that are verified much more often than they are signed.

## Why it matters

- Most certificate chains on the internet are still RSA. Check your certificates' key sizes before 2030.
- SSH RSA keys are fine with `rsa-sha2-256/512` signatures, but OpenSSH disabled the old `ssh-rsa` (SHA-1) signature type in version 8.8. Old clients and devices may fail to connect.
- Any remaining TLS 1.2 configuration with `TLS_RSA_*` suites lacks forward secrecy and risks oracle attacks.

## Example or commands

Tested on Ubuntu 24.04.5 LTS with OpenSSL 3.0.13.

```bash
time openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:3072 -out rsa.key     # About 1.2 s here
openssl pkey -in rsa.key -noout -text | grep -E 'Private-Key|publicExponent'
openssl pkey -in rsa.key -pubout -out rsa.pub
```

```text
Private-Key: (3072 bit, 2 primes)
publicExponent: 65537 (0x10001)
```

Encrypt with OAEP and sign with PSS:

```bash
openssl rand -out session.key 32
openssl pkeyutl -encrypt -pubin -inkey rsa.pub -pkeyopt rsa_padding_mode:oaep -pkeyopt rsa_oaep_md:sha256 -in session.key -out session.key.enc
openssl pkeyutl -decrypt -inkey rsa.key -pkeyopt rsa_padding_mode:oaep -pkeyopt rsa_oaep_md:sha256 -in session.key.enc | cmp - session.key && echo match

openssl dgst -sha256 -sign rsa.key -sigopt rsa_padding_mode:pss -out file.sig file.txt
openssl dgst -sha256 -verify rsa.pub -sigopt rsa_padding_mode:pss -signature file.sig file.txt
```

Audit key sizes on a server:

```bash
for f in /etc/ssh/ssh_host_*_key.pub; do ssh-keygen -lf "$f"; done                     # e.g. "3072 SHA256:... (RSA)"
openssl x509 -in cert.pem -noout -text | grep 'Public-Key'                             # e.g. "Public-Key: (2048 bit)"
```

## Verification

Key generation, the key dump, and `openssl speed rsa2048` (1,211 signs and 28,096 verifies per second on an i5-4300U) were run on 2026-12-18. The OAEP round trip printed `match` and the PSS verification printed `Verified OK`.

## Gotchas and follow-up

- Don't encrypt files directly with RSA. It can only encrypt a few hundred bytes. Encrypt a random key and use an AEAD for the data, as GnuPG and `age` do.
- Use one key per purpose. Signing and decrypting with the same RSA key has enabled cross-protocol attacks.
- [ ] Run `ssh-keygen -lf` on every host key you manage and list any RSA keys under 3072 bits.
- [ ] Next: [Elliptic curves](elliptic-curves.md).

## Sources and related notes

- RFC 8017, PKCS #1 v2.2 (OAEP and PSS): <https://www.rfc-editor.org/rfc/rfc8017>
- ROBOT attack (2017): <https://robotattack.org/>
- NIST SP 800-57 Part 1, key sizes: <https://csrc.nist.gov/pubs/sp/800/57/pt1/r5/final>
- OpenSSH 8.8 release notes, `ssh-rsa` deprecation: <https://www.openssh.com/txt/release-8.8>
- Related: [Digital signatures](digital-signatures.md), [ROCA and other implementation failures](../07-cryptanalysis/implementation-failure-case-studies.md)
