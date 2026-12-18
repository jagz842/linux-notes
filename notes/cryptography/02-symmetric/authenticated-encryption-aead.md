# Authenticated encryption (AEAD)

Added: 2026-12-18
Topic: cryptography/02-symmetric
Status: to-review

[Cryptography roadmap](../README.md)

## 184 servers repeating themselves

In 2016, Hanno Böck and colleagues scanned the internet for HTTPS servers using AES-GCM and looked for a specific mistake: the same nonce used twice with the same key. They found 184 servers doing it, including sites belonging to Visa and a large German stock exchange, and around 70,000 more using random nonces with some risk of collision. Several were caused by network appliances that reset or reused their nonce counter.

With a repeated GCM nonce, an attacker can decrypt traffic by XORing ciphertexts and, worse, recover the authentication key and forge messages that the server accepts as genuine. The paper's title summed up the attacker's position: *Nonce-Disrespecting Adversaries*. One year later, the KRACK attack on WPA2 Wi-Fi showed the same class of failure, forcing clients to reinstall keys and reuse nonces.

## What I learned

**Authenticated encryption with associated data (AEAD)** does three things in one operation:

1. Encrypts the plaintext (confidentiality).
2. Produces a **tag**, usually 16 bytes, over the ciphertext (integrity and authenticity).
3. Also authenticates **associated data (AD)** that is sent in the clear but must not be changed, such as packet headers, a record number, or a file name.

Decryption checks the tag first. If anything was changed, it returns an error and **no plaintext**.

```text
encrypt(key, nonce, plaintext, associated_data) -> ciphertext || tag
decrypt(key, nonce, ciphertext || tag, associated_data) -> plaintext, or FAIL
```

### Why not encrypt and add a MAC yourself?

| Construction | Used by | Safe? |
| --- | --- | --- |
| Encrypt-then-MAC | IPsec, SSH `-etm` MACs | Yes, if done exactly right |
| MAC-then-encrypt | TLS up to 1.2 with CBC | Led to padding-oracle attacks (Lucky 13, POODLE) |
| Encrypt-and-MAC | Original SSH | Can leak information about the plaintext |
| AEAD | TLS 1.3, WireGuard, modern SSH, `age`, QUIC | Yes. The combination is designed and proven together |

TLS 1.3 removed every non-AEAD cipher suite. That alone eliminated a decade of attacks.

### The common AEADs

| AEAD | Nonce | Tag | Notes |
| --- | --- | --- | --- |
| AES-128-GCM / AES-256-GCM | 96 bits, must be unique | 128 bits | Fastest with AES-NI. Catastrophic on nonce reuse |
| ChaCha20-Poly1305 | 96 bits, must be unique | 128 bits | Constant-time in software. Also catastrophic on nonce reuse |
| XChaCha20-Poly1305 | 192 bits, random is fine | 128 bits | Safer for random nonces. Default in libsodium |
| AES-GCM-SIV | 96 bits | 128 bits | **Misuse-resistant**: nonce reuse only reveals whether two messages are identical |
| AES-256-OCB | 96–120 bits | 128 bits | Used by GnuPG 2.3+ for AEAD packets |

### Nonce strategies

| Strategy | How | Risk |
| --- | --- | --- |
| Counter | Increment per message, store the last value | Reset after crash, restore, or VM snapshot repeats nonces |
| Random 96-bit | `os.urandom(12)` per message | Collisions become likely after about 2³² messages per key. Rotate keys earlier |
| Random 192-bit (XChaCha) | `os.urandom(24)` | Negligible collision risk |
| Protocol-derived | TLS and WireGuard derive nonces from record or packet counters | Safe when the protocol manages it. Prefer protocols over custom designs |

## Why it matters

- If you encrypt anything in your own scripts or programs, use an AEAD from a well-known library. Never use bare CBC or CTR.
- A failed tag check is a security event in production. Log it rather than retrying silently.
- Associated data binds context. Encrypting a record with its record ID as AD prevents an attacker from swapping two valid ciphertexts between rows.

## Example or commands

Tested with Python 3.12 and `python3-cryptography` 41.0.7 on Ubuntu 24.04.5 LTS.

```python
import os
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from cryptography.exceptions import InvalidTag

key = AESGCM.generate_key(bit_length=256)
aead, nonce = AESGCM(key), os.urandom(12)

ct = aead.encrypt(nonce, b"transfer 100 to alice", b"invoice-42")
print(len(ct))                                       # 37 = 21 bytes of data + 16-byte tag
print(aead.decrypt(nonce, ct, b"invoice-42"))        # b'transfer 100 to alice'

tampered = bytearray(ct); tampered[0] ^= 1
for c, ad in [(bytes(tampered), b"invoice-42"), (ct, b"invoice-43")]:
    try:
        aead.decrypt(nonce, c, ad)
    except InvalidTag:
        print("InvalidTag")                          # Printed for both: changed data, changed AD
```

| Test | Result |
| --- | --- |
| Correct key, nonce, ciphertext, and AD | Plaintext returned |
| One bit of ciphertext flipped | `InvalidTag`, no plaintext |
| Associated data changed from `invoice-42` to `invoice-43` | `InvalidTag`, no plaintext |
| Same nonce used for two messages | Second plaintext recovered from the first by XOR |

Check which AEADs your services negotiate:

```bash
openssl s_client -connect example.com:443 </dev/null 2>/dev/null | grep -E 'Protocol|Cipher'
ssh -v user@host exit 2>&1 | grep -E 'cipher:|MAC:'     # MAC shows <implicit> for AEAD ciphers
```

## Verification

The Python example was run on 2026-12-18 and produced the results in the table, including recovering `transfer 999 to mallo` from a reused AES-GCM nonce.

## Gotchas and follow-up

- Some streaming APIs release plaintext before checking the tag. Buffer and verify before acting on decrypted data.
- A truncated tag (such as 32 or 64 bits) weakens forgery protection. Keep the full 128 bits.
- VM snapshots and restores can rewind counter-based nonces. Rotate keys after restoring stateful systems.
- [ ] Rewrite a script that uses `openssl enc` to use an AEAD through Python or `age`.
- [ ] Next: [File encryption with age and GnuPG](file-encryption-with-age-and-gnupg.md).

## Sources and related notes

- Böck et al., *Nonce-Disrespecting Adversaries* (2016): <https://eprint.iacr.org/2016/475>
- KRACK attacks (2017): <https://www.krackattacks.com/>
- RFC 5116, an interface for AEAD: <https://www.rfc-editor.org/rfc/rfc5116>
- RFC 8452, AES-GCM-SIV: <https://www.rfc-editor.org/rfc/rfc8452>
- Related: [AES and block cipher modes](aes-and-block-cipher-modes.md), [Stream ciphers and ChaCha20](stream-ciphers-and-chacha20.md)
