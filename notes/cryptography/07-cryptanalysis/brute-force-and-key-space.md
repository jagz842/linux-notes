# Brute force and key-space arithmetic

Added: 2026-12-18
Topic: cryptography/07-cryptanalysis
Status: to-review

[Cryptography roadmap](../README.md)

## Deep Crack and the end of DES

In 1997, RSA Security offered prizes for decrypting messages encrypted with **DES**, the US government's 56-bit standard. Officials had argued that breaking DES was impractical. In July 1998, the Electronic Frontier Foundation built **Deep Crack**, a machine of 1,856 custom chips costing about $250,000, and recovered a DES key in 56 hours by trying keys until one worked. In January 1999, Deep Crack and the volunteer network distributed.net together found a key in 22 hours and 15 minutes.

Nobody found a flaw in DES's design. Its key was simply too short for the hardware of the day. NIST selected AES, with 128-bit and longer keys, in 2000. The same arithmetic now decides how long passwords survive once their hashes leak.

## What I learned

**Brute force** means trying every possible key or password. Its cost depends on three numbers:

```text
time = (number of candidates ÷ 2 on average) × (cost per guess) ÷ (guesses per second of hardware)
```

| Lever | Defender controls it by |
| --- | --- |
| Number of candidates | Longer keys; longer, random passwords |
| Cost per guess | Slow, memory-hard KDFs (Argon2id, yescrypt, scrypt) |
| Guesses per second | Not at all offline. Online: rate limits, lockouts, MFA |

### Keys are not passwords

A random 128-bit AES key has 2¹²⁸ possibilities, out of reach for any foreseeable hardware (see [The math you need](../01-foundations/math-for-cryptography.md#4-key-space-arithmetic)). A password has far less entropy than its length suggests, because people choose predictable ones, and attackers try likely candidates first.

| Password type | Entropy (if truly random) | Time at 10¹⁰ guesses/s, fast hash |
| --- | --- | --- |
| 8 lowercase letters | 38 bits | About 20 seconds |
| 8 characters from all 94 printable | 52 bits | About 7 days |
| 4 random Diceware words | 52 bits | About 4 days |
| 6 random Diceware words | 78 bits | About 700,000 years |
| 12 characters from all 94 printable | 79 bits | About 1.5 million years |
| `Summer2024!` (human-chosen) | Effectively under 30 bits | Seconds: in every wordlist-plus-rules attack |

10¹⁰ guesses per second is in the range of one modern GPU against fast unsalted hashes such as MD5 or NTLM. Against a slow KDF the rate drops by factors of thousands to millions; see [Key derivation](../03-hashing/key-derivation-functions.md).

### How real cracking works

| Attack | Tries | Defeated by |
| --- | --- | --- |
| Dictionary | Leaked password lists (RockYou, Have I Been Pwned corpora) | Passwords not in any list |
| Rules | Dictionary words with capitals, digits, years, symbols appended | Random generation, not "complex" choices |
| Mask | Patterns such as `?u?l?l?l?l?l?d?d` | Length and randomness |
| Hybrid | Word plus mask | Same |
| Pure brute force | Every combination | Length |
| Credential stuffing (online) | Username–password pairs leaked elsewhere | MFA; unique passwords |

### Online versus offline

| | Online (login form, SSH) | Offline (stolen hashes or encrypted files) |
| --- | --- | --- |
| Speed | Tens to thousands of guesses per second, if unthrottled | Billions per second with GPUs |
| Defenses | Rate limiting, fail2ban, lockout, MFA, keys instead of passwords | Only the KDF cost and password strength |

## Why it matters

- It explains why SSH password login on an internet-facing server is a constant target, and why keys plus `fail2ban` end it.
- It gives a defensible password policy: length and randomness from a password manager, not composition rules.
- Leaked hashes are an offline problem. Once they leak, only the KDF and password entropy matter.

## Example or commands

Tested on Ubuntu 24.04.5 LTS with Python 3.12.

```bash
python3 -c "import math; print(round(6 * math.log2(7776), 1))"    # Entropy of 6 Diceware words: 77.5 bits
python3 -c "import secrets, string; a=string.ascii_letters+string.digits+string.punctuation; print(''.join(secrets.choice(a) for _ in range(20)))"
journalctl -u ssh --since today | grep -c 'Failed password'          # Online guessing against this host
```

### Measure cracking speed on your own hardware (lab)

```bash
sudo apt install hashcat
hashcat -b -m 0          # MD5 benchmark
hashcat -b -m 1400       # SHA-256
hashcat -b -m 3200       # bcrypt
```

| Hashcat mode | Algorithm | Relative speed on one GPU |
| --- | --- | --- |
| `-m 0` | MD5 | Fastest: tens to hundreds of billions per second |
| `-m 1400` | SHA-256 | Several times slower than MD5 |
| `-m 1800` | SHA-512-crypt (`$6$`) | Around a million times slower than MD5 |
| `-m 3200` | bcrypt | Similar to or slower than SHA-512-crypt |

## Verification

The entropy figures were computed with Python on 2026-12-18 (`log2(94) × length` and `log2(7776) × words`). Times assume the stated guess rate and an average search of half the space. The `hashcat` benchmarks were not run because there is no GPU or hashcat on this machine; record your own numbers.

## Gotchas and follow-up

- Entropy calculations assume random choice. A password that *looks* random but was chosen by a person is weaker.
- Grover's algorithm halves effective key length against quantum computers, which is why AES-256 is preferred for long-term data.
- [ ] Run `hashcat -b` on a lab machine with a GPU and fill in real numbers.
- [ ] Next: [Side-channel attacks](side-channel-attacks.md).

## Sources and related notes

- EFF, *Cracking DES* (1998): <https://archive.org/details/crackingdes00elec>
- Hashcat: <https://hashcat.net/hashcat/>
- NIST SP 800-63B, password guidance: <https://pages.nist.gov/800-63-4/sp800-63b.html>
- Related: [How Linux stores passwords](../03-hashing/linux-password-storage.md), [SSH hardening](../../ssh/ssh-hardening.md)
