# AES and block cipher modes

Added: 2026-12-18
Topic: cryptography/02-symmetric
Status: to-review

[Cryptography roadmap](../README.md)

## "AES-256 end-to-end", in ECB mode

In April 2020, as video calls replaced offices, researchers at the University of Toronto's Citizen Lab examined Zoom's encryption. Zoom's marketing described meetings as end-to-end encrypted with AES-256. The researchers found AES-**128**, with keys issued by Zoom's own servers (some routed through China), applied in **ECB mode**. ECB encrypts identical blocks identically, so patterns in the video data survived encryption.

Zoom moved to AES-256-GCM within weeks and later added real end-to-end encryption. The cipher had never been the problem. The mode and the key management were.

## What I learned

### AES itself

AES (the Advanced Encryption Standard) was chosen by NIST in an open competition, won by the Belgian design Rijndael in 2000, and published as FIPS 197 in 2001. It is a **block cipher**: a keyed permutation that turns exactly 16 bytes into 16 other bytes.

| Variant | Key size | Rounds | Status |
| --- | --- | --- | --- |
| AES-128 | 128 bits | 10 | Secure. Default in many protocols |
| AES-192 | 192 bits | 12 | Secure, rarely used |
| AES-256 | 256 bits | 14 | Secure. Preferred for long-lived data and post-quantum margin |

Each round substitutes bytes through a fixed table (SubBytes), shuffles rows (ShiftRows), mixes columns (MixColumns), and XORs in a round key (AddRoundKey). After a few rounds, every output bit depends on every input and key bit. The best known attacks on full AES are only marginally better than brute force.

Modern x86 and ARM CPUs have AES instructions (AES-NI, ARMv8 Crypto Extensions) that make AES very fast and resistant to timing attacks. Check with `grep -o -w aes /proc/cpuinfo | head -1`.

### Modes of operation

Real data is longer than 16 bytes. A **mode** defines how to apply the block cipher to it.

| Mode | How it works | Needs | Parallel | Integrity | Main risk |
| --- | --- | --- | --- | --- | --- |
| ECB | Encrypt each block independently | Nothing | Yes | No | Leaks repeated blocks. Never use |
| CBC | XOR each plaintext block with the previous ciphertext block, then encrypt | Random, unpredictable 16-byte IV; padding | Decrypt only | No | Padding-oracle attacks; bit-flipping |
| CTR | Encrypt a counter to make a keystream, XOR with plaintext | Unique nonce | Yes | No | Nonce reuse leaks plaintext; bit-flipping |
| GCM | CTR for encryption plus GHASH for an authentication tag | Unique 96-bit nonce | Yes | **Yes** | Nonce reuse breaks confidentiality and integrity |
| XTS | Tweakable mode for disk sectors | Sector number as the tweak | Yes | No | Designed for disks only. Used by LUKS |

**Padding.** CBC needs input in whole 16-byte blocks. PKCS#7 padding adds `n` bytes of value `n`. A message that is already a multiple of 16 bytes gets a full extra block, so 16 bytes of input become 32 bytes of ciphertext.

**Malleability.** Without an integrity check, an attacker can change ciphertext to make predictable changes to the plaintext. In CTR mode, flipping a ciphertext bit flips the same plaintext bit, as the example below shows.

## Why it matters

- "AES-256" on a datasheet tells you almost nothing. Ask which mode, how nonces or IVs are generated, and where keys come from.
- Use authenticated encryption (GCM or ChaCha20-Poly1305) for new work. See [Authenticated encryption](authenticated-encryption-aead.md).
- LUKS uses `aes-xts-plain64` because disk encryption needs a length-preserving mode with no room for a tag. See [LUKS encryption](../../security/encryption/luks-encryption.md).

## Example or commands

Tested on Ubuntu 24.04.5 LTS with Python 3.12, `python3-cryptography` 41.0.7, and OpenSSL 3.0.13 on an Intel Core i5-4300U.

### Change a CTR-encrypted amount without the key

```python
import os
from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes

key, iv = os.urandom(32), os.urandom(16)
enc = Cipher(algorithms.AES(key), modes.CTR(iv)).encryptor()
ct = bytearray(enc.update(b"PAY 100 TO BOB") + enc.finalize())

ct[4] ^= ord("1") ^ ord("9")          # Attacker knows the format, not the key

dec = Cipher(algorithms.AES(key), modes.CTR(iv)).decryptor()
print(dec.update(bytes(ct)))          # b'PAY 900 TO BOB'
```

### PKCS#7 padding adds a whole block

```python
from cryptography.hazmat.primitives import padding
p = padding.PKCS7(128).padder()
data = p.update(b"A" * 16) + p.finalize()
print(len(data), data[-1])            # 32 16
```

### Speed with hardware AES

```bash
grep -o -w aes /proc/cpuinfo | head -1                       # "aes" means AES-NI is present
openssl speed -evp aes-256-gcm -seconds 1 -bytes 16384
openssl speed -evp aes-256-cbc -seconds 1 -bytes 16384
```

| Algorithm | Throughput on i5-4300U (16 KB blocks) |
| --- | --- |
| AES-256-GCM | About 2.0 GB/s |
| ChaCha20-Poly1305 | About 1.4 GB/s |

### Which ciphers does LUKS use?

```bash
sudo cryptsetup luksDump /dev/sdX2 | grep -E 'cipher|Cipher'       # Typically aes-xts-plain64, 512-bit key (two AES-256 keys)
cryptsetup benchmark                                               # Speed of each cipher and mode on this CPU
```

## Verification

The CTR bit-flip, padding, and `openssl speed` results above were run on 2026-12-18. The `cryptsetup` commands were not run because no LUKS volume is present on this machine.

## Gotchas and follow-up

- CBC IVs must be unpredictable, not just unique. TLS 1.0 used predictable IVs, which enabled the BEAST attack in 2011.
- `openssl enc` supports only non-authenticated modes. Don't use it for real data. See [How encryption works](../01-foundations/how-encryption-works.md).
- AES-XTS gives no integrity. An attacker with access to the raw disk can corrupt or roll back sectors undetected.
- [ ] Run `cryptsetup benchmark` on a lab VM and compare XTS with and without AES-NI.
- [ ] Next: [Stream ciphers and ChaCha20](stream-ciphers-and-chacha20.md).

## Sources and related notes

- FIPS 197, the AES standard: <https://csrc.nist.gov/pubs/fips/197/final>
- NIST SP 800-38A (ECB, CBC, CTR) and SP 800-38D (GCM): <https://csrc.nist.gov/pubs/sp/800/38/d/final>
- Citizen Lab, *Move Fast and Roll Your Own Crypto* (2020): <https://citizenlab.ca/2020/04/move-fast-roll-your-own-crypto-a-quick-look-at-the-confidentiality-of-zoom-meetings/>
- Related: [Authenticated encryption](authenticated-encryption-aead.md), [How encryption works](../01-foundations/how-encryption-works.md)
