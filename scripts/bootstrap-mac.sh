#!/usr/bin/env bash
# Run ON THE MAC by the owner, from the repo root:  bash scripts/bootstrap-mac.sh
# Idempotent. Installs CLIs with Homebrew, registers MCP servers and plugins for Claude Code, copies Xcode's
# bundled agent docs. It never signs in anywhere for you and never uploads anything.
# PHASE 1 (Apple Developer account active 2026-12-03): Simulator builds need no signing; device builds use the paid
# team with project.screentime.yml (docs/APPLE-ACCOUNT-DAY.md).
set -euo pipefail
[ "$(uname)" = Darwin ] || { echo "run this on the Mac"; exit 1; }
say() { printf '\n\033[1m== %s\033[0m\n' "$*"; }

say "macOS / Xcode"
sw_vers -productVersion
xcodebuild -version 2>/dev/null || { echo "Install Xcode 27.x from the App Store first, open it once, then rerun."; exit 1; }
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer 2>/dev/null || true
xcodebuild -runFirstLaunch || true
df -h / | tail -1

say "Homebrew CLIs"
command -v brew >/dev/null || { echo "Install Homebrew first: https://brew.sh"; exit 1; }
brew install xcodegen swiftlint gh node
command -v claude >/dev/null || brew install --cask claude-code
# Backend work happens on the NUC; install the Supabase CLI here only if you want a local stack on the Mac too:
#   brew install supabase/tap/supabase deno

say "Claude Code MCP servers (project scope = this repo)"
claude mcp add -s project --transport stdio xcode -- xcrun mcpbridge 2>/dev/null || echo "xcode MCP already set"
claude mcp add -s project MobileBuildMCP -- npx -y mobilebuildmcp@latest mcp 2>/dev/null || echo "MobileBuildMCP already set"
# sosumi + context7 come from the committed .mcp.json

say "Claude Code plugins"
claude plugin marketplace add anthropics/claude-plugins-official 2>/dev/null || true
claude plugin install swift-lsp@claude-plugins-official 2>/dev/null || echo "install swift-lsp from /plugin if this failed"
claude plugin marketplace add AvdLee/SwiftUI-Agent-Skill 2>/dev/null || true
claude plugin install swiftui-expert@swiftui-expert-skill 2>/dev/null || echo "swiftui-expert: install via /plugin"
claude plugin marketplace add AvdLee/Swift-Concurrency-Agent-Skill 2>/dev/null || true
claude plugin install swift-concurrency@swift-concurrency-agent-skill 2>/dev/null || echo "swift-concurrency: install via /plugin"

say "Xcode bundled agent docs → docs/knowledge/apple-local (gitignored)"
DOCS=$(find /Applications/Xcode.app/Contents -type d -name AdditionalDocumentation 2>/dev/null | head -1 || true)
if [ -n "$DOCS" ]; then mkdir -p docs/knowledge/apple-local && rsync -a "$DOCS/" docs/knowledge/apple-local/ && echo "copied from $DOCS"; else echo "AdditionalDocumentation not found (fine)"; fi

say "First build (project.yml, Simulator)"
(cd apps/ios && xcodegen generate) && echo "generated apps/ios/Ungoon.xcodeproj"

say "Manual steps (one time)"
cat <<'TXT'
1. Xcode → Settings → Intelligence → Model Context Protocol → "Allow external agents to use Xcode tools": While Xcode is Open.
2. Xcode → Settings → Accounts: add your Apple ID; the paid team (active since 2026-12-03) appears next to the
   Personal Team. Never add the Family Controls capability to project.yml — it lives in project.screentime.yml.
3. Download an iOS 26+ simulator runtime (Xcode → Settings → Components) if none is installed.
4. gh auth login   (same GitHub account as the NUC)
5. Tailscale: keep the Mac logged in; for long agent runs: caffeinate -dimsu &   (stop with: kill %1)
6. Optional, lets the NUC smoke-build: System Settings → General → Sharing → Remote Login (SSH) ON, then from the NUC
   ssh phi@100.123.44.113 'cd ~/Documents/projects/ungoon/ungoon && scripts/verify.sh'
   (verify.sh adds /opt/homebrew/bin and /usr/local/bin to PATH itself, since non-login SSH shells lack Homebrew)
7. Start a session in the repo:  claude   → ask: "run the ios-build-verify skill on the hello-world app"
8. Device builds (PHASE 1, account active since 2026-12-03): bundle IDs ch.phish.ungoon… are final (brief D1).
   Register the 5 IDs and enable Family Controls (Distribution) on each (granted account-wide 2026-12-03;
   docs/APPLE-ACCOUNT-DAY.md step 6), then
   xcodegen generate --spec project.screentime.yml  with the team set as in APPLE-ACCOUNT-DAY.md step 10.
TXT
