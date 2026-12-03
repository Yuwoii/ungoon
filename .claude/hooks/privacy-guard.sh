#!/usr/bin/env bash
# Brief D7 privacy guard for backend/, api/ and the client payload/service code (UngoonCore Sources/UngoonCore/Privacy/,
# App/Sources/Services/): what reaches the server may only be counts, levels, states, timestamps.
#   --pre   PreToolUse  (stdin = hook JSON): BLOCK (exit 2) edits that add identity-carrying names
#           (bundle_id, app_name, category_token, web_domain, browsing_*, screenshot*, blocked_site, …).
#   --post  PostToolUse (stdin = hook JSON): WARN (exit 2 = message to Claude, edit already applied) on weaker
#           names that often carry identity (url, host, domain, site, app_id, category, …).
#   --scan [files…]  CI / verify: scan files (default: every file in the scope above). Exit 1 on a block-level hit.
# A line containing "privacy-ok:" plus a reason is skipped (e.g. `avatar_url text -- privacy-ok: user's own photo`).
# Markdown files are skipped (docs describe the rule). Missing python3 never blocks.
here="$(cd "$(dirname "$0")" && pwd)"
command -v python3 >/dev/null 2>&1 || exit 0
if [ "${1:-}" = "--scan" ]; then
  shift
  root="${CLAUDE_PROJECT_DIR:-$(cd "$here/../.." && pwd)}"
  exec python3 "$here/privacy_guard.py" scan "$root" "$@"
fi
mode="${1:---pre}"
exec python3 "$here/privacy_guard.py" "${mode#--}"
