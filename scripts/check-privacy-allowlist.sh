#!/usr/bin/env bash
# PRD PR-1 / brief D7: the backend column allowlist exists once as data (backend/privacy-allowlist.json) and once
# inside pgTAP test 13 (backend/supabase/tests/00_privacy_and_grants.test.sql, between the privacy-allowlist markers),
# which compares it with the live schema. This script fails if the two lists differ, so a column cannot be added to
# the test without the JSON (and the vault 03 Tech Architecture §6.4 review that goes with it). No database needed.
set -euo pipefail
cd "$(dirname "$0")/.."
python3 - <<'PY'
import json, re, sys
allow = json.load(open("backend/privacy-allowlist.json"))["columns"]
json_set = {f"{c}:{t}" for c, t in allow.items()}
sql = open("backend/supabase/tests/00_privacy_and_grants.test.sql").read()
m = re.search(r"--\s*privacy-allowlist:begin(.*?)--\s*privacy-allowlist:end", sql, re.S)
if not m:
    sys.exit("check-privacy-allowlist: markers not found in 00_privacy_and_grants.test.sql")
test_set = set(re.findall(r"'([^']+)'", m.group(1)))
only_json, only_test = sorted(json_set - test_set), sorted(test_set - json_set)
if only_json or only_test:
    print("check-privacy-allowlist: FAIL", file=sys.stderr)
    for x in only_json: print(f"  only in privacy-allowlist.json: {x}", file=sys.stderr)
    for x in only_test: print(f"  only in pgTAP test 13:         {x}", file=sys.stderr)
    sys.exit(1)
print(f"privacy allowlist: ok ({len(json_set)} columns, JSON == pgTAP list)")
PY
