# Mac hand-off — Round 1 build-out (2026-12-05)

> **Finished — kept for history (archived 2026-12-13).** Do not run this hand-off again. All its work is merged into `main`. The MacBook is broken since about 2026-12-10; iOS builds run on GitHub Actions (`.github/workflows/ci.yml`). Current state: `README.md`, `CLAUDE.md` and vault `07 Improvement Round 1`.

Round 1 build-out is on branch `round1` (8e7c5f6, already in this repo): `git switch round1`.

It was written on the NUC overnight without Xcode. The NUC already did the first Xcode 27.2 pass over SSH:
Simulator + device (`project.screentime.yml`) builds are green, 524 app tests ran, and 3 expectation
failures were fixed (re-run to confirm). The deployment target is now **iOS 26.5**, so only the iOS 27.2
simulators work (e.g. iPhone 18 Pro); the 26.3 ones are refused.

## Read first
- Vault `05_Projects/Ungoon/07 Improvement Round 1.md`: the "Overnight decisions" box, then Steps 1, 2, 3, 4, 6 and 5-prep.
- `docs/log/2026-12-05-round1-step{1,2,3,4,6,5-prep}.md`: each log has a "needs the Mac" list. Work through all of them.

## Tasks
1. `scripts/verify.sh` green, 0 compiler warnings, full AppTests on iOS 27.2.
2. Walk every new screen in the Simulator with ios-build-verify, fix what's broken, and take screenshots in light, dark and AX5:
   - X1 Get help: from Home, from a module, and from the shield hand-off DEBUG rows
   - S10 Nudge pause; S6 Commit wait + reason
   - open session + re-shield
   - Home-first onboarding: M1-Start, M1-Supporter, M1-NeedsAccess, O2-PreAlert, O3-*
   - P4-Entry paste
   - X2/X3 urge guide + yes/no outcome; helplines
   - M9 web blocking
   - X4 why media: picker, import, viewer, erase
   - TestFlight Debug "Block-screen style Off/A/B/C" switch
3. Check the SDK/runtime items marked UNVERIFIED in the logs:
   - `.openParentalControlsApp` on iOS 27
   - the new ShieldAction cases
   - BGTask identifiers in the built Info.plist
   - the `FamilyControlsError` cases
4. VoiceOver spot checks named in the step 3 log.
5. Raise `CURRENT_PROJECT_VERSION` to 2 and archive with the TestFlight configuration (`DEBUG_TESTFLIGHT` on). Include the App Review note from the plan. **Don't upload**; tell the owner when the archive is ready.

## Finish
- Commit on a new branch `mac/2026-12-05-round1`. Don't push; the NUC fetches it.
- Write `docs/log/2026-12-05-mac-round1.md` with:
  - what you fixed
  - what you couldn't verify
  - the owner's on-device checklist for build 2
