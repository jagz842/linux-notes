# Cryptography and cybersecurity

[Home](../../README.md) · [All topics](../../docs/topics.md) · [Reading queue](../../docs/LATEST.md)

A learning path from "what does encryption actually do?" to post-quantum migration, cryptanalysis, and defending Linux systems. Work through the levels in order. Each level ends with a small project to do in a lab VM.

## Why this section exists

Cryptography is changing faster than it has in decades. Two pressures drive it:

- **Quantum computing.** A large enough quantum computer would break RSA, Diffie-Hellman, and elliptic-curve cryptography. NIST published the first post-quantum standards in August 2024, and agencies have set deadlines to retire the old algorithms during the 2030s.
- **AI-assisted research.** Frontier models speed up bug-hunting, fuzzing, and cryptanalysis research. So far that pressure lands mostly on *implementations and configurations*, not on the mathematics of well-designed ciphers. See [Post-quantum cryptography and the AI question](06-post-quantum/post-quantum-cryptography-and-ai.md).

Both point to the same skill: knowing which cryptography your systems use, why, and how to change it. That is what this path builds.

## How this section is organized

| Level | Folder index |
| --- | --- |
| 1 | [Foundations](01-foundations/README.md) |
| 2 | [Symmetric encryption](02-symmetric/README.md) |
| 3 | [Hashing, MACs, and passwords](03-hashing/README.md) |
| 4 | [Public-key cryptography](04-public-key/README.md) |
| 5 | [Protocols and PKI](05-protocols-pki/README.md) |
| 6 | [Post-quantum cryptography](06-post-quantum/README.md) |
| 7 | [Cryptanalysis and attacks](07-cryptanalysis/README.md) |
| 8 | [Defending Linux systems](08-defending-linux/README.md) |

- Notes for each level live in their own folder, such as `01-foundations/`. A folder appears when its first note is written.
- The roadmap below lists every planned topic. A plain-text item is not written yet; a link is a written note.
- Create a note with the helper, giving the level folder as the destination:

  ```bash
  python3 scripts/new_note.py cryptography/02-symmetric "AES and block cipher modes"
  ```

  The helper adds the note to **New notes** at the bottom of this page and to the reading queue. Then turn the matching roadmap item into a link.
- Existing notes in [Security](../security/), [SSH](../ssh/README.md), and [Networking](../networking/README.md) stay where they are and are linked from here.
- Run attack exercises only against systems you own or are authorized to test, such as lab VMs and CTF platforms.

## Roadmap

### Level 0: Prerequisites

| Skill | Where to study it |
| --- | --- |
| Shell, pipes, and scripting | [Shell and scripting](../shell/README.md) |
| Users, groups, and permissions | [Users and groups](../user-and-group/README.md), [Filesystems](../file-system/README.md) |
| IP, DNS, ports, and firewalls | [Networking](../networking/README.md) |
| Remote login and keys | [SSH](../ssh/README.md) |
| Reading logs | [systemd logs](../systemd/systemd-logs.md), [Monitoring](../monitoring/README.md) |
| Basic Python, for the exercises | Any introductory tutorial |

### Level 1: Foundations

- [How encryption works](01-foundations/how-encryption-works.md)
- [Security goals and threat modeling](01-foundations/security-goals-and-threat-modeling.md)
- [Randomness and entropy](01-foundations/randomness-and-entropy.md)
- [The math you need for cryptography](01-foundations/math-for-cryptography.md)
- [Classical ciphers and frequency analysis](01-foundations/classical-ciphers-and-frequency-analysis.md)

**Level project:** Break a Vigenère ciphertext with frequency analysis in Python, then explain why the same attack fails against AES.

### Level 2: Symmetric encryption

- [AES and block cipher modes](02-symmetric/aes-and-block-cipher-modes.md)
- [Stream ciphers and ChaCha20](02-symmetric/stream-ciphers-and-chacha20.md)
- [Authenticated encryption (AEAD)](02-symmetric/authenticated-encryption-aead.md)
- [File encryption with age and GnuPG](02-symmetric/file-encryption-with-age-and-gnupg.md)
- Disk encryption: see [LUKS encryption](../security/encryption/luks-encryption.md)

**Level project:** Encrypt a file with `openssl enc`, flip one byte, and show that it still decrypts. Repeat with `age` and show that it refuses.

### Level 3: Hashing, MACs, and passwords

- [Hash functions: SHA-2, SHA-3, and BLAKE2/3](03-hashing/hash-functions.md)
- File integrity with checksums: see [Checksums](../security/checksum/README.md)
- [Message authentication codes: HMAC](03-hashing/hmac-message-authentication.md)
- [Key derivation: PBKDF2, HKDF, scrypt, and Argon2](03-hashing/key-derivation-functions.md)
- [How Linux stores passwords](03-hashing/linux-password-storage.md)

**Level project:** Identify the hash algorithm of every account in a VM's `/etc/shadow`, then time a dictionary attack on a weak test password with John the Ripper.

### Level 4: Public-key cryptography

[Public-key notes index](04-public-key/README.md)

- [Diffie-Hellman and ECDH key exchange](04-public-key/diffie-hellman-and-ecdh.md)
- [RSA: keys, encryption, signatures, and padding](04-public-key/rsa.md)
- [Elliptic curves: P-256, X25519, and Ed25519](04-public-key/elliptic-curves.md)
- [Digital signatures and what they prove](04-public-key/digital-signatures.md)
- [GnuPG keys, signing, and the web of trust](04-public-key/gnupg-keys-and-web-of-trust.md)
- SSH keys: see [Add an SSH key](../ssh/add-ssh-key.md)

**Level project:** Do a Diffie-Hellman exchange by hand with small numbers in Python, then with `openssl genpkey` and `openssl pkeyutl -derive`.

### Level 5: Protocols and PKI

- [The TLS 1.3 handshake, step by step](05-protocols-pki/tls-1-3-handshake.md)
- Certificates: see [OpenSSL introduction](../security/encryption/1.openssl-introduction.md), [CSR](../security/encryption/CSR.md), [Common name](../security/encryption/common-name(cn).md), and [Subject Alternative Name](../security/encryption/Subject-Alternative-Name(SAN))
- Self-signed certificates and private CAs: see [Self-signed SSL certificate](../security/encryption/Self-Signed-SSL-Certificate.md)
- Automated certificates: see [ACME protocol](../security/encryption/ACME-Protocol.md), [Let's Encrypt](../security/encryption/lets-encrypt.md), and [Certbot](../security/encryption/certbot.md)
- [Mutual TLS (mTLS) between services](05-protocols-pki/mutual-tls.md)
- [The SSH transport protocol and host keys](05-protocols-pki/ssh-transport-and-host-keys.md)
- [WireGuard and the Noise protocol framework](05-protocols-pki/wireguard-and-noise.md)
- [DNSSEC](05-protocols-pki/dnssec.md)
- OpenSSL command reference: see [OpenSSL cheat sheet](../security/encryption/cheat-sheet-by-ChristianLempa.md)

**Level project:** Build a private CA, issue a server and a client certificate, and require mTLS on an nginx test site.

### Level 6: Post-quantum cryptography

- [Post-quantum cryptography and the AI question](06-post-quantum/post-quantum-cryptography-and-ai.md)
- [Quantum computing for administrators](06-post-quantum/quantum-computing-for-administrators.md)
- [ML-KEM (FIPS 203) and lattice-based key exchange](06-post-quantum/ml-kem-lattice-key-exchange.md)
- [ML-DSA, SLH-DSA, and post-quantum signatures](06-post-quantum/ml-dsa-slh-dsa-signatures.md)
- [Hybrid key exchange in TLS and SSH](06-post-quantum/hybrid-key-exchange-tls-ssh.md)
- [Cryptographic inventory and crypto-agility](06-post-quantum/cryptographic-inventory-and-agility.md)
- [Cryptographic Bill of Materials (CBOM) for compliance and operations](06-post-quantum/cryptographic-bill-of-materials-cbom.md)
- [PQC migration planning: NIST IR 8547 and CNSA 2.0](06-post-quantum/pqc-migration-planning.md)

**Level project:** Inventory every key, certificate, and protocol on a test server, then enable hybrid post-quantum key exchange for SSH and nginx and confirm it is negotiated.

### Level 7: Cryptanalysis and attacks

- [Brute force and key-space arithmetic](07-cryptanalysis/brute-force-and-key-space.md)
- [Side-channel attacks: timing, cache, and power](07-cryptanalysis/side-channel-attacks.md)
- [Padding oracles and chosen-ciphertext attacks](07-cryptanalysis/padding-oracles.md)
- [Hash collisions: from MD5 to SHAttered](07-cryptanalysis/hash-collisions-md5-to-shattered.md)
- [Case studies of implementation failures](07-cryptanalysis/implementation-failure-case-studies.md)
- [The Cryptopals challenges and CTF cryptography](07-cryptanalysis/cryptopals-and-ctf-cryptography.md)

**Level project:** Complete Cryptopals sets 1 and 2, including breaking ECB with byte-at-a-time decryption.

### Level 8: Defending Linux systems

- [Hardening a Linux server](08-defending-linux/hardening-a-linux-server.md). See also [SSH hardening](../ssh/ssh-hardening.md), [SELinux](../security/selinux/1.Introduction_selinux.md), and [Disable USB storage](../kernel/devices/disable-usb-storage-on-ubuntu.md)
- Patching: see [APT unattended updates](../packages/apt/unattended-updates.md)
- Host firewalls: see [firewalld](../networking/firewall/firewalld.md)
- Network scanning in your own lab: see [nmap](../networking/nmap.md)
- [Auditing with auditd and file integrity with AIDE](08-defending-linux/auditd-and-aide.md)
- Malware scanning: see [ClamAV](../security/clamav.md)
- [Secrets management: pass, SOPS, and HashiCorp Vault](08-defending-linux/secrets-management.md)
- [Vulnerability management: CVEs, CVSS, and security advisories](08-defending-linux/vulnerability-management.md)
- [Intrusion detection with Suricata and Wazuh](08-defending-linux/intrusion-detection-suricata-wazuh.md)
- [Incident response on Linux: triage, evidence, and recovery](08-defending-linux/incident-response-on-linux.md)
- [CIS Benchmarks and OpenSCAP](08-defending-linux/cis-benchmarks-and-openscap.md)

**Level project:** Harden a fresh VM against a CIS Benchmark with OpenSCAP, then attack it from a second VM and confirm the logs and alerts show what happened.

## Case studies

Every note opens with a real incident. These notes collect several at once:

- [Case studies of implementation failures](07-cryptanalysis/implementation-failure-case-studies.md): Debian OpenSSL, Heartbleed, ROCA, goto fail, CurveBall, KyberSlash, the xz backdoor, and more
- [Incident response on Linux](08-defending-linux/incident-response-on-linux.md): the Ebury SSH backdoor and how to respond to a compromise

## New notes

<!-- new-notes -->
- [Cryptographic Bill of Materials (CBOM) for compliance and operations](06-post-quantum/cryptographic-bill-of-materials-cbom.md)
- [CIS Benchmarks and OpenSCAP](08-defending-linux/cis-benchmarks-and-openscap.md)
- [Incident response on Linux: triage, evidence, and recovery](08-defending-linux/incident-response-on-linux.md)
- [Intrusion detection with Suricata and Wazuh](08-defending-linux/intrusion-detection-suricata-wazuh.md)
- [Vulnerability management: CVEs, CVSS, and security advisories](08-defending-linux/vulnerability-management.md)
- [Secrets management: pass, SOPS, and HashiCorp Vault](08-defending-linux/secrets-management.md)
- [Auditing with auditd and file integrity with AIDE](08-defending-linux/auditd-and-aide.md)
- [Hardening a Linux server](08-defending-linux/hardening-a-linux-server.md)
- [The Cryptopals challenges and CTF cryptography](07-cryptanalysis/cryptopals-and-ctf-cryptography.md)
- [Case studies of implementation failures](07-cryptanalysis/implementation-failure-case-studies.md)
- [Hash collisions: from MD5 to SHAttered](07-cryptanalysis/hash-collisions-md5-to-shattered.md)
- [Padding oracles and chosen-ciphertext attacks](07-cryptanalysis/padding-oracles.md)
- [Side-channel attacks: timing, cache, and power](07-cryptanalysis/side-channel-attacks.md)
- [Brute force and key-space arithmetic](07-cryptanalysis/brute-force-and-key-space.md)
- [PQC migration planning: NIST IR 8547 and CNSA 2.0](06-post-quantum/pqc-migration-planning.md)
- [Cryptographic inventory and crypto-agility](06-post-quantum/cryptographic-inventory-and-agility.md)
- [Hybrid key exchange in TLS and SSH](06-post-quantum/hybrid-key-exchange-tls-ssh.md)
- [ML-DSA, SLH-DSA, and post-quantum signatures](06-post-quantum/ml-dsa-slh-dsa-signatures.md)
- [ML-KEM (FIPS 203) and lattice-based key exchange](06-post-quantum/ml-kem-lattice-key-exchange.md)
- [Quantum computing for administrators](06-post-quantum/quantum-computing-for-administrators.md)
- [DNSSEC](05-protocols-pki/dnssec.md)
- [WireGuard and the Noise protocol framework](05-protocols-pki/wireguard-and-noise.md)
- [The SSH transport protocol and host keys](05-protocols-pki/ssh-transport-and-host-keys.md)
- [Mutual TLS (mTLS) between services](05-protocols-pki/mutual-tls.md)
- [The TLS 1.3 handshake, step by step](05-protocols-pki/tls-1-3-handshake.md)
- [GnuPG keys, signing, and the web of trust](04-public-key/gnupg-keys-and-web-of-trust.md)
- [Digital signatures and what they prove](04-public-key/digital-signatures.md)
- [Elliptic curves: P-256, X25519, and Ed25519](04-public-key/elliptic-curves.md)
- [RSA: keys, encryption, signatures, and padding](04-public-key/rsa.md)
- [Diffie-Hellman and ECDH key exchange](04-public-key/diffie-hellman-and-ecdh.md)
- [How Linux stores passwords](03-hashing/linux-password-storage.md)
- [Key derivation: PBKDF2, HKDF, scrypt, and Argon2](03-hashing/key-derivation-functions.md)
- [Message authentication codes: HMAC](03-hashing/hmac-message-authentication.md)
- [Hash functions: SHA-2, SHA-3, and BLAKE2/3](03-hashing/hash-functions.md)
- [File encryption with age and GnuPG](02-symmetric/file-encryption-with-age-and-gnupg.md)
- [Authenticated encryption (AEAD)](02-symmetric/authenticated-encryption-aead.md)
- [Stream ciphers and ChaCha20](02-symmetric/stream-ciphers-and-chacha20.md)
- [AES and block cipher modes](02-symmetric/aes-and-block-cipher-modes.md)
- [Classical ciphers and frequency analysis](01-foundations/classical-ciphers-and-frequency-analysis.md)
- [The math you need for cryptography](01-foundations/math-for-cryptography.md)
- [Randomness and entropy](01-foundations/randomness-and-entropy.md)
- [Security goals and threat modeling](01-foundations/security-goals-and-threat-modeling.md)
- [Post-quantum cryptography and the AI question](06-post-quantum/post-quantum-cryptography-and-ai.md)
- [How encryption works](01-foundations/how-encryption-works.md)
