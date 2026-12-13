# Build 6 plan: real partner connection (Round 1 Step 2D)

> **Finished — kept for history (archived 2026-12-13).** Do not run this hand-off again. All its work is merged into `main`. The MacBook is broken since about 2026-12-10; iOS builds run on GitHub Actions (`.github/workflows/ci.yml`). Current state: `README.md`, `CLAUDE.md` and vault `07 Improvement Round 1`.

> **HOST GUARD: this file is for the NUC orchestrator.** The Mac does NOT run it. The Mac gets one separate prompt
> (section 3, "PASTE INTO THE MAC"), written only after the NUC work is committed and pushed.

Written 2026-12-10. Owner decisions the same day: the NUC writes all code (app and backend). The Mac only builds,
tests and archives. The owner has a friend's phone for the two-phone test. The hosted migrations are deployed:
`20261205000100`, `20261209000100` and `20261209000200`, up to date. The Edge Functions are not redeployed yet:
the CLI needs `supabase login` (owner) or `SUPABASE_ACCESS_TOKEN`.

Spec sources:
- `07 Improvement Round 1.md` Step 2D, plus Step 2 checks 8 and 9.
- `03 Tech Architecture.md` §8.1 Auth and §8.3 Push token handling.
- `05 User Flows.md` S8 and S9 (FL-05).
- `04 PRD.md` UR-1…UR-5, PA-1…PA-6, PR-4, PR-5 and ON-4, ON-5, ON-7.
- `api/openapi.yaml`, the source of truth for every call.

**Goal.** The TestFlight (Screen Time) build uses a live partner service instead of `FakePartnerService`. That
covers pairing, the partner screens, pushes, the 36 h alert, and unlock requests (S8 and S9) between two real
phones. The Simulator build (`project.yml`) stays on the fake: it has no entitlements, so no Sign in with Apple
and no push.

---

## 1. Owner actions (before the Mac build)

1. **Supabase: let the CLI deploy functions.** On the NUC, type `! supabase login` in the Claude prompt and follow
   the browser link. Alternatively, create a personal access token (Dashboard → Account → Access Tokens) and store
   it, never pasted into chat. The NUC then redeploys all 7 functions. This was already approved: it is part of
   the 2026-12-10 deploy.
2. **Supabase: switch on Apple sign-in (native only).**
   - Go to supabase.com/dashboard → project **ungoon** → Authentication → Sign In / Providers → **Apple**.
   - Turn on **Enable Sign in with Apple**.
   - **Client IDs**: `ch.phish.ungoon`.
   - Leave **Secret Key (for OAuth)** empty, and leave the Services ID out.
   - Save.

   Native `signInWithIdToken` accepts any listed client ID as the token audience, so it needs no secret and no
   6-monthly key rotation (Supabase docs, auth-apple; verified 2026-12-10).
3. **Supabase: email sign-in.** Leave it as it is. Build 6 is Sign in with Apple only (see risk 2).
4. **Apple portal: check only, nothing new.**
   - Go to Certificates, IDs & Profiles → Identifiers → `ch.phish.ungoon`.
   - Confirm that **Sign In with Apple** (Enable as a primary App ID) and **Push Notifications** are ticked.
     `APPLE-ACCOUNT-DAY.md` steps 4 and 7 say they are.
   - If either one is missing, tick it and Save. Xcode's automatic signing then refreshes the profile.
5. **SIWA key: not needed for build 6.** See risk 1.
6. **Friend:** install TestFlight on their iPhone and accept the build 6 invite. Internal tester if they are in the
   team, otherwise external, which needs Apple's beta review once.

## 2. NUC work packages

Rules for every package:
- Subagents never commit.
- Use general-purpose agents told to read `~/ungoon/.claude/agents/<role>.md`.
- Never touch `docs/specs/`.
- `project.yml` gets no entitlement, team ID or extension.
- The privacy hooks stay on.
- The gate for every package is `scripts/verify.sh` exit 0, run with `supabase stop` afterwards and
  `ss -tlnp | grep 543` empty.

### Design decision (orchestrator, owner may overturn): a transport seam, so it stays testable on Linux
`supabase-swift` targets Apple platforms, and the app type-check on Linux cannot link it. Split the live service
in two:
- **`LivePartnerService: PartnerService`** (`App/Sources/Services/Live/LivePartnerService.swift`):
  - pure Foundation plus UngoonCore;
  - maps every protocol method to an OpenAPI operation;
  - decodes the responses into `PartnerModels`;
  - maps HTTP codes and error bodies to `PartnerError`: `offline`, `rateLimited(retryAt:)`, `invalidCode`,
    `ownInvite`, `alreadyPaired`, `partnerCap`, `requestClosed`, `notSignedIn`, `notFound`, `server`;
  - owns no network code.
- **`protocol PartnerTransport: Sendable`** (`Services/Live/PartnerTransport.swift`) has five calls:
  - `invoke(function:body:) async throws -> (Int, Data)`
  - `rpc(_:params:) async throws -> (Int, Data)`
  - `rest(_ method:, path:, query:, body:) async throws -> (Int, Data)`
  - `session() async -> TransportSession?`
  - `signInWithApple(idToken:nonce:) async throws -> TransportSession`, plus `signOut()`
- **`SupabasePartnerTransport`** (`Services/Live/SupabasePartnerTransport.swift`): `import Supabase`. It has no
  logic and only forwards the five calls.
  - Session storage is the library's Keychain storage. The access group is app-only, so the extensions never see
    it (§8.1).
- **Linux check:** add `import Supabase` and `import AuthenticationServices` to the exclude grep in
  `scripts/app-typecheck-linux.sh`. `LivePartnerService` is then type-checked and tested on Linux against a
  `FakePartnerTransport` that plays recorded JSON from `api/openapi.yaml` examples.
- **Library version:** pin `supabase-swift` **exact `2.55.8`**, the newest stable release (2026-11-24). v3 is
  `3.0.0-alpha.4`, so it is not used.
  - v2 API: `auth.signInWithIdToken(credentials: OpenIDConnectCredentials(provider: .apple, idToken:, nonce:))`,
    `functions.invoke`, `rpc`, `from(...)`.
  - The Mac confirms the exact v2 signatures on the first compile, and the NUC fixes any mismatch.
- **Choosing live or fake:**
  - `AppEnvironment.live()` picks `LivePartnerService(SupabasePartnerTransport(...))` when the build flag
    `UNGOON_LIVE_BACKEND` is set.
  - Only `project.screentime.yml` sets that flag, next to `UNGOON_FAMILY_CONTROLS`.
  - In live mode, `fakePartner` is `nil`, so the T1 fake-debug section disappears.
- **Config:** the project URL and anon key go in Info.plist keys (`UngoonSupabaseURL`, `UngoonSupabaseAnonKey`)
  from `project.screentime.yml`. The anon key is public by design, and RLS is the protection. No service-role key
  ever goes in the app.

### WP-A Backend: deletion, export and the 2D pgTAP gaps (backend-engineer, parallel-safe)
**Files:**
- new migration `20261210000100_account_rpcs.sql`
- `tests/60_account_and_pairing.test.sql`
- `backend/privacy-allowlist.json` (only if a column changes; none expected)
- `api/openapi.yaml`

**Work:**
- `delete_my_account()`, security definer, caller only:
  - ends active pairings through the same path as `end_partnership`, so the partner gets the `partner_unpaired`
    notice and push ("{name} left");
  - deletes `auth.users` for `auth.uid()` (cascade);
  - returns 204.
- `export_my_data()`: JSON of every row the server holds about the caller (PR-4), with tokens excluded.
- **Missing PR-4 piece:** no deletion or export RPC exists in the migrations today. The app's T2 "Delete account"
  and "Export" would fail live without them.

**pgTAP:**
- A user with no modules can pair and read `partner_overview` (Step 2D scope line).
- `delete_my_account` removes every row of the caller and writes the partner notice.
- Another user cannot call it for someone else, and `anon` has no execute.
- The export contains no `apns_token`.

**Accept:** `supabase test db` green, OpenAPI lint green, privacy-reviewer PASS.

### WP-B Live service, transport and auth (swift-core-engineer role, app target; parallel-safe with A, C, D)
**Files:**
- `Services/Live/{LivePartnerService,PartnerTransport,SupabasePartnerTransport,AppleSignInCoordinator}.swift`
- `Environment/AppEnvironment.swift`
- `AppTests/LivePartnerServiceTests.swift` plus JSON fixtures

**Auth:**
- `AppleSignInCoordinator` (`import AuthenticationServices`, Mac only) creates a fresh nonce for each attempt:
  32 random bytes, with the SHA-256 hex sent to Apple and the raw value sent to Supabase.
- It returns the ID token to the service.
- On first sign-in, the account display name comes from P2. Apple's `fullName` is only a prefill.

**Profile:**
- After the account is created, create or patch `profiles` with `display_name` and `discreet_notifications`
  (ON-5, PR-5).
- Re-patch `discreet_notifications` once per launch while signed in (§8.3).

**Pairing and partner:**
- `pairing` function actions: create, cancel, lookup, accept, unpair.
- RPCs: `partner_overview`, `partner_modules`, `partner_tamper_events`, `unlock_request_counts`,
  `list_partner_notices`, `dismiss_partner_notice`.
- `unlock-request`, `unlock-respond`, `sos`, `heartbeat` (with `web_blocker_state`) and `tamper-report` go exactly
  as in `api/openapi.yaml`.

**Tests:**
- one test per protocol method against `FakePartnerTransport`: request shape and decode;
- error mapping for every documented status;
- `OutboundPayloadPrivacyTests` extended: no live request body contains a module target, token, domain or free
  text beyond the fields the contract allows.

**Accept:** Linux type-check and AppTests green, privacy-guard hook clean.

### WP-C Push: token registration and receiving (ios-engineer role, writes on NUC, Mac compiles; parallel-safe)
**Files:**
- `Services/Live/PushRegistration.swift` (UIKit `UIApplication.registerForRemoteNotifications`, AppDelegate
  adaptor)
- `PushTokenStore` (pure)
- the AppModel hook

**Token:**
- After the just-in-time permission (ON-7) and only when signed in, upsert `device_tokens`:
  - `device_id` = a stable install UUID in UserDefaults;
  - the token as lowercase hex;
  - `apns_env` = `sandbox` in DEBUG, else `production`. TestFlight uses production APNs.
- Delete the token on sign-out and unpair-to-none.

**Receiving:** a push tap routes by `type`/`request_id`:
- partner's unlock request → P6 answer;
- `unlock_approved` / `denied` → S9;
- tamper kinds → P7.

**Accept:** pure-store tests (hex format, env choice, delete on sign-out). Push delivery itself is device-only.

### WP-D S8 and S9 screens; X1 Lockdown card goes live (ios-engineer role; parallel-safe with B via the protocol)
**Files:**
- `Features/Unlock/{UnlockRequestView,UnlockRequestStore,UnlockStatusView,UnlockStatusStore}.swift`
- X1 card in `Features/Help/GetHelpStore.swift`

**S8:**
- duration 5 / 15 / 30 / 60, default 15;
- preset reasons Work / Talking to someone / Other;
- states: Compose, Sending, LimitReached (6 per rolling 24 h or a 10-min gap, with the next allowed time from the
  server's `retryAt`), Offline (offers Get help), Error.

**S9:**
- Waiting, Approved (applying), Active ("Gaming open until 14:17"), Ended, Denied, NoAnswer (30 min),
  ApprovalStale (not applied within 10 min);
- applying goes through `ScreenTimeAdapter` only, never ManagedSettings directly.

**Elsewhere:**
- X1-Shield-Lockdown-Paired card enabled.
- The "Ask partner" card is also added to the Nudge cap / Commit "allowance used" cards (FL table row 8).
- `S3-RequestPending` subtitle "Request sent at 14:02" through `ShieldSubtitleWriter`.

**Tests:** store tests for every state (including limit and stale), a `#Preview` per state, previews snapshot
list updated.

### WP-E Strings (any role; after B, C and D for their new keys)
Push loc-keys must exist in `Localizable.xcstrings`, English and German, or the lock screen shows the raw key.
Today only `push.web_blocker_off` is in the catalog.

**Keys:**
- Generate the full matrix from `backend/supabase/functions/_shared/push.ts`:
  - `push.partner_paired`, `partner_unpaired`, `heartbeat_missing`, `auth_revoked`, `back_online`,
    `protection_restored`, `threshold_raised` (dormant);
  - `push.sos.<kind|discreet|none>` and `push.sos.title`;
  - `push.unlock_requested|approved|denied|expired.<kind|discreet>`;
  - `push.module_weakened|weakening_started|weakening_cancelled.<kind|discreet>.<change>`.
- Add a script, `scripts/check-push-keys.sh`, that lists the keys `push.ts` can produce, diffs them against the
  catalog, and joins `verify.sh`.

**Wording rule:** name plus state only. No app or site names (D7). Discreet variants carry no module kind.

### WP-F Review (privacy-reviewer and app-review-auditor, read-only, after A to E)
**Privacy-reviewer:** every new request body and response, the push payload and the Keychain scope, against
brief D7.

**App-review-auditor:**
- Sign in with Apple button style;
- account deletion reachable in-app (guideline 5.1.1(v));
- the "Delete account" copy matches what the server does.

Fix rounds before the Mac prompt.

### Order
1. A, B, C and D in parallel. D codes against the `PartnerService` protocol only.
2. Then E.
3. Then F.
4. Then the orchestrator:
   - redeploys the backend: migration `20261210000100` plus all 7 functions;
   - runs `verify.sh`;
   - commits;
   - pushes `round1` and `nuc/build6`;
   - writes the Mac prompt.

## 3. Mac prompt outline (the final text goes to the owner labelled "PASTE INTO THE MAC")
1. `uname` must say Darwin, otherwise stop.
2. `git fetch && git switch -c mac/2026-12-1x-build6 origin/nuc/build6`.
3. **`project.screentime.yml`:**
   - SPM package `supabase-swift` exact `2.55.8`, product `Supabase`, app target only;
   - flag `UNGOON_LIVE_BACKEND`;
   - Info.plist keys `UngoonSupabaseURL` and `UngoonSupabaseAnonKey` (values from the NUC prompt, public anon
     key);
   - entitlement properties `com.apple.developer.applesignin: [Default]` and
     `aps-environment: development`. Xcode sets production for distribution.
4. **`project.yml`:**
   - add the same SPM package only if a shared file imports it;
   - preferred: no change, since live files sit behind `#if UNGOON_LIVE_BACKEND`;
   - no entitlements, as the repo-guard requires.
5. Build number `6` in both specs (`CURRENT_PROJECT_VERSION`).
6. `xcodegen generate` for both specs.
7. Simulator `xcodebuild test` (fake backend).
8. Device-spec build.
9. Fix compile errors in `SupabasePartnerTransport` / `AppleSignInCoordinator` / `PushRegistration` (v2 API
   signatures) and log each fix.
10. Walk: Sign in with Apple on one device signs in and creates a `profiles` row (the NUC checks this through
    SQL).
11. Archive build 6. The owner uploads it.
12. `docs/log/2026-12-1x-mac-build6.md`, pushed.

## 4. Two-phone checklist (owner and friend, build 6 TestFlight)
1. **Phone A (owner):** Partner tab › "Invite a partner" (or Settings › Account › "Sign in to pair", which continues to the invite from build 8) → Sign in with Apple → name → invite code shown.
2. **Phone B (friend):** fresh install → "Supporting a friend? Enter a code" → paste → Sign in with Apple →
   confirm.
   - B never sees a Screen Time question.
   - B's Home shows A.
3. A gets the push "{B} is now your partner". Allow notifications on both phones when asked.
4. On B, A's page shows "Last check-in …", the 36 h line, and A's modules with their levels. Nothing can be
   changed there.
5. On A, set Gambling to Lockdown, open a gambling app, then Get help → "Ask {B} to open it" → 15 min, "Work" →
   send.
   - B gets a push.
   - B taps it and sees the request.
   - B approves.
   - A's app opens for 15 min, with S9 showing "open until …", then it is shielded again.
6. Repeat step 5, this time B denies. A sees "Denied".
7. Send a hard moment from A's Get help. B gets "Hard moment" with A's name.
8. **36 h check:** A keeps a module on and goes into Airplane mode. The NUC moves A's last check-in to 37 h ago on
   the server (service role) and runs the watchdog. B gets "A's phone hasn't checked in". A turns Airplane mode
   off and opens Ungoon, and B gets "back online".
9. **Safari off:** on A, switch Ungoon's Safari extension off in Settings. B gets the web-blocker alert. Switching
   it back on gives B "protection restored".
10. **End:** A unpairs. B gets "{A} ended the pairing" and B's Home empties.
11. Delete account on B: the server rows go, and A gets "{B} left Ungoon". Run this only at the very end.

## 5. Risks and open questions (each with a recommendation)
1. **Apple token revocation on "Delete account"** (PR-4, App Store guideline 5.1.1(v)).
   - What it needs: the SIWA key and a client-secret JWT, called from an Edge Function to Apple's `/auth/revoke`.
   - TestFlight does not require it.
   - **Recommendation:** build 6 deletes server data only. Revocation is its own item before App Store
     submission. The owner then makes the SIWA key (`APPLE-ACCOUNT-DAY.md` step 8.2) and the NUC adds a
     `revoke-apple` function. Log it as a known gap in the build notes.
2. **Email sign-in.**
   - Supabase's built-in mailer is rate-limited (a few mails per hour) and meant for testing only.
   - Magic links need a domain Ungoon doesn't own.
   - **Recommendation:** in the live build, hide the email option and use Sign in with Apple only. Revisit
     together with Android, which can't do Sign in with Apple natively.
3. **Hosted database hygiene during the test.** Two real accounts plus the 37 h back-dating snippet touch
   production.
   - **Recommendation:** the back-date snippet runs only against the two named test accounts, through the
     service role from the NUC and with the owner's go. The owner may delete both accounts afterwards. No seed
     data is ever pushed: `db push` never includes the seed.
