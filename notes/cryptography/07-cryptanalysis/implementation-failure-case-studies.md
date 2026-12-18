# Case studies of implementation failures

Added: 2026-12-18
Topic: cryptography/07-cryptanalysis
Status: to-review

[Cryptography roadmap](../README.md)

## None of these broke the math

Most cryptographic disasters of the last two decades share one feature: the algorithms were sound. AES, RSA, ECDSA, and Kyber all survived. What failed was a line of code, a random number generator, a key-generation library, a missing check, or an extra `goto`. This note collects the cases worth knowing by name, because each one teaches a check you can make on your own systems.

## What I learned

### The cases

| Year | Name | What went wrong | Impact | Lesson |
| --- | --- | --- | --- | --- |
| 2008 | Debian OpenSSL (CVE-2008-0166) | A cleanup patch removed entropy; only the PID seeded key generation | Every SSH and SSL key made on Debian and Ubuntu for two years was guessable | Randomness is a single point of failure. See [Randomness and entropy](../01-foundations/randomness-and-entropy.md) |
| 2010 | PlayStation 3 ECDSA | The same nonce for every signature | Sony's signing key recovered | Use deterministic signatures (Ed25519) or vetted nonce generation |
| 2014 | Apple "goto fail" (CVE-2014-1266) | A duplicated `goto fail;` skipped the signature check in TLS | iOS and macOS accepted forged server keys | Test that verification *fails* on bad input |
| 2014 | Heartbleed (CVE-2014-0160) | OpenSSL's heartbeat code trusted a length field and returned up to 64 KB of memory | Private keys, passwords, and session cookies read from about 17% of HTTPS servers | Memory safety; bounds checks; revoke keys after exposure |
| 2014 | GnuTLS certificate bypass (CVE-2014-0092) | An error code treated as success | Forged certificates accepted | Same as goto fail |
| 2017 | ROCA (CVE-2017-15361) | Infineon's RSA library generated primes with a structure that made factoring practical | About 750,000 Estonian ID cards, TPMs, and YubiKey 4 devices needed new keys | Test key generation, not only encryption; check certified hardware too |
| 2020 | CurveBall (CVE-2020-0601) | Windows didn't check curve parameters | Forged certificates trusted | Never accept parameters from the attacker. See [Elliptic curves](../04-public-key/elliptic-curves.md) |
| 2022 | Java "psychic signatures" (CVE-2022-21449) | ECDSA verification accepted signatures with `r = s = 0` | Blank signatures passed checks in Java 15–18 | Check for degenerate values; test with invalid signatures |
| 2024 | KyberSlash | Secret-dependent division leaked timing | Key recovery in several Kyber libraries | Constant-time code. See [ML-KEM](../06-post-quantum/ml-kem-lattice-key-exchange.md) |
| 2024 | xz backdoor (CVE-2024-3094) | Malicious code in a compression library hooked `sshd`'s RSA verification | Caught before most stable releases | Supply chain is part of cryptographic security |

### Patterns behind them

| Pattern | Cases | What to do |
| --- | --- | --- |
| Bad randomness | Debian, PS3 | Use the OS CSPRNG; prefer deterministic constructions |
| Verification skipped or inverted | goto fail, GnuTLS, psychic signatures | Negative tests: confirm bad signatures and certificates are rejected |
| Trusting attacker-controlled lengths or parameters | Heartbleed, CurveBall | Validate all inputs; prefer memory-safe languages |
| Leaky implementation | KyberSlash, TPM-FAIL | Constant-time code from vetted libraries |
| Flawed key generation | ROCA, Debian | Test keys with tools such as `roca-detect`; regenerate on advisories |
| Supply chain | xz | Reproducible builds, review, and least privilege for build systems |

### After a cryptographic vulnerability: a response checklist

| Step | Example for Heartbleed |
| --- | --- |
| 1. Patch | Upgrade OpenSSL, restart every process linked to it |
| 2. Find what was exposed | Keys and secrets in the memory of affected processes |
| 3. Rotate | New private keys and certificates; revoke the old ones |
| 4. Invalidate sessions and credentials | Force logouts; reset passwords that may have leaked |
| 5. Verify | Scan again; confirm new certificates are served |

## Why it matters

- These are the failures that actually happen. Checking for them is more productive than worrying about the algorithms.
- Patching alone isn't enough when keys may already have leaked. Heartbleed needed key rotation, and many sites skipped it.
- AI-assisted code review and fuzzing find this class of bug faster, for both defenders and attackers. Fast patching matters more than ever.

## Example or commands

```bash
openssl version                          # Heartbleed affected 1.0.1 through 1.0.1f
sudo lsof -n | grep -E 'libssl.*DEL'     # Processes still using a deleted (pre-upgrade) libssl: restart them
needrestart -r l                         # Debian and Ubuntu: list services needing a restart after library updates
xz --version                             # 5.6.0 and 5.6.1 contained the backdoor
pip install roca-detect && roca-detect key.pub    # Check an RSA public key for ROCA (lab)
```

| Check | Expected safe result |
| --- | --- |
| `openssl version` | 3.x on current distributions |
| `lsof` for deleted `libssl` | No output |
| `xz --version` | Not 5.6.0 or 5.6.1 |

## Verification

On Ubuntu 24.04.5 LTS (2026-12-18), `openssl version` reported 3.0.13 and `xz --version` reported 5.4.5, neither affected. The `lsof`, `needrestart`, and `roca-detect` commands were not run. The case details are from the cited advisories.

## Gotchas and follow-up

- Long-running processes keep the old library in memory after an upgrade. Restart them.
- Revoking a certificate doesn't stop every client from trusting it; short certificate lifetimes limit the damage.
- [ ] Pick one case and write a short incident timeline: disclosure, patch, and what administrators had to do.
- [ ] Next: [The Cryptopals challenges and CTF cryptography](cryptopals-and-ctf-cryptography.md).

## Sources and related notes

- Heartbleed: <https://heartbleed.com/>
- ROCA (CVE-2017-15361): <https://crocs.fi.muni.cz/public/papers/rsa_ccs17>
- Apple goto fail analysis (Adam Langley): <https://www.imperialviolet.org/2014/02/22/applebug.html>
- Psychic signatures (Neil Madden, 2022): <https://neilmadden.blog/2022/04/19/psychic-signatures-in-java/>
- Related: [Randomness and entropy](../01-foundations/randomness-and-entropy.md), [The SSH transport protocol](../05-protocols-pki/ssh-transport-and-host-keys.md), [Find deleted open files with lsof](../../file-system/disk/deleted-open-files.md)
