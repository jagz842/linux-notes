# Cryptographic inventory and crypto-agility

Added: 2026-12-18
Topic: cryptography/06-post-quantum
Status: to-review

[Cryptography roadmap](../README.md)

## The SHA-1 migration took a decade

In 2005, researchers showed that SHA-1 collisions were far easier than expected. NIST told US agencies to stop using it for signatures by 2010. Browsers and CAs agreed to stop issuing SHA-1 certificates by 2016. When Google and CWI produced an actual collision, SHAttered, in February 2017, SHA-1 was still used for Git, for old certificates inside corporate networks, for code signing, and in payment terminals. Some of those uses lasted years longer.

The slow part was never choosing SHA-256. It was finding every place SHA-1 was used, including firmware, appliances, scripts, and vendor products, and then changing systems that had never been designed to change. Post-quantum migration is the same problem at larger scale, which is why US federal guidance (OMB M-23-02) starts by requiring agencies to **inventory** their quantum-vulnerable cryptography.

## What I learned

### What an inventory records

| Field | Example |
| --- | --- |
| System and owner | `billing-api-01`, payments team |
| Component | nginx TLS, SSH host key, LUKS volume, backup encryption, JWT signing, VPN |
| Algorithm and size | ECDSA P-256 certificate; X25519 key exchange; RSA-2048 JWT key |
| Library and version | OpenSSL 3.0.13, OpenSSH 9.6p1, Java 17 |
| Data protected and its lifetime | Card data, 7 years |
| Quantum exposure | Key exchange: harvest-now risk. Signature: future forgery risk |
| Can it change by configuration? | Yes (nginx groups) / No (vendor firmware) |
| Replacement plan and date | Hybrid key exchange after OpenSSL 3.5 upgrade, Q2 |

Some organizations publish this as a **CBOM** (cryptographic bill of materials). CycloneDX 1.6 has a CBOM format.

### Where cryptography hides

| Place | How to find it |
| --- | --- |
| TLS endpoints | `ss -tln`, then `openssl s_client` or `nmap --script ssl-enum-ciphers` |
| SSH | `sshd -T`, host keys, `authorized_keys` key types |
| Certificates and keys on disk | `find / -name '*.pem' -o -name '*.crt' -o -name '*.key'` |
| Application code | Search for `RSA`, `ECDSA`, `secp256`, `AES`, `SHA1`, `MD5` in source and configuration |
| Libraries in containers and binaries | SBOM tools (`syft`), `ldd`, package lists |
| Hardware and appliances | Vendor documentation; ask vendors directly |
| Tokens and signed data | JWT `alg` headers, SAML signing certificates, signed packages and firmware |

### Crypto-agility

**Crypto-agility** is the ability to change algorithms without redesigning systems.

| Agile | Not agile |
| --- | --- |
| Algorithms chosen in configuration files | Algorithm names hard-coded in source |
| System-wide crypto policies (`update-crypto-policies` on RHEL and Fedora) | Each application configured by hand |
| Protocols with negotiation and version fields | Fixed formats with no version |
| Short-lived certificates issued automatically | Ten-year certificates installed by hand |
| Using a maintained library's high-level API | Custom cryptographic code |

Agility has a cost: negotiation can be abused for downgrade attacks. WireGuard deliberately avoids it and versions the whole protocol instead. Agility is about being able to change, not offering every option at once.

## Why it matters

- You can't migrate what you haven't found. The inventory is the first deliverable of every PQC program.
- It surfaces non-quantum problems too: expiring certificates, RSA-1024 keys, SHA-1 signatures, and unpatched libraries.
- Rapid change is a defense against AI-accelerated vulnerability discovery as well as against quantum computers.

## Example or commands

[`crypto-inventory.sh`](crypto-inventory.sh) is a read-only script that prints a Markdown inventory of one host: library versions, post-quantum support, SSH host keys, certificates under `/etc` outside the system trust store, and listening ports. Run as root for `sshd -T` output.

```bash
bash notes/cryptography/06-post-quantum/crypto-inventory.sh > inventory-$(hostname).md
```

Output on Ubuntu 24.04.5 LTS (host name and addresses shortened):

```text
## Post-quantum support
- SSH client PQ key exchange: sntrup761x25519-sha512@openssh.com
- OpenSSL PQ KEMs: none

## SSH host keys
- 256 SHA256:k/PsPa... root@host (ECDSA)
- 256 SHA256:vvxQff... root@host (ED25519)
- 3072 SHA256:E+rG+y... root@host (RSA)

## Certificates outside the system trust store
- /etc/pki/fwupd/LVFS-CA.pem | rsaEncryption 3072-bit | expires Aug  1 00:00:00 2047 GMT | CN = LVFS CA, ...
- /etc/pki/fwupd/LVFS-CA-2025PQ.pem | 2.16.840.1.101.3.4.3.19  | expires Jan 16 00:00:00 2060 GMT | ... CN = LVFS CA 2025PQ
```

| Finding | Interpretation |
| --- | --- |
| `OpenSSL PQ KEMs: none` | TLS services on this host can't offer hybrid key exchange until OpenSSL is 3.5+ |
| Three host keys, all classical | Expected today; wait for PQ host keys in OpenSSH |
| A certificate with a raw OID | A post-quantum (ML-DSA-87) key that OpenSSL 3.0 can't name. See [ML-DSA and SLH-DSA](ml-dsa-slh-dsa-signatures.md) |

### System-wide policies on RHEL, Fedora, and derivatives

```bash
update-crypto-policies --show                    # DEFAULT, LEGACY, FUTURE, FIPS
sudo update-crypto-policies --set DEFAULT:TEST-PQ   # PQ subpolicy on recent Fedora; name varies by release
```

## Verification

`crypto-inventory.sh` was run on 2026-12-18 on Ubuntu 24.04.5 LTS as a normal user, producing the output above. The `update-crypto-policies` commands are for RHEL-family systems and were not run; check the PQ subpolicy name with `ls /usr/share/crypto-policies/policies/modules/` on your release.

## Gotchas and follow-up

- The script finds certificates only under `/etc`. Applications often keep keys in `/opt`, home directories, Java keystores (`keytool -list`), or secrets managers.
- An inventory goes stale. Re-run it from configuration management and diff the results.
- [ ] Run the script across your lab hosts and merge the results into one table.
- [ ] Next: [PQC migration planning](pqc-migration-planning.md).

## Sources and related notes

- OMB M-23-02, *Migrating to Post-Quantum Cryptography*: <https://www.whitehouse.gov/wp-content/uploads/2022/11/M-23-02-M-Memo-on-Migrating-to-Post-Quantum-Cryptography.pdf>
- CISA, NSA, and NIST, *Quantum-Readiness: Migration to Post-Quantum Cryptography* (2023): <https://www.cisa.gov/resources-tools/resources/quantum-readiness-migration-post-quantum-cryptography>
- CycloneDX CBOM: <https://cyclonedx.org/capabilities/cbom/>
- SHAttered: <https://shattered.io/>
- Related: [Cryptographic Bill of Materials (CBOM) for compliance and operations](cryptographic-bill-of-materials-cbom.md), [Post-quantum cryptography and the AI question](post-quantum-cryptography-and-ai.md), [Hash collisions](../07-cryptanalysis/hash-collisions-md5-to-shattered.md)
