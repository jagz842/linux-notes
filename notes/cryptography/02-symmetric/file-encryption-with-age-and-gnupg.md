# File encryption with age and GnuPG

Added: 2026-12-18
Topic: cryptography/02-symmetric
Status: to-review

[Cryptography roadmap](../README.md)

## A backup server that can't read its own backups

A database server dumps its data every night and ships it to an offsite backup host. If the backup host is compromised, the attacker shouldn't be able to read the dumps. If the database server is compromised, the attacker shouldn't be able to read *old* dumps either.

The answer is public-key file encryption. The database server holds only a **public** key, so it can encrypt but never decrypt. The matching private key lives offline, in a safe or on a hardware token, and comes out only for restores. Neither server alone can read the backups.

Getting the tool right matters. In 2018, the EFAIL research showed that many email clients would display OpenPGP-decrypted content even when GnuPG warned that the integrity check had failed, letting attackers inject content that leaked the plaintext. GnuPG itself raised the warning; the software around it ignored it.

## What I learned

Both tools encrypt files with a random symmetric key and wrap that key for each recipient, using either a password or a public key. They differ mostly in scope.

| | `age` | GnuPG (`gpg`) |
| --- | --- | --- |
| Scope | Encrypt and decrypt files. Nothing else | Encryption, signatures, key management, web of trust, email |
| Keys | One-line keys: `age1...` public, `AGE-SECRET-KEY-1...` private. Also SSH keys | Keyrings in `~/.gnupg`, subkeys, expiry, revocation |
| Payload cipher | ChaCha20-Poly1305 in 64 KB chunks | AES-256 with AEAD (OCB) for modern keys, or CFB with an integrity check (MDC) |
| Integrity | Always; fails closed | Always for modern packets; old CFB-without-MDC data is rejected by default |
| Configuration | None | Many options. Easy to misconfigure |
| Installed by default | No (`sudo apt install age`) | Yes on most distributions |
| Post-quantum | Hybrid ML-KEM recipients in recent releases; check the release notes for your version | Post-quantum OpenPGP is being standardized in the IETF |

Use `age` for scripts and backups. Use GnuPG when you also need signatures, existing OpenPGP keys, or interoperability with other OpenPGP software.

### How the key wrapping works

```text
file key  = random 128/256-bit key
payload   = AEAD(file key, file contents)
header    = for each recipient: encrypt(file key, recipient public key or password)
output    = header || payload
```

Adding recipients adds header entries. The payload is encrypted once.

## Why it matters

- Encrypting backups to a public key separates the ability to write backups from the ability to read them.
- Multiple recipients give recovery options: an admin key plus an offline break-glass key.
- Passwords on the command line leak through shell history and `ps`. Both tools prompt for them interactively instead.

## Example or commands

### GnuPG

Tested on Ubuntu 24.04.5 LTS with GnuPG 2.4.4, using a throwaway keyring (`export GNUPGHOME=$(mktemp -d)`).

```bash
gpg --quick-gen-key "Backup Key <backup@example.com>" ed25519 sign 1y      # Primary key for signing
gpg --quick-add-key <FINGERPRINT> cv25519 encr 1y                           # Encryption subkey
gpg --list-keys backup@example.com
```

```text
pub   ed25519 2026-12-18 [SC] [expires: 2027-12-18]
      E1EB64F56FA8FBBFD56C3F08C91E9CBDC231EA10
uid           [ultimate] Backup Key <backup@example.com>
sub   cv25519 2026-12-18 [E] [expires: 2027-12-18]
```

| Field | Meaning |
| --- | --- |
| `pub` / `sub` | Primary key / subkey |
| `ed25519`, `cv25519` | Algorithms: Ed25519 signatures, X25519 encryption |
| `[SC]`, `[E]` | Capabilities: Sign, Certify (sign other keys), Encrypt |
| `[ultimate]` | Your own key, fully trusted |

Export the public key to the database server and encrypt there:

```bash
gpg --armor --export backup@example.com > backup-pub.asc               # On the admin machine
gpg --import backup-pub.asc                                            # On the database server
pg_dump mydb | gpg --encrypt --recipient backup@example.com -o db-$(date +%F).sql.gpg
gpg --list-packets db-2026-12-18.sql.gpg                               # Inspect without decrypting
gpg --decrypt db-2026-12-18.sql.gpg > restore.sql                      # On the admin machine only
```

`--list-packets` showed `:aead encrypted packet: cipher=9 aead=2`, meaning AES-256 (cipher 9) in OCB mode (AEAD 2).

### age

Not tested here; commands are from the `age` documentation.

```bash
age-keygen -o backup.key                       # Prints the public key: age1...
age -r age1examplepublickey... -o db.sql.age db.sql
age -R ~/.ssh/id_ed25519.pub -o notes.age notes.txt     # Encrypt to an SSH key
age -p -o secret.age secret.txt                 # Password-based; prompts
age -d -i backup.key db.sql.age > db.sql
```

### Scripting safely

```bash
if ! gpg --batch --decrypt db.sql.gpg > restore.sql.tmp; then
    rm -f restore.sql.tmp
    echo "Decryption or integrity check failed" >&2
    exit 1
fi
mv restore.sql.tmp restore.sql
```

GnuPG writes plaintext as it decrypts and reports integrity failures at the end, so check the exit status before using the output.

## Verification

The GnuPG key generation, public-key encryption, `--list-packets`, and decryption were run on 2026-12-18 in a temporary `GNUPGHOME`. The tamper test with a modified file returned `encrypted message has been manipulated` and exit status 2 (see [How encryption works](../01-foundations/how-encryption-works.md#3-tamper-with-the-ciphertext)). The `age` commands are untested because `age` is not installed on this machine.

## Gotchas and follow-up

- Back up the private key and its passphrase somewhere other than the backups it decrypts.
- Set key expiry and calendar a reminder. An expired key can't be used for new encryption, which silently breaks backup scripts that don't check exit status.
- File names and sizes are not hidden. Encrypt into an archive if names are sensitive.
- [ ] Install `age` and repeat the backup workflow with an `age` key and an SSH key recipient.
- [ ] Next: [Hash functions](../03-hashing/hash-functions.md).

## Sources and related notes

- `age` specification and documentation: <https://age-encryption.org/v1>
- GnuPG manual: <https://www.gnupg.org/documentation/manuals/gnupg/>
- RFC 9580, OpenPGP: <https://www.rfc-editor.org/rfc/rfc9580>
- EFAIL (2018): <https://efail.de/>
- Related: [GnuPG keys, signing, and the web of trust](../04-public-key/gnupg-keys-and-web-of-trust.md), [Backup tools quick reference](../../backups/backup-tools-quick-reference.md), [LUKS encryption](../../security/encryption/luks-encryption.md)
