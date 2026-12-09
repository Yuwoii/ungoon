#!/usr/bin/env bash
# Safari blocker list pipeline, step 1: fetch and verify every source into a dated work dir (note 09 §5.1 step 1).
#
#   scripts/safari-blocker/fetch.sh [WORKDIR]      default WORKDIR=/mnt/data/ungoon/safari-blocker/<UTC date>
#
# Writes WORKDIR/raw/ (never the repo; NUC root-disk rule):
#   gambling/          ESBK PDF + pdftotext, Gespa list + signature (verified), via scripts/gambling-list/build-candidates.sh
#   porn.hosts         Sinfonietta pornography-hosts at the pinned commit (sha256 pinned in config.json)
#   porn-license.txt   its MIT LICENSE at the same commit (sha256 pinned)
#   psl.dat            Public Suffix List at the pinned commit (sha256 pinned)
#   tranco.csv         Tranco list (pinned list id, sha256 pinned)
#   sources.json       URLs + sha256 of every raw file, fetch date. build.py reads only raw/ + repo files.
# Any download, pin or signature failure exits non-zero and writes nothing into sources.json: the last good
# work dir and the bundled lists stay as they are.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
DATE="$(date -u +%F)"
WORK="${1:-/mnt/data/ungoon/safari-blocker/$DATE}"
RAW="$WORK/raw"
CFG="$HERE/config.json"
for tool in curl openssl pdftotext python3 sha256sum; do
  command -v "$tool" >/dev/null || { echo "missing tool: $tool" >&2; exit 2; }
done
case "$RAW" in "$ROOT"/*) echo "refusing to write raw downloads inside the repo ($RAW)" >&2; exit 2;; esac
mkdir -p "$RAW"
rm -f "$RAW/sources.json"
cfg() { python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1]));
for k in sys.argv[2].split("."): d=d[k]
print(d)' "$CFG" "$1"; }

pinned() {  # pinned URL OUT SHA256
  curl -fsS --retry 2 -o "$2.tmp" "$1" || { echo "download failed: $1" >&2; exit 3; }
  local got; got="$(sha256sum "$2.tmp" | cut -d' ' -f1)"
  if [ "$got" != "$3" ]; then
    echo "sha256 mismatch for $1: got $got, pinned $3 (update the pin in config.json only after reviewing the change)" >&2
    rm -f "$2.tmp"; exit 4
  fi
  mv "$2.tmp" "$2"
}

# 1. Gambling: ESBK + Gespa (signature + key pin), reused unchanged from the WB-2 helper.
"$ROOT/scripts/gambling-list/build-candidates.sh" "$RAW/gambling" >"$RAW/gambling.log" 2>&1 \
  || { cat "$RAW/gambling.log" >&2; echo "gambling fetch/verify failed (see above)" >&2; exit 5; }
grep -q '^Verified OK' "$RAW/gambling.log" || { echo "Gespa signature not verified" >&2; exit 5; }

# 2. Porn list + licence, PSL: raw.githubusercontent.com at pinned commits.
GH=https://raw.githubusercontent.com
porn_repo="$(cfg porn.repo)"; porn_repo="${porn_repo#https://github.com/}"
PORN_URL="$GH/$porn_repo/$(cfg porn.commit)/$(cfg porn.file)"
LIC_URL="$GH/$porn_repo/$(cfg porn.commit)/$(cfg porn.license_file)"
psl_repo="$(cfg psl.repo)"; psl_repo="${psl_repo#https://github.com/}"
PSL_URL="$GH/$psl_repo/$(cfg psl.commit)/$(cfg psl.file)"
TRANCO_URL="https://tranco-list.eu/download/$(cfg tranco.list_id)/$(cfg tranco.top)"
pinned "$PORN_URL" "$RAW/porn.hosts" "$(cfg porn.sha256)"
pinned "$LIC_URL" "$RAW/porn-license.txt" "$(cfg porn.license_sha256)"
pinned "$PSL_URL" "$RAW/psl.dat" "$(cfg psl.sha256)"
pinned "$TRANCO_URL" "$RAW/tranco.csv" "$(cfg tranco.sha256)"

# 3. sources.json (written last: its presence marks a complete, verified fetch).
python3 -I - "$RAW" "$DATE" "$PORN_URL" "$LIC_URL" "$PSL_URL" "$TRANCO_URL" <<'PY'
import hashlib, json, os, re, sys
raw, date, porn, lic, psl, tranco = sys.argv[1:]
def sha(p):
    with open(os.path.join(raw, p), "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()
esbk_url = open(os.path.join(raw, "gambling/esbk.url")).read().strip()
serial = re.search(r"^#Serial:\s*(\S+)", open(os.path.join(raw, "gambling/gespa_blocklist.txt")).read(), re.M)
esbk_date = re.search(r"sperrliste-(\d{4}-\d{2}-\d{2})", esbk_url)
out = {
    "fetched": date,
    "sources": [
        {"id": "esbk", "url": esbk_url, "file": "gambling/esbk.pdf", "sha256": sha("gambling/esbk.pdf"),
         "note": "ESBK blocklist of %s (pdftotext -layout)" % (esbk_date.group(1) if esbk_date else "?")},
        {"id": "gespa", "url": "https://blocklist.gespa.ch/gespa_blocklist.txt", "file": "gambling/gespa_blocklist.txt",
         "sha256": sha("gambling/gespa_blocklist.txt"),
         "note": "Gespa serial %s, RSA/SHA-256 signature verified, key pinned" % (serial.group(1) if serial else "?")},
        {"id": "porn", "url": porn, "file": "porn.hosts", "sha256": sha("porn.hosts"), "note": "Sinfonietta pornography-hosts, MIT"},
        {"id": "porn-license", "url": lic, "file": "porn-license.txt", "sha256": sha("porn-license.txt"), "note": "MIT notice"},
        {"id": "psl", "url": psl, "file": "psl.dat", "sha256": sha("psl.dat"), "note": "guard only"},
        {"id": "tranco", "url": tranco, "file": "tranco.csv", "sha256": sha("tranco.csv"), "note": "review report only"},
    ],
}
with open(os.path.join(raw, "sources.json"), "w") as f:
    json.dump(out, f, indent=2, sort_keys=True)
    f.write("\n")
PY
echo "fetched + verified into $RAW"
sed -n 's/^ESBK: /   ESBK: /p; s/^Gespa: /   Gespa: /p; s/^esbk=/   esbk=/p' "$RAW/gambling.log"
