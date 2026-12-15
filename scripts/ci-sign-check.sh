#!/usr/bin/env bash
# Build 6 step 5 (docs/archive/NUC-HANDOFF-BUILD6-GITHUB.md): signed export of an unsigned archive.
# Uploads only when UNGOON_UPLOAD=true (the owner's step 6) and only after every check has passed.
# Runs on the GitHub Mac only, from apps/ios, after `xcodegen generate --spec project.screentime.yml`
# (which writes Entitlements/*.entitlements). Needs ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8, APPLE_TEAM_ID.
# Never prints the key.
# R2-3: second argument = which archive this is, `testflight` (default, "Ungoon TestFlight" scheme, keeps the Debug
# section) or `store` ("Ungoon" scheme, Release: the App Store build). Before anything is signed,
# store-check/check-store-archive.py checks the archive: store = no TestFlight-only string and no placeholder;
# testflight = the TestFlight markers ARE found (proves the search works). Upload is the owner's step for both.
set -euo pipefail
archive=$1
scheme=${2:-testflight}
case "$scheme" in store|testflight) ;; *) echo "::error::scheme must be store or testflight"; exit 1;; esac
# An uploaded store build must carry the privacy policy link (T7, App Review 5.1.1(i)): empty URL = error then;
# a sign-only run keeps the warning until R2-12 sets UNGOON_PRIVACY_POLICY_URL.
# (No bash array: macOS /bin/bash 3.2 fails on an empty "${a[@]}" under set -u.)
check_py="$(dirname "$0")/store-check/check-store-archive.py"
if [ "$scheme" = store ] && [ "${UNGOON_UPLOAD:-false}" = true ]; then
  python3 -I "$check_py" "$archive" "$scheme" --require-policy
else
  python3 -I "$check_py" "$archive" "$scheme"
fi \
  || { echo "::error::$scheme archive check failed (R2-3), nothing signed"; exit 1; }
for v in ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_P8 APPLE_TEAM_ID; do
  [ -n "${!v:-}" ] || { echo "::error::GitHub secret $v is missing"; exit 1; }
done
trim() { printf '%s' "$1" | tr -d '[:space:]'; }
key_id=$(trim "$ASC_KEY_ID"); issuer=$(trim "$ASC_ISSUER_ID"); team=$(trim "$APPLE_TEAM_ID")
[[ $key_id =~ ^[A-Z0-9]{10}$ ]] || { echo "::error::ASC_KEY_ID is not a 10-character key ID"; exit 1; }
[[ $issuer =~ ^[0-9a-fA-F-]{36}$ ]] || { echo "::error::ASC_ISSUER_ID is not a UUID"; exit 1; }
[[ $team =~ ^[A-Z0-9]{10}$ ]] || { echo "::error::APPLE_TEAM_ID is not a 10-character team ID"; exit 1; }

work=$(mktemp -d "$RUNNER_TEMP/sign.XXXXXX"); chmod 700 "$work"
trap 'rm -rf "$work"' EXIT
(umask 077; printf '%s\n' "$ASC_KEY_P8" | tr -d '\r' > "$work/key.p8")
unset ASC_KEY_P8
openssl pkey -in "$work/key.p8" -noout >/dev/null 2>&1 || { echo "::error::ASC_KEY_P8 is not a readable .p8 key"; exit 1; }

# 1. Ad-hoc sign the archived app inside out, so the archive carries the entitlements the export reads.
pb=/usr/libexec/PlistBuddy
app="$archive/Products/Applications/Ungoon.app"
[ ! -d "$app/Frameworks" ] || { echo "::error::unexpected Frameworks folder"; exit 1; }
sign() { # <bundle> <entitlements file>
  local id ent="$work/$(basename "$1").plist"
  id=$($pb -c 'Print :CFBundleIdentifier' "$1/Info.plist")
  cp "$2" "$ent"
  $pb -c "Add :application-identifier string $team.$id" "$ent"
  $pb -c "Add :com.apple.developer.team-identifier string $team" "$ent"
  if $pb -c 'Print :aps-environment' "$ent" >/dev/null 2>&1; then $pb -c 'Set :aps-environment production' "$ent"; fi
  codesign --force --sign - --generate-entitlement-der --entitlements "$ent" "$1"
}
for ext in ShieldConfiguration ShieldAction DeviceActivityMonitor SafariBlocker; do
  sign "$app/PlugIns/$ext.appex" "Entitlements/$ext.entitlements"
done
sign "$app" Entitlements/Ungoon.entitlements

# 2. Export with Apple's cloud-managed distribution certificate. destination=export: nothing is uploaded.
cat > "$work/options.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>app-store-connect</string>
<key>destination</key><string>export</string>
<key>signingStyle</key><string>automatic</string>
<key>teamID</key><string>$team</string>
<key>manageAppVersionAndBuildNumber</key><false/>
</dict></plist>
PLIST
if ! xcodebuild -exportArchive -archivePath "$archive" -exportPath "$work/out" \
    -exportOptionsPlist "$work/options.plist" -allowProvisioningUpdates \
    -authenticationKeyPath "$work/key.p8" -authenticationKeyID "$key_id" \
    -authenticationKeyIssuerID "$issuer" > "$work/export.log" 2>&1; then
  grep -iE 'error|fail|profile|permission|cloud' "$work/export.log" | sort -u | head -40 || true
  echo "::error::signed export failed"; exit 1
fi

# 3. Check the IPA: Apple Distribution signature and the exact entitlements per bundle.
ipas=("$work"/out/*.ipa); [ -f "${ipas[0]}" ] || { echo "::error::no IPA"; exit 1; }
unzip -q "${ipas[0]}" -d "$work/ipa"
build=$(sed -nE 's/^ *CURRENT_PROJECT_VERSION: "([0-9]+)".*/\1/p' project.screentime.yml)
[ -n "$build" ] || { echo "::error::no build number in project.screentime.yml"; exit 1; }
python3 -I - "$work/ipa/Payload/Ungoon.app" "$team" "$build" <<'PY'
import plistlib, subprocess, sys
app, team, build = sys.argv[1:]
GROUP = ["group.ch.phish.ungoon"]
FC, AG = "com.apple.developer.family-controls", "com.apple.security.application-groups"
SIWA, APS = "com.apple.developer.applesignin", "aps-environment"
screen = {FC: True, AG: GROUP}
want = {"Ungoon": (app, "ch.phish.ungoon", {**screen, SIWA: ["Default"], APS: "production"})}
for n in ("ShieldConfiguration", "ShieldAction", "DeviceActivityMonitor"):
    want[n] = (f"{app}/PlugIns/{n}.appex", f"ch.phish.ungoon.{n}", screen)
want["SafariBlocker"] = (f"{app}/PlugIns/SafariBlocker.appex", "ch.phish.ungoon.SafariBlocker", {AG: GROUP})
bad = 0
def run(*a): return subprocess.run(a, capture_output=True)
for name, (path, bid, ents) in want.items():
    errs = []
    if run("codesign", "--verify", "--strict", path).returncode: errs.append("signature invalid")
    if b"Authority=Apple Distribution" not in run("codesign", "-dvv", path).stderr:
        errs.append("not signed by Apple Distribution")
    with open(f"{path}/Info.plist", "rb") as f: info = plistlib.load(f)
    if info["CFBundleIdentifier"] != bid: errs.append("wrong bundle ID")
    if info["CFBundleVersion"] != build: errs.append("wrong build number")
    got = plistlib.loads(run("codesign", "-d", "--entitlements", "-", "--xml", path).stdout or plistlib.dumps({}))
    prof = plistlib.loads(run("security", "cms", "-D", "-i", f"{path}/embedded.mobileprovision").stdout or plistlib.dumps({}))
    for key in (FC, AG, SIWA, APS):
        if got.get(key) != ents.get(key): errs.append(f"{key}: got {got.get(key)!r}, want {ents.get(key)!r}")
    for key in ents:
        if key not in prof.get("Entitlements", {}): errs.append(f"profile lacks {key}")
    if got.get("application-identifier") != f"{team}.{bid}": errs.append("wrong application-identifier")
    if got.get("get-task-allow"): errs.append("get-task-allow is on")
    if "ProvisionedDevices" in prof: errs.append("profile is not an App Store profile")
    print(("FAIL " if errs else "ok   ") + name, "; ".join(errs))
    bad += bool(errs)
sys.exit(1 if bad else 0)
PY
if [ "${UNGOON_UPLOAD:-false}" != true ]; then echo "Signed export OK ($scheme archive). Nothing was uploaded."; exit 0; fi

# 4. Owner's upload: same archive and options, destination upload (the command used for builds 3-5).
/usr/libexec/PlistBuddy -c 'Set :destination upload' "$work/options.plist"
if ! xcodebuild -exportArchive -archivePath "$archive" -exportPath "$work/up" \
    -exportOptionsPlist "$work/options.plist" -allowProvisioningUpdates \
    -authenticationKeyPath "$work/key.p8" -authenticationKeyID "$key_id" \
    -authenticationKeyIssuerID "$issuer" > "$work/upload.log" 2>&1; then
  grep -iE 'error|fail|upload' "$work/upload.log" | sort -u | head -40 || true
  echo "::error::upload failed"; exit 1
fi
echo "Uploaded to App Store Connect ($scheme archive)."
