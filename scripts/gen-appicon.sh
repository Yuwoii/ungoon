#!/usr/bin/env bash
# Writes the app icon from the UngoonCore design numbers (06 Wireframes §2.2 "App icon"; Round 1 Step 5 slice 5.4):
# apps/ios/App/Resources/Assets.xcassets/AppIcon.appiconset/{Contents.json, AppIcon-1024.png (Any, Sage on Oat),
# AppIcon-1024-dark.png (Dark), AppIcon-1024-tinted.png (Tinted)}.
# Geometry and colours live only in UngoonCore (`BrandMarkGeometry`, `Hearth`, `AppIconAsset`); `AppIconAssetTests`
# (part of `swift test`) fails when Contents.json drifts. The PNGs are drawn by scripts/gen-appicon.py (Pillow).
#   scripts/gen-appicon.sh          regenerate everything
#   scripts/gen-appicon.sh --check  only check the checked-in PNGs against the plan (exit 1 on a difference)
# NUC (python3 + Pillow). On the Mac it needs `pip3 install pillow`; an Icon Composer .icon may replace it later.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
[ -f "$HOME/.local/share/swiftly/env.sh" ] && . "$HOME/.local/share/swiftly/env.sh"
ICONSET="$ROOT/apps/ios/App/Resources/Assets.xcassets/AppIcon.appiconset"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
PLAN="$TMP/appicon-plan.json"

# `-P` (Python 3.11+) keeps the script's folder off the import path. macOS ships Python 3.9, which rejects it.
PYFLAG=""
python3 -c 'import sys; sys.exit(sys.version_info < (3, 11))' && PYFLAG="-P"
cd "$ROOT/apps/ios/Packages/UngoonCore"
if [ "${1:-}" = "--check" ]; then
  UNGOON_APPICON_PLAN="$PLAN" swift test --filter AppIconAssetTests >/dev/null
  python3 $PYFLAG "$ROOT/scripts/gen-appicon.py" "$PLAN" "$ICONSET" --check
  echo "gen-appicon: OK (PNGs match the plan)"
  exit 0
fi
UNGOON_WRITE_APPICON=1 UNGOON_APPICON_PLAN="$PLAN" swift test --filter AppIconAssetTests >/dev/null || true
python3 $PYFLAG "$ROOT/scripts/gen-appicon.py" "$PLAN" "$ICONSET"
# Re-run the suite now that every PNG exists, so a real failure is reported.
UNGOON_APPICON_PLAN="" swift test --filter AppIconAssetTests
git -C "$ROOT" status --short -- "$ICONSET"
