#!/usr/bin/env bash
# Guard tests for the list pipeline (note 09 §10 "Pipeline"). Needs a fetched work dir; no network.
#
#   scripts/safari-blocker/test-guards.sh WORKDIR        (the folder `pipeline.py fetch` wrote)
#
# Each case copies WORKDIR to a temp folder outside the repo, breaks one input, runs `build --install` and expects:
# a non-zero exit, the guard's message, and byte-identical files in apps/ios/App/Resources/blocker/ (last good kept).
# The repo files (allowlist.tsv, never-block.txt, …) are not touched.
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
BUNDLE="$ROOT/apps/ios/App/Resources/blocker"
WORK="${1:?usage: test-guards.sh WORKDIR}"
[ -f "$WORK/fetch.json" ] || { echo "no fetch.json in $WORK (run pipeline.py fetch first)" >&2; exit 2; }
[ -f "$BUNDLE/manifest.json" ] || { echo "no shipped lists in $BUNDLE (run pipeline.py build --install first)" >&2; exit 2; }
VERSION="$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["version"])' "$BUNDLE/manifest.json")"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/ungoon-guard-test.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
bundle_sum() { cat "$BUNDLE/gambling.txt" "$BUNDLE/porn.txt" "$BUNDLE/manifest.json" | openssl dgst -sha256; }
BEFORE="$(bundle_sum)"
failed=0

# case NAME EXPECTED_MESSAGE_REGEX  (stdin = Python that edits the copy; `work` is its path, `resha(name)` re-records
# a changed file's sha256 in fetch.json so that only the guard under test can catch the change)
case_fails() {
  local name="$1" pattern="$2" copy="$TMP/$1"
  cp -R "$WORK" "$copy"
  { cat <<'PY'; cat; } | python3 -I - "$copy" || { echo "FAIL  $name: could not prepare the broken input"; failed=1; return; }
import hashlib, json, os, re, subprocess, sys
work = sys.argv[1]
def resha(name):
    path = os.path.join(work, "fetch.json")
    record = json.load(open(path))
    entry = record["sources"][name]
    entry["sha256"] = hashlib.sha256(open(os.path.join(work, entry["file"]), "rb").read()).hexdigest()
    json.dump(record, open(path, "w"), indent=2, sort_keys=True)
def esbk_rows():
    path = os.path.join(work, "esbk", "esbk.txt")
    return path, open(path, encoding="utf-8").read().split("\n")
ROW = re.compile(r"^\s*\S+\.\S+\s+(\d{2})\.(\d{2})\.(\d{4})\s*$")
PY
  local output status
  output="$(python3 -I "$HERE/pipeline.py" build "$copy" --version "$VERSION" --install 2>&1)"; status=$?
  if [ "$status" -eq 0 ]; then echo "FAIL  $name: the build passed"; failed=1
  elif ! grep -qE "$pattern" <<<"$output"; then echo "FAIL  $name: no '$pattern' in the output:"; echo "$output" | tail -5; failed=1
  elif [ "$(bundle_sum)" != "$BEFORE" ]; then echo "FAIL  $name: the shipped lists changed"; failed=1
  else echo "ok    $name: exit $status, $(grep -E "$pattern" <<<"$output" | head -1 | cut -c1-150)"; fi
}

case_fails gespa-bad-signature 'Gespa signature does NOT verify' <<'PY'
open(os.path.join(work, "gespa", "gespa_blocklist.txt"), "a").write("injected-example-casino.com\n")
resha("gespa")
PY

case_fails gespa-other-key 'Gespa public key changed' <<'PY'
folder = os.path.join(work, "gespa")
key = os.path.join(folder, "attacker.pem")
subprocess.run(["openssl", "genpkey", "-algorithm", "RSA", "-pkeyopt", "rsa_keygen_bits:2048", "-out", key], check=True, stderr=subprocess.DEVNULL)
subprocess.run(["openssl", "pkey", "-in", key, "-pubout", "-out", os.path.join(folder, "blocklist.gespa.ch.pub")], check=True)
open(os.path.join(folder, "gespa_blocklist.txt"), "a").write("injected-example-casino.com\n")
sig = subprocess.run(["openssl", "dgst", "-sha256", "-sign", key, os.path.join(folder, "gespa_blocklist.txt")], check=True, stdout=subprocess.PIPE).stdout
import base64
open(os.path.join(folder, "gespa_blocklist.txt.sign"), "wb").write(base64.b64encode(sig))
resha("gespa")
PY

case_fails pinned-source-changed "source 'porn': .* does not match the pin in sources.json" <<'PY'
open(os.path.join(work, "porn", "hosts"), "a").write("0.0.0.0 injected-example.com\n")
resha("porn")
PY

case_fails source-changed-after-fetch "source 'esbk': .* changed since fetch" <<'PY'
open(os.path.join(work, "esbk", "esbk.txt"), "a").write("  injected-example-casino.com   24.11.2020\n")
PY

case_fails source-not-verified "source 'gespa' was not fetched or not verified" <<'PY'
path = os.path.join(work, "fetch.json")
record = json.load(open(path))
record["sources"]["gespa"] = {"ok": False, "error": "simulated download failure"}
json.dump(record, open(path, "w"))
PY

case_fails never-block-injected 'NEVER-BLOCK: admin\.ch would block' <<'PY'
path, lines = esbk_rows()
lines += ["  admin.ch                24.11.2020", "  mail.google.com         24.11.2020", ""]
open(path, "w", encoding="utf-8").write("\n".join(lines))
resha("esbk")
PY

case_fails top-site-injected 'TRANCO: .* is rank [0-9]+ of the top sites' <<'PY'
top = [line.strip().split(",")[1] for line in open(os.path.join(work, "tranco", "top.csv"))][200:260]
path, lines = esbk_rows()
lines += ["  %s      24.11.2020" % domain for domain in top] + [""]
open(path, "w", encoding="utf-8").write("\n".join(lines))
resha("esbk")
PY

case_fails esbk-row-without-date 'ESBK: 1 row\(s\) without a date column' <<'PY'
path, lines = esbk_rows()
lines += ["  nodate-example-casino.com", ""]
open(path, "w", encoding="utf-8").write("\n".join(lines))
resha("esbk")
PY

case_fails count-out-of-range 'COUNT: [0-9]+ keys, allowed' <<'PY'
path, lines = esbk_rows()
rows = [line for line in lines if ROW.match(line)]
newest = max(ROW.match(line).group(3, 2, 1) for line in rows)
keep = set(rows[:1100]) | {line for line in rows if ROW.match(line).group(3, 2, 1) == newest}
open(path, "w", encoding="utf-8").write("\n".join(line for line in lines if not ROW.match(line) or line in keep))
resha("esbk")
PY

case_fails diff-over-limit 'DIFF: churn [0-9.]+ % against the shipped list is over 15 %' <<'PY'
path, lines = esbk_rows()
rows = [line for line in lines if ROW.match(line)]
newest = max(ROW.match(line).group(3, 2, 1) for line in rows)
drop = set([line for line in rows if ROW.match(line).group(3, 2, 1) != newest][:1100])
open(path, "w", encoding="utf-8").write("\n".join(line for line in lines if line not in drop))
resha("esbk")
PY

if [ "$(bundle_sum)" != "$BEFORE" ]; then echo "FAIL  the shipped lists changed during the tests: rebuild them" >&2; failed=1; fi
[ "$failed" -eq 0 ] && echo "guard tests: all cases held, shipped lists untouched" || { echo "guard tests: FAILED" >&2; exit 1; }
