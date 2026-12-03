# host:mac issues (pending the GitHub repo)

The GitHub repo `Yuwoii/ungoon` does not exist yet, so work that needs Xcode / the Simulator is tracked here, one
file per issue, the same way Rootframe tracks it as GitHub issues labelled `host:mac` (see Rootframe
`docs/specs/research/agentic-framework.md` §1 "Coordination"). Once the owner has created the repo:

```bash
scripts/open-mac-issues.sh            # dry run: prints what it would create
scripts/open-mac-issues.sh --yes      # creates the label host:mac (if missing) and one issue per file, skips titles that already exist
```

File format: YAML-ish front matter (`title:`, `labels:` comma-separated), then the issue body in Markdown with an
`## Acceptance criteria` checklist. When an issue is opened on GitHub the script records nothing here; delete or
update the files by hand once the GitHub copies are the source of truth. The ready-to-paste Mac session prompt that
works through all of them is `docs/MAC-HANDOFF.md`.
