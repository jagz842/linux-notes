# The SSH transport protocol and host keys

Added: 2026-12-18
Topic: cryptography/05-protocols-pki
Status: to-review

[Cryptography roadmap](../README.md)

## Two attacks on the most trusted daemon

In March 2024, Microsoft engineer Andres Freund noticed SSH logins on a Debian test machine using slightly more CPU than they should. He traced it to a backdoor in **xz/liblzma** (CVE-2024-3094), planted over two years by a contributor who had gained maintainer trust. On distributions that linked `sshd` to liblzma through systemd, the backdoor hooked RSA key verification and would run commands for anyone holding the attacker's Ed448 key. It was caught in pre-release versions of Debian and Fedora, before it reached most stable releases.

Three months earlier, in December 2023, researchers had published **Terrapin** (CVE-2023-48795). By manipulating sequence numbers during the SSH handshake, a man-in-the-middle could silently delete the first encrypted messages, downgrading some security extensions. It affected `chacha20-poly1305@openssh.com` and encrypt-then-MAC modes. OpenSSH 9.6 added "strict key exchange" to block it, provided both sides support it.

One attack targeted the supply chain behind SSH; the other targeted the protocol. Both are reasons to understand what an SSH connection actually negotiates.

## What I learned

SSH has three layers, defined in RFCs 4251–4254:

| Layer | Job |
| --- | --- |
| Transport | Key exchange, server authentication with the host key, encryption, and integrity |
| User authentication | Public key, password, keyboard-interactive, or certificates |
| Connection | Channels for shells, commands, port forwarding, and SFTP over one encrypted connection |

### What happens when you connect

| Step | What is exchanged | Seen in `ssh -v` as |
| --- | --- | --- |
| 1. Version strings | `SSH-2.0-OpenSSH_9.6p1 ...` | `Remote protocol version 2.0, remote software version` |
| 2. Algorithm negotiation | Each side lists key exchanges, host key types, ciphers, MACs. The first client choice the server supports wins | `kex: algorithm`, `kex: host key algorithm`, `kex: ... cipher` |
| 3. Key exchange | Ephemeral X25519 or hybrid PQ exchange. Server signs the exchange hash with its **host key** | `Server host key: ssh-ed25519 SHA256:...` |
| 4. Host key check | Client compares the host key with `~/.ssh/known_hosts` | `Host '...' is known and matches` |
| 5. New keys | Both derive session keys; everything after this is encrypted | `SSH2_MSG_NEWKEYS` |
| 6. User authentication | Client proves who the user is | `Authenticated to ... using "publickey"` |

### Host keys and trust on first use

The first time you connect, `ssh` shows the host key fingerprint and asks whether to trust it. This is **trust on first use (TOFU)**. If you accept a forged key the first time, every later connection goes to the attacker. Ways to do better:

| Method | How |
| --- | --- |
| Compare fingerprints out of band | Run `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub` on the console and compare |
| Publish fingerprints | GitHub, GitLab, and cloud providers document theirs |
| SSHFP DNS records | `VerifyHostKeyDNS yes`, with DNSSEC-validated records |
| SSH host certificates | A host CA signs host keys; clients trust `@cert-authority` in `known_hosts` |
| Configuration management | Push `known_hosts` entries from Ansible or similar |

The famous `WARNING: REMOTE HOST IDENTIFICATION HAS CHANGED!` means the host key differs from the stored one: a reinstall, a clone, an IP reused by a different machine, or an attack. Find out which before removing the old entry.

## Why it matters

- SSH is the administrative entry point to almost every Linux server. Its key exchange is also where post-quantum protection starts.
- Weak algorithms left enabled for old clients weaken every connection that can be downgraded.
- Host-key handling decides whether SSH actually authenticates the server.

## Example or commands

Tested on Ubuntu 24.04.5 LTS with OpenSSH 9.6p1, connecting to GitHub (which accepts the key-based handshake and then closes the session).

```bash
ssh -v -o BatchMode=yes git@github.com 2>&1 | grep -E 'remote software|kex:|Server host key|Authenticated'
```

```text
debug1: kex: algorithm: sntrup761x25519-sha512@openssh.com
debug1: kex: host key algorithm: ssh-ed25519
debug1: kex: server->client cipher: chacha20-poly1305@openssh.com MAC: <implicit> compression: none
debug1: kex: client->server cipher: chacha20-poly1305@openssh.com MAC: <implicit> compression: none
debug1: Server host key: ssh-ed25519 SHA256:+DiY3wvvV6TuJJhbpZisF/zLDA0zPMSvHdkr4UvCOqU
Authenticated to github.com ([...]:22) using "publickey".
```

| Line | Meaning |
| --- | --- |
| `kex: algorithm: sntrup761x25519-sha512@openssh.com` | Hybrid post-quantum key exchange |
| `host key algorithm: ssh-ed25519` | The server proved its identity with an Ed25519 host key |
| `cipher: chacha20-poly1305@openssh.com MAC: <implicit>` | AEAD cipher; no separate MAC |
| `Server host key: ... SHA256:+DiY3w...` | Matches the fingerprint GitHub publishes |

### Inspect and harden a server

```bash
sudo sshd -T | grep -E '^(kexalgorithms|ciphers|macs|hostkeyalgorithms|pubkeyacceptedalgorithms)'
for f in /etc/ssh/ssh_host_*_key.pub; do ssh-keygen -lf "$f"; done
ssh-keyscan -t ed25519 server.example.com | ssh-keygen -lf -          # Fingerprint as a client sees it
ssh-keygen -R server.example.com                                       # Remove a stale known_hosts entry
```

A drop-in such as `/etc/ssh/sshd_config.d/40-crypto.conf`:

```text
KexAlgorithms sntrup761x25519-sha512@openssh.com,curve25519-sha256,curve25519-sha256@libssh.org
Ciphers chacha20-poly1305@openssh.com,aes256-gcm@openssh.com,aes128-gcm@openssh.com
MACs hmac-sha2-256-etm@openssh.com,hmac-sha2-512-etm@openssh.com
HostKeyAlgorithms ssh-ed25519,rsa-sha2-512,rsa-sha2-256
```

Add `mlkem768x25519-sha256` at the front on OpenSSH 9.9 or later. Check with `sudo sshd -t` and test from a second session before closing the first.

### Host certificates (outline)

```bash
ssh-keygen -t ed25519 -f host_ca                                        # Once, kept safe
sudo ssh-keygen -s host_ca -I web01 -h -n web01.example.com -V +52w /etc/ssh/ssh_host_ed25519_key.pub
echo "HostCertificate /etc/ssh/ssh_host_ed25519_key-cert.pub" | sudo tee /etc/ssh/sshd_config.d/10-hostcert.conf
echo "@cert-authority *.example.com $(cat host_ca.pub)" >> ~/.ssh/known_hosts
```

## Verification

The GitHub connection output was captured on 2026-12-18, and its host key fingerprint matched GitHub's published Ed25519 fingerprint. The server-side `sshd -T`, configuration drop-in, and host certificate steps need root and were not run here.

## Gotchas and follow-up

- `StrictHostKeyChecking no` turns off server authentication entirely. Use `accept-new` if you must automate first contact.
- Terrapin's fix needs both client and server on OpenSSH 9.6 or later (or other patched implementations). Check old network devices.
- Cloned VMs share host keys. See [Randomness and entropy](../01-foundations/randomness-and-entropy.md#regenerate-ssh-host-keys-on-a-cloned-vm).
- [ ] Set up an SSH host CA in the lab and remove `known_hosts` prompts for its hosts.
- [ ] Next: [WireGuard and the Noise protocol framework](wireguard-and-noise.md).

## Sources and related notes

- RFC 4253, SSH transport layer protocol: <https://www.rfc-editor.org/rfc/rfc4253>
- Terrapin attack: <https://terrapin-attack.com/>
- Andres Freund's xz backdoor report (oss-security, March 2024): <https://www.openwall.com/lists/oss-security/2024/03/29/4>
- GitHub's SSH key fingerprints: <https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/githubs-ssh-key-fingerprints>
- Related: [SSH hardening](../../ssh/ssh-hardening.md), [SSH jump hosts](../../ssh/ssh-jumphost.md), [Post-quantum cryptography](../06-post-quantum/post-quantum-cryptography-and-ai.md)
