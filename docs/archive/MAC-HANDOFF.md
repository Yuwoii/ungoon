# Mac hand-off — first Simulator build of the app

> **Finished — kept for history (archived 2026-12-13).** Do not run this hand-off again. All its work is merged into `main`. The MacBook is broken since about 2026-12-10; iOS builds run on GitHub Actions (`.github/workflows/ci.yml`). Current state: `README.md`, `CLAUDE.md` and vault `07 Improvement Round 1`.

Written on the NUC on 2026-12-03. Paste everything between the two `-----8<-----` lines into a fresh Claude Code
session **on the Mac** (Apple Silicon MacBook, Tailscale `100.123.44.113`, user `phi`, Xcode 27.x; repo checkout
`~/Documents/projects/ungoon/ungoon`). Updated 2026-12-03 for PHASE 1 (Apple Developer account active).
The tracked work items are in `docs/issues/` (label `host:mac`); `scripts/open-mac-issues.sh` turns them into GitHub
issues once the repo `Yuwoii/ungoon` exists.

-----8<-----

You are working on **Ungoon** (working name; `{{APP}}` in specs), an iOS-first anti-addiction app built around an
accountability partner. `CLAUDE.md` says **PHASE 1**: the paid Apple Developer account is active since 2026-12-03, but this hand-off is only
about the **Simulator**. The NUC (Linux) wrote the whole iOS app shell but cannot compile SwiftUI, so this session
does the first real Xcode build, tests, previews and a Simulator walk-through.

## 0. Ground rules (read before doing anything)
- Read `CLAUDE.md` in the repo root first, then `docs/specs/00 Product Brief.md` only where you need it (the Brief wins
  over every other doc). Use the `spec-lookup` skill and `docs/knowledge/INDEX.md`; do not read large specs whole.
- Check the host: `uname` must print `Darwin`.
- **Simulator only in this session:** build with `apps/ios/project.yml` only. Do **not** run `xcodegen generate --spec
  project.screentime.yml`, do not add the Family Controls capability/entitlement, a team ID, extension targets or the
  `UNGOON_FAMILY_CONTROLS` flag to `project.yml` (the `repo-guard` hook refuses it). No signing is needed for the Simulator (device builds
  with `project.screentime.yml` are a separate session with the owner). The bundle ID `ch.phish.ungoon` and App Group
  `group.ch.phish.ungoon` are **final** (brief D1); do not change them.
- **Privacy (Brief D7):** nothing that reaches the backend may carry an app, site, domain or category/activity token —
  only counts, levels, states, timestamps. If a compile fix tempts you to add such a field to anything under
  `Packages/UngoonCore/Sources/UngoonCore/Privacy/` or `App/Sources/Services/`, stop and report instead.
- No third-party SDKs, no accounts, no sign-ups, no TestFlight. **Do not commit and do not push**; the NUC
  orchestrator commits. Never read or print secrets (`.env*`, `*.p8`, `*.p12`, keychain).
- Never touch any Rootframe checkout.
- Max 2 simulators booted at once (16 GB Mac). Screenshots and agent output go to `artifacts/` (gitignored).

## 1. Get the repo to `~/Documents/projects/ungoon/ungoon`
Pick the case that applies:

**A. The GitHub repo exists** (`gh repo view Yuwoii/ungoon` succeeds):
```bash
mkdir -p ~/Documents/projects/ungoon && cd ~/Documents/projects/ungoon
[ -d ungoon/.git ] && git -C ungoon pull --ff-only || gh repo clone Yuwoii/ungoon
cd ungoon
```

**B. The repo is not created yet** — copy the working tree from the NUC over Tailscale (SSH port 12679, user
`nucadmin`, path `~/ungoon`). `.gitignore` is honoured so generated projects, build output and secrets are not copied:
```bash
mkdir -p ~/Documents/projects/ungoon/ungoon
rsync -az --delete -e 'ssh -p 12679' \
  --filter=':- .gitignore' --exclude '.build/' --exclude 'artifacts/' \
  nucadmin@100.75.215.89:ungoon/ ~/Documents/projects/ungoon/ungoon/
cd ~/Documents/projects/ungoon/ungoon
```
(`scp -P 12679 -r nucadmin@100.75.215.89:ungoon ~/Documents/projects/ungoon/` also works but copies `.build/` and is slower.)
In case B the NUC remains the source of truth: when you finish, **send your changes back to a staging folder**, never
straight over the NUC checkout:
```bash
rsync -az -e 'ssh -p 12679' --filter=':- .gitignore' --exclude '.build/' --exclude 'artifacts/' \
  apps/ios/App apps/ios/AppTests apps/ios/Packages docs/log \
  nucadmin@100.75.215.89:/mnt/data/ungoon/mac-return/$(date +%F)/
```
and list every file you changed in the log note (step 8) so the orchestrator can merge them.

## 2. Bootstrap the Mac (idempotent)
```bash
bash scripts/bootstrap-mac.sh
```
It installs `xcodegen swiftlint gh node`, registers the `xcode` and `MobileBuildMCP` MCP servers (project scope),
plugins, copies Xcode's bundled docs, and runs a first `xcodegen generate`. Do the manual steps it prints that are
still missing (Xcode → Settings → Intelligence → allow external agents; an iOS 26+ simulator runtime). If MCP servers
were newly added, restart this Claude session so the tools load, then continue.

## 3. Generate and build (skill `ios-build-verify`)
```bash
cd apps/ios && xcodegen generate     # project.yml — NOT the screentime spec
```
- `list_sims`, pick one shut-down iPhone 17 (iOS 26+); record its UDID. Set MobileBuildMCP session defaults
  (project `apps/ios/Ungoon.xcodeproj`, scheme `Ungoon`, that UDID), then `build_run_sim`.
- CLI fallback: `xcodebuild -project Ungoon.xcodeproj -scheme Ungoon -destination 'platform=iOS Simulator,name=iPhone 17' build`.

## 4. Fix compile errors in `App/`
The views (every file importing SwiftUI) have **never been compiled**; expect errors. Rules:
- Fix in `apps/ios/App/Sources/**` (and `AppTests/` if needed). Read the first error, fix, rebuild; keep going until
  the build is clean with **no new warnings** (Swift 6 language mode, strict concurrency, MainActor default isolation).
- Keep the **`UngoonCore` public API stable**. If a core change is unavoidable, make it minimal and keep
  `cd apps/ios/Packages/UngoonCore && swift test` green; note it in the log for the NUC.
- Business rules stay in stores / `UngoonCore`, never in views. All UI strings stay in
  `App/Resources/Localizable.xcstrings`.
- Do not "fix" by deleting a state, a `#Preview`, or a DEBUG simulation row.
- Anything under `#if UNGOON_FAMILY_CONTROLS` is not compiled in this build; leave it alone (issue
  `docs/issues/07-*` covers it).
- Run SwiftLint and swift-format on every file you touched (`swiftlint lint --quiet <file>`, `xcrun swift-format lint <file>`).

## 5. Tests
- `test_sim` for scheme `Ungoon` (or `xcodebuild … test`). Expected: the **54 store tests in 8 suites** that pass on
  the NUC also pass here — on the NUC they ran with Linux stand-ins for `String(localized:)`,
  `RelativeDateTimeFormatter`, `URL.applicationSupportDirectory` and the notification client, so a failure here that
  involves those APIs is a real finding.
- `cd apps/ios/Packages/UngoonCore && swift test` (macOS Foundation) must be green.
- `scripts/verify.sh` from the repo root (on macOS it also runs xcodegen + xcodebuild test).

## 6. Previews — every `#Preview` variant, via the `ios-ui-verifier` agent
There are ~130 `#Preview` blocks (O1–O7, M1–M8, P1–P8, T1–T7, X1–X4 and component previews; list them with
`grep -rn '#Preview' apps/ios/App/Sources`). With Xcode open, render each with the Xcode MCP `RenderPreview` (fallback:
build and screenshot the equivalent state in the Simulator). Hand the list to the **`ios-ui-verifier`** agent (it
never edits) with the simulator UDID; it saves `artifacts/previews/<PreviewName>.png` and returns findings
`{severity, check, evidence, spec reference}`. Ask it to repeat a representative set (one per screen) at the largest
Dynamic Type size and in dark mode. Fix only `block`/`major` findings that are clearly code bugs; list the rest.

## 7. Simulator walk-through on the Fake adapter
Fresh install (erase the app first), DEBUG build, `FakeScreenTimeAdapter` + `FakePartnerService` (the default for
Simulator builds; no network). Screenshot each step to `artifacts/walk/NN-<screen>.png` with `screenshot` + `snapshot_ui`:
1. **Onboarding:** O1 pages 1–3 → O2 (the O2-Fake sheet lets you choose approve / deny; try deny once → O3-Denied →
   resume, then approve) → O4 level choice → O5 pick targets in the fake picker (`FakeActivityPicker`) → O6 apply →
   O6-Protected (or O6-Partial).
2. **Module:** M1 Home → open a module (M2) → change targets (M3, check the cap states).
3. **Level:** M4 → move to Commit and Lockdown; Lockdown needs a lock period (M6). Then try to weaken: M7 gate →
   M8 pending change.
4. **Shield simulation:** Settings (T1) → DEBUG section → "Simulate: a shield silently dropped" → back on Home expect
   M1-Repaired / T5 self-check repaired; then "Simulate: Screen Time revoked" → T6 takeover → restore.
   There is **no runtime trigger yet for a shield button hand-off (S5: Help / Commit reason / Nudge pause)**; record
   that and see `docs/issues/08-*` — do not build it in this session unless it is a one-row DEBUG addition.
5. **Partner:** P1 → P2 invite (email / link) → P3 link → T1 DEBUG "Simulate: invite accepted" → P1-Paired → P5
   status, P6 request, P7 alerts. Toggle the fake offline mode once (P3-Offline). Check that **nothing on any partner
   screen names an app or site** (D6/D7).
6. **SOS:** the SOS pill on Home → X1 → X2 running → X3 note → X4. Also from a Gambling module if one is set up.
Report every crash, dead end, missing state, truncated text, or copy that is shaming.

## 8. Write the log note
Create `docs/log/2026-MM-DD-mac.md` (today's date) with: Xcode / macOS / simulator versions and UDID; build result
and the compile errors you fixed (file + one line each); any `UngoonCore` change; test counts (app + core); preview
results (rendered / failed, artifact folder); walk-through results per step; ios-ui-verifier findings by severity;
the status of each item in the checklist below; open owner questions; next 3 tasks; and (case B) the list of changed
files. Then stop. Do not commit or push.

## Needs-Mac-verification checklist (from the NUC iOS shell run, 2026-12-03)
What the NUC already did: every `.swift` file in `App/Sources`, `AppTests`, `Extensions` passes `swiftc -parse` with
and without `-D UNGOON_FAMILY_CONTROLS`; the 27 Foundation-only app files (stores, `AppModel`, services,
`PreviewData`) type-check and their 54 tests pass under Swift 6 + MainActor default isolation
(`scripts/app-typecheck-linux.sh`, warnings as errors); a script confirmed every `store.` / `app.` / `PreviewData.` /
`ModuleText.` / `Fmt.` member a view uses is declared; `swift format lint` is clean; `scripts/verify.sh` PASS
(pgTAP 177/177). `project.yml` is unchanged (no entitlement, team ID or extensions).
Still unverified — each maps to a file in `docs/issues/`:
1. [ ] All SwiftUI views compile (first Xcode build) and SwiftLint is clean — `01`.
2. [ ] AppTests (54) pass with the real Darwin APIs; UngoonCore green on macOS — `02`.
3. [ ] Every `#Preview` variant renders; screenshots captured — `03`.
4. [ ] Fake-adapter walk-through: onboarding → module → level → shield simulation → partner → SOS — `04`.
5. [ ] String Catalog (`App/Resources/Localizable.xcstrings`, 558 keys, all interpolations `%@`) matches what Xcode
       extracts; no stale/new keys; `Extensions/Shared/Localizable.xcstrings` untouched — `05`.
6. [ ] `SystemNotificationPermissionClient`: the non-Sendable value that crosses to the main actor compiles cleanly
       under the iOS 26 SDK annotations — `06`.
7. [ ] `#if UNGOON_FAMILY_CONTROLS` code (`FamilyControlsScreenTimeAdapter`, `Extensions/Shared/ShieldSharedState`,
       the three extensions) type-checks against the real SDK (only parse-checked so far) — `07` (needs owner OK).
8. [ ] S5 shield hand-off can be triggered in the Simulator (currently test-only) — `08`.
9. [ ] Accessibility: largest Dynamic Type, dark mode, VoiceOver labels, 44 pt targets, Reduce Motion — `09`.
10. [ ] The `OnboardingStore.applyAll` fix (a module repaired by the follow-up self-check counts as protected, so
       O6-Protected instead of O6-Partial) behaves the same in the running app — covered by `04`.

-----8<-----

## TestFlight upload (Improvement Round 1 Step 1)

Owner-approved upload session only (TestFlight is an owner action, `CLAUDE.md`). Branch `round1`, Mac build and tests
green first (skill `ios-build-verify`, both specs).
1. [ ] Device project: `cd apps/ios && xcodegen generate --spec project.screentime.yml` (team ID passed at generate
       time, never committed; `docs/APPLE-ACCOUNT-DAY.md` step 10). Deployment target 26.5 for the app and all three
       extensions.
2. [ ] `CURRENT_PROJECT_VERSION` is `2` (raise it for every further upload; `project.yml` / `project.screentime.yml`).
3. [ ] Archive with the **"Ungoon TestFlight"** scheme (TestFlight configuration = Release + `DEBUG_TESTFLIGHT`, so the
       Settings > Debug section is in the build, five rows in build 2: "Opens left today = 0", "Check-in reminder
       after 2 min" (stays off: it needs a partner, and pairing is simulated until the partner service ships), the
       token-expiry counts, "Block-screen style" and "Preview block screen"). Never archive an App Store build with it.
4. [ ] SDK check before uploading: grep `ManagedSettings.swiftinterface` in the Xcode iPhoneOS SDK for
       `ShieldActionResponse` / `ShieldAction` cases, and note any `@available(iOS 27` case in the log note
       (`grep -rn "ShieldActionResponse" "$(xcrun --sdk iphoneos --show-sdk-path)"/System/Library/Frameworks/ManagedSettings.framework`).
5. [ ] Paste this reviewer note, word for word, into **Beta App Review** (TestFlight "What to Test" / review notes) and
       later into **App Review notes** for every App Store submission:

       The block screen's 'Get help' button opens Ungoon. The first card lets the user open the app after a pause
       (Nudge) or a wait plus a reason (Commit); below it are tools for a strong urge and helplines.

       Build 2 is for **internal** testers only. Before any external group (Beta App Review), add to the note:
       the Settings > Debug section and its rows; that sign-in and pairing are simulated in this build; that the app
       uses Family Controls with individual authorisation, not parental controls.

6. [ ] Write the build number and the upload date into the log note; the owner then runs the on-device checks of
       Step 1 (vault `07 Improvement Round 1`).
