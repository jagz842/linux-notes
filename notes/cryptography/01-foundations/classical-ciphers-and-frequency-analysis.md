# Classical ciphers and frequency analysis

Added: 2026-12-18
Topic: cryptography/01-foundations
Status: to-review

[Cryptography roadmap](../README.md)

## A cipher that cost a queen her head

In 1586, Mary, Queen of Scots, was imprisoned in England. She wrote to the conspirators of the Babington Plot in a substitution cipher, a code that replaced each letter with a symbol. Her letters were intercepted and passed to Thomas Phelippes, who broke the cipher using **frequency analysis**: the most common symbol stood for E, the next for T, and so on. The decrypted letters, in which Mary approved the plot to assassinate Elizabeth I, were used at her trial, and she was executed in 1587.

The cipher looked secure to its users. It wasn't, because it preserved the statistics of the language underneath. Every classical cipher fails for some version of that reason, and modern ciphers are designed specifically so that it can't happen.

## What I learned

### The classical ciphers

| Cipher | How it works | Key space | How it breaks |
| --- | --- | --- | --- |
| Caesar | Shift every letter by the same amount | 25 | Try every shift |
| Monoalphabetic substitution | Replace each letter with a fixed other letter | 26! ≈ 4 × 10²⁶ | Frequency analysis. The huge key space doesn't help |
| Vigenère | Shift each letter by the matching letter of a repeating keyword | 26^(key length) | Find the key length, then frequency-analyze each column |
| One-time pad | Random key as long as the message, never reused | Unlimited | Unbreakable if used correctly; breaks completely on reuse |
| Enigma (1930s–1940s) | Rotors that change the substitution on every key press | About 10²³ settings in military use | Operator habits, known plaintexts ("cribs"), and electromechanical search |

The monoalphabetic row is the key lesson: **a big key space is necessary but not sufficient**. If the ciphertext leaks structure, the attacker never needs to search the keys.

### Frequency analysis

English letters have a stable distribution: E about 12.7%, T 9.1%, A 8.2%, and Z under 0.1%. A substitution cipher moves these frequencies to other letters but keeps the shape. A Caesar shift of 3 applied to a 576-letter English paragraph made `H` (from E) and `W` (from T) the two most common letters, which gives away the key immediately.

### Breaking Vigenère

Vigenère, called *le chiffre indéchiffrable*, resisted attack for about 300 years until Charles Babbage broke it privately in the 1850s and Friedrich Kasiski published a method in 1863. The modern approach:

1. **Find the key length.** Split the ciphertext into `k` columns, one for each key position. When `k` is correct, each column is a simple Caesar cipher and looks like English. The **index of coincidence** (IoC) measures this: about 0.066 for English and 0.038 for random letters.
2. **Solve each column.** Each column is a Caesar cipher. Try all 26 shifts and pick the one whose letter frequencies best match English, measured with a chi-squared score.

### Why modern ciphers resist this

| Property | Classical cipher | AES |
| --- | --- | --- |
| Unit of encryption | One letter | 128-bit block, with every output bit depending on every input and key bit |
| Statistics preserved | Yes | No. Output is indistinguishable from random |
| Effect of one changed input bit | One changed letter | About half the output bits change (avalanche) |
| Security argument | "Nobody has broken it yet" | Decades of public cryptanalysis with large safety margins |

ECB mode reintroduces the classical weakness at block level, since identical blocks still give identical output. See [How encryption works](how-encryption-works.md#2-see-ecb-leak-patterns).

## Why it matters

- It shows that cipher security depends on hiding structure, not only on key-space size.
- The same statistical thinking finds weaknesses in modern systems, such as ECB images, compressed-then-encrypted data (the CRIME and BREACH attacks), and traffic analysis of encrypted packet sizes.
- Classical cryptanalysis is the standard first category in CTF competitions.

## Example or commands

Save as `vigenere.py`. Tested with Python 3.12.

```python
#!/usr/bin/env python3
"""Encrypt, decrypt, and break the Vigenere cipher (letters A-Z only)."""
import string, sys

ENGLISH = [8.2, 1.5, 2.8, 4.3, 12.7, 2.2, 2.0, 6.1, 7.0, 0.15, 0.77, 4.0, 2.4,
           6.7, 7.5, 1.9, 0.095, 6.0, 6.3, 9.1, 2.8, 0.98, 2.4, 0.15, 2.0, 0.074]

def clean(text):
    return "".join(c for c in text.upper() if c in string.ascii_uppercase)

def shift(text, key, sign):
    return "".join(chr((ord(c) - 65 + sign * (ord(key[i % len(key)]) - 65)) % 26 + 65)
                   for i, c in enumerate(text))

def ioc(text):
    """Index of coincidence: about 0.066 for English, 0.038 for random letters."""
    n = len(text)
    return sum(text.count(c) * (text.count(c) - 1) for c in set(text)) / (n * (n - 1))

def guess_key_length(ct, max_len=12):
    scores = {k: sum(ioc(ct[i::k]) for i in range(k)) / k for k in range(1, max_len + 1)}
    for k, s in scores.items():
        print(f"  key length {k:2}: average IoC {s:.3f}")
    return min((k for k, s in scores.items() if s > 0.058), default=1)

def best_shift(column):
    def chi2(s):
        dec = shift(column, chr(65 + s), -1)
        return sum((dec.count(chr(65 + i)) - len(dec) * f / 100) ** 2 / (len(dec) * f / 100)
                   for i, f in enumerate(ENGLISH))
    return min(range(26), key=chi2)

if __name__ == "__main__":
    ct = clean(sys.stdin.read())
    k = guess_key_length(ct)
    key = "".join(chr(65 + best_shift(ct[i::k])) for i in range(k))
    print("Key:", key)
    print("Plaintext:", shift(ct, key, -1)[:120], "...")
```

Encrypt a paragraph of at least a few hundred letters of English with the key `LINUX`, then break it:

```bash
python3 -c "import vigenere; print(vigenere.shift(vigenere.clean(open('plain.txt').read()), 'LINUX', 1))" > cipher.txt
python3 vigenere.py < cipher.txt
```

```text
  key length  1: average IoC 0.042
  key length  4: average IoC 0.041
  key length  5: average IoC 0.066
  key length 10: average IoC 0.067
Key: LINUX
Plaintext: THEBACKUPSERVERINTHESECONDRACKFAILEDITSNIGHTLYJOBAGAINANDTHEOPERATIONSTEAMSPENTTHEMORNINGTRACINGTHEFAULT ...
```

(Some key lengths omitted.) Lengths 5 and 10 both score like English, because a multiple of the real key length also works. The script picks the smallest.

## Verification

Run on 2026-12-18 against a 576-letter paragraph about a backup failure. The script found key length 5 and recovered `LINUX` and the full plaintext. Short texts (under about 100 letters per key position) make the frequency step unreliable.

## Gotchas and follow-up

- The script ignores spaces and punctuation. Real historical ciphertexts often need manual cleanup first.
- Frequency tables differ by language. Change `ENGLISH` for other languages.
- [ ] Break a monoalphabetic substitution cipher by hand using letter frequencies and common words.
- [ ] Next: [AES and block cipher modes](../02-symmetric/aes-and-block-cipher-modes.md).

## Sources and related notes

- The National Archives (UK), Mary Queen of Scots cipher letters: <https://www.nationalarchives.gov.uk/education/resources/mary-queen-of-scots/>
- Simon Singh, *The Code Book* (1999), chapters 1–4
- Cryptopals challenge 6, breaking repeating-key XOR (the same idea in bytes): <https://cryptopals.com/sets/1/challenges/6>
- Related: [The math you need](math-for-cryptography.md), [How encryption works](how-encryption-works.md)
