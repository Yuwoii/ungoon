#!/usr/bin/env bash
# NUC only: mirror the Ungoon planning pack from the Obsidian vault into docs/specs (read-only copy for the Mac).
# The vault is the source of truth; never edit docs/specs by hand.
set -euo pipefail
VAULT="${UNGOON_VAULT:-/mnt/data/samba/shared/obsidian/Personal/05_Projects/Ungoon}"
DEST="$(cd "$(dirname "$0")/.." && pwd)/docs/specs"
[ -d "$VAULT" ] || { echo "vault not found: $VAULT (sync-specs runs on the NUC)" >&2; exit 1; }
mkdir -p "$DEST"
# Markdown + wireframes.html only. Private notes (interviews, personal data) must never enter the repo:
# put them in a vault subfolder named private/ — it is excluded here.
rsync -a --delete --exclude='/private/' --exclude='_GENERATED.md' --include='*/' --include='*.md' --include='wireframes.html' --exclude='*' "$VAULT/" "$DEST/"
cat > "$DEST/_GENERATED.md" <<EON
# Generated mirror — do not edit
Copied from the Obsidian vault (\`05_Projects/Ungoon\`) by \`scripts/sync-specs.sh\` on $(date -u +%F).
Edit the vault on the NUC (agent \`spec-keeper\`), then rerun the script and commit.
EON
find "$DEST" -type d -empty -delete 2>/dev/null || true
echo "synced $(find "$DEST" -name '*.md' ! -name '_GENERATED.md' | wc -l) files into docs/specs"
