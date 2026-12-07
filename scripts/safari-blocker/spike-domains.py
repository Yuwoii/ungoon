#!/usr/bin/env python3
"""Slice 0 spike only: write a deterministic test list of 100,000 domains for the Safari blocker load tests.

Usage: python3 spike-domains.py OUT.txt   (macOS Python 3.9 and Linux; stdlib only)

The first lines are real test domains (they must be blocked on the phone), then synthetic
domains that look like real ones. Lowercase ASCII only, no duplicates, same bytes every run.
Not the real block list: that is slice 2 (careful porn list + ESBK/Gespa).
"""
import hashlib
import sys

FIXED = [
    "bet365.com",        # test 3: www., m. and paths must be blocked
    "pokerstars.ch",     # test 3: a Swiss gambling site
    "xn--bcher-kva.de",  # test 3: Punycode (bücher.de)
]
TLDS = ["com", "net", "ch", "de", "org", "io", "co.uk", "xyz", "info", "fr"]
TOTAL = 100_000


def synthetic(i: int) -> str:
    h = hashlib.sha256(f"ungoon-spike-{i}".encode()).hexdigest()
    letters = "".join(chr(ord("a") + int(c, 16) % 26) for c in h[:12])
    return f"{letters[: 6 + int(h[12], 16) % 7]}{i % 97}.{TLDS[int(h[13], 16) % len(TLDS)]}"


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit("usage: spike-domains.py OUT.txt")
    seen, out = set(), []
    for d in FIXED:
        seen.add(d)
        out.append(d)
    i = 0
    while len(out) < TOTAL:
        d = synthetic(i)
        i += 1
        if d not in seen:
            seen.add(d)
            out.append(d)
    assert all(d == d.lower() and d.isascii() for d in out)
    with open(sys.argv[1], "w", encoding="ascii") as f:
        f.write("\n".join(out) + "\n")
    print(f"wrote {len(out)} domains to {sys.argv[1]}")


if __name__ == "__main__":
    main()
