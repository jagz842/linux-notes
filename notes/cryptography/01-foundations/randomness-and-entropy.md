# Randomness and entropy

Added: 2026-12-18
Topic: cryptography/01-foundations
Status: to-review

[Cryptography roadmap](../README.md)

## One line of code, two years of weak keys

In 2006 a Debian maintainer removed two lines from OpenSSL because a memory-checking tool, Valgrind, complained about them. One of those lines mixed real entropy into the random number generator. Afterwards the only varying input was the process ID, which on Linux was at most 32,768.

For almost two years, every SSH and SSL key generated on Debian and Ubuntu came from a set of about 32,768 possibilities per key type and size. When it was disclosed in May 2008 (DSA-1571, CVE-2008-0166), researchers had already generated every possible key. An attacker could look up a server's private key from its public key. AES and RSA were fine. The randomness was not.

A 2012 study, *Mining Your Ps and Qs*, found the same failure in the wild: about 0.5% of HTTPS hosts shared an RSA prime factor with another host, mostly embedded devices that generated keys at first boot, before they had collected any entropy.

## What I learned

Cryptography needs numbers an attacker can't predict, for keys, nonces, IVs, salts, and session IDs. **Entropy** is the measure of that unpredictability, in bits. A 256-bit key is only as strong as the entropy that went into it.

### Two kinds of random

| | Pseudo-random (PRNG) | Cryptographically secure (CSPRNG) |
| --- | --- | --- |
| Goal | Statistically even output, reproducible | Unpredictable even if an attacker sees earlier output |
| Seeded from | Often a fixed seed or the time | Kernel entropy from hardware events and CPU instructions |
| Examples | Python `random`, C `rand()`, Bash `$RANDOM` | `/dev/urandom`, `getrandom()`, Python `secrets`, `openssl rand` |
| Use for | Simulations, tests, games | Keys, tokens, passwords, nonces, salts |

### How Linux provides randomness

The kernel collects unpredictable timing from interrupts, disk and network events, and CPU instructions such as RDRAND and RDSEED where present. It mixes them into an entropy pool and expands that into a stream using a cryptographic algorithm (ChaCha20, with BLAKE2s for mixing since kernel 5.17/5.18).

| Interface | Behavior on modern kernels (5.6 and later) | Use it? |
| --- | --- | --- |
| `getrandom()` system call | Blocks only until the pool is first initialized at boot, then never | **Yes**, the preferred API |
| `/dev/urandom` | Never blocks. Before initialization at early boot it may return weaker data | Yes, after boot |
| `/dev/random` | Same as `getrandom()`: blocks only until initialized | Fine, no longer "more random" than urandom |
| `/proc/sys/kernel/random/entropy_avail` | Fixed at 256 on recent kernels once initialized | Not a useful health metric any more |

Older advice to prefer `/dev/random` and watch `entropy_avail` dates from kernels before 5.6. The real risk today is software generating keys **before** the pool is initialized, such as first-boot key generation in VMs and embedded devices.

## Why it matters

- Every key on your systems is only as good as the randomness it was generated with.
- Cloned VM images can share SSH host keys and, in older setups, random seeds. Regenerate host keys on every clone.
- Using `random` instead of `secrets` in a password-reset token generator is a common real-world bug.

## Example or commands

Tested on Ubuntu 24.04.5 LTS, kernel 7.0.0, Python 3.12.

```bash
openssl rand -hex 16                           # 128 random bits as hex
head -c 16 /dev/urandom | xxd -p              # The same from the kernel directly
openssl rand -base64 24                        # A 192-bit random password
python3 -c "import secrets; print(secrets.token_urlsafe(16))"   # URL-safe token
cat /proc/sys/kernel/random/entropy_avail     # 256 on recent kernels
journalctl -k -b | grep -i 'crng init done'   # When the pool was ready this boot
```

### Why `random` is not secret

```python
import random
random.seed(1234); print([random.randint(0, 999) for _ in range(5)])
random.seed(1234); print([random.randint(0, 999) for _ in range(5)])
```

```text
[989, 796, 451, 119, 7]
[989, 796, 451, 119, 7]
```

The same seed gives the same sequence. Python's `random` uses the Mersenne Twister, and 624 consecutive 32-bit outputs are enough to reconstruct its state and predict everything that follows.

### Regenerate SSH host keys on a cloned VM

```bash
sudo rm /etc/ssh/ssh_host_*
sudo ssh-keygen -A                 # Creates new host keys of every default type
sudo systemctl restart ssh
```

Clients that knew the old keys will show a host-key warning. That's expected after a reclone; remove the old entry with `ssh-keygen -R <host>`.

## Verification

The `openssl rand`, `/dev/urandom`, `secrets`, `entropy_avail` (output `256`), and `random.seed` commands were run on 2026-12-18 with the results shown. Host-key regeneration was not run here because it needs root; it is the standard procedure from `ssh-keygen(1)`.

## Gotchas and follow-up

- Never write your own random number generator or seed one from the time.
- A random value used as a nonce must also be unique. For AES-GCM with random 96-bit nonces, NIST limits one key to 2³² messages.
- Containers share the host kernel's generator, which is fine. Embedded devices at first boot are the dangerous case.
- [ ] Check `journalctl -k -b` on a VM to see how soon after boot `crng init done` appears.
- [ ] Next: [The math you need](math-for-cryptography.md).

## Sources and related notes

- Debian security advisory DSA-1571: <https://www.debian.org/security/2008/dsa-1571>
- Heninger et al., *Mining Your Ps and Qs* (2012): <https://factorable.net/>
- `random(7)` manual page: <https://man7.org/linux/man-pages/man7/random.7.html>
- Python `secrets` module: <https://docs.python.org/3/library/secrets.html>
- Related: [How encryption works](how-encryption-works.md), [Add an SSH key](../../ssh/add-ssh-key.md)
