# Hash functions: SHA-2, SHA-3, and BLAKE2/3

Added: 2026-12-18
Topic: cryptography/03-hashing
Status: to-review

[Cryptography roadmap](../README.md)

## Malware signed by Microsoft

In 2012, researchers analyzing the **Flame** espionage malware, found on computers in Iran and the Middle East, discovered that it could spread through Windows Update. Its components carried a valid Microsoft code-signing signature.

Flame's authors had not stolen a key. A Microsoft licensing service still issued certificates signed with **MD5**. The attackers computed a **chosen-prefix collision**: a certificate request that Microsoft would sign, whose MD5 hash matched a different certificate with code-signing rights. Because a signature covers only the hash, Microsoft's signature on the first was valid on the second. Microsoft issued an emergency advisory and revoked the affected certificates. MD5 collisions had been public since 2004.

## What I learned

A **cryptographic hash function** maps any input to a fixed-size output, the **digest**, such that:

| Property | Meaning | Broken for |
| --- | --- | --- |
| Preimage resistance | Given a digest, you can't find an input that produces it | Nothing in common use |
| Second-preimage resistance | Given an input, you can't find a different input with the same digest | Nothing in common use |
| Collision resistance | You can't find any two inputs with the same digest | **MD5** (2004) and **SHA-1** (2017) |
| Avalanche | A one-bit change changes about half the output bits | — |

Collisions are easier than preimages because of the **birthday bound**: for an `n`-bit hash, a collision takes about 2^(n/2) attempts. A 256-bit hash gives 128-bit collision security.

### The hash families

| Algorithm | Output | Design | Status | Typical use on Linux |
| --- | --- | --- | --- | --- |
| MD5 | 128 bits | Merkle–Damgård | **Broken.** Collisions in seconds | Non-security checksums only |
| SHA-1 | 160 bits | Merkle–Damgård | **Broken.** Chosen-prefix collisions since 2020 | Legacy Git object IDs (with collision detection) |
| SHA-256 / SHA-512 (SHA-2) | 256 / 512 bits | Merkle–Damgård | Secure | Package signatures, TLS, Git SHA-256 mode, `sha256sum` |
| SHA3-256 / SHA3-512 | 256 / 512 bits | Sponge (Keccak) | Secure | Alternative to SHA-2; used inside ML-KEM and ML-DSA |
| BLAKE2b / BLAKE2s | Up to 512 / 256 bits | HAIFA, ChaCha-based | Secure, fast in software | `b2sum`, WireGuard, Linux RNG, Argon2 |
| BLAKE3 | 256 bits, extendable | Merkle tree | Secure, very fast and parallel | `b3sum`, some backup tools |

### Length extension

SHA-256, SHA-512, MD5, and SHA-1 share the Merkle–Damgård structure. Given `H(secret || message)` and the length of the secret, anyone can compute `H(secret || message || padding || extra)` without knowing the secret. This is why `H(key || data)` is **not** a safe MAC. Use HMAC. SHA-3, BLAKE2, BLAKE3, and truncated variants such as SHA-512/256 are not affected. See [HMAC](hmac-message-authentication.md).

### What a hash does and doesn't prove

| Situation | What a matching hash proves |
| --- | --- |
| You got the hash from the same web page as the file | Only that the download wasn't corrupted. An attacker who changed the file could change the hash too |
| You got the hash over a separate trusted channel, or it's signed | That the file is the one the publisher hashed |
| A signed `SHA256SUMS` file verified with GPG | Authenticity and integrity, as far as you trust the signing key |

## Why it matters

- Package managers trust packages because their hashes are listed in signed metadata. If that hash were weak, the signature would protect nothing, as Flame showed.
- Integrity tools (AIDE, checksums, Git) are only as good as their hash. Replace MD5 and SHA-1 wherever an attacker could choose the input.
- SHA-2 and SHA-3 remain fine against quantum computers at 256 bits and above.

## Example or commands

Tested on Ubuntu 24.04.5 LTS with coreutils 9.4 and OpenSSL 3.0.13. Input is the 5 bytes `hello`, with no newline.

```bash
echo -n "hello" > h.txt
md5sum h.txt; sha1sum h.txt; sha256sum h.txt; b2sum h.txt
openssl dgst -sha3-256 h.txt
```

```text
5d41402abc4b2a76b9719d911017c592  h.txt
aaf4c61ddcc5e8a2dabede0f3b482cd9aea9434d  h.txt
2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824  h.txt
e4cfa39a3d37be31c59609e807970799caa68a19bfaa15135f165085e01d41a65ba1e1b146aeb6bd0092b49eac214c103ccfa3a365954bbbe52f74a2b3620c94  h.txt
SHA3-256(h.txt)= 3338be694f50c5f338814986cdf0686453a888b84f424d792af4b9202398f392
```

`echo "hello"` without `-n` adds a newline and gives a completely different hash. This is the most common reason a checksum "doesn't match".

### Verify a Linux ISO properly

```bash
wget https://releases.ubuntu.com/24.04/SHA256SUMS https://releases.ubuntu.com/24.04/SHA256SUMS.gpg
gpg --keyid-format long --verify SHA256SUMS.gpg SHA256SUMS     # Signature on the list of hashes
sha256sum -c SHA256SUMS --ignore-missing                       # Hash of the ISO you downloaded
```

Import Ubuntu's signing key from a trusted source first. Ubuntu's verification tutorial gives the key fingerprint.

## Verification

The digests above were produced on 2026-12-18 and match the published test values for `hello`. The ISO verification steps follow Ubuntu's tutorial and were not run here.

## Gotchas and follow-up

- `sha256sum -c` reads file names from the checksum file. Run it in the directory with the files.
- Git's SHA-1 has collision detection (SHA-1DC), and Git supports SHA-256 repositories with `git init --object-format=sha256`.
- A hash is not encryption, and hashing alone is not suitable for passwords. See [How Linux stores passwords](linux-password-storage.md).
- [ ] Verify an ISO end to end, including the GPG key fingerprint.
- [ ] Next: [HMAC](hmac-message-authentication.md).

## Sources and related notes

- FIPS 180-4 (SHA-2) and FIPS 202 (SHA-3): <https://csrc.nist.gov/pubs/fips/180-4/upd1/final>, <https://csrc.nist.gov/pubs/fips/202/final>
- Microsoft Security Advisory 2718704 (Flame certificates): <https://learn.microsoft.com/en-us/security-updates/securityadvisories/2012/2718704>
- Stevens, *Counter-cryptanalysis* and the Flame collision analysis: <https://marc-stevens.nl/research/papers/C13-S.pdf>
- Ubuntu, *How to verify your Ubuntu download*: <https://ubuntu.com/tutorials/how-to-verify-ubuntu>
- Related: [Checksums](../../security/checksum/README.md), [Hash collisions: from MD5 to SHAttered](../07-cryptanalysis/hash-collisions-md5-to-shattered.md)
