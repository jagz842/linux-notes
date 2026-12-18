# How Linux stores passwords

Added: 2026-12-18
Topic: cryptography/03-hashing
Status: to-review

[Cryptography roadmap](../README.md)

## 6.5 million hashes, mostly cracked

In June 2012, a file of about 6.5 million password hashes from LinkedIn was posted on a Russian forum. They were **unsalted SHA-1**. Because SHA-1 is fast and nothing made identical passwords look different, crackers recovered most of them within days, using GPUs and wordlists. In 2016 the full dump surfaced: about 117 million accounts.

Unix systems had already solved this problem. `crypt()` used salts in the 1970s, and since the mid-2000s Linux has stored passwords with deliberately slow, salted, iterated hashes in a root-only file. Knowing how to read that file tells you whether a server's accounts are protected the way LinkedIn's weren't.

## What I learned

Linux keeps account data in `/etc/passwd` (readable by everyone) and password hashes in **`/etc/shadow`** (readable only by root and the `shadow` group). A line looks like:

```text
alice:$y$j9T$PNg2x0Yd8kC1C2B9J6YFQ/$K3fh...:20440:0:99999:7:::
```

| Field | Example | Meaning |
| --- | --- | --- |
| 1. User | `alice` | Account name |
| 2. Password hash | `$y$j9T$...$...` | `$id$params$salt$hash`. See below |
| 3. Last change | `20440` | Days since 1 January 1970 |
| 4. Minimum age | `0` | Days before the password can be changed again |
| 5. Maximum age | `99999` | Days before it must be changed |
| 6. Warning | `7` | Days of warning before expiry |
| 7–9 | (empty) | Inactivity period, account expiry date, reserved |

### The `$id$` prefix

| Prefix | Algorithm | Status |
| --- | --- | --- |
| (13 characters, no `$`) | Traditional DES crypt | Broken. Only 8 characters used |
| `$1$` | MD5-crypt | Weak. Replace |
| `$2b$`, `$2y$` | bcrypt | Fine. Rare in `/etc/shadow` on Linux |
| `$5$` | SHA-256-crypt | Acceptable with high rounds |
| `$6$` | SHA-512-crypt (5,000 rounds by default) | Acceptable. Former default on most distributions |
| `$y$` | yescrypt | **Current default** on Debian 11+, Ubuntu 22.04+, Fedora 35+ |
| `$gy$` | gost-yescrypt | Russian GOST variant of yescrypt |

### Special values

| Field 2 contains | Meaning |
| --- | --- |
| `!` or `!!` at the start | Password locked (`passwd -l`). Key-based SSH may still work |
| `*` | No password has ever been set; password login impossible. Typical for system accounts |
| Empty | **No password needed.** A serious problem on any reachable system |

### Who decides the algorithm

On Debian and Ubuntu, two settings choose it, and they can disagree:

| Tool | Reads | Ubuntu 24.04 default |
| --- | --- | --- |
| `passwd` (through PAM) | `pam_unix.so` options in `/etc/pam.d/common-password` | `yescrypt` |
| `useradd -p`, `chpasswd`, `newusers` | `ENCRYPT_METHOD` in `/etc/login.defs` | `SHA512` |

So a password set with `passwd` becomes yescrypt, while a bulk import with `chpasswd` becomes SHA-512 unless you pass `-c YESCRYPT`. Both work; the mix is surprising in an audit.

## Why it matters

- If `/etc/shadow` leaks through a backup, a misconfigured share, or an exploit, the hash algorithm and password strength decide how many accounts fall.
- Old `$1$` hashes survive OS upgrades because hashes only change when a password is changed.
- Locked versus no-password versus empty are easy to confuse and have very different consequences.

## Example or commands

Tested on Ubuntu 24.04.5 LTS.

```bash
sudo awk -F: '{split($2,a,"$"); id=($2 ~ /^\$/) ? a[2] : $2; print $1, id}' /etc/shadow   # Algorithm per account
sudo awk -F: '$2 == "" {print "EMPTY PASSWORD:", $1}' /etc/shadow
sudo chage -l alice                         # Ageing fields in readable form
grep -E '^ENCRYPT_METHOD|^YESCRYPT_COST' /etc/login.defs
grep pam_unix /etc/pam.d/common-password
```

Generate hashes in each format without touching real accounts:

```bash
openssl passwd -6 -salt saltsaltsalt 'Summer2024!'          # SHA-512-crypt
python3 -W ignore -c 'import crypt; print(crypt.crypt("Summer2024!", "$y$j9T$saltsaltsaltsaltsalt$"))'   # yescrypt via libxcrypt
```

```text
$6$saltsaltsalt$DWjMm0Rs9FwTf.vapJpor.lhOKNqwkLLfGi4vhTITEra32ihmNsw8ULZBuAKeI8PEgAAa1D8eK58gQEM3gxjg/
$y$j9T$saltsaltsaltsaltsalt$7GW9PIi5Gi1umvopozAa50LAZ7vJ0XPgK1s6dWqIT.7
```

`j9T` in a yescrypt hash encodes its cost parameters; `YESCRYPT_COST_FACTOR` in `/etc/login.defs` changes it.

### Level project: crack a weak test password

On a lab VM only, with a throwaway account:

```bash
sudo useradd -m testuser && echo 'testuser:Summer2024!' | sudo chpasswd -c YESCRYPT
sudo apt install john
sudo unshadow /etc/passwd /etc/shadow | grep testuser > hashes.txt
john --format=crypt --wordlist=/usr/share/john/password.lst hashes.txt
john --show hashes.txt
```

Record how long it takes, then repeat with a 5-word random passphrase and note the difference.

## Verification

On 2026-12-18 on Ubuntu 24.04.5 LTS: `/etc/login.defs` had `ENCRYPT_METHOD SHA512`, `common-password` had `pam_unix.so ... yescrypt`, and the `openssl` and Python commands produced the hashes shown. The `/etc/shadow` commands and the John the Ripper project need root and were not run here.

## Gotchas and follow-up

- Python's `crypt` module is deprecated and removed in Python 3.13. Use `openssl passwd` or `mkpasswd` from the `whois` package instead.
- Changing `ENCRYPT_METHOD` doesn't re-hash existing passwords. Expire them with `chage -d 0 user` to force a change.
- `/etc/shadow` should be mode `640` or `600`, owned by `root:shadow`. Check with `ls -l /etc/shadow`.
- [ ] Do the John the Ripper project and record times for weak and strong passwords.
- [ ] Next: [Diffie-Hellman and ECDH](../04-public-key/diffie-hellman-and-ecdh.md).

## Sources and related notes

- `shadow(5)` and `crypt(5)` manual pages: <https://man7.org/linux/man-pages/man5/shadow.5.html>, <https://manpages.debian.org/bookworm/libcrypt-dev/crypt.5.en.html>
- yescrypt: <https://www.openwall.com/yescrypt/>
- John the Ripper: <https://www.openwall.com/john/>
- Troy Hunt on the 2016 LinkedIn data: <https://www.troyhunt.com/observations-and-thoughts-on-the-linkedin-data-breach/>
- Related: [Key derivation](key-derivation-functions.md), [Users and groups](../../user-and-group/README.md)
