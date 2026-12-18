# GnuPG keys, signing, and the web of trust

Added: 2026-12-18
Topic: cryptography/04-public-key
Status: to-review

[Cryptography roadmap](../README.md)

## Keyservers flooded with signatures

In June 2019, two well-known OpenPGP maintainers, Robert J. Hansen and Daniel Kahn Gillmor, found their public keys on the SKS keyserver network attached to tens of thousands of junk signatures. Anyone could add a signature to anyone's key on SKS, and nothing could ever be deleted. Importing the poisoned keys made GnuPG hang or become unusable.

The attack used the very feature the **web of trust** depends on: people signing each other's keys. It led many projects to move to `keys.openpgp.org`, which strips third-party signatures and publishes identities only after verifying the email address. It also showed that trust models need defenses against abuse, not just cryptography.

## What I learned

GnuPG's job beyond encryption is answering: **is this public key really Alice's?**

### Anatomy of an OpenPGP key

| Part | Purpose | Good practice |
| --- | --- | --- |
| Primary key `[C]` (often `[SC]`) | Certifies subkeys and user IDs; the key's identity | Keep offline after setup if you can |
| Signing subkey `[S]` | Signs files, commits, email | Can live on a laptop or YubiKey |
| Encryption subkey `[E]` | Receives encrypted data | Separate from signing |
| Authentication subkey `[A]` | SSH login through `gpg-agent` | Optional |
| User IDs | `Name <email>` | One per identity |
| Self-signatures | Bind subkeys and user IDs to the primary key | Created automatically |
| Revocation certificate | Declares the key invalid | Generated at creation in `~/.gnupg/openpgp-revocs.d/`. Store a copy offline |

### Trust models

| Model | Who vouches for a key | Used by |
| --- | --- | --- |
| Web of trust | Other people sign your key after checking your identity; you decide whom to trust as an introducer | Classic OpenPGP, Debian developer keyring |
| Trust on first use (TOFU) | First key seen for an address is accepted; changes are flagged | SSH `known_hosts`, GnuPG `--trust-model tofu` |
| Direct verification | You compare fingerprints out of band (in person, by phone, on an HTTPS page you trust) | Most real-world GPG use |
| Certificate authorities | A hierarchy of CAs signs identities | TLS and S/MIME. See [OpenSSL introduction](../../security/encryption/1.openssl-introduction.md) |

**Validity** (is this key bound to this identity?) differs from **owner trust** (how much do I trust this person to verify others?). The `[ultimate]`, `[full]`, `[marginal]`, and `[unknown]` labels in `gpg --list-keys` show validity.

## Why it matters

- Linux distributions sign packages and ISOs with OpenPGP keys. Verifying a download depends on getting the right fingerprint.
- Git commit and tag signing, encrypted backups, and password stores (`pass`) all use GnuPG keys.
- An expired, lost, or compromised key without a revocation certificate can't be cleanly retired.

## Example or commands

Tested on Ubuntu 24.04.5 LTS with GnuPG 2.4.4, in a throwaway keyring (`export GNUPGHOME=$(mktemp -d)`).

### Sign and verify a file

```bash
gpg --local-user backup@example.com --armor --detach-sign rel.txt     # Creates rel.txt.asc
gpg --verify rel.txt.asc rel.txt
```

```text
gpg:                using EDDSA key E1EB64F56FA8FBBFD56C3F08C91E9CBDC231EA10
gpg: Good signature from "Backup Key <backup@example.com>" [ultimate]
```

After changing `rel.txt`, the same command prints `BAD signature`.

### Verify and certify someone's key

```bash
gpg --import colleague.asc
gpg --fingerprint colleague@example.com           # Compare this with the owner, out of band
gpg --quick-sign-key <FINGERPRINT>                # Certify it with your key
gpg --check-sigs colleague@example.com
```

```text
uid           [ultimate] Colleague <colleague@example.com>
sig!3        9C8A2BC7726EE3C2 2026-12-18  [self-signature]
sig!         C91E9CBDC231EA10 2026-12-18  Backup Key <backup@example.com>
```

| Marker | Meaning |
| --- | --- |
| `sig!` | Signature checked and valid |
| `sig-` | Signature checked and **bad** |
| `sig%` | Error while checking |
| `3` after `sig!` | Certification level 3: "I checked carefully" (self-signatures are level 3) |

Use `--quick-lsign-key` for a **local** signature that is never exported, when you trust a key yourself but don't want to vouch for it publicly.

### Key maintenance

```bash
gpg --quick-set-expire <FINGERPRINT> 2y               # Extend expiry of the primary key
gpg --quick-set-expire <FINGERPRINT> 2y '*'           # Extend all subkeys
gpg --armor --export-secret-keys <FINGERPRINT> > primary-backup.asc   # Store offline, encrypted
gpg --import ~/.gnupg/openpgp-revocs.d/<FINGERPRINT>.rev              # Revoke (only when needed)
gpg --send-keys --keyserver hkps://keys.openpgp.org <FINGERPRINT>
```

### Sign Git commits

```bash
git config --global user.signingkey <FINGERPRINT>
git config --global commit.gpgsign true
git log --show-signature -1
```

## Verification

Signing, verification (good and bad), key certification, and `--check-sigs` were run on 2026-12-18 in a temporary keyring. Keyserver upload, expiry changes, and Git signing were not run.

## Gotchas and follow-up

- Short key IDs (8 hex characters) can be forged easily. Always compare full fingerprints.
- Expiry is a safety net, not a burden. It can be extended any time while you hold the primary key.
- `gpg-agent` caches passphrases. Run `gpgconf --kill gpg-agent` to clear the cache on shared machines.
- [ ] Move signing and encryption subkeys to a hardware token and keep the primary key offline.
- [ ] Next: [The TLS 1.3 handshake](../05-protocols-pki/tls-1-3-handshake.md).

## Sources and related notes

- GnuPG manual: <https://www.gnupg.org/documentation/manuals/gnupg/>
- Robert J. Hansen, *SKS Keyserver Network Under Attack* (2019): <https://gist.github.com/rjhansen/67ab921ffb4084c865b3618d6955275f>
- keys.openpgp.org about page: <https://keys.openpgp.org/about>
- Related: [File encryption with age and GnuPG](../02-symmetric/file-encryption-with-age-and-gnupg.md), [Digital signatures](digital-signatures.md)
