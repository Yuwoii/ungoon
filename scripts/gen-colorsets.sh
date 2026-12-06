#!/usr/bin/env bash
# Writes the asset-catalog colour sets from the UngoonCore design tokens (06 Wireframes §2.2 "AccentColor";
# Round 1 Step 5): apps/ios/App/Resources/Assets.xcassets/<Name>.colorset/Contents.json for every entry of
# `ColorSetAsset.entries` (today: AccentColor = brand.primary, Sage, light / dark / both Increase Contrast).
# The values live only in UngoonCore `Design/BrandTokens.swift`; `ColorSetAssetTests` (part of `swift test`, so of
# scripts/verify.sh) fails when a checked-in file drifts. Run this after any token change. Both hosts.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
[ -f "$HOME/.local/share/swiftly/env.sh" ] && . "$HOME/.local/share/swiftly/env.sh"
cd "$ROOT/apps/ios/Packages/UngoonCore"
UNGOON_WRITE_COLORSETS=1 swift test --filter ColorSetAssetTests
git -C "$ROOT" status --short -- apps/ios/App/Resources/Assets.xcassets
