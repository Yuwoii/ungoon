# Mac hand-off — build 6: real partner connection (Round 1 Step 2D), 2026-12-10

> **Finished — kept for history (archived 2026-12-13).** Do not run this hand-off again. All its work is merged into `main`. The MacBook is broken since about 2026-12-10; iOS builds run on GitHub Actions (`.github/workflows/ci.yml`). Current state: `README.md`, `CLAUDE.md` and vault `07 Improvement Round 1`.

> **HOST GUARD: this file is for the MAC only.** First run `uname`. If it does not print `Darwin`, stop and tell
> the owner "this is the Mac hand-off, I am not on the Mac". The NUC already wrote and tested all code; the Mac only
> builds, fixes compile errors the Linux check cannot see, tests, archives and logs.

Branch: **`nuc/build6`** (also merged into `round1`). It contains the Mac's build 5 branch
(`mac/2026-12-09-build5`, ca2af0f) merged in, so build 5's issue 11 and review fixes are included.
Plan and design: `docs/archive/PLAN-BUILD6-NUC.md`.

## What is already done (NUC, 2026-12-10)
| Part | State |
|---|---|
| Backend: migrations `20261210000100` (delete/export account, device-token RPCs, `claim_device`), `20261210000200` (invite lookup, withdraw, 30-day hard-moment count); `pairing` lookup | **deployed to the hosted project**; pgTAP 618, Deno 57 |
| Apple provider in Supabase (native only, Client ID `ch.phish.ungoon`, no secret) | on (owner) |
| App ID `ch.phish.ungoon`: Sign In with Apple + Push Notifications | ticked (owner) |
| `LivePartnerService` + `PartnerTransport` seam, `SupabasePartnerTransport`, `AppleSignInCoordinator`, `UNGOON_LIVE_BACKEND` switch | written; pure parts tested on Linux |
| Push registration (`Services/Live/PushRegistration.swift`, `PushTokenStore`, `PushRoute`, `AppModel+Push`) | written; pure parts tested |
| S8 / S9 unlock screens, live X1 ask cards, M1 request banner, M7 ask, P6/P7 wording, SIWA system button, email hidden in live | written; stores tested, views **never compiled** |
| Strings: 431 push keys + 79 UI strings, en + de; `scripts/check-push-keys.sh` | done |
| `project.screentime.yml`: supabase-swift **exact 2.55.8** (app only), flag `UNGOON_LIVE_BACKEND`, Info.plist `UngoonSupabaseURL` / `UngoonSupabaseAnonKey` (publishable key, public by design), entitlements `com.apple.developer.applesignin` + `aps-environment`; build number **6** in both specs | done |
| Linux gate | UngoonCore 542, app type-check + AppTests 785, `verify.sh` exit 0 |

**Never compiled anywhere yet** (Linux skips SwiftUI / UIKit / AuthenticationServices / Supabase files):
`SupabasePartnerTransport.swift`, `AppleSignInCoordinator.swift`, `PushRegistration.swift`, `P2P3P4Views.swift`,
`Features/Unlock/*View.swift`, `M1HomeView.swift`, `GetHelpView.swift`, `P5P6P7P8Views.swift`, previews.
The supabase-swift v2 calls were taken from source, not compiled: `KeychainLocalStorage(service:accessGroup:)`,
`SupabaseClientOptions.AuthOptions(storage:emitLocalSessionAsInitialSession:)`, `auth.session.user.id` /
`auth.currentSession`, `signInWithIdToken(credentials: OpenIDConnectCredentials(provider: .apple, idToken:nonce:))`,
`signOut(scope: .local)`. Also check: `ASAuthorizationControllerDelegate` and `UNUserNotificationCenterDelegate`
conformances under MainActor-default isolation (may need `@preconcurrency`), `extension UserDefaults: PushTokenDefaults`.

## Steps
1. `uname` → `Darwin`, else stop.
2. `git fetch origin && git switch -c mac/2026-12-10-build6 origin/nuc/build6`.
3. `cd apps/ios && xcodegen generate` (Simulator spec) → `xcodebuild … -scheme Ungoon -destination 'platform=iOS Simulator,name=iPhone 17' test`.
   The Simulator build has **no** live backend (no flag, no package) and must stay on the fake partner service.
4. `xcodegen generate --spec project.screentime.yml` (team ID passed at generate/build time, never committed) and
   build the device scheme. Xcode resolves the Supabase package (first time needs network).
5. Fix compile errors in the never-compiled files. Keep fixes minimal; do not change behaviour or the request
   contract (`api/openapi.yaml`). Log each fix (file, what, why) in the session log. Re-run step 3 after fixes.
6. Check the built app's Info.plist has `UngoonSupabaseURL` + `UngoonSupabaseAnonKey`, and the entitlements of the
   archive have `com.apple.developer.applesignin` and `aps-environment` = `production` (distribution signing).
   The four Screen Time extensions and SafariBlocker must have **no** push and **no** Sign in with Apple.
7. On the owner's phone (development build), one walk: Settings › Partner › Add a partner → **Continue with
   Apple** → name → an invite code appears. Cancel the Apple sheet once: it must go back without an error.
   Tell the owner, who tells the NUC; the NUC checks the `profiles` row exists.
8. Archive build 6 with the "Ungoon TestFlight" scheme (`CFBundleVersion` 6). The owner uploads it.
9. Write `docs/log/2026-12-10-mac-build6.md` (what compiled, every fix, test counts, the walk, open questions),
   commit with `git -c user.name=phish -c user.email=lachs.beschte@gmail.com commit` + trailer
   `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`, push `mac/2026-12-10-build6`. Never `--force`.

## Rules
- Never add entitlements, a team ID, the Supabase package or `UNGOON_LIVE_BACKEND` to `project.yml`.
- Never put a `sb_secret_…` or service-role key anywhere; the app refuses them at launch.
- No deploys from the Mac. Backend questions go into the log for the NUC.

## Known gaps (not for this build)
- Apple token revocation on "Delete account" (App Store 5.1.1(v)): needs the SIWA key + a `revoke-apple` function
  before App Store submission.
- App Store privacy label must match `PrivacyInfo.xcprivacy` (Name, User ID, Device ID, Other usage data, Other
  diagnostic data; linked, no tracking). Owner question: declare Health / Sensitive info for the module kinds?
- No Approve / Deny buttons on the notification itself (tap opens the app).
