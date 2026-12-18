# Hybrid key exchange in TLS and SSH

Added: 2026-12-18
Topic: cryptography/06-post-quantum
Status: to-review

[Cryptography roadmap](../README.md)

## The ClientHello that didn't fit

In April 2024, Chrome 124 turned on the hybrid key exchange `X25519Kyber768` by default for desktop users. Adding a Kyber key share made the TLS ClientHello more than a kilobyte larger, enough to span two TCP packets. Some servers and middleboxes had always assumed the ClientHello arrived in a single read. They reset the connection or hung.

Users of affected sites, and of corporate networks with affected proxies, found pages failing to load. Google added an enterprise policy to switch the feature off temporarily, and a site, tldr.fail, catalogued the broken implementations. Vendors shipped fixes, and Chrome 131 moved to the standardized `X25519MLKEM768` that November. The cryptography had worked from the start. The failures were in code that made assumptions about packet sizes.

## What I learned

A **hybrid** key exchange runs a classical exchange and a post-quantum KEM in the same handshake and combines the two secrets. The session is secure if **either** component is secure.

```text
shared_secret = KDF( ML-KEM-768 secret || X25519 secret, transcript )
```

### The names you'll see

| Protocol | Name | Components | Notes |
| --- | --- | --- | --- |
| TLS 1.3 | `X25519MLKEM768` (codepoint `0x11EC`) | ML-KEM-768 + X25519 | The standard hybrid. Chrome, Firefox, Safari, Cloudflare, OpenSSL 3.5+ |
| TLS 1.3 | `SecP256r1MLKEM768` | ML-KEM-768 + P-256 | For FIPS-oriented deployments |
| TLS 1.3 | `X25519Kyber768Draft00` | Draft Kyber + X25519 | **Obsolete**. Remove from configurations |
| SSH | `mlkem768x25519-sha256` | ML-KEM-768 + X25519 | OpenSSH 9.9+; default from 10.0 |
| SSH | `sntrup761x25519-sha512@openssh.com` | NTRU Prime + X25519 | OpenSSH 8.5+; default from 9.0 until 10.0 |

### Negotiation and fallback

| Situation | Result |
| --- | --- |
| Both sides support the hybrid | Hybrid is used |
| Client offers hybrid and classical key shares; server supports only classical | Classical, in the same round trip |
| Client sends only a hybrid key share; server supports only classical | Server sends HelloRetryRequest; one extra round trip, then classical |
| A broken middlebox drops the large ClientHello | Connection fails. Fix or bypass the middlebox |

Hybrid key exchange doesn't change certificates. A server with a normal RSA or ECDSA certificate can use `X25519MLKEM768` today. It protects confidentiality against future decryption; authentication stays classical until PQ certificates arrive.

### Typical overhead

| | X25519 alone | X25519MLKEM768 |
| --- | --- | --- |
| Client key share | 32 bytes | 1,216 bytes |
| Server key share | 32 bytes | 1,120 bytes |
| Extra CPU | — | Small; ML-KEM is fast |
| Extra round trips | — | None when supported |

## Why it matters

- It's the single change that stops "harvest now, decrypt later" for TLS and SSH, and it mostly comes from upgrading OpenSSL and OpenSSH.
- Proxies, load balancers, IDS appliances, and old TLS terminators in the path must handle larger handshakes.
- Removing obsolete draft names avoids configurations that silently fall back to classical.

## Example or commands

### SSH

```bash
ssh -Q kex | grep -E 'mlkem|sntrup'                         # Client support
ssh -v user@host exit 2>&1 | grep 'kex: algorithm'           # What was negotiated
sudo sshd -T | grep kexalgorithms                            # Server offer
```

On Ubuntu 24.04 (OpenSSH 9.6), the client supports only `sntrup761x25519-sha512@openssh.com`; connecting to GitHub negotiated it. See [SSH transport and host keys](../05-protocols-pki/ssh-transport-and-host-keys.md#example-or-commands).

### TLS with OpenSSL 3.5 or later

```bash
openssl s_client -connect www.cloudflare.com:443 -groups X25519MLKEM768 </dev/null 2>/dev/null | grep -iE 'group|Temp Key'
```

nginx built against OpenSSL 3.5+:

```nginx
ssl_protocols TLSv1.3 TLSv1.2;
ssl_ecdh_curve X25519MLKEM768:X25519:prime256v1;     # Hybrid first, classical fallbacks
```

```bash
sudo nginx -t && sudo systemctl reload nginx
openssl s_client -connect yourserver:443 -groups X25519MLKEM768 </dev/null 2>/dev/null | grep -i group
```

### Check from a browser

In Chrome or Firefox, open developer tools → **Security** tab (Chrome) or the connection details, and look for `X25519MLKEM768` as the key exchange group.

### Troubleshoot handshake failures

| Symptom | Likely cause | Check |
| --- | --- | --- |
| Works with `-groups X25519`, fails with the hybrid | Middlebox or server can't handle a large ClientHello | Test from inside and outside the proxy; capture with `tcpdump` |
| Server never picks the hybrid | Server library too old, or group not listed | `openssl version` on the server; `ssl_ecdh_curve` |
| SSH falls back to `curve25519-sha256` | One side older than OpenSSH 9.0 / 9.9 | `ssh -V` on both sides |

## Verification

The SSH checks were run on 2026-12-18 on Ubuntu 24.04.5 LTS with OpenSSH 9.6p1. The TLS hybrid commands and nginx configuration need OpenSSL 3.5 or later and were not run; this machine has OpenSSL 3.0.13, which doesn't recognize `X25519MLKEM768`.

## Gotchas and follow-up

- A load balancer that terminates TLS decides the key exchange for clients. Upgrading only the backend servers changes nothing for external traffic.
- Pinning `ssl_ecdh_curve` to a list without the hybrid disables it, even on new OpenSSL.
- [ ] On an OpenSSL 3.5+ VM behind your real proxy, confirm `X25519MLKEM768` reaches the client.
- [ ] Next: [Cryptographic inventory and crypto-agility](cryptographic-inventory-and-agility.md).

## Sources and related notes

- IETF draft, *Hybrid ECDHE-MLKEM Key Agreement for TLSv1.3*: <https://datatracker.ietf.org/doc/draft-ietf-tls-ecdhe-mlkem/>
- Chromium blog, *Protecting Chrome Traffic with Hybrid Kyber KEM* (2023): <https://blog.chromium.org/2023/08/protecting-chrome-traffic-with-hybrid.html>
- tldr.fail, servers broken by large ClientHellos: <https://tldr.fail/>
- OpenSSH 10.0 release notes: <https://www.openssh.com/txt/release-10.0>
- Related: [ML-KEM](ml-kem-lattice-key-exchange.md), [The TLS 1.3 handshake](../05-protocols-pki/tls-1-3-handshake.md), [Post-quantum cryptography and the AI question](post-quantum-cryptography-and-ai.md)
