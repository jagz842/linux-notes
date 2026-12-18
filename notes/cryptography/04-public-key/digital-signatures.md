# Digital signatures and what they prove

Added: 2026-12-18
Topic: cryptography/04-public-key
Status: to-review

[Cryptography roadmap](../README.md)

## Two failures at opposite ends

In December 2010, the fail0verflow group showed how they had recovered Sony's private signing key for the PlayStation 3. Sony signed software with ECDSA, which needs a fresh random number for every signature. Sony used **the same number every time**. With two signatures, the private key fell out of simple algebra, and anyone could sign software the console would trust.

In December 2020, the opposite problem came to light. Attackers had inserted a backdoor into SolarWinds Orion's build process. The trojaned update, later called SUNBURST, was **correctly signed** with SolarWinds' real code-signing certificate and installed by around 18,000 customers. The signature was valid. It proved the code came from SolarWinds' build system, which it did, not that the code was safe.

Together they mark the limits: a signature is only as good as the private key's protection, and it proves origin, not intent.

## What I learned

A **digital signature** is computed with a private key over a message (in practice, over its hash) and verified with the matching public key.

| A valid signature proves | It doesn't prove |
| --- | --- |
| The holder of the private key signed this exact data | That the holder is who you think. That needs a trusted link from the public key to an identity, such as a certificate or a verified fingerprint |
| The data hasn't changed since signing | That the data is safe, correct, or what the signer intended |
| The signer can't easily deny it (non-repudiation), if the key was protected | When it was signed, unless a trusted timestamp is included |

### Signature algorithms

| Algorithm | Based on | Per-signature randomness | Signature size | Status |
| --- | --- | --- | --- | --- |
| RSA-PSS / RSA PKCS#1 v1.5 | Factoring | PSS: random salt; v1.5: none | 256–512 bytes | Widely used, quantum-vulnerable |
| ECDSA (P-256, P-384) | Elliptic curves | **Secret nonce. Reuse or bias leaks the key** | 64–96 bytes | Widely used, quantum-vulnerable |
| Ed25519 | Edwards curves | Deterministic, derived from key and message | 64 bytes | Recommended classical choice |
| ML-DSA (FIPS 204) | Lattices | Hedged (optional randomness) | 2,420–4,627 bytes | Post-quantum standard |
| SLH-DSA (FIPS 205) | Hash functions | Optional randomness | 7,856–49,856 bytes | Post-quantum, very conservative |

### Where signatures are checked on Linux

| What | Signed with | How it's checked |
| --- | --- | --- |
| APT and DNF packages | Repository GPG keys | `Release` / `repomd.xml` signatures, then hashes for each package |
| Kernel modules and UEFI Secure Boot | X.509 keys in firmware and the kernel keyring | Shim, GRUB, and the kernel verify the chain at boot |
| Git commits and tags | GPG or SSH keys | `git log --show-signature`, `git verify-tag` |
| Container images | Sigstore (cosign) or GPG | `cosign verify` |
| SSH host authentication | Host key | Compared with `~/.ssh/known_hosts` |
| TLS certificates | CA keys | Chain built to a root in the system trust store |

## Why it matters

- Supply-chain security rests on signatures: packages, firmware, containers, and updates. Protect signing keys in hardware (HSMs, YubiKeys) and protect the build system that feeds them.
- Signature checks that are skipped, such as `--nogpgcheck` or `[trusted=yes]` in APT sources, remove that protection silently.
- Signature migration is the slow part of the post-quantum transition because roots of trust are embedded in firmware and devices for years.

## Example or commands

Tested on Ubuntu 24.04.5 LTS with OpenSSL 3.0.13.

```bash
echo "release v2.1" > rel.txt
openssl genpkey -algorithm ED25519 -out sign.key
openssl pkey -in sign.key -pubout -out sign.pub
openssl pkeyutl -sign -inkey sign.key -rawin -in rel.txt -out rel.sig      # 64-byte signature
openssl pkeyutl -verify -pubin -inkey sign.pub -rawin -in rel.txt -sigfile rel.sig
```

```text
Signature Verified Successfully
```

After changing `rel.txt` to `release v2.2`, the same command prints `Signature Verification Failure` and exits with status 1.

### Sign files with an SSH key

OpenSSH can sign arbitrary files, which is handy when everyone already has SSH keys:

```bash
ssh-keygen -Y sign -f ~/.ssh/id_ed25519 -n file rel.txt                  # Creates rel.txt.sig
echo "alice@example.com $(cat ~/.ssh/id_ed25519.pub)" > allowed_signers
ssh-keygen -Y verify -f allowed_signers -I alice@example.com -n file -s rel.txt.sig < rel.txt
```

### Check package signing is enforced

```bash
grep -r 'trusted=yes' /etc/apt/sources.list /etc/apt/sources.list.d/     # Should find nothing
grep -r 'gpgcheck=0' /etc/yum.repos.d/ /etc/dnf/dnf.conf 2>/dev/null       # Should find nothing
mokutil --sb-state                                                         # Secure Boot status
```

## Verification

The Ed25519 sign and verify, including the failure after a change, were run on 2026-12-18. `ssh-keygen -Y verify` printed `Good "file" signature for alice@example.com with ED25519 key`.

## Gotchas and follow-up

- `-rawin` is needed for Ed25519 in `openssl pkeyutl`, because Ed25519 hashes the message itself.
- The `-n` namespace in `ssh-keygen -Y` prevents a signature made for one purpose (such as `git`) being reused for another (`file`).
- Revocation matters as much as signing. Know how to revoke a key and how relying parties learn about it.
- [ ] Sign a Git tag with an SSH key and verify it with `git verify-tag`.
- [ ] Next: [GnuPG keys, signing, and the web of trust](gnupg-keys-and-web-of-trust.md).

## Sources and related notes

- fail0verflow, *Console Hacking 2010* (27C3 talk): <https://media.ccc.de/v/27c3-4087-en-console_hacking_2010>
- CISA, SolarWinds Orion supply-chain compromise (AA20-352A): <https://www.cisa.gov/news-events/cybersecurity-advisories/aa20-352a>
- FIPS 186-5, digital signature standard: <https://csrc.nist.gov/pubs/fips/186-5/final>
- Related: [RSA](rsa.md), [Elliptic curves](elliptic-curves.md), [Post-quantum signatures](../06-post-quantum/ml-dsa-slh-dsa-signatures.md)
