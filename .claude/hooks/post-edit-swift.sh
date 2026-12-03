#!/usr/bin/env bash
# PostToolUse (Write|Edit|MultiEdit): lint the edited Swift file, regenerate the Xcode project after XcodeGen spec edits.
# Reports problems back to Claude (exit 2) but never blocks on a missing tool.
input=$(cat)
path=$(printf '%s' "$input" | python3 -c 'import json,sys; d=json.load(sys.stdin); print((d.get("tool_input") or {}).get("file_path",""))')
out=""
case "$path" in
  *.swift)
    [ -f "$HOME/.local/share/swiftly/env.sh" ] && . "$HOME/.local/share/swiftly/env.sh" >/dev/null 2>&1
    if command -v swift-format >/dev/null 2>&1; then out+=$(swift-format lint "$path" 2>&1)
    elif command -v xcrun >/dev/null 2>&1; then out+=$(xcrun swift-format lint "$path" 2>&1); fi
    if command -v swiftlint >/dev/null 2>&1; then out+=$(swiftlint lint --quiet "$path" 2>&1); fi ;;
  */apps/ios/project.yml)
    if command -v xcodegen >/dev/null 2>&1; then
      out+=$(cd "$(dirname "$path")" && xcodegen generate --quiet 2>&1 | grep -iE 'error|warn' || true)
    fi ;;
  */apps/ios/project.screentime.yml)
    # Only validate; the plain spec stays the generated project on the Simulator machine.
    if command -v xcodegen >/dev/null 2>&1; then
      out+=$(cd "$(dirname "$path")" && xcodegen dump --spec project.screentime.yml --type summary 2>&1 | grep -iE 'error|warn' || true)
    fi ;;
esac
if [ -n "${out//[[:space:]]/}" ]; then printf 'Lint/generate output for %s:\n%s\n' "$path" "$out" >&2; exit 2; fi
exit 0
