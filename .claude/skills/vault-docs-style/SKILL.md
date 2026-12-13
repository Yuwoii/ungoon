---
name: vault-docs-style
description: House style and procedure for editing the Ungoon planning pack in the Obsidian vault (05_Projects/Ungoon) and for writing the weekly-log entry. Use for any spec change and at the end of every session.
---
# Vault docs style

Vault folder: `/mnt/data/samba/shared/obsidian/Personal/05_Projects/Ungoon/` (NUC). Write the files directly; never
use the Obsidian REST API. Style reference (skim, don't read whole): Rootframe's
`05_Projects/Reel_App/04 PRD.md`, `05 User Flows.md`, `06 Wireframes.md`.

- **Order:** change `00 Product Brief.md` first, then the PRD and the rest. The brief wins.
- **File names:** numbered like Rootframe. Existing: `00 Product Brief`, `02 Competitor Analysis`, `03 Tech Architecture`,
  `04 PRD`, `05 User Flows`, `06 Wireframes`, `07 Improvement Round 1`, `08 Step 7 URL filter`, `09 Step 7 Safari blocker`;
  research notes under `research/` (Round 1 notes under `research/round1/`).
- **Keep the doc's shape:** YAML frontmatter (`type`, `status`, `created`, `updated` — bump it, `project: Ungoon`,
  `tags`), callouts (`> [!important]`, `> [!info]`), section numbering, IDs (D1–D11, F1–F10; new IDs follow the same
  pattern and are never reused), `{{APP}}` token for the product name.
- **Decision labels:** `✅ Decided YYYY-MM-DD` or `Proposed — owner to confirm`. Only the owner decides.
- **Sources:** every new factual claim gets a source with an access date (`(accessed 2026-12-03)`); unconfirmed
  claims are labelled **UNVERIFIED**.
- **Links:** wikilinks use the real file names (`[[00 Product Brief]]`, `[[02 Competitor Analysis]]`).
- **Privacy wording:** never describe a feature in a way that implies the server sees apps or sites (brief D7).
- **After editing:** run `scripts/sync-specs.sh` in `~/ungoon` and update `docs/knowledge/INDEX.md` if IDs moved.

## Weekly log
Append to `research/weekly-log.md` in the vault folder:
```
## YYYY-MM-DD — <host> — <one-line topic>
- Finished: …
- Open questions for the owner: …
- Next 3 tasks: 1. … 2. … 3. …
```
On the Mac, write the same block to `docs/log/YYYY-MM-DD-mac.md`; the next NUC session folds it into the vault.
