# Cryptographic Bill of Materials (CBOM) for compliance and operations

Added: 2026-12-30
Topic: cryptography/06-post-quantum
Status: to-review

[Cryptography roadmap](../README.md) · [Cryptographic inventory and crypto-agility](cryptographic-inventory-and-agility.md)

## An audit questionnaire that nobody can answer in one afternoon

A payment or SaaS operator preparing for a SOC 2 Type II, ISO 27001, or sponsor-bank security review receives a standard set of questions: *Which ciphers protect PII at rest? Which keys can rotate without downtime? Are any services bypassing TLS verification? Where is RSA-2048 or SHA-1 still used? What is your post-quantum migration posture?*

Most teams can answer for their public HTTPS load balancer in five minutes, then spend weeks hunting through dozens of repositories, mobile apps, internal CAs, VPN tunnels, cron backup scripts, and legacy microservices. A **Cryptographic Bill of Materials (CBOM)** solves this by maintaining one living inventory of every cryptographic asset across both source code and infrastructure—without ever storing secret material inside the document.

## What I learned

### What a CBOM is (and how it differs from an SBOM)

An SBOM lists software packages and versions. A **CBOM** lists every cryptographic primitive, certificate, protocol, and key-lifecycle boundary those systems rely on. CycloneDX 1.6 defines four core CBOM asset types:

| Asset type | What it captures | Examples |
| --- | --- | --- |
| `algorithm` | Cipher, mode, key size, padding, hash, KDF, signature scheme | `AES-256-GCM`, `ECDH-P256`, `HKDF-SHA-256`, `Ed25519`, `bcrypt` (cost 12) |
| `certificate` | X.509 issuer, subject, SANs, key type, signature algorithm, expiry | Internal CA root (RSA-3072), leaf server cert (ECDSA P-256, 90-day ACME) |
| `protocol` | Transport/handshake versions, cipher suites, key-exchange groups | TLS 1.3 (`X25519MLKEM768`), WireGuard (`Noise_IKpsk2`), SSH (`ssh-ed25519`) |
| `related-crypto-material` | Keys, tokens, secrets, storage medium, rotation state (metadata only—never secret values) | DB field-encryption key ring in `.env`, Android Keystore TEE key, DKIM selector |

Minimal CycloneDX 1.6 CBOM snippet for a single AEAD component:

```json
{
  "bomFormat": "CycloneDX",
  "specVersion": "1.6",
  "components": [
    {
      "type": "cryptographic-asset",
      "name": "AES-256-GCM",
      "cryptoProperties": {
        "assetType": "algorithm",
        "algorithmProperties": {
          "primitive": "ae",
          "parameterSetIdentifier": "256",
          "mode": "gcm",
          "cryptoFunctions": ["encrypt", "decrypt", "tag"]
        }
      }
    }
  ]
}
```

In day-to-day DevOps and sysadmin work, maintaining a **human-readable Markdown CBOM** alongside machine-generated CycloneDX JSON is usually the most practical setup: scanners catch library dependencies and certificates, while the Markdown registry captures key-rotation readiness, deployment status, feature flags, and compliance gaps.

### Compliance framework crosswalk

A well-structured CBOM maps directly to the cryptographic clauses of common frameworks:

| Framework | Controls covered by a CBOM | What auditors look for |
| --- | --- | --- |
| **SOC 2 (TSC)** | CC6.1 (logical access), CC6.6 (boundary protection), CC6.7 (transmission security) | Approved TLS versions, encrypted sensitive fields at rest, secret handling, key rotation evidence |
| **ISO/IEC 27001:2022** | A.8.24 (use of cryptography), A.8.20 (network security), A.5.17 (authentication info) | Documented cryptographic policy, full asset inventory, key lifecycle management, no hardcoded keys |
| **NIST SP 800-57 / 800-131A** | Key management & algorithm transitions | Key lengths (≥128-bit symmetric, ≥256-bit HMAC-SHA256 keys, ≥2048-bit RSA), key separation, deprecation of SHA-1/PKCS#1 v1.5/CBC-without-MAC |
| **PCI-DSS v4.0** | Req 3 (protect stored account data), Req 4 (strong cryptography in transit) | Authenticated encryption, no plaintext secrets in repos/logs/swap, documented key-custody & rotation procedures |
| **NIST PQC / CNSA 2.0** | FIPS 203 (ML-KEM), FIPS 204 (ML-DSA), FIPS 205 (SLH-DSA) | Harvest-now-decrypt-later inventory, algorithm agility tags, hybrid key exchange (`X25519MLKEM768`) rollout |

### The five layers every org-wide CBOM should audit

When auditing multiple repositories and Linux hosts, group findings into five layers so nothing falls between application developers and systems administrators:

| Layer | What to inspect | Typical blind spots |
| --- | --- | --- |
| **1. Data in transit** | Edge TLS, internal private CAs, mTLS, VPNs (WireGuard/OpenVPN), SSH, custom app-layer encrypted channels | Internal HTTP hops, `rejectUnauthorized: false` / `verify=False`, CA-generated leaf private keys escrowed on disk, missing SSH `known_hosts` verification |
| **2. Data at rest** | DB column/model encryption, envelope-encrypted file stores, mobile Keystore/TEE/StrongBox, browser storage, host swap, offsite backups | Plaintext embedded DBs (SQLite/bbolt/LevelDB), unencrypted swap holding upload buffers, `localStorage` bearer tokens, legacy `zip --encrypt` backups |
| **3. Auth, signing & hashing** | JWT (`RS256` vs `HS256`), OAuth/Bearer tokens, TOTP, password KDFs, webhook HMACs, DKIM, service-to-service signatures | Short HS256 secrets (<256 bits), missing JWT `alg` pinning, non-constant-time `==`/`!=` token compares, unauthenticated internal APIs |
| **4. Key management & rotation** | Env vars, HSM/KMS/Keystore aliases, key rings (`previous_keys` / `kid`), memory zeroization, backup custody | Single static encryption keys that break decryption on rotation, one master key reused for both encryption and HMAC, committed `.env` or SSH private keys |
| **5. Post-quantum readiness** | Public-key exchange, long-lived encrypted data, firmware/app-pinned signing keys | Hardcoded algorithm names without version/alg prefixes, clients that cannot negotiate hybrid TLS (`X25519MLKEM768`) |

## Reusable Markdown CBOM templates

Copy these three tables into an internal security repository (never commit secret values—only algorithms, key IDs/fingerprints, env var names, and paths).

### 1. Master CBOM matrix

| Component / Repo | Use Case | Algorithm & Parameters | Library / Runtime | Key Storage & Rotation | Status |
| --- | --- | --- | --- | --- | --- |
| `api-backend` | DB sensitive PII fields | AES-256-GCM (96-bit IV, 128-bit tag, AAD) | OpenSSL / Framework Encrypter | Key ring (`ENC_KEYS`, `ENC_KEY_CURRENT`) | Active |
| `api-backend` | Service-to-service JWTs | RS256 (RSA-3072, JWKS `kid`, TTL ≤1h) | Standard JWT library | Private key in secrets manager; JWKS rotation | Active |
| `mobile-app` ↔ `edge-api` | App-layer token channel | ECDH P-256 + HKDF-SHA-256 + AES-256-GCM | OS Keystore TEE/StrongBox + Go stdlib | Hardware-backed key (API 31+); wrapped fallback (API 30) | Active |
| `internal-ca` | Service TLS leaves | ECDSA P-256 / RSA-3072, SHA-256, 90–365d | OpenSSL / step-ca | CSR-only issuance; offline root CA | Active |
| `vpn-mesh` | Site-to-site admin & backend tunnel | WireGuard (`Noise_IKpsk2`, ChaCha20-Poly1305) | Linux kernel WireGuard | Host-only `/etc/wireguard/*.conf` (`0600`) | Active |
| `backup-pipeline` | Offsite DB & key archives | `age` (X25519 + ChaCha20-Poly1305) | `age` CLI | Public key on source host; private key offline | Active |

### 2. Key management and rotation ledger

| Key / Material | Location / Env Var | Rotation Supported? | Backup Custody | Impact of Rotation |
| --- | --- | --- | --- | --- |
| App field-encryption ring | `ENC_KEYS` / `ENC_KEY_CURRENT` | Yes (key-ID prefix) | Secrets manager + encrypted offline copy | Zero downtime; re-encrypt existing rows via batch job |
| Webhook signing secret | `WEBHOOK_SIGNING_SECRET` | Yes (dual-secret window) | Secrets manager | Verify against current + previous during cutover |
| Mobile-pinned signing key | Server `.env` + app build var | Partial (requires app release) | Offline encrypted backup | Old app versions reject signatures until updated |
| Internal root CA key | Offline CA host (`0400`) | Manual trust-store rollover | Encrypted cold storage | Re-issue leaf certs and update client trust bundles |
| Offsite backup decryption key | Offline admin vault | Yes (add new recipient) | Split offline copies | Re-encrypt future archives immediately; keep old key for restore window |

### 3. Compliance gap register

Track audit findings by severity so remediation work turns directly into tickets and PRs:

| Severity | Common real-world findings to check for | Standard remediation |
| --- | --- | --- |
| **Critical** | Private keys or `.env` files committed in git; unauthenticated internal payout/control APIs; hardcoded credentials in source | Rotate exposed secrets immediately, purge from repo/history, enable CI secret scanning (`gitleaks`), enforce auth middleware |
| **High** | Outbound TLS verification disabled (`rejectUnauthorized: false`, `verify=False`); HS256 JWT secrets <256 bits; legacy RSA PKCS#1 v1.5; plaintext secrets in embedded DBs or unencrypted swap; long-lived bearer tokens in `localStorage`; unencrypted offsite backups | Pin CA / restore TLS verification, require ≥256-bit secrets + `alg` pinning, migrate to AEAD + ECDH/hybrid KEM, move browser tokens to `HttpOnly; SameSite=Strict` BFF cookies, encrypt backups with `age`/GPG |
| **Medium** | Single static encryption keys without a rotation ring; same master key reused for encryption and HMAC; missing AAD on GCM ciphertexts; non-constant-time `==`/`!=` secret checks; opt-in encryption defaulting to off | Add key-ID version prefixes and previous-key arrays, derive purpose-specific keys via HKDF, bind record/filename AAD, use `timingSafeEqual`/`hmac.compare_digest`/`subtle.ConstantTimeCompare`, fail closed when key env vars are unset |
| **Low** | Legacy CBC mode on VPNs or internal tools; non-auth `md5`/`sha1` helper hashes; missing zeroization of transient secret buffers; overly broad file permissions (`umask` instead of `0600`) | Upgrade VPN ciphers to AEAD (`AES-256-GCM` / `ChaCha20-Poly1305`), standardize on SHA-256, zero sensitive byte slices, enforce `0600`/`0700` on key files |

## Commands for building a code + host CBOM

### Quick read-only code grep patterns across repositories

```bash
# Find TLS verification bypasses
rg -n "rejectUnauthorized:\s*false|verify\s*=\s*False|InsecureSkipVerify|withoutVerifying|ignore-certificate-errors" .

# Find legacy or risky primitives (RSA PKCS#1 v1.5, ECB/CFB, MD5, SHA-1, weak random)
rg -n "EncryptPKCS1v15|PKCS1Padding|AES/ECB|NewCFBEncrypter|md5\(|sha1\(|random\.choices\(" .

# Find JWT, signing, encryption, and key-loading entry points
rg -n "SigningMethod|jsonwebtoken|firebase/php-jwt|PyJWT|createCipheriv|openssl_encrypt|MultiFernet|sodium_crypto_|crypto/ecdh|crypto/hkdf|AndroidKeyStore" .

# Spot potential non-constant-time secret comparisons
rg -n "(token|secret|api_key|auth_key)\s*(==|!=|!==)" .
```

### Host and dependency discovery

```bash
# Inventory one Linux host (TLS/SSH/certs/PQC support)
bash notes/cryptography/06-post-quantum/crypto-inventory.sh > cbom-$(hostname).md

# Inspect a certificate's key type, size, signature algorithm, SANs, and expiry
openssl x509 -in /path/to/cert.pem -noout -subject -issuer -dates -text | grep -E "Public-Key|Signature Algorithm|DNS:|IP Address|Not After"

# Scan a git repository for accidentally committed keys and secrets
gitleaks detect --source . --no-banner
```

### Keeping a CBOM from going stale

1. **Tie updates to PR review:** Add a checklist item in the repository guide requiring a CBOM update whenever a PR touches ciphers, key storage, TLS trust stores, JWT/token formats, or rotation config.
2. **Never store secret values in the CBOM:** Record only env var names, file paths, key IDs, and public SHA-256 fingerprints so the inventory itself can be reviewed safely by engineers and auditors.
3. **Schedule quarterly checks:** Verify certificate expiry dates (<90 days remaining), confirm key rotation rings have been exercised, and re-run automated scanners against active branches.

## Verification

- The `rg`, `openssl x509`, and `gitleaks` commands are standard read-only inspection commands; verify flag compatibility against your installed versions (`rg --version`, `openssl version`, `gitleaks version`) before adding them to CI.
- The CycloneDX 1.6 JSON schema fields (`bomFormat`, `specVersion`, `type: "cryptographic-asset"`, `cryptoProperties.assetType`, `algorithmProperties`) match the published CycloneDX 1.6 CBOM specification.

## Gotchas and follow-up

- **A CBOM is not a secret vault.** Including a single private key, symmetric key, or live API token turns a compliance document into a high-value breach target.
- **Code inspection alone misses runtime state.** Always pair repository audits with host checks (nginx TLS configs, mounted container certs, active `.env` switches, swap encryption, and backup cron jobs).
- **Feature-flagged crypto isn't live protection.** Mark gated-off stores and unmerged PRs explicitly (`Gated Off` / `PR Pending`) so auditors and operators do not confuse merged code with deployed controls.
- [ ] Run the grep audit patterns against a sample multi-service lab repository and populate the three CBOM tables.
- [ ] Next: [PQC migration planning](pqc-migration-planning.md).

## Sources and related notes

- CycloneDX 1.6 CBOM specification and examples: <https://cyclonedx.org/capabilities/cbom/>
- NIST SP 800-57 Part 1 Rev. 5, *Recommendation for Key Management*: <https://csrc.nist.gov/pubs/sp/800/57/pt1/r5/final>
- NIST SP 800-131A Rev. 2, *Transitioning the Use of Cryptographic Algorithms and Key Lengths*: <https://csrc.nist.gov/pubs/sp/800/131/a/r2/final>
- OWASP Cryptographic Failures (A02) & Key Management Cheat Sheet: <https://cheatsheetseries.owasp.org/cheatsheets/Key_Management_Cheat_Sheet.html>
- Related: [Cryptographic inventory and crypto-agility](cryptographic-inventory-and-agility.md), [PQC migration planning](pqc-migration-planning.md), [Secrets management](../08-defending-linux/secrets-management.md), [CIS Benchmarks and OpenSCAP](../08-defending-linux/cis-benchmarks-and-openscap.md)
