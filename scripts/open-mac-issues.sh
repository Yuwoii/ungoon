#!/usr/bin/env bash
# Turn docs/issues/*.md (host:mac work tracked in files while the GitHub repo does not exist) into GitHub issues.
# Run by the OWNER only, after the owner has created the repo. Dry run by default; --yes actually creates.
#   scripts/open-mac-issues.sh                 # print what would be created
#   scripts/open-mac-issues.sh --yes           # create the label (if missing) + one issue per file
#   REPO=owner/name scripts/open-mac-issues.sh --yes
# Idempotent: an issue whose exact title already exists (open or closed) is skipped.
# File format: front matter between '---' lines with `title:` and `labels:` (comma-separated), then the body.
set -euo pipefail
cd "$(dirname "$0")/.."
REPO="${REPO:-Yuwoii/ungoon}"
APPLY=0
[ "${1:-}" = "--yes" ] && APPLY=1

command -v gh >/dev/null || { echo "gh not installed"; exit 1; }
if ! gh repo view "$REPO" >/dev/null 2>&1; then
  echo "Repo $REPO not found (or gh not logged in). Create it first (owner decision), then rerun."; exit 1
fi

shopt -s nullglob
files=(docs/issues/[0-9]*.md)
[ ${#files[@]} -gt 0 ] || { echo "no docs/issues/NN-*.md files"; exit 0; }

existing=$(gh issue list -R "$REPO" --state all --limit 500 --json title --jq '.[].title')
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

if [ $APPLY = 1 ]; then
  gh label create "host:mac" -R "$REPO" --color 5319E7 --description "Needs the Mac (Xcode / Simulator)" 2>/dev/null \
    || true   # already exists
fi

for f in "${files[@]}"; do
  title=$(awk '/^---$/{n++; next} n==1 && /^title:/{sub(/^title:[ ]*/,""); gsub(/^"|"$/,""); print; exit}' "$f")
  labels=$(awk '/^---$/{n++; next} n==1 && /^labels:/{sub(/^labels:[ ]*/,""); gsub(/[ "]/,""); print; exit}' "$f")
  [ -n "$title" ] || { echo "skip $f: no title"; continue; }
  labels="${labels:-host:mac}"
  body="$tmp/$(basename "$f")"
  awk '/^---$/{n++; next} n>=2' "$f" > "$body"
  printf '\n---\n_Opened from `%s` by scripts/open-mac-issues.sh._\n' "$f" >> "$body"
  if printf '%s\n' "$existing" | grep -qxF -- "$title"; then
    echo "exists, skip: $title"; continue
  fi
  if [ $APPLY = 1 ]; then
    gh issue create -R "$REPO" --title "$title" --label "$labels" --body-file "$body"
  else
    echo "would create [$labels]: $title"
  fi
done
[ $APPLY = 1 ] || echo "(dry run: rerun with --yes to create)"
