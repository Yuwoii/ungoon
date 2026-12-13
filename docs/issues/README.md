# host:mac issues (copies of GitHub issues #1-#11)

These files are the original text of the GitHub issues in `Yuwoii/ungoon` (label `host:mac`). They were created with `scripts/open-mac-issues.sh`. File `NN-*.md` is issue #NN. **GitHub is the source of truth for the status.** A short "Status" line at the top of a file says what the logs show so far.

Since about 2026-12-10 the MacBook is broken. iOS builds, Simulator tests and signed exports run on GitHub Actions macOS runners (`.github/workflows/ci.yml`, manual inputs `ios` / `sign_check` / `upload`; `upload` is owner-only).

File format: YAML-ish front matter (`title:`, `labels:` comma-separated), then the issue body in Markdown with an `## Acceptance criteria` checklist.
