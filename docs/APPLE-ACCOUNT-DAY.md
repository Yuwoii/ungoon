# Apple Account Day: checklist

> **When to use:** as a reference. The Apple Developer Program membership is **active since 2026-12-03** (brief D4) and
> `CLAUDE.md` says `PHASE: 1`. Done: steps 2 and 9 (bundle prefix `ch.phish.ungoon` final, brief D1), steps 3, 4 and 6
> (App Group and the 5 App IDs registered; Family Controls (Distribution) enabled), step 7 (APNs key, set as Supabase
> function secrets) and step 10 (device builds; TestFlight builds 2–8). Still open for the App Store: Apple token
> revocation on account delete (App Store guideline 5.1.1(v)). The Edge Function `revoke-apple` is **deployed
> (2026-12-13)**; the Apple sheet in "Delete account" is on `main` and ships in TestFlight build 9. It needs **no new
> key or secret**: it reuses the APNs key `2M6C6FQQCG` and its secrets (step 8.2). Sign in with Apple is ticked on that key
> (owner, 2026-12-15). Left: build 9 (owner uploads) and RT-18.
> Also open: the App Store parts of step 12 (privacy label, privacy policy URL, listing).
> **Who:** the owner (the **Account Holder**). Several steps can only be done by the Account Holder (PF-02).
> **Written:** 2026-12-03 (Phase 0), updated the same day for Phase 1. Portal menu names and URLs are as of that date; Apple renames menus often, so
> if a path has moved, search the portal for the item name.

**Sources.** `docs/specs/00 Product Brief.md` wins over everything (D1, D2, D4, D6, D7, D8). Platform facts are cited
as **PF-nn** from the vault note `05_Projects/Ungoon/research/platform-facts.md` (mirror:
`docs/specs/research/platform-facts.md`). Steps marked **(general Apple process, not in platform-facts)** come from
Apple's standard developer workflow and were **not** fact-checked in the 2026-12-03 pass: verify them on the day.

**Update 2026-12-03:** the Family Controls **distribution** entitlement is **already granted**. The request was a
single "Request entitlement" button with no bundle-ID input, and Apple assigned it **to the whole account within
minutes** (PF-02, PF-03, observed 2026-12-03). The old plan (5 per-ID requests, 1–6 week wait) is superseded; its
justification drafts are kept in the appendix as history. What is left is portal work: enable the capability on
each App ID (step 6) and refresh the profiles.

---

## 0. Order of the day (overview)

| # | Step | Portal | Typical wait after the step |
|---|---|---|---|
| 1 | Confirm membership, note the **Team ID** | developer.apple.com/account | enrolment itself: usually ≤ 48 h (general Apple process) |
| 2 | ~~Decide the final bundle prefix~~ ✅ done 2026-12-03: `ch.phish.ungoon` (brief D1) | — | — |
| 3 | Register **App Group** ✅ done | Identifiers | instant |
| 4 | Register **App IDs** (app + each extension) with capabilities ✅ done (5 App IDs) | Identifiers | instant |
| 5 | Enable **Family Controls (Development)** on each App ID | Identifiers | instant (paid team, no request, PF-01) |
| 6 | ~~Request distribution per ID~~ ✅ entitlement granted account-wide 2026-12-03; **Family Controls (Distribution)** enabled on the 5 App IDs ✅ | Identifiers | instant (PF-02, PF-03) |
| 7 | Create **APNs auth key** (.p8) ✅ done (set as Supabase function secrets) | Keys | instant |
| 8 | **Sign in with Apple**: App ID capability ✅, Supabase provider ✅ (2026-12-10); revocation reuses the APNs key (step 8.2: only the SIWA checkbox on that key); no Services ID (native only) | Identifiers + Keys | instant |
| 9 | ~~Drop the provisional wording in the repo; flip `PHASE`~~ ✅ done 2026-12-03 | repo | — |
| 10 | Build with `project.screentime.yml`, first device run ✅ done (TestFlight builds 2–8; since ~2026-12-10 on GitHub Actions macOS runners) | Mac + iPhone | same day |
| 11 | Real-shield test plan (§11) | iPhone | 1–3 days |
| 12 | App Store Connect record, privacy label draft, export compliance, internal testers — record, export compliance and internal TestFlight done; privacy label and privacy policy URL open | App Store Connect | record instant; TestFlight needs step 6 done on all 5 IDs |

Do steps 1 → 8 in one sitting at a desk: the identifiers have to exist before step 6 can enable the capability on them.

---

## 1. Confirm membership and note the Team ID

1. Enrolment (if not already done): <https://developer.apple.com/programs/enroll/> or the **Apple Developer** app on
   iPhone (Account → Enroll). **Individual** enrolment is enough for the friends beta (brief D2). It shows the
   owner's **legal name** as the seller on the App Store. An **Organization** needs a D-U-N-S number and takes
   longer (general Apple process, not in platform-facts). Brief D4 assumes 99 USD/year.
2. Wait for the "Welcome to the Apple Developer Program" email. (Individual approvals usually take from minutes to
   about 48 h; general Apple process, not in platform-facts.)
3. Open <https://developer.apple.com/account> → **Membership details**. Write down:
   - **Team ID** (10 characters, e.g. `AB12CD34EF`). It is used for `DEVELOPMENT_TEAM` (step 10) and `APNS_TEAM_ID`
     (step 7). It is not a secret, but it stays out of git (see step 10 for how).
   - **Account Holder** = the owner. The Family Controls (Distribution) entitlement is assigned to this account
     (2026-12-03); for an organization, Admins on the team can also configure it (PF-02).
4. App Store Connect: <https://appstoreconnect.apple.com/business> (**Business** / Agreements) → accept the current
   **Free Apps** agreement if shown. Paid Apps (banking, tax) is **not** needed for the free friends beta (brief D10).
5. Xcode on the Mac → **Settings → Accounts** → add the Apple ID → the paid team appears next to the Personal Team.

## 2. The final bundle prefix (✅ decided 2026-12-03)

Brief D1 (✅ 2026-12-03): the bundle ID prefix **`ch.phish.ungoon` is final**, with the 5 IDs below and the App
Group `group.ch.phish.ungoon`. Every identifier in the repo already uses it (NFR-13). Why it had to be fixed before
step 3:
- A bundle ID is **permanent** once an App Store Connect app record uses it (general Apple process, not in
  platform-facts). The display name can change later (D1 rename); the bundle ID cannot.
- Users never see the bundle ID, so keeping `ungoon` in it is fine even if the product is renamed.
- Extension IDs must start with the app's ID (`<app-id>.<Extension>`).

The decision is in the vault brief D1 (the repo mirror updates via `scripts/sync-specs.sh`).

The identifiers to register (from `apps/ios/project.yml` and `apps/ios/project.screentime.yml`; Tech Architecture
§3 bundle table; PF-02):

| Target | Bundle ID (final) | Source | Family Controls (Distribution) capability? |
|---|---|---|---|
| App `Ungoon` | `ch.phish.ungoon` | `project.yml` | yes |
| ShieldConfiguration | `ch.phish.ungoon.ShieldConfiguration` | `project.screentime.yml` | yes |
| ShieldAction | `ch.phish.ungoon.ShieldAction` | `project.screentime.yml` | yes |
| DeviceActivityMonitor | `ch.phish.ungoon.DeviceActivityMonitor` | `project.screentime.yml` | yes |
| DeviceActivityReport (not yet a target) | `ch.phish.ungoon.DeviceActivityReport` | Tech Architecture §3 ("not yet added") | yes |
| UngoonTests | `ch.phish.ungoon.tests` | `project.yml` | no (not registered; hosted unit tests) |
| App Group | `group.ch.phish.ungoon` | `Entitlements/*.entitlements`, `Extensions/Shared/ShieldSharedState.swift` | — |

> **DeviceActivityReport (decided 2026-12-03, brief D1/D4):** it is one of the 5 IDs, so **register it and enable
> the capability with the others** (costs nothing). If the target is not ready when the other four ship, simply do
> not ship it yet. Keep the total at ≤ 4 extensions (PF-02).

## 3. Register the App Group

<https://developer.apple.com/account/resources/identifiers/list/applicationGroup> → **+** → **App Groups** →
Continue.
- Description: `Ungoon shared state`
- Identifier: `group.ch.phish.ungoon`
- Register.

## 4. Register the App IDs

<https://developer.apple.com/account/resources/identifiers/add/bundleId> (or Identifiers → **+** → **App IDs** →
type **App**). One App ID per row with "yes" in the table above (4 or 5 IDs). For each:
- Description: `Ungoon`, `Ungoon ShieldConfiguration`, `Ungoon ShieldAction`, `Ungoon DeviceActivityMonitor`,
  `Ungoon DeviceActivityReport`.
- Bundle ID: **Explicit**, the exact string from the table.
- Capabilities (tick them now, in this step):

| Capability | App | ShieldConfiguration | ShieldAction | DeviceActivityMonitor | DeviceActivityReport |
|---|---|---|---|---|---|
| **App Groups** → Configure → `group.ch.phish.ungoon` | ✓ | ✓ | ✓ | ✓ | ✓ |
| **Family Controls (Development)** | ✓ | ✓ | ✓ | ✓ | ✓ |
| **Family Controls (Distribution)** (step 6) | ✓ | ✓ | ✓ | ✓ | ✓ |
| **Push Notifications** | ✓ | — | — | — | — |
| **Sign In with Apple** (Enable as a primary App ID) | ✓ | — | — | — | — |

The extensions get **no** push, no Sign in with Apple and no networking (PF-17: monitor stays minimal; brief D7:
extensions never send app identity anywhere).

## 5. Family Controls (Development) on each App ID

Covered by the capability tick in step 4. A paid team gets the **development** variant without a request (PF-01).
Development-signed builds run on a registered device **immediately**; the distribution variant (step 6) is only
needed for Ad Hoc, TestFlight and the App Store (PF-02 "Provisioning Support").

Check: Identifiers → open each App ID → "Family Controls (Development)" is ticked and saved.

## 6. Family Controls DISTRIBUTION: enable on every App ID (✅ entitlement granted 2026-12-03)

**Done 2026-12-03: account-level grant.** The request on developer.apple.com was one **"Request entitlement"** button
with **no bundle-ID input**. Apple approved it within minutes: *"The entitlement for Family Controls (Distribution)
has been assigned to your account, and you can now configure this capability for eligible apps. If you're enrolled
as an organization, Admins on your team can also use this capability."* (PF-02, PF-03, observed 2026-12-03). The old
per-bundle-ID request flow and its 1–6 week wait no longer apply.

What is left (instant, portal only):
1. Identifiers → open each of the **5 App IDs** (app + ShieldConfiguration + ShieldAction + DeviceActivityMonitor
   + DeviceActivityReport) → **Additional / Managed Capabilities** (Apple moves this between tabs; search the page
   for "Family Controls") → enable **Family Controls (Distribution)** → Save.
2. Check: each App ID shows Family Controls (Distribution) enabled, next to Family Controls (Development) from step 4.
3. Refresh the provisioning profiles of all 5 targets: Xcode automatic signing regenerates them on the next build
   (Settings → Accounts → Download Manual Profiles if it does not); manual profiles must be regenerated in
   Profiles (PF-02 "Update each extension's provisioning profile").
4. Note the date in `docs/log/`.

## 7. APNs auth key (.p8)

<https://developer.apple.com/account/resources/authkeys/list> → **+** → name `Ungoon APNs` → tick **Apple Push
Notifications service (APNs)** → Configure (if the form asks for an environment, choose **Sandbox & Production**;
general Apple process, not in platform-facts) → Continue → Register → **Download** (possible **once** only).

Note the **Key ID** (10 characters).

Storage rules (NFR-10, brief D8, `.gitignore` already ignores `*.p8` and `.env*`):
- The `.p8` file never enters `~/ungoon`, never a commit, never a chat message or log.
- Keep the original in the owner's password manager. If a copy is needed on the NUC for the local stack, put it at
  `/mnt/data/ungoon/secrets/AuthKey_<KEYID>.p8` (`install -d -m 700 /mnt/data/ungoon/secrets`, file mode `600`;
  homelab root-disk rule: data under `/mnt/data/<service>/`).
- How it is consumed: `backend/supabase/functions/_shared/apns.ts` reads `APNS_KEY_ID`, `APNS_TEAM_ID`,
  `APNS_TOPIC` (= the final app bundle ID `ch.phish.ungoon`) and `APNS_PRIVATE_KEY` (PEM contents of the .p8). Without them
  every push logs `push.skipped` (backend README "Push (APNs)").
  - **Phase 1, local stack:** an env file **outside the repo**, e.g. `/mnt/data/ungoon/secrets/functions.env`
    (mode 600), passed with `supabase functions serve --env-file /mnt/data/ungoon/secrets/functions.env`. Device
    tokens from development builds are `apns_env = sandbox`.
  - **Friends beta (hosted Supabase, needs owner approval, brief D8 / Tech Architecture §12):** the owner runs
    `supabase secrets set --env-file /mnt/data/ungoon/secrets/functions.env` against the hosted project. Agents never
    run `secrets set` (backend README: deploy only on the owner's request). TestFlight builds register `production` tokens.
- Rotation: create a new key, update the secrets, then revoke the old key in the same Keys page.

## 8. Sign in with Apple (for Supabase Auth)

Native flow (Tech Architecture §8.1): `ASAuthorizationAppleIDProvider` → Supabase `signInWithIdToken` with a hashed
nonce. Supabase guide: <https://supabase.com/docs/guides/auth/social-login/auth-apple>.

1. **App ID capability:** done in step 4 (Sign In with Apple, primary App ID on the app's ID).
2. **Key** (needed to revoke Apple tokens on account deletion, PR-4, guideline 5.1.1(v)). **No new key and no new
   secret are needed.** Native Sign in with Apple is fully done: App ID capability (owner, 2026-12-10), entitlement
   (step 8.5), hosted Supabase Apple provider with `client_id` `ch.phish.ungoon` (owner, 2026-12-10); it works on
   TestFlight build 7. The Edge Function `revoke-apple` is **deployed (2026-12-13)**; the app side ships in build 9.
   - **One Apple key on file:** `2M6C6FQQCG` (made 2026-12-04 as the APNs key, step 7). Its secrets are already set
     on the hosted project: `APNS_KEY_ID`, `APNS_PRIVATE_KEY`, `APNS_TEAM_ID`, `APNS_TOPIC` (= `ch.phish.ungoon`).
   - **`revoke-apple` reuses them by default** (`backend/supabase/functions/_shared/apple.ts`, `appleConfigFromEnv`):
     key ID, team ID, bundle ID (client ID) and private key all come from the `APNS_*` secrets.
     `APPLE_SIWA_KEY_ID`, `APPLE_SIWA_PRIVATE_KEY`, `APPLE_TEAM_ID` and `APPLE_CLIENT_ID` are only optional overrides.
   What is left:
   1. ✅ **Done (owner, 2026-12-15):** developer.apple.com → Keys → `2M6C6FQQCG` has **Sign in with Apple** ticked.
      Nothing else to do. If not, Apple answers `invalid_client`; the function logs `exchange_rejected` (a fixed code)
      and "Delete account" still deletes the account (it just cannot remove the Apple sign-in; T2-Deleted then tells
      the user how to do it in iPhone Settings). The fix then is a key with Sign in with Apple ticked: its Key ID and
      private key go in as the `APPLE_SIWA_KEY_ID` / `APPLE_SIWA_PRIVATE_KEY` overrides. The NUC sets them (with the
      owner's OK), because the NUC has the Supabase access token. The owner never runs `supabase secrets set`.
   2. ~~**Deploy:**~~ ✅ done 2026-12-13 (owner said deploy): `revoke-apple` v1, ACTIVE, `verify_jwt` on; a call
      with no token gets 401. The other 7 functions were not redeployed.
   3. **Check on the phone:** RT-18 (step 11), on build 9 (the owner uploads it).
   The function makes a new client secret (valid 5 minutes) from the key on every call, so there is **no** 6-monthly
   renewal. It stores nothing from Apple and never logs a code or token.
3. **Services ID** (needed only for the web/OAuth flow: the hosted Supabase callback, and Android later, brief D3):
   <https://developer.apple.com/account/resources/identifiers/list/serviceId> → **+** → Services IDs →
   identifier `ch.phish.ungoon.signin` (suggestion; not part of the 5 Family Controls IDs) → enable Sign in with Apple →
   Configure → primary App ID `ch.phish.ungoon`, domain + return URL = `https://<project-ref>.supabase.co/auth/v1/callback`.
   That URL exists only once a hosted project exists (owner approval, D8), so this sub-step can wait; the native
   iOS flow does not need it.
4. **Supabase config** (✅ done 2026-12-10 on the hosted project: Apple provider on, `client_id` `ch.phish.ungoon`, no secret needed for the native flow; the notes below are the reference): `backend/supabase/config.jsonc`
   → `auth.external.apple`: `enabled: true`, `client_id` = the app bundle ID `ch.phish.ungoon` (plus the Services ID if the
   web flow is used), `secret` stays `env(SUPABASE_AUTH_EXTERNAL_APPLE_SECRET)`. The secret is a JWT signed with the
   SIWA key; it expires after at most 6 months, so put a renewal reminder in the calendar (general Apple process,
   not in platform-facts). This renewal is only for the web/OAuth flow (Services ID). The native flow and
   `revoke-apple` need none: `revoke-apple` makes its own 5-minute client secret on every call.
5. **Entitlement in the repo:** ✅ done in build 6. `apps/ios/project.screentime.yml` (app target, `entitlements.properties`) sets `com.apple.developer.applesignin = [Default]` and `aps-environment = development` (Xcode sets `production` in distribution profiles automatically). XcodeGen writes them into `Entitlements/Ungoon.entitlements` at generate time.

## 9. Replace the provisional prefix in the repo, flip the phase (✅ done 2026-12-03)

> Done on 2026-12-03: the prefix stayed `ch.phish.ungoon`, so only the `PROVISIONAL` comments and wording were
> removed (`BuildInfo.provisionalBundleIDPrefix` was renamed `bundleIDPrefix`), and `CLAUDE.md` now says
> `PHASE: 1 (Apple Developer account active 2026-12-03)`. The record below is kept for reference.

List every occurrence (run from `~/ungoon`):

```bash
grep -rn --exclude-dir=.git -e 'ch\.phish\.ungoon' -e 'group\.ch\.phish' . | grep -v '^./docs/specs/'
```

Files that contain it on 2026-12-03 (25 files incl. the mirror):

| Area | Files |
|---|---|
| XcodeGen | `apps/ios/project.yml` (bundleIdPrefix, app, tests), `apps/ios/project.screentime.yml` (3 extensions) |
| Entitlements (App Group) | `apps/ios/Entitlements/Ungoon.entitlements`, `ShieldConfiguration.entitlements`, `ShieldAction.entitlements`, `DeviceActivityMonitor.entitlements` |
| Swift | `apps/ios/Extensions/Shared/ShieldSharedState.swift` (`appGroupID`), `apps/ios/Packages/UngoonCore/Sources/UngoonCore/BuildInfo.swift` (`provisionalBundleIDPrefix`, rename it), `apps/ios/Packages/UngoonCore/Tests/UngoonCoreTests/BuildInfoTests.swift` |
| Backend | `backend/supabase/functions/_shared/apns.ts` (comment on `APNS_TOPIC`), `backend/supabase/functions/tests/apns_test.ts`, `backend/README.md` |
| Docs / scripts | `CLAUDE.md`, `apps/ios/README.md`, `apps/ios/Extensions/{ShieldConfiguration,ShieldAction,DeviceActivityMonitor}/README.md`, `docs/decisions/ADR-0001-screen-time-adapter-seam.md`, `scripts/bootstrap-mac.sh` |
| **Vault mirror (do not edit here)** | `docs/specs/03 Tech Architecture.md`, `04 PRD.md`, `05 User Flows.md`, `06 Wireframes.md`, `research/platform-facts.md` → change them in the vault (`05_Projects/Ungoon/`), then run `scripts/sync-specs.sh` |

Then:
1. Replace the IDs; drop every `PROVISIONAL` comment that is now final (NFR-13 says the switch should be one
   search-and-replace). If `ch.phish.ungoon` stays `ch.phish.ungoon`, only the comments change.
2. Change the `CLAUDE.md` line to `PHASE: 1 (Apple Developer account active 2026-12-03)`. The `repo-guard` hook
   and `scripts/verify.sh` keep `project.yml` free of Family Controls in every phase.
3. Run `scripts/verify.sh` on the NUC (UngoonCore tests, privacy allowlist check) and on the Mac.
4. Log the date and the final IDs in `docs/log/`.

## 10. Build: `project.screentime.yml`, DEVELOPMENT_TEAM, first device run

On the **Mac** (FamilyControls does not compile on Linux, PF-01 also: no Screen Time in the Simulator).

> **Since about 2026-12-10** the MacBook is broken. Device builds and signed exports run on GitHub Actions macOS runners (`.github/workflows/ci.yml`, Xcode 27.2; the team ID comes from the `APPLE_TEAM_ID` secret and is never committed). The steps below are how the first device run was done on the Mac.

1. **Team ID locally, not in git.** `project.yml` has `DEVELOPMENT_TEAM: ""` and a real team ID is never committed
   in it. Options (owner picks one, then document it in `apps/ios/README.md`):
   - XcodeGen expands environment variables: change the value to `DEVELOPMENT_TEAM: "${UNGOON_TEAM_ID}"` and run
     `UNGOON_TEAM_ID=<TEAMID> xcodegen generate --spec project.screentime.yml`; put the export in `~/.zshrc` on
     the Mac. Recommended: nothing team-specific is committed.
   - Or pick the team in Xcode → target → **Signing & Capabilities** (lost on every `xcodegen generate`).
   - Or `xcodebuild ... DEVELOPMENT_TEAM=<TEAMID>` on the command line.
2. iPhone: connect by cable, trust the Mac, enable **Settings → Privacy & Security → Developer Mode** (restart).
   Automatic signing registers the device (or add it at
   <https://developer.apple.com/account/resources/devices/list>). Note the iOS version: 26.5+ is needed for
   `.openParentalControlsApp` and token expiry tests (PF-09, PF-10).
3. Generate and build:
   ```bash
   cd ~/ungoon/apps/ios
   xcodegen generate --spec project.screentime.yml      # app + 3 extensions, UNGOON_FAMILY_CONTROLS on
   xcodebuild -project Ungoon.xcodeproj -scheme Ungoon -destination 'platform=iOS,name=<iPhone name>' build
   ```
   Then run from Xcode on the device. If signing fails with "Personal development teams … do not support the Family
   Controls (Development) capability", the paid team is not selected (PF-01).
4. **First run checks:** onboarding → Screen Time explanation → Apple's `.individual` prompt (Face ID / Touch ID,
   PF-04) → "approved"; pick a harmless app (e.g. a game) in the FamilyActivityPicker → apply Nudge → open the app
   from the Home Screen → the {{APP}} shield appears. If that works, the real adapter (`FamilyControlsScreenTimeAdapter`)
   and the ShieldConfiguration extension are alive.
5. Keep the Simulator path working: `xcodegen generate` (plain `project.yml`) must still build for the Simulator with
   the Fake adapter (NFR-6).

## 11. Test plan for the real shields (device, development signing)

Run each on a real device. Several bugs only appear **without a debugger** and in **Release** (PF-06, PF-18): for
those, build the Release configuration with development signing (Scheme → Run → Build Configuration: Release), then
stop Xcode and launch from the Home Screen. Record results in `docs/log/` (skill `screen-time-adapter`, "Testing":
real-adapter behaviour is an open item until verified on a device).

| ID | Test | Expected | Fact |
|---|---|---|---|
| RT-01 | Authorise `.individual`; deny once, then approve | Denial handled (F1); approval shows "Protected" only after TA-5 passes | PF-04, F1 |
| RT-02 | Apply each level (Nudge, Commit, Lockdown) to one module | Shield shows icon, title, subtitle, ≤ 2 buttons; typed reason / partner request happen **in the app** | PF-12 |
| RT-03 | Shield button "Talk to my partner" on iOS ≥ 26.5 and on < 26.5 (if a device exists) | 26.5+: `.openParentalControlsApp` opens {{APP}}; older: `.close`/`.defer` + local notification | PF-10 |
| RT-04 | **Token limit:** pick 50 apps → apply; pick 51 | 50 works; 51 is refused **by the adapter before writing**, with a user message; check whether >50 fails silently (read the property back) | PF-07 |
| RT-05 | **Cross-store cap:** 30 app tokens in store "social" + 30 in "gaming" | Record whether all 60 are shielded (is the cap global?). Until proven, the model assumes global | PF-07, PF-08 |
| RT-06 | Category tokens (Social, Games) instead of apps; 50 + 50 exceptions | Shielded; {{APP}} itself never shielded (`.all` exempts it) | PF-07, PF-11 |
| RT-07 | System apps (Phone, Settings, Messages, Safari app, Find My) in a selection | Not shielded; UI never promised it; record the list for this iOS version | PF-11 |
| RT-08 | Porn/Gambling web filter: `webContent.blockedByFilter = .auto(≤50 curated, except: …)` in Safari | Adult filter active + curated domains blocked; a 51st string domain is refused | PF-13 |
| RT-09 | **Revocation detection without debugger:** Settings → Screen Time → Apps With Screen Time Access → turn {{APP}} off; also Settings → Apps → {{APP}}. Relaunch from Home Screen | All shields gone immediately (PF-05); on launch/foreground `requestAuthorization(for: .individual)` + status read reports revoked → `authorization_revoked` tamper event queued with the original time (TA-1); state never sent as anything but state + timestamp | PF-05, PF-06 |
| RT-10 | Re-authorise after RT-09 | Tokens voided → modules show "Needs re-picking" → re-pick flow restores shields | PF-09, MO story (TA-5 "Needs re-picking") |
| RT-11 | **Self-check (TA-5):** clear a named store behind the app's back (debug build menu), relaunch | Mismatch found within 1 s → re-applied → "Protection repaired" + local count; only counts reach the heartbeat | TA-5, NFR-7 |
| RT-12 | DeviceActivity schedule start/end and allowance threshold, Release build, phone locked overnight | Callbacks may be late or missing: the app reconciles on foreground; "last callback seen" timestamps in the App Group; **no partner alert on a single miss** | PF-18 |
| RT-13 | Monitor extension memory | Stays well under ~6 MB (Xcode memory gauge / jetsam reports in Analytics Data); no networking in the extension | PF-17 |
| RT-14 | Token expiry on iOS 26.5+ | `TokenExpiryMessage` handled → `refresh`; unknown tokens get the generic shield, no crash | PF-09 |
| RT-15 | Delete the app (paired, local backend) | Heartbeats stop → TA-3 watchdog pushes "may have been removed" after the threshold (use 24 h for the test) | PF-04, TA-2, TA-3 |
| RT-16 | **Privacy capture (D7):** proxy all device traffic (e.g. mitmproxy on the Mac) through RT-01…RT-15 | No request body, header, push payload or log contains an app name, bundle ID, domain, category, token or selection; every column written is in `backend/privacy-allowlist.json` | D7, PR-1, PR-5 |
| RT-17 | Push end-to-end (sandbox): unlock request → partner approves | Push arrives with generic wording only; shield lifted for the set time, then restored | PR-5, F7, step 7 |
| RT-18 | **Apple sign-in removed on delete** (after step 8.2 and the `revoke-apple` deploy): Settings → Delete account → "Delete everything"; once tap Cancel on the Apple sheet, once turn on flight mode during the sheet, once go through | The Apple sheet appears over T2-DeleteConfirm. Cancel → back to T2-DeleteConfirm, nothing deleted. Flight mode → "Nothing was deleted yet". Through → account deleted; {{APP}} is gone from iPhone Settings → your name → Sign-In & Security → Sign in with Apple; the next sign-in shows Apple's first-time screen. Function logs show only `revoke_apple.done` with `kind`, no code or token | PR-4, guideline 5.1.1(v), step 8.2 |

Anything that contradicts a PF entry → update `research/platform-facts.md` in the vault (via `apple-researcher` /
`spec-keeper`) before changing code.

## 12. App Store Connect, TestFlight, privacy label, export compliance

Can be prepared on the day; uploading Screen Time builds to TestFlight needs **step 6 done on all 5 App IDs** (capability
enabled, profiles refreshed) (PF-02).

1. **App record:** <https://appstoreconnect.apple.com/apps> → **+** → New App → iOS, name **Loggout** (✅ owner 2026-12-16; must be
   unique on the store; if the record was created as "Ungoon", change it under App Information → Name), primary language English,
   Bundle ID `ch.phish.ungoon` (pick from the list; **permanent** after this), SKU `ungoon-ios`, User Access: Full.
2. **Internal testers = owner + friends:** internal testers must be **users of the App Store Connect team**
   (<https://appstoreconnect.apple.com/access/users> → invite each friend with a minimal role, e.g. "Customer
   Support"; up to 100), then TestFlight → Internal Testing → create group "Friends" → add them. Internal builds
   need **no Beta App Review**. External testers (public link) would need Beta App Review and a privacy policy URL.
   (General Apple process, not in platform-facts.)
3. **Export compliance:** the app uses only HTTPS / Apple's system crypto, which is exempt. ✅ `ITSAppUsesNonExemptEncryption: false` is in the app's `info.properties` in `project.yml`, so each upload skips the question.
4. **Privacy manifest:** ✅ `PrivacyInfo.xcprivacy` exists for the app (`App/Resources/`) and the extensions (`Extensions/Shared/`, `Extensions/SafariBlocker/`). Re-check it before the App Store submission (`app-review-auditor` / `privacy-reviewer` agents).
5. **App Privacy "nutrition label" — draft** (App Store Connect → app → **App Privacy**). Must match
   `backend/privacy-allowlist.json` and the privacy policy exactly (PR-6); **"used for tracking": No for every
   type**; no third-party SDKs (D7). Draft, to be re-checked against the allowlist on the day:

| Apple data type | Collected? | Linked to user | Purpose | Why (allowlist column) |
|---|---|---|---|---|
| Contact Info → Email Address | Yes (email sign-in) | Yes | App Functionality | Supabase Auth (email OTP / Sign in with Apple relay) |
| Contact Info → Name | Yes (display name the user types) | Yes | App Functionality | `profiles.display_name`, shown to the partner |
| Identifiers → User ID | Yes | Yes | App Functionality | `*.user_id` (account UUID) |
| Identifiers → Device ID | Yes (random per-install UUID, not a hardware ID) | Yes | App Functionality | `heartbeats.device_id`, `device_tokens.device_id` (TA-2); declared conservatively |
| Usage Data → Product Interaction / Other Usage Data | Yes: module **kind** + level + on/off, unlock/weaken requests, streak counts, heartbeat counts and timestamps | Yes | App Functionality | `module_states.*`, `heartbeats.*`, requests, outbox. **No app, site, domain or category identity** (D7) |
| Sensitive Info | Owner decision: a module kind like "Porn" or "Gambling" being enabled may count as sensitive; declaring it is the honest choice | Yes | App Functionality | `module_states.module_kind` |
| Browsing History, Search History | **No** | — | — | never leaves the device (D7, PF-13) |
| Location, Contacts, Photos, Health, Financial, Purchases, Audio | **No** | — | — | — |
| Diagnostics → Other Diagnostic Data | **Yes** (decided 2026-12-15: heartbeats send app version, shield expected/applied counts, web blocker state, auth status; matches `PrivacyInfo.xcprivacy`) | Yes | App Functionality | `heartbeats.app_version`, `shields_*_count`, `web_blocker_state`, `auth_status` |
| Diagnostics → Crash Data / Performance Data | **No** (Apple's own crash reports / MetricKit only, PR-3 proposed) | — | — | no third-party crash SDK |
| User Content → Other | Only if the SOS/unlock flow lets the user send free text (check PRD) | Yes | App Functionality | — |

6. **Privacy policy URL:** required for external TestFlight and the App Store (brief D2 "real privacy policy").
   The owner bought `loggout.de/.com/.store/.info` on 2026-12-10, but the app name is not decided yet, so the policy URL is still open (needs the name / domain) → internal-only TestFlight until the owner decides where the policy lives.
7. **Upload:** owner only. Run the GitHub Actions workflow `.github/workflows/ci.yml` manually with `upload` ticked (signs the archive with the App Store Connect key, checks the entitlements, uploads). Builds 3–5 were uploaded from the Mac with `xcodebuild -exportArchive`, because Organizer → Distribute App did nothing. Processing usually takes 5–30 min (general Apple process).

## 13. What still waits

| Item | Blocked until | Who / where | Fact |
|---|---|---|---|
| ~~TestFlight internal with Screen Time~~ | ✅ works since build 2 (step 6 done) | — | PF-02, PF-03 |
| App Store submission | Apple token revocation on account delete (function `revoke-apple` deployed 2026-12-13; no new key or secret: it reuses the APNs key; key `2M6C6FQQCG` has Sign in with Apple ticked (2026-12-15); left: build 9 with the app side, then RT-18), TestFlight Debug section removed from the store build, privacy label, privacy policy URL, listing + screenshots, pricing (D10) | owner + NUC | brief D4, NFR-12, guideline 5.1.1(v) |
| External TestFlight testers | Beta App Review (+ privacy policy URL) | later | general Apple process |

**Not blocked** (works on day 1 with development signing): device runs on registered iPhones, all of §11, push in
the APNs **sandbox**, Sign in with Apple in development builds (PF-01).

## 14. Rollback and plan B

**Plan B for the distribution wait is no longer needed** (entitlement granted account-wide 2026-12-03). If the
Distribution capability cannot be enabled on an App ID, or a profile will not pick it up:
1. **Keep testing with development signing** (Family Controls (Development) from step 4): registered devices only,
   friends' UDIDs can be added (100 iPhones per year), Organizer → Distribute App → **Debugging** (general Apple
   process, not in platform-facts).
2. **Escalate**: code-level support request with Team ID + the affected bundle IDs
   (<https://developer.apple.com/support/technical/>).

**If a step goes wrong:**
- **Wrong prefix in the repo:** the step 9 replacement is one commit → `git revert`. Nothing in the repo depends on
  the portal until a build is signed.
- **Wrong App ID registered:** an explicit App ID can be deleted in Identifiers as long as no App Store Connect app
  record uses it (general Apple process). Never create the App Store Connect record (step 12.1) before the prefix
  is final: after that the bundle ID is permanent.
- **Key leaked or committed:** revoke it in Keys immediately, create a new one, update the secrets, and treat the
  git history as compromised (rewrite before any push; the repo has no remote yet).
- **Device build broken after the switch:** `xcodegen generate` (plain `project.yml`) still gives the Simulator
  build with the Fake adapter; keep working there until the `project.screentime.yml` build is fixed.

---

## Appendix: justification drafts (historical, unused)

Written in Phase 0 for the per-bundle-ID request form. **Not needed:** on 2026-12-03 the request had no text field
and was approved account-wide (step 6). Kept for reference in case Apple ever asks for a justification.

### Draft justification text (per ID)

Keep it factual. Do not call the app "parental controls" (it uses `.individual` authorisation, NFR-12) and never
call it tamper-proof (PF-04, platform-facts §9 item 13).

**App (`ch.phish.ungoon`):**

> Ungoon is a self-control app for adults who want help limiting their own use of social media, games, gambling
> and pornography. The user authorises it for themself with FamilyControls `.individual` authorisation; there is no
> parent/child relationship and no device management. The user chooses apps, categories and websites with Apple's
> FamilyActivityPicker, and Ungoon shields them with ManagedSettings at a strictness level the user picks per
> category (a pause screen, a cooldown, or a hard lock), on a schedule enforced with DeviceActivity.
> The user can optionally pair with a trusted friend (an "accountability partner") who can approve a temporary
> unlock and is told if protection is switched off. Privacy is the core design rule: all Screen Time tokens and
> selections stay on the device. Our server never receives which apps, categories or websites are blocked or used,
> no browsing data and no screenshots; it only stores account, pairing, request and streak data as counts, levels,
> states and timestamps. The app uses only public APIs, has no ads or third-party analytics, and the user can
> revoke authorisation at any time in Settings.

**ShieldConfiguration (`ch.phish.ungoon.ShieldConfiguration`):**

> Shield Configuration extension of Ungoon (`ch.phish.ungoon`). It renders the shield the user sees when opening an app or
> website they chose to limit: a title, a short message and buttons matching the strictness level the user picked
> (pause, cooldown, or locked). It reads only the user's own settings from the app's App Group and makes no network
> requests. Same purpose and privacy model as the main app request.

**ShieldAction (`ch.phish.ungoon.ShieldAction`):**

> Shield Action extension of Ungoon (`ch.phish.ungoon`). It handles the shield's buttons: close the app, continue after a
> pause, or hand off to Ungoon to ask the user's accountability partner for a temporary unlock. It records the
> choice in the App Group for the main app; it makes no network requests and never records which app was shielded.

**DeviceActivityMonitor (`ch.phish.ungoon.DeviceActivityMonitor`):**

> Device Activity Monitor extension of Ungoon (`ch.phish.ungoon`). It applies and removes the user's shields at the start
> and end of schedules the user set, and when a daily time allowance the user chose is used up. It writes only
> counters and timestamps to the App Group and makes no network requests.

**DeviceActivityReport (`ch.phish.ungoon.DeviceActivityReport`):**

> Device Activity Report extension of Ungoon (`ch.phish.ungoon`). It shows the user their own usage of the categories they
> chose to limit, inside the app only. The data stays in the system's report sandbox and is never sent anywhere.

---

**Related:** `CLAUDE.md` (Phase rules) · `apps/ios/README.md` (two specs) · `docs/decisions/ADR-0001-screen-time-adapter-seam.md` ·
`backend/README.md` (Push, Auth) · vault `05_Projects/Ungoon/research/platform-facts.md` (PF-01 … PF-18) ·
`03 Tech Architecture.md` §3 (bundle IDs), §8.1 (Auth), §12 (hosting) · `04 PRD.md` TA-1 … TA-5, PR-1 … PR-6, NFR-6, NFR-10, NFR-12, NFR-13.
