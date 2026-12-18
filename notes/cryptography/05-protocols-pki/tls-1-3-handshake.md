# The TLS 1.3 handshake, step by step

Added: 2026-12-18
Topic: cryptography/05-protocols-pki
Status: to-review

[Cryptography roadmap](../README.md)

## Twenty years of patches, then a rewrite

In October 2014, Google researchers published **POODLE**, a padding-oracle attack on SSL 3.0. A network attacker could force browsers to fall back to SSL 3.0 and then decrypt cookies one byte at a time. It followed BEAST (2011), CRIME (2012), Lucky 13 (2013), and RC4 biases (2013), each an attack on some option TLS still carried for compatibility.

TLS 1.3, published as RFC 8446 in August 2018, removed the options instead of patching them: no RSA key transport, no CBC, no RC4, no compression, no renegotiation, and no custom DH groups. In 2020, the major browsers stopped accepting TLS 1.0 and 1.1 altogether. Administrators running old appliances and Java applications found out when those systems' web interfaces stopped loading.

## What I learned

TLS gives a client and server an encrypted, authenticated channel. TLS 1.3 completes the handshake in one round trip (1-RTT).

### The messages

| # | Direction | Message | Encrypted? | Purpose |
| --- | --- | --- | --- | --- |
| 1 | Client → server | ClientHello | No | Random, cipher suites, `supported_versions`, `key_share` (an X25519 or hybrid ML-KEM public key), `server_name` (SNI) |
| 2 | Server → client | ServerHello | No | Chosen suite and the server's `key_share`. Both sides can now compute the shared secret |
| 3 | Server → client | EncryptedExtensions | **Yes** | Remaining negotiated options, such as ALPN (`h2`, `http/1.1`) |
| 4 | Server → client | Certificate | Yes | The server's certificate chain |
| 5 | Server → client | CertificateVerify | Yes | Signature over the whole handshake so far, proving the server holds the certificate's private key |
| 6 | Server → client | Finished | Yes | MAC over the handshake, using a key derived from the shared secret |
| 7 | Client → server | (Certificate, CertificateVerify) | Yes | Only for mutual TLS. See [mTLS](mutual-tls.md) |
| 8 | Client → server | Finished | Yes | Client's MAC. Application data can follow immediately |
| 9 | Server → client | NewSessionTicket | Yes | For resumption later, optionally with 0-RTT |

Keys are derived with HKDF from the key-exchange output and a hash of the transcript. A man-in-the-middle can't alter the hellos without breaking the Finished MACs, and can't impersonate the server without its private key for CertificateVerify.

### TLS 1.2 compared with TLS 1.3

| | TLS 1.2 | TLS 1.3 |
| --- | --- | --- |
| Round trips | 2 | 1 (0 with resumption and early data) |
| Key exchange | RSA, DHE, or ECDHE | ECDHE or DHE only (forward secrecy always) |
| Ciphers | Many, including CBC and RC4 | 5 AEAD suites |
| Certificate visible to eavesdroppers | Yes | No, encrypted |
| Signatures | Over parts of the handshake | Over the full transcript |

The TLS 1.3 suites: `TLS_AES_128_GCM_SHA256`, `TLS_AES_256_GCM_SHA384`, `TLS_CHACHA20_POLY1305_SHA256`, and the rarely used `TLS_AES_128_CCM_SHA256` and `TLS_AES_128_CCM_8_SHA256`.

### 0-RTT early data

With a previous session ticket, the client can send data in its first flight. That data can be **replayed** by an attacker. Only allow it for idempotent requests such as `GET`; nginx leaves it off unless `ssl_early_data on` is set.

## Why it matters

- Knowing the message order makes `openssl s_client` and Wireshark output readable when diagnosing failures.
- Post-quantum migration happens in the `key_share` extension. Hybrid key shares are larger, which has broken some middleboxes that assumed the ClientHello fits in one packet.
- Disabling TLS 1.0 and 1.1 and using only AEAD suites in TLS 1.2 removes most historic attacks.

## Example or commands

Tested on Ubuntu 24.04.5 LTS with OpenSSL 3.0.13, using a local `openssl s_server` and a lab CA (see [mTLS](mutual-tls.md) for creating it).

```bash
openssl s_server -accept 8444 -cert server.crt -key server.key -www -tls1_3 &
echo | openssl s_client -connect localhost:8444 -CAfile ca.crt -servername localhost -trace
```

The `-trace` output contained, in order: `ClientHello` (with `supported_versions` and `key_share`), `ServerHello`, `EncryptedExtensions`, `Certificate`, `CertificateVerify`, and two `Finished` messages. The summary lines:

```text
Peer signature type: ECDSA
Server Temp Key: X25519, 253 bits
New, TLSv1.3, Cipher is TLS_AES_256_GCM_SHA384
Verify return code: 0 (ok)
```

| Line | Meaning |
| --- | --- |
| `Peer signature type` | Algorithm of the server's CertificateVerify signature |
| `Server Temp Key` | Ephemeral key exchange group |
| `Cipher is` | Negotiated AEAD suite |
| `Verify return code: 0 (ok)` | Certificate chain validated against `-CAfile`. Any other code means the chain or name failed |

### Audit a server

```bash
for v in tls1 tls1_1 tls1_2 tls1_3; do
  printf "%-8s " $v; echo | openssl s_client -connect example.com:443 -$v 2>/dev/null | grep -q 'Cipher is' && echo accepted || echo refused
done
nmap --script ssl-enum-ciphers -p 443 example.com          # Grades each protocol and suite
```

On Ubuntu, OpenSSL's default security level refuses TLS 1.0 and 1.1 on the client side even if the server offers them, so "refused" can come from either end. Add `-cipher 'DEFAULT:@SECLEVEL=0'` to test the server alone.

### A reasonable nginx configuration

```nginx
ssl_protocols TLSv1.2 TLSv1.3;
ssl_ciphers ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-RSA-AES128-GCM-SHA256:ECDHE-ECDSA-CHACHA20-POLY1305:ECDHE-RSA-CHACHA20-POLY1305:ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES256-GCM-SHA384;
ssl_prefer_server_ciphers off;
ssl_session_tickets off;
```

`ssl_ciphers` only affects TLS 1.2. Mozilla's SSL Configuration Generator produces current versions of this for many servers.

### Decrypt your own traffic in Wireshark

```bash
SSLKEYLOGFILE=$HOME/tls-keys.log curl -s https://example.com -o /dev/null
```

Point Wireshark at the file under **Preferences → Protocols → TLS → (Pre)-Master-Secret log filename**. Delete the file afterwards; it decrypts those sessions.

## Verification

The local TLS 1.3 handshake, `-trace` message list, and summary lines were captured on 2026-12-18. The protocol audit loop, `nmap`, nginx configuration, and key-log steps were not run here.

## Gotchas and follow-up

- SNI (`-servername`) is sent in clear in the ClientHello. Encrypted Client Hello (ECH) hides it but is not widely deployed on self-hosted servers yet.
- A `Verify return code` of 0 doesn't check the host name unless you pass `-verify_hostname`.
- [ ] Capture a handshake in Wireshark and match each packet to the table above.
- [ ] Next: [Mutual TLS](mutual-tls.md).

## Sources and related notes

- RFC 8446, TLS 1.3: <https://www.rfc-editor.org/rfc/rfc8446>
- *The Illustrated TLS 1.3 Connection*: <https://tls13.xargs.org/>
- POODLE (Google, 2014): <https://www.openssl.org/~bodo/ssl-poodle.pdf>
- Mozilla SSL Configuration Generator: <https://ssl-config.mozilla.org/>
- Related: [Diffie-Hellman and ECDH](../04-public-key/diffie-hellman-and-ecdh.md), [OpenSSL introduction](../../security/encryption/1.openssl-introduction.md), [Self-signed SSL certificate](../../security/encryption/Self-Signed-SSL-Certificate.md)
