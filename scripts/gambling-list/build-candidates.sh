#!/usr/bin/env bash
# NUC helper for the WB-2 gambling list (Improvement Round 1, Step 4). Downloads the two official Swiss blocklists,
# verifies the Gespa list's signature, extracts the ESBK PDF with pdftotext and writes ONE candidate CSV with a source
# column. A person then picks the shipped entries by hand into apps/ios/App/Resources/gambling-domains.json.
#
# The official lists (~4,100 ESBK + ~1,040 Gespa domains) are NEVER copied into the repo or the app: everything lands
# in $WORK (default /mnt/data/ungoon/gambling-list/<date>, outside the checkout). See README.md.
#
# Usage: scripts/gambling-list/build-candidates.sh [WORKDIR]
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
WORK="${1:-/mnt/data/ungoon/gambling-list/$(date -u +%F)}"
ESBK_PAGE="https://www.esbk.admin.ch/de/nicht-bewilligte-online-spiele"
GESPA="https://blocklist.gespa.ch"
# SHA-256 of the DER-encoded Gespa RSA public key (blocklist.gespa.ch.pub, checked 2026-12-05; the file also carries
# Gespa's certificate, QuoVadis Swiss Regulated CA G3, valid until 2027-05-03). The key is downloaded from the same
# host as the list, so it is pinned here: a changed key stops the script instead of being trusted silently.
GESPA_KEY_SHA256="4955d7fad869e30d7157dd0c646729fa5243cac050b39438d7678ae90a7a754b"

for tool in curl openssl pdftotext python3; do
  command -v "$tool" >/dev/null || { echo "missing tool: $tool" >&2; exit 2; }
done
mkdir -p "$WORK"
cd "$WORK"

# 1. ESBK: the newest dated "sperrliste-YYYY-MM-DD-dfi.pdf" linked from the ESBK page (PDF only, about quarterly).
pdf_url="$(curl -fsS "$ESBK_PAGE" | grep -oE 'https://www\.esbk\.admin\.ch/dam/[^"]*/sperrliste-[0-9]{4}-[0-9]{2}-[0-9]{2}-dfi\.pdf' |
  sort -u | awk -F/ '{print $NF" "$0}' | sort | tail -1 | cut -d' ' -f2)"
[ -n "$pdf_url" ] || { echo "no ESBK PDF link found on $ESBK_PAGE (page layout changed?)" >&2; exit 3; }
echo "ESBK: $pdf_url"
curl -fsS -o esbk.pdf "$pdf_url"
echo "$pdf_url" > esbk.url
pdftotext -layout esbk.pdf esbk.txt

# 2. Gespa: signed plain-text list. Verify the key pin, then the RSA/SHA-256 signature, before reading a line.
for f in gespa_blocklist.txt gespa_blocklist.txt.sign blocklist.gespa.ch.pub; do curl -fsS -o "$f" "$GESPA/$f"; done
key_sha="$(openssl pkey -pubin -in blocklist.gespa.ch.pub -outform DER | sha256sum | cut -d' ' -f1)"
if [ "$key_sha" != "$GESPA_KEY_SHA256" ]; then
  echo "Gespa public key changed ($key_sha). Check it with Gespa before updating GESPA_KEY_SHA256." >&2
  exit 4
fi
base64 -d gespa_blocklist.txt.sign > gespa_blocklist.sig
openssl dgst -sha256 -verify blocklist.gespa.ch.pub -signature gespa_blocklist.sig gespa_blocklist.txt
echo "Gespa: $(grep '^#Serial' gespa_blocklist.txt)"

# 3. One CSV: domain, source (esbk|gespa|esbk+gespa), date first listed by ESBK, whether it is already shipped.
python3 -I "$HERE/candidates.py" \
  --esbk esbk.txt --gespa gespa_blocklist.txt \
  --bundled "$ROOT/apps/ios/App/Resources/gambling-domains.json" \
  --out candidates.csv
echo "wrote $WORK/candidates.csv"
