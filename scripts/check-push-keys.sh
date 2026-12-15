#!/usr/bin/env bash
# Push loc-keys (PR-5, NFR-9): every key backend/supabase/functions/_shared/push.ts can put into an APNs payload
# (`loc-key` and `title-loc-key`) must exist in the app's String Catalog with an English and a German value,
# otherwise the lock screen shows the raw key. Also checks that no value uses more format arguments than push.ts
# sends as `loc-args`, and that values use only `%@` / `%n$@` (loc-args are always strings).
#
# The key matrix is derived from push.ts and validate.ts (MODULE_KINDS, LEVELS, WEAKEN_CHANGES), not hard-coded:
#   kind   = a module kind | `discreet` | `any` (only for messages whose moduleKind is nullable, `& Weak`)
#   change = a weaken_change | `lower_level.<from>_<to>` (from stricter to weaker level only, LV-10)
#            | `change` (overall partner view; then kind is always `discreet`)
#   sos    = a module kind | `discreet` | `none`
#   squad  = `` | `.discreet` (push.squad_rough_week only; the discreet variant sends no loc-args)
# A template piece this script does not understand fails loudly, so push.ts changes cannot slip past it.
#
# Usage: scripts/check-push-keys.sh          diff against the catalog, exit 1 on any missing or bad key
#        scripts/check-push-keys.sh --list   print every producible key with its loc-args count
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
exec python3 -I - "$ROOT/backend/supabase/functions/_shared/push.ts" \
  "$ROOT/backend/supabase/functions/_shared/validate.ts" \
  "$ROOT/apps/ios/App/Resources/Localizable.xcstrings" "${1:-}" <<'PY'
import json, re, sys

push_path, validate_path, catalog_path, mode = sys.argv[1:5]
push = open(push_path, encoding="utf-8").read()
validate = open(validate_path, encoding="utf-8").read()


def fail(msg):
    print(f"   FAIL: {msg}", file=sys.stderr)
    sys.exit(1)


def const_list(name):
    m = re.search(rf"export const {name} = \[(.*?)\]", validate, re.S)
    if not m:
        fail(f"{name} not found in validate.ts")
    body = re.sub(r"//[^\n]*", "", m.group(1))
    return re.findall(r'"([a-z_]+)"', body)


KINDS = const_list("MODULE_KINDS")
LEVELS = const_list("LEVELS")  # weakest first (nudge < commit < lockdown)
CHANGES = const_list("WEAKEN_CHANGES")

# Message union: which types carry a nullable module kind (`& Weak`) vs a required one (`& Req`).
union = re.search(r"export type Message =(.*?);\s*\n\s*\n", push, re.S)
if not union:
    fail("Message union not found in push.ts")
weak_types, req_types = set(), set()
for m in re.finditer(r'type: "([a-z_]+)"[^)\n]*\}\s*&\s*(Weak|Req)\)', union.group(1)):
    (weak_types if m.group(2) == "Weak" else req_types).add(m.group(1))


def kinds_for(t):
    ks = KINDS + ["discreet"]
    return ks if t in req_types else ks + ["any"]


real_changes = []
for c in CHANGES:
    real_changes.append(c)  # lower_level without both levels falls back to the bare change
    if c == "lower_level":
        for i, frm in enumerate(LEVELS):
            for to in LEVELS[:i]:
                real_changes.append(f"lower_level.{frm}_{to}")

# buildPayload's switch: groups of `case "x":` followed by a body with `locKey = …` and optionally `args = […]`.
body = push[push.index("export function buildPayload"):]
body = body[body.index("switch (msg.type) {"):body.index('const alert: Record<string, unknown>')]
keys = {}  # key -> number of loc-args
for grp in re.finditer(r'((?:\s*case "[a-z_]+":[^\n]*\n)+)(.*?)(?=\n\s*case "|\Z)', body, re.S):
    types = re.findall(r'case "([a-z_]+)":', grp.group(1))
    block = grp.group(2)
    lk = re.search(r"locKey = (.+?);", block)
    if not lk:
        fail(f"no locKey for case(s) {types}")
    expr = lk.group(1).strip()
    am = re.search(r"args = \[(.*?)\];", block)
    nargs = len([a for a in am.group(1).split(",") if a.strip()]) if am else 1  # default: [name]
    for t in types:
        if expr.startswith('"'):
            tmpl = expr.strip('"')
        elif expr.startswith("`"):
            tmpl = expr.strip("`").replace("${msg.type}", t)
        else:
            fail(f"unknown locKey expression for {t}: {expr}")
        kind_pat = "${kindKey(msg.moduleKind, subject)}"
        change_pat = "${changeKey(msg.change, msg.from, msg.to, subject)}"
        sos_pat = '${msg.moduleKind ? kindKey(msg.moduleKind, subject) : "none"}'
        squad_pat = "${squadDiscreet(subject)}"  # 11 Squads §7: "" or ".discreet" (the discreet variant has no name)
        out = []
        if kind_pat in tmpl and change_pat in tmpl:
            for k in kinds_for(t):
                for c in real_changes:
                    out.append(tmpl.replace(kind_pat, k).replace(change_pat, c))
            out.append(tmpl.replace(kind_pat, "discreet").replace(change_pat, "change"))
        elif kind_pat in tmpl:
            out = [tmpl.replace(kind_pat, k) for k in kinds_for(t)]
        elif sos_pat in tmpl:
            out = [tmpl.replace(sos_pat, k) for k in KINDS + ["discreet", "none"]]
        elif squad_pat in tmpl:
            out = [tmpl.replace(squad_pat, ""), tmpl.replace(squad_pat, ".discreet")]
        else:
            out = [tmpl]
        for k in out:
            if "${" in k or not re.fullmatch(r"push\.[a-z_.]+", k):
                fail(f"could not expand loc-key template for {t}: {expr}")
            keys[k] = nargs
            # `args = subject.discreet ? [] : [name]`: the discreet variant gets no loc-args at all.
            if squad_pat in tmpl and k.endswith(".discreet") and "subject.discreet ? []" in block:
                keys[k] = 0
for title in re.findall(r'"title-loc-key"\]\s*=\s*"([^"]+)"', push):
    keys[title] = 0

if len(keys) < 20:
    fail(f"only {len(keys)} keys derived from push.ts; parser out of date?")

if mode == "--list":
    for k in sorted(keys):
        print(f"{k}\t{keys[k]}")
    sys.exit(0)

catalog = json.load(open(catalog_path, encoding="utf-8"))["strings"]
spec = re.compile(r"%(?:(\d+)\$)?([@a-zA-Z]+|%)")
problems = []
for k in sorted(keys):
    entry = catalog.get(k)
    if entry is None:
        problems.append(f"missing: {k}")
        continue
    for lang in ("en", "de"):
        unit = entry.get("localizations", {}).get(lang, {}).get("stringUnit", {})
        value = unit.get("value", "")
        if not value.strip():
            problems.append(f"no {lang} value: {k}")
            continue
        used, seq = 0, 0
        for m in spec.finditer(value):
            if m.group(2) == "%":
                continue
            if m.group(2) != "@":
                problems.append(f"{lang} uses %{m.group(2)} (loc-args are strings, use %@): {k}")
            if m.group(1):
                used = max(used, int(m.group(1)))
            else:
                seq += 1
                used = max(used, seq)
        if used > keys[k]:
            problems.append(f"{lang} needs {used} args, push.ts sends {keys[k]}: {k}")
for p in problems:
    print(f"   {p}", file=sys.stderr)
if problems:
    fail(f"{len(problems)} push loc-key problem(s) in Localizable.xcstrings")
print(f"   {len(keys)} push loc-keys, all in the catalog (en + de)")
PY
