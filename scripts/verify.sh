#!/usr/bin/env bash
# Run every check this host can run.
#   Both hosts: UngoonCore swift test, config sanity, PHASE marker, privacy scan (brief D7) of backend/, api/ and the
#   client payload/service code, backend column allowlist (JSON == pgTAP list), helplines.json `checked` ≤ 90 days,
#   no user-visible "SOS" in the app or extensions (scripts/check-no-sos.sh), why-media guards (no media in
#   Services/ or Extensions/, no required-reason APIs, no photoLibrary:, no photo/camera/mic keys, pinned privacy
#   manifests; scripts/check-why-media-guards.sh), bundled Safari blocker lists (scripts/safari-blocker/check-lists.py), URL filter
#   dataset builder tests (scripts/url-filter/test_build_dataset.py), no URL filter report endpoint in Swift code,
#   push loc-keys in the String Catalog (scripts/check-push-keys.sh), store build without TestFlight-only code or
#   placeholder text (scripts/check-store-build.sh + archive-check self-test, R2-3).
#   If available: Supabase local stack (db reset + test db), Edge Function deno tests, OpenAPI lint.
#   macOS: also xcodegen + xcodebuild test of the Simulator spec (project.yml); missing xcodegen is a skip.
# Exits non-zero on the first failing check. Missing tools are reported as "skipped", never as failures.
set -euo pipefail
cd "$(dirname "$0")/.."
skip() { echo "   skipped: $*"; }
# macOS: non-login SSH shells do not source the Homebrew shellenv, so xcodegen / swiftlint are missing from PATH.
if [ "$(uname)" = Darwin ]; then
  for d in /usr/local/bin /opt/homebrew/bin; do
    if [ -d "$d" ]; then case ":$PATH:" in *":$d:"*) ;; *) PATH="$d:$PATH";; esac; fi
  done
  export PATH
fi
# `timeout` is GNU coreutils: present on Linux, absent on stock macOS (Homebrew coreutils installs it as `gtimeout`).
# Without either, the command runs with no time limit.
with_timeout() {
  local seconds="$1"; shift
  if command -v timeout >/dev/null; then timeout "$seconds" "$@"
  elif command -v gtimeout >/dev/null; then gtimeout "$seconds" "$@"
  else "$@"; fi
}
[ -f "$HOME/.local/share/swiftly/env.sh" ] && . "$HOME/.local/share/swiftly/env.sh"

echo "== UngoonCore: swift test"
if command -v swift >/dev/null; then
  (cd apps/ios/Packages/UngoonCore && swift test 2>&1 | tail -3; exit "${PIPESTATUS[0]}")
else skip "swift not on PATH"; fi

echo "== config"
python3 -m json.tool .claude/settings.json >/dev/null && python3 -m json.tool .mcp.json >/dev/null && echo "   json ok"
python3 -m json.tool apps/ios/App/Resources/Localizable.xcstrings >/dev/null && echo "   String Catalog ok"
# Every key needs German (Mac walk 2026-12-05, W-02: 258 keys had none, so German screens mixed both languages).
python3 - <<'PY' || { echo "   FAIL: String Catalog keys without German (list above)" >&2; exit 1; }
import json, sys
strings = json.load(open("apps/ios/App/Resources/Localizable.xcstrings"))["strings"]
missing = [k for k, v in strings.items() if "de" not in v.get("localizations", {})]
for key in missing[:20]:
    print("   no German:", repr(key))
print("   String Catalog: %d keys, %d without German" % (len(strings), len(missing)))
sys.exit(1 if missing else 0)
PY
if python3 -c 'import yaml' 2>/dev/null; then
  python3 -c 'import yaml; [yaml.safe_load(open(f)) for f in ("apps/ios/project.yml","apps/ios/project.screentime.yml","api/openapi.yaml")]; print("   yaml parses")' \
    || { echo "   FAIL: YAML does not parse" >&2; exit 1; }
else skip "PyYAML missing"; fi
grep -E '^PHASE: ' CLAUDE.md | sed 's/^/   /'
grep -qE '^PHASE: [01]( |$)' CLAUDE.md || { echo "   FAIL: CLAUDE.md has no 'PHASE: 0 …' or 'PHASE: 1 …' line" >&2; exit 1; }
# Every phase: project.yml is the Simulator spec; Family Controls belongs in project.screentime.yml only.
if grep -qE 'family-controls|UNGOON_FAMILY_CONTROLS' apps/ios/project.yml; then
  echo "   FAIL: project.yml references Family Controls (use project.screentime.yml)" >&2; exit 1
fi

echo "== helplines freshness (PF-30 release gate)"
scripts/check-helplines-fresh.sh

echo "== no user-visible \"SOS\" (SO-1)"
scripts/check-no-sos.sh

echo "== why media stays on this phone (SO-3, PR-2)"
scripts/check-why-media-guards.sh

echo "== push loc-keys in the String Catalog (PR-5, NFR-9: every key push.ts can send, en + de)"
scripts/check-push-keys.sh

echo "== Safari blocker lists (Step 7: format, sha256 and counts == manifest, never-block, not in project.yml)"
python3 -I scripts/safari-blocker/check-lists.py

echo "== URL filter dataset builder (lane U2: shared key vectors, determinism, Bloom ⊆ PIR; no network)"
python3 -I scripts/url-filter/test_build_dataset.py 2>&1 | tail -1; [ "${PIPESTATUS[0]}" -eq 0 ]

echo "== URL filter: no report endpoint (D7, ADR-0004: blocked URLs never go to a server)"
# Any code use of NEURLFilterManager's report settings in the app, extensions or UngoonCore fails; doc comments
# that name them (to forbid them) are fine.
report_hits=$(grep -rnE '\breport(Endpoint|Format|Interval)\b' --include='*.swift' \
  apps/ios/App apps/ios/Extensions apps/ios/Packages/UngoonCore/Sources \
  | grep -vE '^[^:]+:[0-9]+:[[:space:]]*//' || true)
if [ -n "$report_hits" ]; then echo "$report_hits" >&2; echo "   FAIL: URL filter report endpoint in code" >&2; exit 1; fi

echo "== store build: no TestFlight-only code, no placeholder (R2-3)"
if python3 -c 'import yaml' 2>/dev/null; then scripts/check-store-build.sh
else skip "PyYAML missing (scripts/check-store-build.sh)"; fi
python3 -I scripts/store-check/check-store-archive.py --self-test | tail -1; [ "${PIPESTATUS[0]}" -eq 0 ]

echo "== spec mirror (docs/specs)"
[ -f "docs/specs/00 Product Brief.md" ] || { echo "   FAIL: docs/specs/00 Product Brief.md missing — run scripts/sync-specs.sh (NUC)" >&2; exit 1; }
VAULT="${UNGOON_VAULT:-/mnt/data/samba/shared/obsidian/Personal/05_Projects/Ungoon}"
if [ -d "$VAULT" ]; then
  stale=0
  while IFS= read -r -d '' f; do
    rel="${f#"$VAULT"/}"
    case "$rel" in private/*|_GENERATED.md) continue;; esac
    cmp -s "$f" "docs/specs/$rel" || { echo "   stale or missing: docs/specs/$rel" >&2; stale=1; }
  done < <(find "$VAULT" -type f \( -name '*.md' -o -name 'wireframes.html' \) -print0)
  [ "$stale" = 0 ] || { echo "   FAIL: docs/specs differs from the vault — run scripts/sync-specs.sh and commit" >&2; exit 1; }
  echo "   in sync with the vault"
else echo "   present (vault not reachable on this host, freshness not checked)"; fi

echo "== privacy scan (brief D7)"
.claude/hooks/privacy-guard.sh --scan | sed 's/^/   /'; [ "${PIPESTATUS[0]}" -eq 0 ]
scripts/check-privacy-allowlist.sh | sed 's/^/   /'; [ "${PIPESTATUS[0]}" -eq 0 ]

echo "== backend (Supabase local)"
if [ -f backend/supabase/config.jsonc ] || [ -f backend/supabase/config.toml ]; then
  if command -v supabase >/dev/null && command -v docker >/dev/null && docker info >/dev/null 2>&1; then
    # The CLI publishes 54321/54322 on ALL interfaces (Docker bypasses UFW; demo keys, postgres/postgres), so a
    # stack this script starts is stopped again on exit, pass or fail. A stack that was already running is left
    # as is (stop it yourself, or apply backend/scripts/lan-guard.sh). backend/README.md "Ports".
    (cd backend
     started=0
     if ! supabase status >/dev/null 2>&1; then supabase start -x postgrest >/dev/null; started=1; fi  # postgrest skipped: pgTAP needs only Postgres, and the linked project pins a postgrest tag that has no image
     [ "$started" = 1 ] && trap 'supabase stop >/dev/null 2>&1 && echo "   supabase stack stopped (LAN exposure)"' EXIT
     supabase db reset && supabase test db)
  else skip "supabase CLI or docker unavailable"; fi
  if [ -d backend/supabase/functions ] && command -v deno >/dev/null; then
    (cd backend/supabase/functions && deno test --allow-env --allow-read 2>&1 | tail -3; exit "${PIPESTATUS[0]}")
  else skip "deno or functions/ missing"; fi
else skip "backend/supabase not created yet"; fi

echo "== OpenAPI lint"
if command -v redocly >/dev/null; then redocly lint api/openapi.yaml
elif command -v npx >/dev/null && [ "${VERIFY_NO_NETWORK:-0}" != 1 ]; then
  with_timeout 180 npx -y @redocly/cli@2.72.0 lint api/openapi.yaml || { echo "   OpenAPI lint failed" >&2; exit 1; }
else skip "redocly/npx unavailable (or VERIFY_NO_NETWORK=1)"; fi

if [ "$(uname)" = Darwin ]; then
  echo "== app: xcodegen + xcodebuild test (project.yml, Simulator)"
  if ! command -v xcodegen >/dev/null; then
    skip "xcodegen not installed (brew install xcodegen, or run scripts/bootstrap-mac.sh)"
  elif ! command -v xcodebuild >/dev/null; then
    skip "xcodebuild not found (install Xcode and run xcode-select)"
  else
    (cd apps/ios && xcodegen generate --quiet)
    SIM="${UNGOON_SIM:-iPhone 17}"
    xcodebuild -project apps/ios/Ungoon.xcodeproj -scheme Ungoon -destination "platform=iOS Simulator,name=$SIM" -quiet test CODE_SIGNING_ALLOWED=NO
  fi
else
  skip "app build (needs macOS + Xcode)"
fi
echo "verify: done"
