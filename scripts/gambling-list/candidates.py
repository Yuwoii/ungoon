"""Merge the ESBK (pdftotext output) and Gespa blocklists into one candidate CSV. Stdlib only; run with python3 -I.

Columns: domain, source (esbk | gespa | esbk+gespa), esbk_listed_since (YYYY-MM-DD or empty), shipped (yes/no:
already in gambling-domains.json). Sorted by domain. The CSV stays outside the repo (see README.md).
"""

import argparse
import csv
import json
import re
import sys

# One ESBK row in `pdftotext -layout`: "  domain.tld      24.11.2026"
ESBK_ROW = re.compile(r"^\s*([a-z0-9][a-z0-9.-]*\.[a-z]{2,})\s+(\d{2})\.(\d{2})\.(\d{4})\s*$", re.I)
DOMAIN = re.compile(r"^[a-z0-9][a-z0-9.-]*\.[a-z]{2,}$")


def read_esbk(path):
    found = {}
    with open(path, encoding="utf-8", errors="replace") as handle:
        for line in handle:
            match = ESBK_ROW.match(line)
            if match:
                domain, day, month, year = match.groups()
                found[domain.lower()] = f"{year}-{month}-{day}"
    return found


def read_gespa(path):
    found = set()
    with open(path, encoding="utf-8") as handle:
        for line in handle:
            line = line.strip().lower()
            if line and not line.startswith("#") and DOMAIN.match(line):
                found.add(line)
    return found


def read_bundled(path):
    try:
        with open(path, encoding="utf-8") as handle:
            return {entry["domain"].lower() for entry in json.load(handle)["entries"]}
    except FileNotFoundError:
        return set()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--esbk", required=True)
    parser.add_argument("--gespa", required=True)
    parser.add_argument("--bundled", required=True)
    parser.add_argument("--out", required=True)
    args = parser.parse_args()

    esbk = read_esbk(args.esbk)
    gespa = read_gespa(args.gespa)
    if len(esbk) < 1000 or len(gespa) < 300:
        # Both lists had thousands / about a thousand rows on 2026-12-05; far fewer means the format changed.
        sys.exit(f"suspiciously short lists (esbk={len(esbk)}, gespa={len(gespa)}): check the parser")
    shipped = read_bundled(args.bundled)

    with open(args.out, "w", newline="", encoding="utf-8") as handle:
        writer = csv.writer(handle)
        writer.writerow(["domain", "source", "esbk_listed_since", "shipped"])
        for domain in sorted(set(esbk) | gespa):
            source = "+".join(name for name, hit in (("esbk", domain in esbk), ("gespa", domain in gespa)) if hit)
            writer.writerow([domain, source, esbk.get(domain, ""), "yes" if domain in shipped else "no"])
    print(f"esbk={len(esbk)} gespa={len(gespa)} union={len(set(esbk) | gespa)} shipped={len(shipped)}")


if __name__ == "__main__":
    main()
