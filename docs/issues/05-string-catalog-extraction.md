---
title: "Mac: check Localizable.xcstrings against Xcode's string extraction"
labels: host:mac
---
> **Status: done (2026-12-04, Mac).** 563 keys, sync is a no-op. Log `docs/log/2026-12-04-mac.md`. GitHub #5 still open (the owner closes it).

## Context
`apps/ios/App/Resources/Localizable.xcstrings` was regenerated on the NUC by script from the sources: 558 keys,
source language `en`, every interpolation is a `String` and so becomes `%@`. Xcode's own extraction (build-time sync)
has never run, so keys, format specifiers or comments may differ. The extensions have a separate catalog
`Extensions/Shared/Localizable.xcstrings` (only built by the Phase 1 spec).

## Steps
1. Build once (issue "first Simulator build") and open the catalog in Xcode; note keys marked Stale or New.
2. Compare with `git diff` / the NUC copy: specifiers (`%@` vs `%lld`), keys created by `Text(verbatim:)` (should
   not exist), DEBUG-only strings.
3. Fix sources or the catalog so Xcode's sync is a no-op.

## Acceptance criteria
- [ ] After a clean build Xcode reports no stale and no new keys in the app catalog.
- [ ] No key contains an app or site name taken from user data.
- [ ] `python3 -m json.tool` still passes on the catalog; key count change explained in the log.
- [ ] `Extensions/Shared/Localizable.xcstrings` untouched.
