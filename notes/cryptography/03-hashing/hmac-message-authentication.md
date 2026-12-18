# Message authentication codes: HMAC

Added: 2026-12-18
Topic: cryptography/03-hashing
Status: to-review

[Cryptography roadmap](../README.md)

## A signed API request anyone could extend

In 2009, Thai Duong and Juliano Rizzo showed that Flickr's API signatures could be forged. Flickr authenticated requests with `MD5(secret || parameters)`: the shared secret followed by the request parameters, hashed. Only someone with the secret could compute it, or so it seemed.

Because of MD5's **length-extension** property, anyone holding one valid signed request could append more parameters and compute a valid signature for the longer request without knowing the secret. An application authorized for a harmless call could be turned into one that performed other actions. The fix was to use **HMAC**, a construction designed for exactly this purpose and immune to length extension.

## What I learned

A **message authentication code (MAC)** is a short tag computed from a message and a **shared secret key**. Anyone with the key can compute and check it. Anyone without it can't forge one.

| | Hash | MAC | Digital signature |
| --- | --- | --- | --- |
| Key | None | One shared secret key | Private key signs, public key verifies |
| Who can create | Anyone | Anyone with the key | Only the private-key holder |
| Who can verify | Anyone | Anyone with the key | Anyone with the public key |
| Proves | Data unchanged since the hash was obtained | Data came from a key holder and wasn't changed | Data came from the signer; third parties can check |
| Speed | Fastest | Fast | Slow |
| Examples | SHA-256 | HMAC-SHA256, Poly1305, GMAC | Ed25519, ML-DSA |

### How HMAC works

```text
HMAC(K, m) = H( (K ⊕ opad) || H( (K ⊕ ipad) || m ) )
```

HMAC hashes twice with two derived keys. The outer hash hides the inner hash's internal state, which defeats length extension. It works with any hash: HMAC-SHA256 is the common choice. Even HMAC-MD5 and HMAC-SHA1 are not broken as MACs, though they should still be retired.

### Where you meet HMAC on Linux

| Place | Use |
| --- | --- |
| SSH | `hmac-sha2-256-etm@openssh.com` and similar, for non-AEAD ciphers |
| TLS 1.2 and earlier | Record integrity in CBC suites; key derivation in the PRF |
| TLS 1.3, WireGuard | HKDF, built on HMAC, derives session keys |
| JSON Web Tokens | `HS256` = HMAC-SHA256 |
| Webhooks (GitHub, Stripe, Slack) | `X-Hub-Signature-256` and similar headers |
| TOTP codes (Google Authenticator) | HMAC-SHA1 of the time counter |
| AWS Signature Version 4 | Chained HMAC-SHA256 |

### Verify in constant time

Comparing tags with `==` can stop at the first differing byte. Timing differences then let an attacker guess a valid tag byte by byte. Use a constant-time comparison: `hmac.compare_digest()` in Python, `crypto.timingSafeEqual()` in Node.js, `CRYPTO_memcmp()` in OpenSSL.

## Why it matters

- Webhook receivers, API gateways, and internal service calls often rely on HMAC. A naive `H(secret || data)` or a non-constant-time comparison makes them forgeable.
- A MAC proves the message came from *someone with the key*. If several services share the key, it doesn't tell you which one.
- HMAC is the building block of HKDF and PBKDF2. See [Key derivation](key-derivation-functions.md).

## Example or commands

Tested on Ubuntu 24.04.5 LTS with OpenSSL 3.0.13 and Python 3.12. All three commands produce the same tag for the message `hello` with key `s3cret`.

```bash
echo -n "hello" > h.txt
openssl dgst -sha256 -hmac "s3cret" h.txt
openssl mac -digest SHA256 -macopt key:s3cret -in h.txt HMAC
python3 -c 'import hmac; print(hmac.new(b"s3cret", b"hello", "sha256").hexdigest())'
```

```text
HMAC-SHA2-256(h.txt)= e5a01537481fa0b2c697f787c7aff885412cf0760d08e08502259b39d2d6ae68
E5A01537481FA0B2C697F787C7AFF885412CF0760D08E08502259B39D2D6AE68
e5a01537481fa0b2c697f787c7aff885412cf0760d08e08502259b39d2d6ae68
```

### Verify a GitHub webhook

```python
import hmac, hashlib

def verify(secret: bytes, body: bytes, header: str) -> bool:
    expected = "sha256=" + hmac.new(secret, body, hashlib.sha256).hexdigest()
    return hmac.compare_digest(expected, header)      # Constant-time comparison
```

Compute the tag over the raw request body bytes, before any JSON parsing or re-serialization, which can change whitespace and break the match.

### Check the MACs SSH offers

```bash
ssh -Q mac
sudo sshd -T | grep -i '^macs'
```

Prefer the `-etm@openssh.com` (encrypt-then-MAC) variants; they're only used with non-AEAD ciphers.

## Verification

The three HMAC commands were run on 2026-12-18 and produced identical tags. The webhook function follows GitHub's documentation and was not tested against a live webhook.

## Gotchas and follow-up

- Passing the key with `-hmac` puts it in shell history and process listings. Use a file or environment variable in real scripts.
- A MAC doesn't stop replay. Include a timestamp or nonce in the authenticated data and reject old or repeated messages.
- Use separate keys for separate purposes, such as encryption and MAC, or different services.
- [ ] Write a small Flask or `http.server` webhook receiver that rejects bad signatures.
- [ ] Next: [Key derivation](key-derivation-functions.md).

## Sources and related notes

- RFC 2104, HMAC: <https://www.rfc-editor.org/rfc/rfc2104>
- Duong and Rizzo, *Flickr's API Signature Forgery Vulnerability* (2009): <http://netifera.com/research/flickr_api_signature_forgery.pdf>
- GitHub, validating webhook deliveries: <https://docs.github.com/en/webhooks/using-webhooks/validating-webhook-deliveries>
- Related: [Hash functions](hash-functions.md), [Authenticated encryption](../02-symmetric/authenticated-encryption-aead.md)
