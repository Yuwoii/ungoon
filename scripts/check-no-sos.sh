#!/usr/bin/env bash
# Static check (SO-1 (c), Improvement Round 1 Step 3): the word "SOS" is not shown anywhere in the iOS app or its
# extensions. Scans every string literal in apps/ios/App/Sources and apps/ios/Extensions (*.swift, including
# multi-line """ literals) and every text in the String Catalogs, Info.plist files and bundled JSON.
# Allowed: the helpline name "SOS Spielsucht", developer-only #Preview names (e.g. "P7-SOS", which keeps its ID),
# and internal identifiers outside string literals (`sendSOSPing`, the `sos` Edge Function, `push.sos.*` loc-keys).
# Run by scripts/verify.sh; the AppTests suite GetHelpEverywhereTests checks the catalog the same way.
set -euo pipefail
cd "$(dirname "$0")/.."
python3 - <<'PY'
import json, pathlib, re, sys

ROOTS = [pathlib.Path("apps/ios/App"), pathlib.Path("apps/ios/Extensions")]
ALLOWED = "SOS Spielsucht"
offenders = []

def visible(text: str) -> bool:
    return "SOS" in text.replace(ALLOWED, "")

def strip_comments(line: str) -> str:
    # Drop // comments that are not inside a string literal.
    out, in_str, i = [], False, 0
    while i < len(line):
        c = line[i]
        if c == "\\" and in_str:
            out.append(line[i : i + 2]); i += 2; continue
        if c == '"':
            in_str = not in_str
        if not in_str and line.startswith("//", i):
            break
        out.append(c); i += 1
    return "".join(out)

literal = re.compile(r'"((?:[^"\\]|\\.)*)"')
for root in ROOTS:
    for path in sorted(root.rglob("*.swift")):
        in_block = False
        for number, raw in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            stripped = raw.strip()
            if stripped.count('"""') % 2 == 1:
                in_block = not in_block
                continue
            if in_block:
                if visible(raw):
                    offenders.append(f"{path}:{number}: {stripped}")
                continue
            if stripped.startswith("#Preview("):
                continue
            for text in literal.findall(strip_comments(raw)):
                if visible(text):
                    offenders.append(f"{path}:{number}: {stripped}")

def walk(node, where):
    if isinstance(node, dict):
        for key, value in node.items():
            if visible(key) and not key.startswith("_"):
                offenders.append(f"{where}: key {key!r}")
            walk(value, where)
    elif isinstance(node, list):
        for item in node:
            walk(item, where)
    elif isinstance(node, str) and visible(node):
        offenders.append(f"{where}: {node!r}")

for root in ROOTS:
    for path in sorted(list(root.rglob("*.xcstrings")) + list(root.rglob("*.json"))):
        data = json.loads(path.read_text(encoding="utf-8"))
        data.pop("_sources", None) if isinstance(data, dict) else None
        walk(data, str(path))
    for path in sorted(root.rglob("*.plist")) + sorted(root.rglob("*.strings")):
        text = path.read_text(encoding="utf-8", errors="replace")
        for number, line in enumerate(text.splitlines(), 1):
            if visible(line):
                offenders.append(f"{path}:{number}: {line.strip()}")

if offenders:
    print('   FAIL: user-visible "SOS" (only "SOS Spielsucht" is allowed):', file=sys.stderr)
    for o in offenders:
        print("     " + o, file=sys.stderr)
    sys.exit(1)
print('   no user-visible "SOS" (app + extensions)')
PY
