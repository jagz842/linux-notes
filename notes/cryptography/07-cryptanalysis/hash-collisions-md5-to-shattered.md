# Hash collisions: from MD5 to SHAttered

Added: 2026-12-18
Topic: cryptography/07-cryptanalysis
Status: to-review

[Cryptography roadmap](../README.md)

## A rogue certificate authority built from 200 PlayStations

In December 2008, a team led by Alexander Sotirov and Marc Stevens announced that they had created a **rogue certificate authority** trusted by every major browser. A commercial CA, RapidSSL, still signed certificates using MD5. The team requested an ordinary website certificate whose MD5 hash collided with a certificate they had prepared themselves, one with CA rights. RapidSSL's signature on the first was valid on the second.

Finding the collision took a cluster of about 200 PlayStation 3 consoles. The team deliberately backdated their CA certificate's validity so it couldn't be abused, and CAs stopped using MD5 within weeks. Nine years later, in February 2017, Google and CWI Amsterdam published **SHAttered**: the first real SHA-1 collision, two different PDF files with the same SHA-1 hash.

## What I learned

### Types of collision attack

| Attack | Attacker controls | Difficulty | Consequence |
| --- | --- | --- | --- |
| Identical-prefix collision | Two messages sharing the same start, differing in crafted middle blocks | Easier | Two files with the same hash that look similar (SHAttered PDFs) |
| Chosen-prefix collision | Two **arbitrary** different prefixes, plus crafted suffixes | Harder | Forge certificates or signatures on meaningful, different content (rogue CA, Flame, SHA-1 is a Shambles) |
| Second preimage | Match a specific existing hash | Far harder; not achieved for MD5 or SHA-1 | Replace an existing signed file |

### Timeline

| Year | Event |
| --- | --- |
| 2004 | Wang et al. publish practical MD5 collisions |
| 2008 | Rogue CA via MD5 chosen-prefix collision |
| 2012 | Flame malware forges a Microsoft code-signing certificate with an MD5 chosen-prefix collision |
| 2017 | SHAttered: first SHA-1 collision, about 9.2 × 10¹⁸ SHA-1 computations (6,500 CPU-years plus 110 GPU-years) |
| 2020 | *SHA-1 is a Shambles*: chosen-prefix SHA-1 collision for about $45,000 of GPU time, used to forge a PGP key certification |
| Today | No collision known for SHA-256, SHA-3, or BLAKE2 |

### The birthday bound

For an `n`-bit hash, a generic search finds a collision after about 2^(n/2) attempts, because the number of pairs grows with the square of the number of hashes. A 32-bit hash collides after about 65,000 tries; a 256-bit hash needs about 2¹²⁸. MD5's and SHA-1's breaks are far faster than this generic bound, which is what makes them "broken".

### Where SHA-1 and MD5 still appear

| Place | Status | Action |
| --- | --- | --- |
| Git object IDs | SHA-1 with collision detection (SHA-1DC) since Git 2.13 | Fine for now; SHA-256 repositories available |
| Old internal certificates | May still use `sha1WithRSAEncryption` | Reissue with SHA-256 |
| SSH `ssh-rsa` signatures | SHA-1 | Disabled by default since OpenSSH 8.8; use `rsa-sha2-*` |
| `md5sum` checksums on mirrors | Accidental corruption only | Prefer signed SHA-256 sums |
| Password hashes `$1$` | MD5-crypt | Re-hash. See [How Linux stores passwords](../03-hashing/linux-password-storage.md) |

## Why it matters

- Signatures cover hashes. A collision in the hash lets an attacker move a signature from harmless content to malicious content.
- Where an attacker can choose or influence what gets signed (certificate requests, uploaded documents, commits), only collision-resistant hashes are safe.
- Old certificates and appliances keep SHA-1 alive inside networks long after browsers rejected it.

## Example or commands

### A birthday collision on a truncated hash

Python 3.12 on Ubuntu 24.04.5 LTS. Truncating SHA-256 to 32 bits makes the birthday bound visible:

```python
import hashlib, os
seen, n = {}, 0
while True:
    m = os.urandom(16); h = hashlib.sha256(m).digest()[:4]; n += 1
    if h in seen and seen[h] != m:
        print(f"collision after {n} hashes: {seen[h].hex()} {m.hex()} -> {h.hex()}"); break
    seen[h] = m
```

```text
collision after 63886 hashes: 6681de7856ae345dcce525b6ca68a747 631b1f4a5728151c6dbcd74c190e8015 -> 68b5e66e
```

That's close to the expected √(2³²) ≈ 65,536 and took 0.17 seconds. Each extra 2 bits of hash length doubles the work.

### Find SHA-1 and MD5 in your environment

```bash
openssl x509 -in cert.pem -noout -text | grep 'Signature Algorithm'          # sha1WithRSAEncryption is a problem
find /etc -name '*.pem' -o -name '*.crt' 2>/dev/null | while read c; do
  openssl x509 -in "$c" -noout -text 2>/dev/null | grep -q 'sha1With\|md5With' && echo "$c"
done
git rev-parse --show-object-format                                           # sha1 or sha256
```

### Check the SHAttered files (lab)

```bash
curl -O https://shattered.io/static/shattered-1.pdf -O https://shattered.io/static/shattered-2.pdf
sha1sum shattered-*.pdf          # Same SHA-1
sha256sum shattered-*.pdf        # Different SHA-256
```

## Verification

The truncated-hash collision was run on 2026-12-18 with the output shown. The SHAttered download and certificate scan were not run here.

## Gotchas and follow-up

- Collision attacks don't let an attacker match a hash you already published. They need control over both inputs. That's still enough to forge signatures.
- Truncating a hash cuts collision resistance to half the remaining bits. Avoid truncation below 128 bits in security uses.
- [ ] Download the SHAttered PDFs and confirm the matching SHA-1 and differing SHA-256.
- [ ] Next: [Case studies of implementation failures](implementation-failure-case-studies.md).

## Sources and related notes

- *MD5 considered harmful today* (rogue CA, 2008): <https://www.win.tue.nl/hashclash/rogue-ca/>
- SHAttered (2017): <https://shattered.io/>
- *SHA-1 is a Shambles* (2020): <https://sha-mbles.github.io/>
- Related: [Hash functions](../03-hashing/hash-functions.md), [Digital signatures](../04-public-key/digital-signatures.md)
