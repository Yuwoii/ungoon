#!/usr/bin/env bash
# R2-3: the App Store (Release) build must not compile TestFlight-only code or ship placeholder text. Static check
# for any host (scripts/verify.sh, CI core-linux); the archive itself is checked on the GitHub Mac by
# scripts/store-check/check-store-archive.py (ci-sign-check.sh, `-f scheme=store`).
#   1. project.yml + project.screentime.yml: DEBUG_TESTFLIGHT is set only in configs.TestFlight, no setting block
#      adds DEBUG / DEBUG_TESTFLIGHT to Release (base or configs), no xcconfig files; the "Ungoon" scheme archives
#      Release and "Ungoon TestFlight" archives TestFlight; UNGOON_PRIVACY_POLICY_URL is empty or https.
#   2. Swift (App/Sources, Extensions): DEBUG_TESTFLIGHT appears only as `#if DEBUG || DEBUG_TESTFLIGHT`; every
#      TestFlight marker (store-check/testflight-markers.txt) sits inside such a block.
#   3. Placeholders (store-check/placeholders.txt) in no String Catalog, no Swift string literal outside `#if DEBUG`
#      blocks, no Info.plist value of either spec.
# Needs python3 + PyYAML. A Release type-check of the Foundation-only files runs in scripts/app-typecheck-linux.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
exec python3 -I - "$PWD" <<'PY'
import json, os, re, sys
import yaml

root = sys.argv[1]
ios = os.path.join(root, "apps/ios")
check_dir = os.path.join(root, "scripts/store-check")
errs = []

def read_list(name):
    with open(os.path.join(check_dir, name), encoding="utf-8") as f:
        return [l.rstrip("\n") for l in f if l.strip() and not l.startswith("#")]

markers = read_list("testflight-markers.txt")
placeholders = [re.compile(l.removeprefix("@tables "), re.I) for l in read_list("placeholders.txt")]
FLAG_KEYS = ("SWIFT_ACTIVE_COMPILATION_CONDITIONS", "OTHER_SWIFT_FLAGS", "GCC_PREPROCESSOR_DEFINITIONS")
DEBUG_TOKEN = re.compile(r"(?<![A-Za-z0-9_])(DEBUG|DEBUG_TESTFLIGHT)(?![A-Za-z0-9_])")

# 1. XcodeGen specs
specs = {n: yaml.safe_load(open(os.path.join(ios, n))) for n in ("project.yml", "project.screentime.yml")}
base = specs["project.yml"]
if base.get("configs", {}).get("Release") != "release":
    errs.append("project.yml: configs.Release must be `release`")

def check_settings(where, settings):
    if not isinstance(settings, dict):
        return
    if "configFiles" in settings:
        errs.append(f"{where}: configFiles are not checked by this script; set flags in the spec")
    blocks = [("base", settings.get("base") or {})]
    blocks += [(f"configs.{k}", v or {}) for k, v in (settings.get("configs") or {}).items()]
    for name, block in blocks:
        for key in FLAG_KEYS:
            for token in DEBUG_TOKEN.findall(str(block.get(key, ""))):
                if not (name == "configs.TestFlight" and token == "DEBUG_TESTFLIGHT"):
                    errs.append(f"{where}.{name}: {key} sets {token} (TestFlight-only code would reach Release)")

for spec_name, spec in specs.items():
    if "configFiles" in spec:
        errs.append(f"{spec_name}: configFiles are not checked by this script")
    check_settings(f"{spec_name} settings", spec.get("settings"))
    for t, target in (spec.get("targets") or {}).items():
        if "configFiles" in (target or {}):
            errs.append(f"{spec_name} {t}: configFiles are not checked by this script")
        check_settings(f"{spec_name} {t}.settings", (target or {}).get("settings"))
        for key, value in ((target or {}).get("info", {}).get("properties") or {}).items():
            for p in placeholders:
                if p.search(str(value)):
                    errs.append(f"{spec_name} {t} Info.plist {key}: placeholder /{p.pattern}/")

schemes = base.get("schemes", {})
for scheme, config in (("Ungoon", "Release"), ("Ungoon TestFlight", "TestFlight")):
    got = (schemes.get(scheme) or {}).get("archive", {}).get("config")
    if got != config:
        errs.append(f"project.yml: scheme {scheme!r} archives {got!r}, want {config!r}")
policy = None
for spec in specs.values():
    policy = ((spec.get("settings") or {}).get("base") or {}).get("UNGOON_PRIVACY_POLICY_URL", policy)
if policy is None:
    errs.append("project.yml: settings.base.UNGOON_PRIVACY_POLICY_URL missing (T7 privacy policy row)")
elif policy and not str(policy).startswith("https://"):
    errs.append(f"UNGOON_PRIVACY_POLICY_URL is not https: {policy!r}")
app_info = (base.get("targets", {}).get("Ungoon", {}).get("info", {}).get("properties") or {})
if app_info.get("UngoonPrivacyPolicyURL") != "$(UNGOON_PRIVACY_POLICY_URL)":
    errs.append("project.yml: Ungoon Info.plist UngoonPrivacyPolicyURL must be $(UNGOON_PRIVACY_POLICY_URL)")

# 2 + 3. Swift sources
GUARD = "#if DEBUG || DEBUG_TESTFLIGHT"
LITERAL = re.compile(r'"(?:[^"\\]|\\.)*"')
found = {m: [] for m in markers}
swift_files = []
for sub in ("App/Sources", "Extensions"):
    for dirpath, _, files in os.walk(os.path.join(ios, sub)):
        swift_files += [os.path.join(dirpath, f) for f in files if f.endswith(".swift")]
for path in sorted(swift_files):
    rel = os.path.relpath(path, ios)
    stack = []  # one entry per open #if: "tf" (TestFlight-only branch), "debug" (DEBUG-only branch) or "other"
    for n, line in enumerate(open(path, encoding="utf-8"), 1):
        s = line.strip()
        if s.startswith("#if"):
            if "DEBUG_TESTFLIGHT" in s and s != GUARD:
                errs.append(f"{rel}:{n}: use exactly `{GUARD}` (got `{s}`)")
            stack.append("tf" if s == GUARD else "debug" if s == "#if DEBUG" or s.startswith("#if DEBUG &&") else "other")
            continue
        if s.startswith("#elseif") or s.startswith("#else"):
            if "DEBUG_TESTFLIGHT" in s:
                errs.append(f"{rel}:{n}: DEBUG_TESTFLIGHT only in `{GUARD}`")
            if stack:
                stack[-1] = "other"
            continue
        if s.startswith("#endif"):
            if stack:
                stack.pop()
            continue
        if s.startswith("//"):
            continue
        code = line.split("//")[0] if '"' not in line else line
        if "DEBUG_TESTFLIGHT" in code:
            errs.append(f"{rel}:{n}: DEBUG_TESTFLIGHT outside an #if line")
        guarded_tf = "tf" in stack
        never_release = "tf" in stack or "debug" in stack
        for m in markers:
            if f'"{m}' in line or m in "".join(LITERAL.findall(line)):
                found[m].append((rel, n, guarded_tf))
        if never_release:
            continue
        for lit in LITERAL.findall(line):
            for p in placeholders:
                if p.search(lit):
                    errs.append(f"{rel}:{n}: placeholder /{p.pattern}/ in {lit[:60]}")
for m, hits in found.items():
    if not hits:
        errs.append(f"marker {m!r} is in no Swift source: update store-check/testflight-markers.txt")
    for rel, n, guarded in hits:
        if not guarded:
            errs.append(f"{rel}:{n}: TestFlight marker {m!r} outside `{GUARD}`")

for cat in ("App/Resources/Localizable.xcstrings", "Extensions/Shared/Localizable.xcstrings"):
    strings = json.load(open(os.path.join(ios, cat)))["strings"]
    for key, entry in strings.items():
        values = [key] + [l.get("stringUnit", {}).get("value", "")
                          for l in entry.get("localizations", {}).values()]
        for v in values:
            for p in placeholders:
                if p.search(v):
                    errs.append(f"{cat}: placeholder /{p.pattern}/ in {key[:60]!r}")
                    break

for e in errs:
    print("   FAIL:", e, file=sys.stderr)
if errs:
    sys.exit(1)
print(f"   store build ok: Release has no DEBUG/DEBUG_TESTFLIGHT, {len(markers)} TestFlight markers guarded, "
      f"{len(swift_files)} Swift files and 2 String Catalogs free of {len(placeholders)} placeholder patterns")
PY
