---
name: spec-lookup
description: Resolve an Ungoon decision ID (D1–D11), v1 feature ID (F1–F10), PRD story ID (ON-1…NFR-14), screen/state ID (O1…T7), flow (FL-01…FL-10), platform fact (PF-01…PF-35, PF-41, PF-42), platform risk or open question to the exact spec text without reading whole docs. Use before implementing, reviewing or questioning any product behaviour.
---
# Spec lookup

1. Open `docs/knowledge/INDEX.md` and find the row for the ID → file + section heading.
2. Find the line: `grep -n "<ID>\b" "docs/specs/<file>"` (IDs appear as `### D5.`, `| F3 |`, `**D6**` …) or grep
   the heading.
3. Read only that region (`Read` with offset/limit, ~40–150 lines). The Brief (~34 KB) may be read
   whole; the PRD, 03, flows, wireframes and platform-facts (50–180 KB) must not be.
4. Precedence: `00 Product Brief.md` > `04 PRD.md` > `03 Tech Architecture.md` > `05 User Flows.md` >
   `06 Wireframes.md` > `02 Competitor Analysis.md`. Platform facts: `research/platform-facts.md` (PF-01…PF-35, PF-41, PF-42).
   If two docs disagree, quote both and report the conflict; do not pick silently.
5. "Proposed — owner to confirm" is not final; "✅ Decided (date)" is. Facts marked **UNVERIFIED** must be checked
   (agent `apple-researcher`) before they drive a build decision.
6. UI terms are copy: module names (Social, Gaming, Gambling, Porn, Custom), levels (Nudge, Commit, Lockdown),
   Partner, Squad, SOS. The product name is `{{APP}}` in specs.
7. `docs/specs/` is a mirror. If something looks stale, say so; edits happen in the vault via `spec-keeper` (NUC),
   then `scripts/sync-specs.sh`.

Return the quoted spec text with `file § heading` references, not a paraphrase.
