#!/usr/bin/env bash
# The local Supabase stack for the end-to-end tests: a scratch copy of backend/supabase with its own project id and
# ports, so it never touches a developer's own `ungoon` stack (or a running scripts/verify.sh) and backend/ stays as
# committed for the hosted project. Differences from backend/supabase/config.jsonc, all in the copy only:
#   project_id ungoon-e2e, ports 5532x instead of 5432x (API 55321, DB 55322, Mailpit 55324),
#   Mailpit (local_smtp) on: the email sign-in code is read from its API,
#   email rate limit 2/h -> 200/h: every simulated user signs in by email,
#   sign-in mail template with the 6-digit code ({{ .Token }}), as the app's email-code sign-in needs,
#   no .temp folder: the linked project's postgrest pin (an image tag that may not exist locally) is not copied, so the
#   CLI's own default PostgREST image is used (verify.sh skips PostgREST for that reason; the e2e tests need it).
#   apps/android/e2e/stack.sh up     start (or reuse) and print the env lines E2E_API, E2E_KEY, E2E_SERVICE, E2E_MAIL
#   apps/android/e2e/stack.sh env    the same lines for a running stack
#   apps/android/e2e/stack.sh down   stop it (only this project id; data is not kept)
# Work folder: $E2E_STACK (default: a folder under $E2E_OUT or the temp folder). Keys are printed to stdout only.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$here/../../.."
work="${E2E_STACK:-${E2E_OUT:-${TMPDIR:-/tmp}/ungoon-e2e}/stack}"
what="${1:-up}"

prepare() {
  rm -rf "$work/supabase"; mkdir -p "$work/supabase"
  cp -r "$root/backend/supabase/migrations" "$root/backend/supabase/functions" "$root/backend/supabase/seed.sql" "$work/supabase/"
  mkdir -p "$work/supabase/templates"; echo '<p>Your code: {{ .Token }}</p>' >"$work/supabase/templates/code.html"
  python3 - "$root/backend/supabase/config.jsonc" "$work/supabase/config.jsonc" <<'PY'
import re, sys
src, dst = sys.argv[1], sys.argv[2]
text = open(src).read()
def swap(old, new, count=1):
    global text
    n = text.count(old)
    if n != count: sys.exit(f"stack.sh: expected {count}x {old!r} in config.jsonc, found {n}")
    text = text.replace(old, new)
swap('"project_id": "ungoon"', '"project_id": "ungoon-e2e"')
for port in ("54321", "54322", "54320", "54329", "54323", "54324", "54327"):
    text = re.sub(rf'(port"\s*:\s*){port}\b', lambda m: m[1] + "55" + port[2:], text)
text = re.sub(r'("local_smtp"\s*:\s*\{\s*"enabled"\s*:\s*)false', r'\1true', text)
if '"enabled": true,\n    // Port to use for the email testing server' not in text: sys.exit("stack.sh: local_smtp not switched on")
swap('"email_sent": 2,', '"email_sent": 200,')
swap('"inspector_port": 8083', '"inspector_port": 55383')
# The hosted project's sign-in mail carries the 6-digit code; the CLI's default local template has only the link.
tpl = '"template": {' + ", ".join(
    f'"{k}": {{"subject": "Your sign-in code", "content_path": "./supabase/templates/code.html"}}'
    for k in ("magic_link", "confirmation")) + "},\n"
swap('      // Uncomment to customize email template\n', '      ' + tpl)
open(dst, "w").write(text)
PY
}

envlines() {
  ( cd "$work" && supabase status -o env 2>/dev/null ) | python3 -c '
import sys
kv = dict(l.strip().split("=", 1) for l in sys.stdin if "=" in l)
kv = {k: v.strip("\"") for k, v in kv.items()}
key = kv.get("PUBLISHABLE_KEY") or kv.get("ANON_KEY")
svc = kv.get("SERVICE_ROLE_KEY") or kv.get("SECRET_KEY")
mail = kv.get("MAILPIT_URL") or kv.get("INBUCKET_URL")
if not (kv.get("API_URL") and key and svc): sys.exit("stack.sh: supabase status gave no API URL / keys")
print("E2E_API=" + kv["API_URL"]); print("E2E_KEY=" + key); print("E2E_ANON=" + kv.get("ANON_KEY", key))
print("E2E_SERVICE=" + svc); print("E2E_MAIL=" + mail)'
}

case "$what" in
  up)
    if ! ( cd "$work" 2>/dev/null && supabase status >/dev/null 2>&1 ); then
      prepare
      # The start summary holds the (well-known, local only) keys: only its errors are shown.
      ok=0; ( cd "$work" && supabase start -x studio,storage-api,imgproxy,logflare,vector,supavisor >"$work/start.log" 2>&1 ) || ok=$?
      grep -v -i -E 'key|secret|jwt|DB_URL' "$work/start.log" >&2 || true; rm -f "$work/start.log"
      [ "$ok" = 0 ] || { echo "stack.sh: supabase start failed ($ok)" >&2; exit 1; }
    fi
    envlines ;;
  env) envlines ;;
  down) [ -d "$work/supabase" ] && ( cd "$work" && supabase stop --no-backup >&2 ) || true ;;
  *) echo "usage: $0 up|env|down" >&2; exit 64 ;;
esac
