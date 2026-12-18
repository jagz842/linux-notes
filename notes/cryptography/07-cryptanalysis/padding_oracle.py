#!/usr/bin/env python3
"""CBC padding-oracle attack against a simulated vulnerable server. Lab use only."""
import os
from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes
from cryptography.hazmat.primitives import padding

KEY = os.urandom(16)                       # Known only to the "server"

def server_encrypt(plaintext: bytes) -> bytes:
    iv = os.urandom(16)
    p = padding.PKCS7(128).padder()
    enc = Cipher(algorithms.AES(KEY), modes.CBC(iv)).encryptor()
    return iv + enc.update(p.update(plaintext) + p.finalize()) + enc.finalize()

def oracle(ct: bytes) -> bool:
    """The flaw: the server reveals whether padding was valid (different error, status, or timing)."""
    iv, body = ct[:16], ct[16:]
    dec = Cipher(algorithms.AES(KEY), modes.CBC(iv)).decryptor()
    data = dec.update(body) + dec.finalize()
    try:
        u = padding.PKCS7(128).unpadder(); u.update(data); u.finalize()
        return True
    except ValueError:
        return False

def attack_block(prev: bytes, block: bytes) -> bytes:
    """Recover one plaintext block using only the oracle."""
    inter = bytearray(16)                  # AES-decrypt(block), before XOR with prev
    for pad in range(1, 17):
        i = 16 - pad
        for guess in range(256):
            forged = bytearray(16)
            for j in range(i + 1, 16):
                forged[j] = inter[j] ^ pad
            forged[i] = guess
            if oracle(bytes(forged) + block):
                if pad == 1:               # Rule out an accidental longer padding
                    forged[i - 1] ^= 1
                    if not oracle(bytes(forged) + block):
                        continue
                inter[i] = guess ^ pad
                break
    return bytes(a ^ b for a, b in zip(inter, prev))

if __name__ == "__main__":
    ct = server_encrypt(b"user=alice;role=admin;session=7f3a9c")
    blocks = [ct[i:i + 16] for i in range(0, len(ct), 16)]
    calls = 0
    real_oracle = oracle
    def counting(c):
        global calls; calls += 1; return real_oracle(c)
    oracle = counting
    recovered = b"".join(attack_block(blocks[k - 1], blocks[k]) for k in range(1, len(blocks)))
    print("Recovered:", recovered[:-recovered[-1]])
    print("Oracle queries:", calls)
