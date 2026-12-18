#!/usr/bin/env python3
"""Recover a secret token through a timing leak in an early-exit comparison. Lab use only."""
import hmac, secrets, string, time

SECRET = "".join(secrets.choice(string.ascii_lowercase) for _ in range(6))

def insecure_check(guess: str) -> bool:
    if len(guess) != len(SECRET):
        return False
    for a, b in zip(guess, SECRET):
        if a != b:
            return False                  # Exits early: time depends on how many characters match
        time.sleep(0.0002)                # Stands in for per-character work, amplified for the demo
    return True

def secure_check(guess: str) -> bool:
    return hmac.compare_digest(guess.encode(), SECRET.encode())   # Constant time

def measure(check, guess, tries=5):
    best = float("inf")
    for _ in range(tries):
        t = time.perf_counter(); check(guess); best = min(best, time.perf_counter() - t)
    return best

known = ""
for pos in range(len(SECRET)):
    pad = "a" * (len(SECRET) - pos - 1)
    known += max(string.ascii_lowercase, key=lambda c: measure(insecure_check, known + c + pad))
print("secret   :", SECRET)
print("recovered:", known, "->", insecure_check(known))
