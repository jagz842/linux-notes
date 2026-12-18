# WireGuard and the Noise protocol framework

Added: 2026-12-18
Topic: cryptography/05-protocols-pki
Status: to-review

[Cryptography roadmap](../README.md)

## The VPN appliances that let attackers in

In 2019 and 2020, attackers scanned the internet for corporate VPN gateways and exploited them at scale. A flaw in Pulse Secure (CVE-2019-11510) let anyone read files, including cached plaintext passwords, from the device without logging in. A flaw in Fortinet's SSL VPN (CVE-2018-13379) did much the same. US and UK agencies issued repeated warnings as ransomware groups and state actors used these gateways as their way in, long after patches were available.

These products ran large, complex TLS-based VPN stacks with web portals, many options, and code that handled untrusted input before authenticating anyone. **WireGuard**, merged into Linux 5.6 in March 2020, takes the opposite approach: about 4,000 lines of kernel code, one fixed set of algorithms, and no response at all to packets that don't prove knowledge of a valid key.

## What I learned

WireGuard is a layer-3 VPN that runs as a network interface (`wg0`) in the Linux kernel. Each peer is identified by a Curve25519 public key.

### Fixed cryptography

| Function | Algorithm |
| --- | --- |
| Handshake pattern | Noise_IKpsk2 from the Noise Protocol Framework |
| Key exchange | X25519 |
| Encryption | ChaCha20-Poly1305 |
| Hashing and key derivation | BLAKE2s, HKDF |
| Optional extra secret | 256-bit pre-shared key mixed into the handshake |
| DoS protection | Cookie replies (MAC with XChaCha20-Poly1305) when under load |

There is no negotiation. If an algorithm is ever broken, the protocol gets a new version rather than a configuration option. This rules out downgrade attacks entirely.

### Noise in brief

**Noise** is a framework for building handshakes from DH operations, with patterns named by what each side knows in advance. In `IK`, the initiator already knows the responder's static public key (`K`) and sends its own identity encrypted in the first message (`I`). The handshake takes one round trip, gives mutual authentication and forward secrecy, and hides the initiator's identity from eavesdroppers. Noise is also used by WhatsApp, Lightning Network, and libp2p.

### Properties that matter for administrators

| Property | Effect |
| --- | --- |
| Silent to unauthenticated packets | A port scanner can't tell a WireGuard port is open |
| Cryptokey routing | Each peer's `AllowedIPs` is both a route and an access rule: packets from a peer must come from its allowed IPs |
| Roaming | Peers can change IP address; the endpoint updates automatically |
| Rekeying | New session keys every two minutes or so |
| Stateless configuration | No users, certificates, or expiry. Key management is up to you |

### Quantum resistance

X25519 is vulnerable to Shor's algorithm, so recorded WireGuard traffic could be decrypted later. Setting a **`PresharedKey`** for each peer pair mixes in a symmetric secret that a quantum computer can't recover, provided the PSK was distributed securely and not derived from public keys. Projects such as Rosenpass add a post-quantum key exchange that rotates the PSK automatically.

## Why it matters

- WireGuard is simple enough to audit and configure correctly, and it's the basis of Tailscale, Netmaker, and many commercial VPNs.
- `AllowedIPs` mistakes are the most common configuration error, and they are also security errors.
- Adding a PSK is the quickest post-quantum improvement available for existing tunnels.

## Example or commands

Not tested here: WireGuard tools are not installed on this machine. Commands are from the WireGuard documentation, for Ubuntu (`sudo apt install wireguard`).

### Keys

```bash
umask 077
wg genkey | tee server.key | wg pubkey > server.pub
wg genkey | tee laptop.key | wg pubkey > laptop.pub
wg genpsk > laptop-server.psk
```

### Server: `/etc/wireguard/wg0.conf`

```ini
[Interface]
Address = 10.8.0.1/24
ListenPort = 51820
PrivateKey = <contents of server.key>

[Peer]
# laptop
PublicKey = <contents of laptop.pub>
PresharedKey = <contents of laptop-server.psk>
AllowedIPs = 10.8.0.2/32
```

### Client: `/etc/wireguard/wg0.conf`

```ini
[Interface]
Address = 10.8.0.2/24
PrivateKey = <contents of laptop.key>

[Peer]
PublicKey = <contents of server.pub>
PresharedKey = <contents of laptop-server.psk>
Endpoint = vpn.example.com:51820
AllowedIPs = 10.8.0.0/24          # Only the VPN subnet. 0.0.0.0/0 sends all traffic through the tunnel
PersistentKeepalive = 25
```

```bash
sudo systemctl enable --now wg-quick@wg0
sudo wg show
```

### Reading `wg show`

```text
interface: wg0
  public key: Xh3...=
  listening port: 51820

peer: Lp9...=
  preshared key: (hidden)
  endpoint: 203.0.113.7:41522
  allowed ips: 10.8.0.2/32
  latest handshake: 47 seconds ago
  transfer: 1.21 MiB received, 3.40 MiB sent
```

| Field | Meaning |
| --- | --- |
| `preshared key: (hidden)` | A PSK is configured. Absent if none |
| `endpoint` | Where the peer was last seen. Updates on roaming |
| `latest handshake` | Should be under about 2 minutes on an active tunnel. Missing means the handshake never succeeded: wrong key, blocked port, or wrong endpoint |
| `allowed ips` | Routes and source-address filter for this peer |

## Verification

Not tested; WireGuard is not installed on this machine. The example `wg show` output is illustrative. Test on two lab VMs, then capture traffic with `tcpdump -ni eth0 udp port 51820` to confirm only encrypted UDP is visible.

## Gotchas and follow-up

- Private keys in `wg0.conf` must be readable only by root: `chmod 600 /etc/wireguard/wg0.conf`.
- Two peers with overlapping `AllowedIPs` on one interface: the last one configured wins the route.
- WireGuard uses UDP only. Networks that allow only TCP 443 block it.
- [ ] Build a two-VM tunnel with a PSK and confirm the port appears closed to `nmap -sU`.
- [ ] Next: [DNSSEC](dnssec.md).

## Sources and related notes

- WireGuard whitepaper: <https://www.wireguard.com/papers/wireguard.pdf>
- The Noise Protocol Framework: <https://noiseprotocol.org/noise.html>
- CISA advisory on Pulse Secure exploitation (AA20-107A): <https://www.cisa.gov/news-events/cybersecurity-advisories/aa20-107a>
- Rosenpass (post-quantum WireGuard key exchange): <https://rosenpass.eu/>
- Related: [Stream ciphers and ChaCha20](../02-symmetric/stream-ciphers-and-chacha20.md), [VPN in firewalls](../../networking/firewall/vpn-in-firewalls.md)
