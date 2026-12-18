# How encryption works

Added: 2026-12-18
Topic: cryptography/01-foundations
Status: to-review

[Cryptography roadmap](../README.md)

## Encrypted, but not protected

An administrator has to send a payroll export to an outside accountant. They encrypt it with a one-liner they found online, `openssl enc -aes-256-cbc`, and send the password by phone. AES-256 is the same cipher governments use, so the job feels done.

It isn't. Anyone who intercepts the file can change bytes in it, and it will still decrypt without an error. The accountant gets slightly wrong numbers and no warning. The cipher was strong; the *construction* around it gave confidentiality but no integrity.

Real breaches follow the same pattern. When Adobe was breached in 2013, its 150 million passwords were encrypted with 3DES, a real cipher, but in ECB mode with one key and no salt. Identical passwords produced identical ciphertexts, so attackers could group users by password and read the plaintext hints stored next to them. Strong algorithms are rarely the weak point. How they are used usually is.

## What I learned

Encryption turns readable **plaintext** into unreadable **ciphertext** using a **key**. Decryption reverses it. Good encryption has three properties:

1. Without the key, the ciphertext reveals nothing useful about the plaintext.
2. The algorithm is public. Only the key is secret (**Kerckhoffs's principle**). Secret, home-made algorithms fail because nobody qualified has attacked them.
3. The key space is too large to search. A 128-bit key has 2¹²⁸ ≈ 3.4 × 10³⁸ possible values. At 10¹⁸ guesses per second, a search would take about 10¹³ years, roughly a thousand times the age of the universe.

### The security goals

Encryption alone covers only the first row. Real systems combine several tools.

| Goal | Question it answers | Tool |
| --- | --- | --- |
| Confidentiality | Can anyone else read it? | Encryption (AES, ChaCha20) |
| Integrity | Has it been changed? | MAC (HMAC) or authenticated encryption (AES-GCM) |
| Authenticity | Who sent it? | MAC with a shared key, or a digital signature |
| Non-repudiation | Can the sender deny sending it? | Digital signature (Ed25519, RSA, ML-DSA) |
| Availability | Can I still get to it? | Not cryptography: backups, redundancy |

### The building blocks

| Primitive | What it does | Key | Examples | Level |
| --- | --- | --- | --- | --- |
| Symmetric cipher | Encrypts and decrypts with the same key | One shared secret key | AES, ChaCha20 | 2 |
| Authenticated encryption (AEAD) | Encrypts and detects any tampering | One shared secret key | AES-256-GCM, ChaCha20-Poly1305 | 2 |
| Hash function | Fixed-size fingerprint of any data. One-way | None | SHA-256, SHA-3, BLAKE3 | 3 |
| MAC | Fingerprint only key holders can create or check | Shared secret key | HMAC-SHA256, Poly1305 | 3 |
| Key derivation function | Turns a password into a key, slowly on purpose | Password and salt | PBKDF2, Argon2, scrypt | 3 |
| Key exchange | Two parties agree on a secret over a public channel | Key pair each | ECDH (X25519), ML-KEM | 4, 6 |
| Digital signature | Proves who signed and that nothing changed | Private key signs, public key verifies | Ed25519, RSA, ML-DSA | 4, 6 |

Symmetric ciphers are fast but need a shared key. Public-key algorithms solve key sharing but are slow. Every real protocol (TLS, SSH, WireGuard, GPG) is **hybrid**: public-key cryptography agrees on or wraps a random session key, and a symmetric AEAD cipher encrypts the data.

### Why the mode matters

AES encrypts one 16-byte block at a time. The **mode** decides how blocks are chained:

| Mode | Behavior | Use it? |
| --- | --- | --- |
| ECB | Each block encrypted on its own. Identical plaintext blocks give identical ciphertext blocks | Never |
| CBC | Each block mixed with the previous ciphertext. Hides patterns but has no integrity check | Only with a separate MAC; legacy |
| CTR | Turns AES into a stream cipher. No integrity check | Only inside a larger construction |
| GCM | CTR plus a built-in authentication tag. Rejects tampered data | Yes, with a unique nonce per message |

## Why it matters

- Most cryptographic failures are misuse: the wrong mode, no integrity check, reused nonces, weak passwords, or poor randomness. Recognizing those is more useful day to day than knowing the cipher internals.
- The post-quantum change replaces the *public-key* row of the table. The symmetric and hash rows stay, with larger key sizes. Knowing which row a component sits in tells you whether a migration affects it. See [Post-quantum cryptography and the AI question](../06-post-quantum/post-quantum-cryptography-and-ai.md).

## Example or commands

Tested on Ubuntu 24.04.5 LTS with OpenSSL 3.0.13 and GnuPG 2.4.4. Work in a scratch directory.

### 1. Encrypt and decrypt with a password

```bash
echo "Payroll export, March" > secret.txt
openssl enc -aes-256-cbc -pbkdf2 -iter 600000 -salt -in secret.txt -out secret.enc
openssl enc -d -aes-256-cbc -pbkdf2 -iter 600000 -in secret.enc
xxd secret.enc | head -2
```

```text
00000000: 5361 6c74 6564 5f5f e558 890e a8e7 2342  Salted__.X....#B
00000010: a03f aaf4 ceda c4b4 3e29 b807 e8a9 1e05  .?......>)......
```

| Part | Meaning |
| --- | --- |
| `Salted__` | Magic header written by `openssl enc` |
| Next 8 bytes | Random salt. Encrypting the same file twice gives different output |
| The rest | Ciphertext, padded to a multiple of 16 bytes |
| `-pbkdf2 -iter 600000` | Derive the key from the password slowly, which hinders guessing. Without `-pbkdf2`, OpenSSL uses a weak legacy derivation and prints a warning |

### 2. See ECB leak patterns

```bash
python3 -c "print('A'*64, end='')" > blocks.txt
openssl enc -aes-128-ecb -K 000102030405060708090a0b0c0d0e0f -nosalt -in blocks.txt | xxd | head -4
```

```text
00000000: dd4b 1a0b 47da a706 7d0b 59d9 5d58 a6ae  .K..G...}.Y.]X..
00000010: dd4b 1a0b 47da a706 7d0b 59d9 5d58 a6ae  .K..G...}.Y.]X..
00000020: dd4b 1a0b 47da a706 7d0b 59d9 5d58 a6ae  .K..G...}.Y.]X..
00000030: dd4b 1a0b 47da a706 7d0b 59d9 5d58 a6ae  .K..G...}.Y.]X..
```

Four identical plaintext blocks produce four identical ciphertext blocks. This is the Adobe failure in miniature.

### 3. Tamper with the ciphertext

Overwrite one byte of the CBC file, then decrypt it:

```bash
cp secret.enc tampered.enc
printf '\x01' | dd of=tampered.enc bs=1 seek=20 conv=notrunc
openssl enc -d -aes-256-cbc -pbkdf2 -iter 600000 -in tampered.enc | xxd; echo "exit=$?"
```

The first plaintext block came out as garbage and a byte in the second block changed, yet OpenSSL exited with status `0` and no warning. CBC has no integrity check, and `openssl enc` refuses AEAD modes outright (`enc: AEAD ciphers not supported`).

The same test against GnuPG, which adds an integrity check:

```bash
gpg --symmetric --cipher-algo AES256 -o secret.gpg secret.txt
# overwrite a byte near the end of secret.gpg, then:
gpg -d secret.gpg; echo "exit=$?"
```

```text
gpg: WARNING: encrypted message has been manipulated!
exit=2
```

### Choosing a file-encryption tool

| Tool | Integrity check | Notes |
| --- | --- | --- |
| `openssl enc` | No | Fine for learning. Avoid for real data |
| `gpg --symmetric` | Yes | Widely installed. Check the exit status, not just the output |
| `age` | Yes (ChaCha20-Poly1305) | Small and modern. `sudo apt install age` |
| LUKS | Disk-level | For whole disks and partitions. See [LUKS encryption](../../security/encryption/luks-encryption.md) |

### Hashes change completely on a tiny edit

```bash
sha256sum secret.txt
echo "Payroll export, March." | sha256sum
```

```text
c489baed6bd36a50c46dab38f663803f33126cc58be22ff7b2c2ef10f65e6d59  secret.txt
2ec35028d208ea094fe8febf77fc5e6c86ab7f6210d0f722552c5c0974aee4d0  -
```

One added full stop changes the whole hash. This is the **avalanche effect**.

## Verification

All commands and outputs above were run on Ubuntu 24.04.5 LTS (OpenSSL 3.0.13, GnuPG 2.4.4) on 2026-12-18. Decrypting with a wrong password failed with exit status `1` in three of four tries; once it printed garbage with status `0`, because CBC padding checks occasionally pass by chance.

## Gotchas and follow-up

- A successful decryption does not mean the data is authentic. Use an AEAD mode or a tool that checks integrity.
- GnuPG prints the tampered plaintext *before* the warning. Scripts must check the exit status and discard output on failure.
- Passwords on the command line (`-pass pass:...`) appear in shell history and in `ps`. Let the tool prompt instead.
- Never reuse a nonce with the same key in GCM or ChaCha20-Poly1305. It breaks both confidentiality and integrity.
- [ ] Install `age` and repeat the tamper test.
- [ ] Next: [Security goals and threat modeling](security-goals-and-threat-modeling.md).

## Sources and related notes

- `openssl-enc` manual, including the AEAD limitation: <https://docs.openssl.org/3.0/man1/openssl-enc/>
- OWASP Password Storage Cheat Sheet, for PBKDF2 iteration counts: <https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html>
- NIST SP 800-38A, block cipher modes: <https://csrc.nist.gov/pubs/sp/800/38/a/final>
- `age` file encryption: <https://github.com/FiloSottile/age>
- Related: [OpenSSL introduction](../../security/encryption/1.openssl-introduction.md), [Checksums](../../security/checksum/README.md), [LUKS encryption](../../security/encryption/luks-encryption.md)
