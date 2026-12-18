# Mutual TLS (mTLS) between services

Added: 2026-12-18
Topic: cryptography/05-protocols-pki
Status: to-review

[Cryptography roadmap](../README.md)

## After Aurora, no more trusted network

In January 2010, Google disclosed that attackers had broken into its corporate network and those of dozens of other companies, in what became known as **Operation Aurora**. Once inside, the attackers moved between internal systems that trusted each other simply because the traffic came from inside the network.

Google's response, published from 2014 as **BeyondCorp**, dropped the idea of a trusted internal network. Every request had to prove which device and which user or service it came from, whatever network it arrived on. A core tool for proving service identity is **mutual TLS**: not only does the client check the server's certificate, the server checks a certificate presented by the client. Service meshes such as Istio and Linkerd now turn it on between every pair of services by default.

## What I learned

In normal TLS, only the server proves its identity. In **mTLS**, the server sends a `CertificateRequest`, and the client answers with its own certificate and a `CertificateVerify` signature.

| | One-way TLS | Mutual TLS |
| --- | --- | --- |
| Server authenticated | Yes, by certificate | Yes, by certificate |
| Client authenticated | No, or later by password or token | Yes, by certificate during the handshake |
| Typical use | Public websites | Service-to-service APIs, VPNs, admin interfaces, IoT devices, Kubernetes components |
| Identity source | Public CA | Usually a **private CA** you control |

### Pieces you need

| Piece | Purpose | Key extensions |
| --- | --- | --- |
| Private root CA | Signs all certificates; kept offline or in a secrets manager | `basicConstraints=CA:TRUE`, `keyUsage=keyCertSign,cRLSign` |
| Server certificate | Proves the server's name | `subjectAltName=DNS:...`, `extendedKeyUsage=serverAuth` |
| Client certificate | Proves the client's identity | `extendedKeyUsage=clientAuth`; identity in CN or a SAN URI such as `spiffe://lab/billing` |
| Server configuration | Requires and validates client certificates | Trusted client CA, verification depth, and an authorization rule on the identity |

**Authentication is not authorization.** mTLS tells the server *who* the client is. The server must still decide what that identity is allowed to do, for example by checking the CN or SAN against an allow list.

### Operational concerns

| Concern | Approach |
| --- | --- |
| Expiry | Short-lived certificates (hours to days) issued automatically: cert-manager, HashiCorp Vault PKI, step-ca, SPIRE |
| Revocation | Short lifetimes are simpler than CRLs or OCSP for internal PKI |
| Rotation | Reload certificates without restarts (`nginx -s reload`, mesh sidecars) |
| Key protection | Keys readable only by the service account; consider TPM or HSM for high-value keys |

## Why it matters

- It replaces shared API keys and IP allow lists with cryptographic identity for each service.
- It is required in several standards and zero-trust designs, and used internally by Kubernetes (API server to kubelet, etcd).
- Misconfigured mTLS fails closed with confusing errors. Knowing the handshake helps diagnose them.

## Example or commands

Tested on Ubuntu 24.04.5 LTS with OpenSSL 3.0.13. This is the [Level 5 project](../README.md#level-5-protocols-and-pki) in miniature.

### Build a lab CA and certificates

```bash
# Root CA (Ed25519)
openssl req -x509 -newkey ed25519 -nodes -keyout ca.key -out ca.crt -days 3650 -subj "/CN=Lab Root CA" \
  -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign,cRLSign"

# Server certificate
openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -keyout server.key -out server.csr -subj "/CN=app.lab.internal"
printf "subjectAltName=DNS:app.lab.internal,DNS:localhost\nextendedKeyUsage=serverAuth\nbasicConstraints=CA:FALSE\n" > server.ext
openssl x509 -req -in server.csr -CA ca.crt -CAkey ca.key -CAcreateserial -out server.crt -days 90 -extfile server.ext

# Client certificate
openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -keyout client.key -out client.csr -subj "/CN=billing-service"
printf "extendedKeyUsage=clientAuth\nbasicConstraints=CA:FALSE\n" > client.ext
openssl x509 -req -in client.csr -CA ca.crt -CAkey ca.key -CAcreateserial -out client.crt -days 90 -extfile client.ext

openssl verify -CAfile ca.crt server.crt client.crt
```

```text
server.crt: OK
client.crt: OK
```

### Require a client certificate

```bash
openssl s_server -accept 8443 -cert server.crt -key server.key -CAfile ca.crt -Verify 1 -www -tls1_3 &

# Without a client certificate
printf 'GET / HTTP/1.0\r\n\r\n' | openssl s_client -connect localhost:8443 -CAfile ca.crt -servername localhost -ign_eof

# With one
printf 'GET / HTTP/1.0\r\n\r\n' | openssl s_client -connect localhost:8443 -CAfile ca.crt \
  -cert client.crt -key client.key -servername localhost -ign_eof
```

| Test | Client sees | Server logs |
| --- | --- | --- |
| No client certificate | `tlsv13 alert certificate required ... SSL alert number 116` | `peer did not return a certificate` |
| Valid client certificate | Page showing `Client certificate ... Subject: CN=billing-service` | Handshake completes |

In TLS 1.3 the client's handshake appears to succeed first; the rejection arrives as an alert when it tries to read. Don't mistake a "connected" line for success.

### nginx

```nginx
server {
    listen 443 ssl;
    server_name app.lab.internal;
    ssl_certificate         /etc/nginx/tls/server.crt;
    ssl_certificate_key     /etc/nginx/tls/server.key;
    ssl_client_certificate  /etc/nginx/tls/ca.crt;     # CA that signs client certificates
    ssl_verify_client       on;
    ssl_verify_depth        2;

    location / {
        if ($ssl_client_s_dn !~ "CN=billing-service") { return 403; }   # Authorization
        proxy_pass http://127.0.0.1:8080;
        proxy_set_header X-Client-DN $ssl_client_s_dn;
    }
}
```

Test with `curl --cacert ca.crt --cert client.crt --key client.key https://app.lab.internal/`.

## Verification

The CA, certificates, `openssl verify`, and both `s_server` tests were run on 2026-12-18 with the results in the table. The nginx configuration was not tested because nginx isn't installed here.

## Gotchas and follow-up

- A server certificate without `extendedKeyUsage=serverAuth`, or a client certificate without `clientAuth`, is rejected by many clients and servers.
- Modern clients ignore the CN for host-name checks. The name must be in `subjectAltName`.
- Don't use your public website's CA for client certificates. Anyone with a certificate from that CA would pass.
- [ ] Set up nginx with mTLS and the authorization rule above, and confirm a second client certificate gets `403`.
- [ ] Next: [The SSH transport protocol and host keys](ssh-transport-and-host-keys.md).

## Sources and related notes

- Google, *BeyondCorp: A New Approach to Enterprise Security* (2014): <https://research.google/pubs/beyondcorp-a-new-approach-to-enterprise-security/>
- nginx `ngx_http_ssl_module`: <https://nginx.org/en/docs/http/ngx_http_ssl_module.html>
- SPIFFE, service identity standard: <https://spiffe.io/>
- Related: [The TLS 1.3 handshake](tls-1-3-handshake.md), [CSR](../../security/encryption/CSR.md), [Subject Alternative Name](../../security/encryption/Subject-Alternative-Name(SAN)), [Self-signed SSL certificate](../../security/encryption/Self-Signed-SSL-Certificate.md)
