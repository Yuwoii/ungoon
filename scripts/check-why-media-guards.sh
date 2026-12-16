#!/usr/bin/env bash
# Static guards for why media (SO-3, PR-2, Improvement Round 1 Step 6). Fails if:
#   1. `WhyMedia` appears in apps/ios/App/Sources/Services (backend clients) or apps/ios/Extensions (the block screen
#      shows no note or photo, and `.complete` media can never be read by an extension);
#   2. a `WhyMedia*.swift` file uses a required-reason API: file creation / modification dates or free disk space
#      (`creationDate`, `contentModificationDate`, `modificationDate`, `volumeAvailableCapacity*`, `systemFreeSize`,
#      `statfs`): this keeps PrivacyInfo.xcprivacy free of the disputed FileTimestamp / DiskSpace reasons;
#   3. `photoLibrary:` is passed anywhere in the app (PhotosPicker must run without library access, no prompt);
#   4. project.yml / project.screentime.yml (or a checked-in Info.plist) carry NSPhotoLibrary*, NSCamera* or
#      NSMicrophone* keys (no photo, camera or microphone permission in v1);
#   6. a file under App/Sources that creates an AVPlayer / AVQueuePlayer does not also set
#      `allowsExternalPlayback = false` (why videos never go to an AirPlay screen; the AVPlayer default is true);
#   5. a PrivacyInfo.xcprivacy differs from its pinned copy (Step 6 leaves both manifests unchanged; a deliberate
#      change updates the sha256 below in the same commit, after a privacy review).
# Comments are ignored for 1–3 and 6. Run by scripts/verify.sh (static section).
set -euo pipefail
cd "$(dirname "$0")/.."
python3 - <<'PY'
import hashlib, pathlib, re, sys

IOS = pathlib.Path("apps/ios")
offenders = []

def code_lines(path: pathlib.Path):
    """(line number, code) with // comments and /* */ blocks removed; string literals are kept."""
    in_block = False
    for number, raw in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        line, out, i, in_str = raw, [], 0, False
        while i < len(line):
            if in_block:
                end = line.find("*/", i)
                if end < 0:
                    i = len(line)
                    break
                in_block, i = False, end + 2
                continue
            c = line[i]
            if c == "\\" and in_str:
                out.append(line[i : i + 2]); i += 2; continue
            if c == '"':
                in_str = not in_str
            if not in_str and line.startswith("//", i):
                break
            if not in_str and line.startswith("/*", i):
                in_block, i = True, i + 2
                continue
            out.append(c); i += 1
        yield number, "".join(out)

def scan(paths, pattern, why):
    regex = re.compile(pattern)
    for path in paths:
        for number, code in code_lines(path):
            if regex.search(code):
                offenders.append(f"{path}:{number}: {why}: {code.strip()}")

# 1. No why media in backend clients or extensions.
boundary = sorted((IOS / "App/Sources/Services").rglob("*.swift")) + sorted(
    (IOS / "Extensions").rglob("*.swift"))
scan(boundary, r"WhyMedia", "why media referenced across the device boundary")

# 2. No required-reason APIs in why-media code.
media_files = sorted(p for p in IOS.rglob("WhyMedia*.swift") if "AppTests" not in p.parts)
if not media_files:
    offenders.append("no WhyMedia*.swift file found: the guard is looking in the wrong place")
scan(
    media_files,
    r"\b(creationDate|contentModificationDate|modificationDate|creationDateKey|"
    r"contentModificationDateKey|volumeAvailableCapacity\w*|systemFreeSize|statfs)\b",
    "required-reason API (file timestamps / disk space) in why-media code",
)

# 3. PhotosPicker without library access.
scan(sorted((IOS / "App/Sources").rglob("*.swift")), r"\bphotoLibrary\s*:", "photoLibrary: argument")

# 6. No AirPlay for why videos: every file that creates a player turns external playback off.
creates_player = re.compile(r"\bAV(Queue)?Player\s*\(")
turns_airplay_off = re.compile(r"\ballowsExternalPlayback\s*=\s*false\b")
for path in sorted((IOS / "App/Sources").rglob("*.swift")):
    code = [(number, line) for number, line in code_lines(path)]
    made = [(number, line) for number, line in code if creates_player.search(line)]
    if made and not any(turns_airplay_off.search(line) for _, line in code):
        number, line = made[0]
        offenders.append(
            f"{path}:{number}: player without `allowsExternalPlayback = false` (AirPlay): {line.strip()}")

# 4. No photo, camera or microphone usage keys.
keys = re.compile(r"NS(PhotoLibrary|Camera|Microphone)\w*")
specs = [IOS / "project.yml", IOS / "project.screentime.yml"]
plists = sorted(p for p in IOS.rglob("*.plist") if "build" not in p.parts)
for path in specs + plists:
    if not path.exists():
        offenders.append(f"{path}: missing")
        continue
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if keys.search(line):
            offenders.append(f"{path}:{number}: photo/camera/microphone usage key: {line.strip()}")

# 5. Privacy manifests pinned.
PINNED = {
    IOS / "App/Resources/PrivacyInfo.xcprivacy":
        "aa0982a7733e0c6e89213ba92a104cd59ab7a2dde51e0244d0aaec2ce678fad5",  # build 6: collected data types (privacy review 2026-12-10)
    IOS / "Extensions/Shared/PrivacyInfo.xcprivacy":
        "d9b381f55565094453fc62604ee93d90922f339417d063ae5ca3b6dd54a57342",
    # Step 7: the Safari content blocker extension's own manifest (no tracking, no data, no required-reason API).
    IOS / "Extensions/SafariBlocker/PrivacyInfo.xcprivacy":
        "521eb6ef8430773e5c010e1838fe9dd8fa5d62b7b76d1cea8d7d8daadcb144e2",
}
for path, digest in PINNED.items():
    if not path.exists():
        offenders.append(f"{path}: missing")
    elif hashlib.sha256(path.read_bytes()).hexdigest() != digest:
        offenders.append(
            f"{path}: changed (Step 6 keeps the privacy manifests unchanged; update the pin in "
            "scripts/check-why-media-guards.sh only with a reviewed, deliberate change)")

if offenders:
    print("   FAIL: why-media guard (SO-3, PR-2):", file=sys.stderr)
    for o in offenders:
        print("     " + o, file=sys.stderr)
    sys.exit(1)
print(f"   why media: {len(boundary)} boundary files, {len(media_files)} WhyMedia*.swift files, "
      f"{len(specs) + len(plists)} specs/plists, {len(PINNED)} privacy manifests ok")
PY
