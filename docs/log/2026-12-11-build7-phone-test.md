# Build 7 phone test: NUC log (2026-12-11)

Hand-off: `docs/archive/NUC-HANDOFF-BUILD7-PHONE-TEST.md`. Host guard OK (`adguard-srv`).

## Step 2: hosted DB check (read-only)
Read-only path without `supabase login`: `supabase db query --remote --read-only` with `SUPABASE_ACCESS_TOKEN`
loaded from `~/ungoon/.env` (not printed). The CLI refuses non-`--read-only` statements in agent mode without `--yes`.
Only counts and timestamps were printed:

| Table | Rows | Latest (UTC) |
|---|---|---|
| `auth.users` | 1 | created 22:46:47, last sign-in 22:46:47 |
| `public.profiles` | 1 | 22:46:50 |
| `public.partnerships` | 0 | — |
| `public.device_tokens` | 0 | — |
| `public.heartbeats` | 0 | — |

Result: **Sign in with Apple on build 7 works** (fixes build 6) and the profile is created. There is no invite
(partnership) row yet, so either the owner had not reached "invite code shown" by 22:47 UTC or creating the invite
failed. Waiting for the owner.

## Update 2026-12-12: no-invite cause found, pairing works

- Hosted logs (read-only): build 7 never called `POST /functions/v1/pairing` in either sign-in session; no server errors. All 7 edge functions ACTIVE v5 (match repo), all 12 migrations applied.
- Cause: Settings › Account › "Sign in to pair" (`SettingsViews.swift:288`) closes after the name and never opens P3. The Partner tab path (P1 → "Invite a partner" → P3) works: the owner got a code.
- Second device (separate Apple Account) accepted the code. DB counts: partnerships 1 active (accepted, not mutual) + 1 ended (earlier invite); device_tokens 2; heartbeats 1; notification_outbox 1; partner_notices 0.
- Build 8 candidates: (1) Account sign-in continues to "Invite a partner"; (2) P3 shows a real error instead of always "You're offline" (`P2P3P4Views.swift:228`).

## Two-device run 2026-12-12 (~19:28–19:48 UTC), owner report + read-only DB
| Step | Result | Server evidence |
|---|---|---|
| 3 paired push | PASS | outbox partner_paired sent |
| 4 partner sees modules / last check-in / 36 h | **FAIL**: nothing shown | `module_states` 0 rows ever; requester heartbeat says 2 Lockdown enabled |
| 5 unlock approve | PASS, but the open request screen updates 10–15 s after the push | unlock_requests social approved 19:32:01→19:32:14 |
| 6 deny | not run: a second request (gambling) within ~10 min was refused | no second unlock_requests row |
| module edit push | partner pushed "weakened" when owner *added* an app | tamper_events module_weakened ×3 |
| 9 Safari extension off | not possible: toggle greyed out | — |
| 10 unpair | warning shown, unpair done | partner_unpaired + notice |
| reinstall | partner warned protection off | tamper_events auth_revoked |
Investigation running (3 read-only subagents).

## Diagnosis (3 read-only subagents, 2026-12-12)
- **Partner page empty (confirmed):** no iOS code writes `module_states` (contract `upsertModuleStates` exists, no client call). Edge logs 19:20–19:50: 421 requests, 0 to module_states. 36 h line hidden because `hasEnabledModules` is false. Column-limited grants (rls.sql:86-87) would block a PostgREST upsert → needs a definer RPC. Same gap for `streak_counts`. Suspected: decode risk on 4-digit fractional timestamps.
- **False "weakened" on adding apps (confirmed):** `AppModel.commit` re-classifies without `targetsRemoved` → `remove_targets` (DB rows confirm all 3).
- **Request screen lag (confirmed):** 20 s poll; foreground push not used to refresh.
- **10 min between requests across modules:** UR-4 as specced (marked proposed; owner to confirm).
- **Safari toggle greyed:** iOS locks extension toggles while a web-content filter is active; spec 09 wrong (vault fix). Step 9 alternate test noted.
- **Unpair warning / reinstall alert:** as specced (PA-5, TA-1). Wireframe sentence on P8-Lockdown missing (minor).
- **Shield second button blank on SE:** label fixed white (issue 11) but iOS draws the pill light on that device → make it appearance-dependent.

## Build 8 (2026-12-12)
- Commits 4caf1f1 + follow-up on nuc/build6; build number 8 in both specs.
- Linux: app typecheck 803 tests, UngoonCore 575, pgTAP 709, deno 60, verify.sh done. Privacy review PASS (minor notes only).
- GitHub Mac: ios-macos green (run 49026299438, ~6 min), ios-sign-check green (run 49026915488, ~5 min). Budget ≈ 70/100.
- Owner-approved deploy: migration 20261212000100_build8.sql pushed; all 7 edge functions redeployed; 5 new RPCs present, pairing answers 401 unauthenticated.
- Next: owner uploads build 8 (Run workflow → nuc/build6 → upload only), re-run checklist steps 4–11 + PA-7 partner-back + P9 Requests; check shield button on SE (light mode).
