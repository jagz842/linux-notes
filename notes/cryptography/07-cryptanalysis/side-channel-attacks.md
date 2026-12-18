# Side-channel attacks: timing, cache, and power

Added: 2026-12-18
Topic: cryptography/07-cryptanalysis
Status: to-review

[Cryptography roadmap](../README.md)

## Stealing a VPN key by timing a chip

In November 2019, researchers published **TPM-FAIL**. Trusted Platform Modules are chips designed to keep keys safe even from the operating system. The researchers found that ECDSA signing on Intel's firmware TPM and on an STMicroelectronics TPM took slightly different amounts of time depending on the secret nonce. By collecting timings and applying lattice techniques, they recovered private keys, including, across a network, the authentication key of a strongSwan VPN server in about five hours.

The algorithm was sound and the chip was certified. The key leaked through **how long** the computation took. That is a side channel: information leaking from the physical or timing behavior of an implementation rather than from its inputs and outputs.

## What I learned

| Side channel | What leaks | Famous examples | Main defense |
| --- | --- | --- | --- |
| Timing | Execution time depends on secret data | Kocher (1996) on RSA; Lucky 13 (2013); TPM-FAIL (2019); KyberSlash (2024) | Constant-time code: no secret-dependent branches, memory indexes, or divisions |
| Cache | Which memory lines a victim touched | AES T-table attacks (2005); Flush+Reload (2014) | Hardware AES (AES-NI); constant-time code; no sharing of cores between tenants |
| Speculative execution | Data read speculatively, recovered through cache timing | Spectre and Meltdown (January 2018) | Microcode and kernel mitigations; process isolation |
| Power and electromagnetic | Power draw or EM emissions during computation | Smart-card key extraction; Hertzbleed (2022, CPU frequency scaling) | Masking, hardware countermeasures |
| Fault injection | Errors induced by voltage glitches, lasers, or Rowhammer | Bellcore attack on RSA-CRT (1997); Rowhammer bit flips | Verify results before output; ECC memory |
| Error messages | Different responses for different failures | Padding oracles (see [Padding oracles](padding-oracles.md)) | Uniform errors and timing |
| Size and compression | Ciphertext length reveals plaintext | CRIME and BREACH (2012–2013) | Don't compress secrets together with attacker-controlled data |

### Constant-time rules

1. No `if` on a secret value.
2. No array index computed from a secret (`table[secret]`).
3. No early exit when comparing secrets: compare every byte.
4. No division or modulo by secret values on CPUs where those are variable-time.
5. Let a vetted library do it: OpenSSL, libsodium, BoringSSL, and Go's `crypto` have spent years on this.

## Why it matters

- Shared hosting, cloud VMs, and containers put attacker code on the same physical CPU as yours. Cache and speculative attacks are realistic there.
- "Certified" or "hardware-protected" doesn't mean side-channel-free. Keep firmware updated.
- Your own code is most at risk in comparisons: tokens, HMACs, API keys.

## Example or commands

### A timing attack in Python

[`timing_attack.py`](timing_attack.py) recovers a random 6-letter secret through an early-exit comparison. The per-character delay is exaggerated so the effect is visible on a laptop; real attacks use many more measurements and statistics to detect nanosecond differences.

```bash
python3 notes/cryptography/07-cryptanalysis/timing_attack.py
```

```text
secret   : yllise
recovered: yllise -> True
```

| Function | Behavior | Leaks? |
| --- | --- | --- |
| `insecure_check` | Returns at the first mismatch | Yes: more matching characters take longer |
| `secure_check` (`hmac.compare_digest`) | Compares every byte regardless | No |

The attack needs only `26 × 6 × 5` timed guesses instead of 26⁶ ≈ 309 million.

### Check CPU mitigations on Linux

```bash
grep -r . /sys/devices/system/cpu/vulnerabilities/
lscpu | grep -i -A20 vulnerab
```

| Status text | Meaning |
| --- | --- |
| `Not affected` | CPU isn't vulnerable |
| `Mitigation: ...` | Kernel or microcode mitigation is active |
| `Vulnerable` | No mitigation. Update microcode (`intel-microcode` or `amd64-microcode`) and the kernel |
| `Vulnerable: SMT vulnerable` | Hyper-threading lets sibling threads leak; consider disabling SMT for multi-tenant hosts |

## Verification

`timing_attack.py` was run on 2026-12-18 with Python 3.12 and recovered the secret. The `/sys/devices/system/cpu/vulnerabilities/` files exist on this Ubuntu 24.04 kernel and are readable without root.

## Gotchas and follow-up

- Disabling mitigations with `mitigations=off` on the kernel command line gains speed and reopens these attacks. Only do it on single-tenant systems you control.
- Network jitter doesn't stop timing attacks. It only means more samples.
- [ ] Run `grep -r . /sys/devices/system/cpu/vulnerabilities/` on each lab host and record unmitigated issues.
- [ ] Next: [Padding oracles](padding-oracles.md).

## Sources and related notes

- TPM-FAIL (2019): <https://tpm.fail/>
- Kocher, *Timing Attacks on Implementations of Diffie-Hellman, RSA, DSS, and Other Systems* (1996): <https://paulkocher.com/doc/TimingAttacks.pdf>
- Meltdown and Spectre: <https://meltdownattack.com/>
- Linux kernel documentation, hardware vulnerabilities: <https://docs.kernel.org/admin-guide/hw-vuln/index.html>
- Related: [HMAC](../03-hashing/hmac-message-authentication.md), [ML-KEM and KyberSlash](../06-post-quantum/ml-kem-lattice-key-exchange.md)
