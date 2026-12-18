#!/usr/bin/env python3
"""Toy Learning With Errors (LWE) encryption of single bits. Insecure: for learning only."""
import secrets

n, m, q = 16, 64, 3329            # q is the same modulus ML-KEM uses

def small():                       # Small noise in {-2..2}
    return secrets.randbelow(5) - 2

def keygen():
    s = [secrets.randbelow(q) for _ in range(n)]                          # secret vector
    A = [[secrets.randbelow(q) for _ in range(n)] for _ in range(m)]      # public random matrix
    b = [(sum(A[i][j] * s[j] for j in range(n)) + small()) % q for i in range(m)]  # b = A·s + e
    return s, (A, b)

def encrypt(pub, bit):
    A, b = pub
    r = [secrets.randbelow(2) for _ in range(m)]                           # random subset of rows
    u = [sum(r[i] * A[i][j] for i in range(m)) % q for j in range(n)]
    v = (sum(r[i] * b[i] for i in range(m)) + bit * (q // 2)) % q
    return u, v

def decrypt(s, ct):
    u, v = ct
    d = (v - sum(u[j] * s[j] for j in range(n))) % q                       # = bit*q/2 + small noise
    return 1 if q // 4 < d < 3 * q // 4 else 0

if __name__ == "__main__":
    s, pub = keygen()
    bits = [secrets.randbelow(2) for _ in range(1000)]
    ok = sum(decrypt(s, encrypt(pub, x)) == x for x in bits)
    print(f"{ok}/1000 bits decrypted correctly")
    A, b = pub
    print("Without noise, b - A·s would be all zeros. With noise:",
          [((b[i] - sum(A[i][j] * s[j] for j in range(n))) % q + 2) % q - 2 for i in range(8)])
