#!/usr/bin/env bash
# Release gate (PF-30, Improvement Round 1 Step 3): fails when apps/ios/App/Resources/helplines.json is not a v2
# catalog or its "checked" day is older than 90 days (HelplineFile.maxAgeDays). Re-check every entry against the
# operators' sites (sources in the file's "_sources"), then bump "checked".
# UNGOON_TODAY=YYYY-MM-DD overrides today's date (for testing the gate). Run by scripts/verify.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
FILE="${1:-apps/ios/App/Resources/helplines.json}"
python3 - "$FILE" "${UNGOON_TODAY:-}" <<'PY'
import datetime, json, sys
path, today = sys.argv[1], sys.argv[2]
MAX_AGE_DAYS = 90
with open(path, encoding="utf-8") as f:
    data = json.load(f)
if data.get("version") != 2:
    sys.exit(f"   FAIL: {path} is version {data.get('version')!r}, expected 2")
try:
    checked = datetime.date.fromisoformat(str(data.get("checked")))
except ValueError:
    sys.exit(f"   FAIL: {path} 'checked' is not an ISO day: {data.get('checked')!r}")
now = datetime.date.fromisoformat(today) if today else datetime.date.today()
age = (now - checked).days
if age > MAX_AGE_DAYS:
    sys.exit(f"   FAIL: helplines checked {checked} ({age} days ago, max {MAX_AGE_DAYS}): re-check every entry (PF-30) and bump 'checked'")
if age < 0:
    sys.exit(f"   FAIL: helplines 'checked' {checked} is in the future")
print(f"   helplines checked {checked} ({age} days ago, max {MAX_AGE_DAYS})")
PY
