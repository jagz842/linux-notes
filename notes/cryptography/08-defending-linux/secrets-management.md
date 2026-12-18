# Secrets management: pass, SOPS, and HashiCorp Vault

Added: 2026-12-18
Topic: cryptography/08-defending-linux
Status: to-review

[Cryptography roadmap](../README.md)

## The key in the repository

In late 2016, attackers found AWS access credentials in a private GitHub repository used by Uber engineers. With them they downloaded data on 57 million riders and drivers from Uber's cloud storage. Uber paid the attackers $100,000 through its bug bounty program and didn't disclose the breach for a year. In 2022, its former chief security officer was convicted for his part in concealing it.

The encryption on Uber's storage was never touched. The key that unlocked it was sitting in source code. Secrets in repositories, configuration files, environment variables, and chat messages are among the most common causes of cloud breaches, and GitHub's own secret scanning detects millions of leaked credentials on its platform every year.

## What I learned

A **secret** is anything that grants access: passwords, API keys, private keys, database credentials, tokens. Secrets management is about storing them encrypted, giving each one only to what needs it, rotating them, and knowing who used them.

### Where secrets leak

| Place | How it leaks | Better option |
| --- | --- | --- |
| Source code and Git history | Committed once, stays in history forever | Secrets manager; pre-commit scanning |
| Command-line arguments | Visible in `ps` and shell history to other users | Read from a file or prompt |
| Environment variables | Readable in `/proc/<pid>/environ` by the same user and root; inherited by child processes; dumped in crash reports | File with tight permissions, or `systemd` credentials |
| Configuration files | World-readable permissions; copied to backups and tickets | Mode `600`; encrypted with SOPS |
| CI logs | Printed by debug output | Masked CI variables; short-lived tokens |
| Container images | Baked into layers | Mount at runtime |

### Tools by scale

| Tool | Scale | How it protects secrets | Good for |
| --- | --- | --- | --- |
| `pass` | One person or small team | Each secret a GPG-encrypted file, optionally in Git | Personal admin passwords |
| SOPS (with `age` or GPG, or a cloud KMS) | Team, GitOps | Encrypts *values* in YAML, JSON, or `.env` files, leaving keys readable for review | Secrets stored alongside configuration in Git |
| `systemd` credentials (`LoadCredential`, `systemd-creds`) | One host | Encrypted with a host key or TPM; exposed only to the service at runtime | Service passwords on a single server |
| HashiCorp Vault / OpenBao | Organization | Central encrypted store, access policies, audit log, **dynamic secrets** (credentials created per request and expired automatically) | Many services and teams |
| Cloud secret managers (AWS, GCP, Azure) | Cloud workloads | Managed store integrated with cloud identity | Workloads already in that cloud |

**Dynamic, short-lived credentials** are the strongest pattern: a database password that exists for one hour can't be leaked usefully a week later.

## Why it matters

- Stolen credentials make encryption irrelevant. Protecting keys is part of cryptography.
- Rotation is only practical when secrets live in one managed place.
- Leaked secrets must be **revoked**, not just deleted from the repository. Git history and forks keep them.

## Example or commands

### See how environment variables leak

Tested on Ubuntu 24.04.5 LTS:

```bash
DB_PASSWORD=hunter2 sleep 30 &
tr '\0' '\n' < /proc/$!/environ | grep DB_
```

```text
DB_PASSWORD=hunter2
```

Any process running as the same user, and root, can read it. Command-line arguments are worse: `ps aux` shows them to every user.

### pass

```bash
sudo apt install pass
pass init <GPG-KEY-FINGERPRINT>
pass insert servers/db01/root
pass show servers/db01/root
pass git init                                  # Version the encrypted store
```

### SOPS with age

```bash
age-keygen -o ~/.config/sops/age/keys.txt     # Note the age1... public key
cat > .sops.yaml <<'EOF'
creation_rules:
  - path_regex: secrets/.*\.yaml$
    age: age1examplepublickey...
EOF
sops secrets/db.yaml                           # Opens an editor; values are encrypted on save
sops -d secrets/db.yaml                        # Decrypt to stdout
```

### systemd credentials for a service

```bash
echo -n 'S3cure!' | sudo systemd-creds encrypt --name=db-pass - /etc/credstore.encrypted/db-pass
```

```ini
# In the service unit
[Service]
LoadCredentialEncrypted=db-pass:/etc/credstore.encrypted/db-pass
# The service reads it from $CREDENTIALS_DIRECTORY/db-pass, visible only to that service
```

### Find secrets before they're committed

```bash
gitleaks detect --source . --verbose          # Scan a repository and its history
gitleaks protect --staged                     # As a pre-commit hook
```

## Verification

The `/proc/<pid>/environ` demonstration was run on 2026-12-18. `pass`, SOPS, `age`, and `gitleaks` aren't installed here. `systemd-creds encrypt` without root failed on systemd 255 (the `--user` option arrived in a later version), so the `systemd` example needs root and was not run.

## Gotchas and follow-up

- `.gitignore` doesn't remove a file that was already committed. Rotate the secret, then clean history if needed.
- A secrets manager concentrates risk. Protect its unseal keys and admin access with MFA and hardware where possible.
- [ ] Move one real service's password into `systemd` credentials or SOPS, and delete the plaintext copy.
- [ ] Next: [Vulnerability management](vulnerability-management.md).

## Sources and related notes

- US Federal Trade Commission, Uber settlement over the 2016 breach (2018): <https://www.ftc.gov/news-events/news/press-releases/2018/04/uber-agrees-expanded-settlement-ftc-related-privacy-security-claims>
- SOPS: <https://github.com/getsops/sops>
- systemd credentials: <https://systemd.io/CREDENTIALS/>
- gitleaks: <https://github.com/gitleaks/gitleaks>
- Related: [File encryption with age and GnuPG](../02-symmetric/file-encryption-with-age-and-gnupg.md), [GnuPG keys](../04-public-key/gnupg-keys-and-web-of-trust.md)
