# backend — Supabase (hosted project `ungoon` + local CLI stack for development)

Postgres + row-level security, Auth, Realtime and Deno Edge Functions for {{APP}} (brief D8, ADR-0002).
**Hosted project (since 2026-12-04):** `ungoon`, ref `hwgtpnseprzbciujfzaw`, eu-west-1, linked from this folder.
Deployed: migrations 0100–0400 (`db push --remote`), all 7 functions, Vault `ungoon_functions_url` set, cron
`ungoon-tamper-watchdog` active (manual invoke returned 200). Anonymous REST access to every table → 401; RLS forced on
13/13 public tables at that time. **2026-12-04 deploy:** `20261204000100` (retire `unpair_with_lockdown`), `20261204000200`
(`partner_notices`, 14th table) and `20261204000300` (`end_partnership` writes the notice) applied, functions redeployed. Develop on the local stack; deploy only on the owner's request. The pgTAP suite depends on
`seed.sql` users and must run locally, never against the hosted DB.
**2026-12-10 deploys (owner-approved):** `20261205000100`, `20261209000100`, `20261209000200` (build 5) and
`20261210000100` (account RPCs, device-token RPCs, `claim_device`, direct `device_tokens` writes revoked),
`20261210000200` (invite lookup, `withdraw_request`, `sos_count_30d`) applied; all 7 functions redeployed (v5+).
Apple provider on (native only, Client ID `ch.phish.ungoon`, no secret). Local gate before deploy: pgTAP 618,
Deno 57. Not yet proven on the hosted project: `delete_my_account` deleting from `auth.users` (two-phone test step 11).
**2026-12-12 deploy (owner-approved, build 8):** `20261212000100` (module-state upload RPC `publish_module_states`, partner-back request, unlock-request gap rule) applied; all 7 functions redeployed. Local gate before deploy: pgTAP 709, Deno 60.
**2026-12-15 deploy (owner-approved, build 9):** `20261213000100_streak_upload.sql` (`publish_streak_counts`, `end_partnership` deletes the requester's streak rows) applied via `db push`; no functions redeployed. Local gate before deploy: pgTAP 760, Deno 82; GitHub Mac run 49509002854 green (871 app tests).
**2026-12-13 deploy (owner-approved):** `revoke-apple` v1 only (PR #13, merge `20de4ba`); ACTIVE, `verify_jwt` on, no-token call gets 401. The other 7 functions were not redeployed (stay v6; the `_shared` changes are additive only). Local gate before deploy: Deno 82, pgTAP 709.
**2026-12-15 deploy (owner-approved, Squads, from `nuc/build10` `766369d`):** `20261214000100`, `20261214000200`, `20261214000300` and `20261215000100` applied via `db push`; new function `squad` v1 (`verify_jwt` on, no-token call gets 401); `pairing`, `tamper-watchdog`, `tamper-report`, `heartbeat`, `sos`, `unlock-request`, `unlock-respond` redeployed (v7); `revoke-apple` not touched (v1). Checked read-only afterwards: RLS on for all squad tables and `user_blocks`, no squad RPC executable by `anon`, cron `ungoon-squad-digest` and `ungoon-squads-retention` active. Local gate before deploy: pgTAP 947, Deno 96; GitHub Mac run 49556991403 green (962 app tests).
**2026-12-15 deploy, second (owner-approved, partner consent PA-8, from `nuc/build10` `5b4c036`):** `20261215000200` applied via `db push`, then all nine functions redeployed (`squad` and `revoke-apple` v2, the other seven v8). Checked read-only afterwards: every profile `overall` (also the default), `partner_requests`, `my_partner_sharing` and `shows_kinds` not executable by `anon`, no-token calls get 401, RLS on for all public tables, watchdog run 23:45 UTC returned 200. Local gate before deploy: pgTAP 992, Deno 99; GitHub Mac runs 49673824344 (1012 app tests) and 49674774570 (signed export) green.
**2026-12-16 deploy (owner-approved, App Review check, from `nuc/build10` `e1c1621`):** `20261216000100_review_fixes.sql` applied via `db push`; no functions redeployed (none changed). Before: no module states and no old ended pairings, so the clean-up deleted nothing. Checked read-only afterwards: both name triggers and the cron `ungoon-partnerships-retention` exist, `end_partnership` still not executable by `anon`. Local gate before deploy: pgTAP 1036; 976 app tests on Linux.
The CLI uses `SUPABASE_ACCESS_TOKEN` from `~/ungoon/.env` (never print it).

Contract: [`../api/openapi.yaml`](../api/openapi.yaml). PRD story IDs (PA-*, UR-*, TA-*, ST-*, PR-*) are in the
SQL and TypeScript comments.

## Run it (NUC)

Tools (installed 2026-12-03, no sudo): Supabase CLI **3.5.0** and Deno **2.9.8** in `~/.local/bin`
(GitHub release binaries, SHA-256 checked). Docker must be running.

```bash
cd ~/ungoon/backend
supabase start            # first run pulls images; config: supabase/config.jsonc
supabase db reset         # migrations + seed.sql (3 test users)
supabase test db          # pgTAP: supabase/tests/*.test.sql
(cd supabase/functions && deno test --allow-env --allow-read)   # Edge Function unit tests
supabase stop             # ALWAYS stop when done — see "Ports" below
```

No local deno? `docker run --rm -v "$PWD/supabase/functions:/f" -w /f denoland/deno:2.9.8 test --allow-env --allow-read`.
`scripts/verify.sh` at the repo root runs all of the above when the tools are present.

Seed users (local only, password `ungoon-dev-password`): `alice@ungoon.test` (protected user),
`bob@ungoon.test` (alice's active partner), `cleo@ungoon.test` (unpaired). Get a JWT with
`POST /auth/v1/token?grant_type=password` and call the functions at `http://127.0.0.1:54321/functions/v1/<name>`.

The CLI 3.x writes `supabase/config.jsonc` (not `config.toml`). Disabled to save resources: Studio, Mailpit
(`local_smtp`), Storage, Analytics/Logflare/Vector. Enabled: Postgres, PostgREST, Auth, Realtime (for UR-3),
Kong, Edge Runtime.

## Build 5 backend history (deployed 2026-12-10)

> Done: the NUC ran this gate (pgTAP 618, Deno 57) and the owner-approved deploy went out on 2026-12-10 (see the top of this file). The table and steps below show the state before that.

| Migration | Local Supabase stack (NUC) | Hosted project |
|---|---|---|
| `20261205000100_fixed_heartbeat_threshold.sql` | run and green since 2026-12-05 | **not deployed** |
| `20261209000100_web_blocker_enums.sql` | **not run** | **not deployed** |
| `20261209000200_web_blocker_state.sql` | **not run** | **not deployed** |

The two `20261209*` migrations, `tests/50_web_blocker.test.sql`, the changed `tests/00_privacy_and_grants.test.sql` and
the build 5 Edge Function changes (`_shared/validate.ts`, `_shared/push.ts`, `heartbeat/handler.ts`, 6 new Deno tests)
were written on the Mac, which has no Docker, no Supabase CLI and no Deno install. What was checked there instead:
the SQL parses (pglast, PL/pgSQL bodies included); all 10 migrations + `seed.sql` + the 7 pgTAP files pass
(410 assertions) on an in-memory Postgres (PGlite 0.6.3, minimal stubs for `auth`, `vault`, `cron`, `net` and the three
roles); `deno test` passes 56/56 on a scratch copy (Deno 2.9.6). That is **not** the Supabase Postgres image: the
real roles and default privileges, PostgREST's call of the 10-argument `record_heartbeat` and the migration runner
are unproven for these files until the NUC has run:

```bash
cd ~/ungoon/backend
supabase start
supabase db reset         # applies all 10 migrations + seed.sql; 20261209000100 must commit before 20261209000200
supabase test db          # expect 7 files, 410 assertions
(cd supabase/functions && deno test --allow-env --allow-read)   # expect 56 tests
supabase stop             # then check that no supabase container is left
```

> Build 5 rollout order (2026-12-09), done; the hosted project runs the build 8 backend since 2026-12-12. The rule
> stays for future deploys: migrations before functions, both before an app build that needs them.

Only after that is green, and only when the owner asks for it: the three migrations first (`db push --remote`, as on
2026-12-04), then all 7 functions (`functions deploy`; every function bundles `_shared/`). Order and timing matter:
- Migrations before functions. The new `heartbeat` function passes `p_web_blocker_state`, which exists only after
  `20261209000200`. The deployed (pre-build-5) functions keep working on the migrated database (the new argument is
  last and defaults to null).
- Both before a build 5 app talks to the hosted project. The deployed `heartbeat` function rejects the unknown
  field `web_blocker_state` (`400 invalid_input`) and the deployed `tamper-report` rejects kind `web_blocker_off`, so
  every build 5 heartbeat that carries the field would be refused, and a paired user with a module on would look
  silent after 36 h (TA-3).
- `20261205000100` sets every profile's threshold to 36 and drops the raise-guard trigger (TA-3, 2026-12-05). A push
  applies every pending migration in order, so it goes out together with the two build 5 files.

## Ports

| Port | Service | Bound to |
|---|---|---|
| 54321 | API gateway (Kong): `/rest/v1`, `/auth/v1`, `/functions/v1`, `/realtime/v1` | **0.0.0.0 + [::]** |
| 54322 | Postgres (`postgres` / `postgres`) | **0.0.0.0 + [::]** |
| 54320 / 54329 | shadow DB / pooler | not started |
| 54323 / 54324 / 54327 | Studio / Mailpit / Analytics | disabled |

> [!warning] LAN exposure (NUC gotcha)
> The CLI publishes 54321 and 54322 on **all interfaces** (IPv4 + IPv6) and `config.jsonc` has no bind-address
> option (checked CLI 3.5.0). Docker bypasses UFW, so while the stack runs, any LAN (`192.168.1.10`) or tailnet
> (`100.75.215.89`) host gets the dev database (`postgres`/`postgres`, incl. the Vault cron secret) and the API with
> the well-known demo `service_role` key, i.e. RLS bypass. Rules:
> - Run the stack only while working and **`supabase stop` afterwards**. `scripts/verify.sh` stops a stack it
>   started itself (trap on exit).
> - If it must stay up: `sudo backend/scripts/lan-guard.sh --apply` adds `DOCKER-USER` DROP rules for non-loopback
>   sources whose original destination port is 54321–54322 (conntrack; IPv4 + IPv6), `--status` / `--remove`.
>   Owner decision (host firewall), not persistent across reboots. Same pattern as homelab-control's IP binding.
> - Never reuse the demo keys or the local DB password outside this machine.

## Privacy boundary (brief D7, PRD PR-1/PR-2)

The backend stores **only**: accounts (display name, threshold, partner view, notification style), pairings,
requests (unlock: module kind/slot, level, minutes; weakening: module kind/slot, level, change KIND, target level for
lower_level; preset reason code, status, timestamps), one heartbeat row per device (timestamp, authorisation state,
counts, app version, since build 5 the state of the Safari content blocker as one enum word, and since B3 the platform and three
state flags per install), module states (enabled, level, lock end), streak counts per module kind, tamper events (type,
module kind + change kind + level change for weakenings, threshold hours, a count for self-check mismatches,
timestamps; `web_blocker_off` carries the times only), SOS pings (time, opt-in module kind), the push outbox (the same enum/number/id fields), APNs device tokens and, for Android, one random
Firebase address per install.

It **never** receives which app, site, domain or Screen Time token was blocked or opened, browsing data,
screenshots, per-app usage, typed reasons, "why" notes, urge ratings, Custom module labels or custom domains.

Enforcement:
- `supabase/tests/00_privacy_and_grants.test.sql` scans `information_schema` for identity-carrying column and
  argument names, forbids json/jsonb/bytea/array columns, and pins the **exact** text-column allowlist
  (`profiles.display_name`, `device_tokens.apns_token`, `device_tokens.push_address`, `partnerships.invite_code_sha256`, `heartbeats.app_version`,
  each shape-checked), and pins **every** column of every `public` table with its type to
  [`privacy-allowlist.json`](privacy-allowlist.json) (test 13: a new column of any type fails until it is added
  there; `scripts/check-privacy-allowlist.sh` keeps the JSON and the test list equal). The name scans (tests 1
  and 5) match `web`; the one reviewed exception is pinned there exactly: column `heartbeats.web_blocker_state` and
  argument `p_web_blocker_state` of `record_heartbeat`, each only with the enum type `public.web_blocker_state`.
- Every Edge Function rejects unknown request fields (`400 invalid_input` + `field`).
- Push payloads use only loc-keys, the display name and numbers (tests in `functions/tests/shared_test.ts`).
- Logs pass through `_shared/log.ts`, which drops names, ids, tokens, free text **and module kinds** (vice
  categories next to request metadata would link a person to e.g. gambling; 03 §6.4: event type, status, counts).
- `.claude/hooks/privacy-guard.sh` scans `backend/`, `api/` and the client payload/service code
  (`UngoonCore/Sources/UngoonCore/Privacy/`, `App/Sources/Services/`).

### Privacy decisions (made in this change — owner to confirm)
1. **`module_kind` is stored** (social/gaming/gambling/porn/custom). It is the user's own vice category, not app
   identity, and D6 needs it (the partner approves "Gaming for 15 min", sees streaks per module, gets "changed
   Gambling from Lockdown to Commit"; PR-5 allows module kind in pushes). It is still sensitive (it reveals e.g. a
   gambling problem), so: readable only by the user and their **active** partner; pushes use a neutral word when
   the module owner enables `discreet_notifications` (PR-5); Custom modules are only `custom` + a numeric slot 1–3 (presets use 0),
   never the label (MO-4).
2. **Heartbeats keep no history**: one row per device, overwritten. The partner never reads heartbeats directly,
   only `partner_overview()` (last check-in time + authorisation state).
3. **Self-check mismatches** are stored as a count and never pushed (TA-5).
4. **Invite codes** are stored only as SHA-256; the plain code is returned once.
5. **No squad names** (stub tables carry no text; PR-2).
6. **Partner sees module kinds only with consent** (PA-8, owner 2026-12-15; replaces "always per module" of PA-4 / D6).
   `profiles.partner_view` is the consent as the server knows it: default `overall`, `per_module` only after an explicit
   yes in the app; `end_partnership` resets the requester to `overall`. Enforced **server-side**, fails closed
   (`ungoon_private.shows_kinds`): the partner has no direct SELECT on `module_states`, `streak_counts` or
   `tamper_events` and reads them only through `partner_modules()`, `partner_tamper_events()`, `unlock_request_counts()`
   and `partner_requests()`, which return aggregates / null module kinds, slots, change kinds and levels without it
   (`web_blocker_off` is told as `module_weakened`). `respond_unlock_request()` masks the row it returns, the direct
   read of pending `unlock_requests` returns nothing, and pushes use the neutral word, **also for requests**. Which
   kinds the user agreed to stays on the phone: the app writes `overall` before it uploads a kind not yet agreed to.
7. **Partner history starts at pairing**: partner reads return only events / requests of the **current** pairing
   (`detected_at >= accepted_at`, `partnership_id`), and pushes are addressed when the event happens, so a new
   partner never sees or receives an earlier pairing's history. Self-check diagnostics are never shown to partners.
8. **Retention (Proposed)**: tamper events, requests and SOS pings are deleted after 90 days, invite attempts after
   1 h, delivered outbox rows after 30 days (by `watchdog_scan`). Partner notices (PA-5 Home card) are deleted 30
   days after creation by their own daily pg_cron job `ungoon-partner-notices-retention` (owner decision 2026-12-04).
9. **Partner notices (PA-5, owner decision 2026-12-04)**: when one person unpairs, the person who did not unpair
   gets one `partner_notices` row: `kind` (`partner_unpaired` only), `counterpart_name` (display-name snapshot,
   PR-2 shape rules), `occurred_at`, `dismissed_at`. Who, what, when only: no module, level, app or site data.
   Readable only by the recipient; the snapshot exists because the recipient can no longer read the unpairing
   person's profile after unpairing.
10. **Safari content blocker (build 5, plan "09 Step 7 Safari blocker" §7/§8)**: the backend learns one thing, its
    state: `heartbeats.web_blocker_state` (enum `not_set_up` / `on` / `off` / `fault`; null = app version before
    build 5), overwritten with the heartbeat row, readable only by the user. `off` opens one `web_blocker_off` tamper
    episode (kind + times only; the CHECK constraints refuse a module, level or count on it) and the partner is told
    once; `on` resolves it (`protection_restored`); `not_set_up` resolves it silently (no push; decision 2026-12-09);
    `on` / `not_set_up` resolve it only while no other device of the user still reports `off` (one heartbeat row per
    device); `fault` never reaches the partner (owner rule). Never which list, which
    web address, how many entries or what kind of content: the lists and the user's own entries stay on the device.

## Schema (migrations)

| Migration | Contents |
|---|---|
| `20261203000100_core_schema.sql` | enums, tables, CHECK/UNIQUE constraints, indexes, the D7 header comment |
| `20261203000200_rls.sql` | RLS enabled + **forced** everywhere, grants, policies, `ungoon_private` helpers |
| `20261203000300_functions.sql` | SECURITY DEFINER state machines: pairing, requests, heartbeat, tamper, SOS, partner reads, outbox, watchdog |
| `20261203000400_watchdog_cron.sql` | pg_cron + pg_net schedule, Vault cron secret, `verify_cron_secret` |
| `20261204000100_retire_unpair_with_lockdown.sql` | PA-5: `unpair_with_lockdown` rejected in every `weaken_change` column |
| `20261204000200_partner_notices.sql` | PA-5 Home card: `partner_notices` table (RLS forced, recipient SELECT only), `list_partner_notices()`, `dismiss_partner_notice(p_id)`, `ungoon_private.prune_partner_notices()` + daily cron `ungoon-partner-notices-retention` (03:17 UTC, deletes `created_at` < now() − 30 days) |
| `20261204000300_end_partnership_notice.sql` | `end_partnership` also inserts one `partner_notices` row for the counterpart (never the caller) in the same transaction; otherwise unchanged |
| `20261205000100_fixed_heartbeat_threshold.sql` | TA-3 fixed 36 h: every profile set to 36, CHECK `= 36`, `threshold_prev_*` cleared (dormant); `authenticated` re-granted insert (`id`, `display_name`, `discreet_notifications`, `partner_view`) / update (`display_name`, `discreet_notifications`, `partner_view`) only; trigger `profiles_threshold_guard` + function dropped; `effective_threshold_hours()` = 36 (same signature); `watchdog_scan()` skips users whose newest heartbeat reports 0 enabled modules (decision 3a). **Local only until a deploy is approved** |
| `20261209000100_web_blocker_enums.sql` | Build 5: `tamper_kind` += `web_blocker_off`, `notification_type` += `web_blocker_off`, new enum `web_blocker_state` (`not_set_up`, `on`, `off`, `fault`). Enum values only, in a file of its own: a value added with `ALTER TYPE … ADD VALUE` cannot be used in the transaction that added it. **Not run, not deployed** |
| `20261209000200_web_blocker_state.sql` | Build 5: column `heartbeats.web_blocker_state` (nullable, no default); `web_blocker_off` is a resolvable episode (CHECK `tamper_events_resolution`, partial unique index `tamper_events_one_open_episode` recreated for three kinds); `record_heartbeat` dropped and recreated with a 10th argument `p_web_blocker_state` (default null; `off` opens the episode + partner alert, `on` resolves it + `protection_restored`, `not_set_up` resolves it silently, `fault` / null do nothing; `on` / `not_set_up` only while no other device of the user is `off`); `report_tamper_event` and `watchdog_scan` replaced with the new index predicate; retention keeps an open `web_blocker_off` episode past 90 days. **Not run, not deployed** |
| `20261210000100_account_rpcs.sql` | Build 6: `delete_my_account()` / `export_my_data()` (PR-4, T2), `register_device_token` / `unregister_device_token` / `claim_device` (ON-7); direct `device_tokens` writes revoked |
| `20261210000200_contract_gaps.sql` | Build 6: `lookup_invite(p_code)` (PA-2, P4-Confirm), `withdraw_request(p_request_id)` (S9-Waiting, M2-RequestSent), `partner_overview` gains `sos_count_30d` (P5). No new table or column |
| `20261212000100_build8.sql` | Build 8: `notification_type` += `partner_back_requested` (only used inside plpgsql bodies, so it stays in this file); `publish_module_states(p_modules jsonb)` (replace-the-set, D7 key allowlist); `create_request` gap rule = 10 min between **unlock** requests only (weakening never gap-limited), 6 / 24 h unchanged; partner-back (PA-3): `partnerships_pending_shape` allows a pending row with `partner_id` and no code, index `partnerships_partner_pending`, `request_partner_back`, `respond_partner_back`, `cancel_partner_back`, `pending_partner_back`; `end_partnership` also ends open partner-back rows between the pair. **Local only until a deploy is approved** |
| `20261213000100_streak_upload.sql` | R2-2 (ST-3, ST-4): `publish_streak_counts(p_counts jsonb)` mirrors `publish_module_states` (replace-the-set, one `updated_at`, D7 key allowlist: kind, slot, current, best, `as_of_date`, optional `user_id` that must be the caller), plus a server-side gate: a non-empty list needs an ACTIVE partner of the caller's own (`UG_NO_PARTNER`); `[]` (clear) needs none. Also redefines `end_partnership` so an ended active pairing deletes the requester's `streak_counts` (D7 retention). Ranges 0–36600, best ≥ current, `as_of_date` a plain day at most one day after the server's UTC day. No new table or column. **Deployed 2026-12-15** |
| `20261214000100_squad_enums.sql` | Squads K1 (vault "11 Squads" §5): `notification_type` += `squad_member_joined`, `squad_rough_week`, `squad_cheer`, `squad_removed`, `squad_week_complete` (permanent); new enum `squad_week_mood` (`good`, `mixed`, `rough`). Enum-only file. **Deployed 2026-12-15** |
| `20261214000200_squads_schema.sql` | Squads K1: `squads.created_by` nullable + `ON DELETE SET NULL` (SQ-15), `squads` += `active_since`, `streak_weeks`, `best_streak_weeks`, `last_complete_week`; `squad_members` += `share_streak`, unique `user_id` (one squad per user), one owner per squad; new tables `squad_invites`, `squad_week_checkins`, `squad_stats`, `squad_cheers`, `squad_removals`, `user_blocks` (RLS forced, **no client grant**); `notification_outbox.week_count` + CHECK `notification_outbox_squad_shape` + day-truncation trigger for `squad_*` rows; the stub's `grant select on squads, squad_members` revoked. **Deployed 2026-12-15** |
| `20261214000300_squads_functions.sql` | Squads K1: RPCs `squad_create`, `squad_invite_create`, `squad_join(p_hash)`, `squad_leave`, `squad_remove_member(p_user)`, `squad_checkin(p_week_start, p_mood)`, `squad_set_sharing(p_share_streak, p_signal)`, `squad_cheer(p_user)`, `user_block(p_user)`, `user_unblock(p_user)`, `publish_squad_stats(p_current, p_best, p_as_of)`, reader `squad_overview()`; `lookup_invite` gains `kind: partner\|squad`; AFTER DELETE trigger on `squad_members` (SQ-10 cleanup, owner promotion, empty squad deleted, Forming sync, week re-check); service-only `ungoon_private.squad_queue_digest()`, `ungoon_private.prune_squads()`; `finish_notifications` deletes delivered `squad_*` rows; `export_my_data` gains the squad sections; cron jobs `ungoon-squad-digest` (`0 16,17 * * *` UTC, runs only when it is 18:00 in Europe/Zurich, then drains via tamper-watchdog) and `ungoon-squads-retention` (`17 3 * * *`). **Deployed 2026-12-15** |
| `20261215000100_squad_overview_week_complete.sql` | Squads: `squad_overview()` gains two top-level fields, no new table or column. `last_complete_week` (K1-WeekComplete, SQ-7): the Monday of the last completed week, only this or last week, never from before the caller's join week, null while Forming and for the marker week a resumed streak is moved to (before `active_since`). `next_owner_id` (K6, SQ-10): for the owner only, the member who joined first after her (same order as the promotion trigger); the join time is never returned. **Deployed 2026-12-15** |
| `20261215000200_partner_view_consent.sql` | PA-8: `profiles.partner_view` default `overall`, every existing row set to `overall`; `ungoon_private.shows_kinds(p_user)`; new reader `partner_requests()`; policy `unlock_requests_select_partner_pending` needs `per_module`; `respond_unlock_request`, `partner_tamper_events`, `unlock_request_counts` mask and fail closed; `end_partnership` resets the requester. No new table or column. Deploy with every Edge Function that sends pushes (`_shared/push.ts`, `_shared/supabase.ts` changed) and **before** the app build that calls `partner_requests`. **Deployed 2026-12-15**. Also `my_partner_sharing()` (own data: my view and the kinds the server has of the current pairing); without consent `partner_tamper_events` gives no `resolved_at` for the Safari list and `record_heartbeat` queues no `protection_restored` for it; `partner_modules` ignores rows from before the pairing |
| `20261216000100_review_fixes.sql` | App Review check (deployed 2026-12-16): `end_partnership` also deletes the requester's `module_states`; `ungoon_private.prune_partnerships()` + daily cron deletes pairings 90 days after they ended; triggers on `profiles` refuse abusive display names (`UG_NAME_NOT_ALLOWED`, `is_name_allowed`) |
| `20261217000100_android_support.sql` | B3 Android (**not deployed**): `device_tokens.platform` / `push_address` / `push_address_kind`, `register_android_push()`; `notification_outbox.only_platform` + `limit_notification_platform()`; `heartbeats.platform` / `install_role` / `auth_lost` / `watched`, optional argument `p_platform`, per-device `record_heartbeat`, `watchdog_scan`, `partner_overview`; `export_my_data` with the new columns and `sign_in_methods` |

Tables: `profiles`, `device_tokens`, `partnerships`, `invite_attempts` (server-internal), `squads` +
`squad_members` + `squad_invites`, `squad_week_checkins`, `squad_stats`, `squad_cheers`, `squad_removals`, `user_blocks`
(Squads, v1.0 since 2026-12-13, see "Squads (K1)" below), `unlock_requests` (unlock + LV-11 weakening requests), `heartbeats`, `module_states`,
`streak_counts`, `tamper_events`, `sos_pings`, `notification_outbox` (server-internal), `partner_notices` (PA-5 Home
card for the person who did not unpair).
`partnerships.requester_id` = the protected user who invited; `partner_id` = the accountability partner.
Mutual pairing (PA-3) = two rows in opposite directions, both `mutual = true`. A `pending` row WITH `partner_id` and
no code is a partner-back request (build 8): the active partner asks the protected user to be their partner too
(7-day expiry, one open invite **or** request per user).

**Write model.** Clients write directly (PostgREST, column-scoped grants) only to `profiles`, `module_states`
and `streak_counts`, own rows. `module_states` is published with `rpc/publish_module_states` since build 8 and
`streak_counts` with `rpc/publish_streak_counts` since R2-2 (a PostgREST upsert cannot work: the key columns have no
UPDATE grant; the streak RPC also refuses callers without an active partner of their own, ST-3). `device_tokens` is read-only for clients since build 6: writes go through
`register_device_token`, `unregister_device_token` and `claim_device` (one account per install and per token). Everything else goes through SECURITY DEFINER functions (called by
the Edge Functions with the user's JWT), so rate limits and state machines cannot be bypassed.

**Durable notifications (outbox).** Every function that must tell someone (pairing, unpairing, request created /
answered / expired, revocation, Safari list switched off, restore, back online, silence, weakening, threshold
raise, SOS) inserts one
`notification_outbox` row per recipient **in the same transaction**. Recipients are the partners at that moment.
The Edge Function that made the call drains its caller's rows right away (`claim_notifications(p_subject)` →
APNs → `finish_notifications`); `tamper-watchdog` drains whatever is left every 15 min. Claims take a 5-min lease
with `FOR UPDATE SKIP LOCKED`, so overlapping drainers never double-send; failed sends are released and retried
(≤ 10 attempts, ≤ 7 days). Consequence: calling e.g. `/rest/v1/rpc/record_heartbeat` or `end_partnership`
directly still alerts the partner (≤ 15 min later), and a revocation resolved before its push went out still yields
both "protection switched off" and "back on".

**Fixed threshold (TA-3, since 2026-12-05).** `heartbeat_threshold_hours` is the constant 36 (CHECK `= 36`, no
client grant: a write fails with 42501). The old raise-guard trigger is dropped; `threshold_prev_hours`,
`threshold_raised_at` and the enum value `threshold_raised` stay dormant (enum values cannot be dropped). There is
**no** UPDATE grant on
`unlock_requests`: the partner answers only through `respond_unlock_request`, which touches only `status`,
`granted_minutes`, `responded_at`.

## RLS matrix

`own` = the row's user; `partner` = the user's **active** partner (ended pairing → no access, PA-5);
`other` = any other signed-in user; `anon` has no grant on any table or function.

| Table | own | partner | other | anon | writes |
|---|---|---|---|---|---|
| profiles | read, insert (id, name, discreet, partner_view), update (name, discreet, partner_view); no threshold grant | read (active counterpart either direction) | — | — | direct |
| device_tokens | read the five iPhone columns only (writes: `register_device_token` / `register_android_push` / `unregister_device_token` / `claim_device`, build 6) | — | — | — | definer fn only |
| partnerships | read all own (as requester) | read **active** rows where they are partner | — | — | `pairing` fn only |
| invite_attempts | — | — | — | — | definer fn only |
| squads, squad_members, squad_invites, squad_week_checkins, squad_stats, squad_cheers, squad_removals, user_blocks | — (no grant; read via `squad_overview()`) | — | — | — | squad definer fns only (K1) |
| unlock_requests | read all own | read **pending** requests addressed to them, current pairing, only with `per_module`; otherwise `partner_requests()` (masked) | — | — | `unlock-request` / `unlock-respond` only |
| heartbeats | read own | — (last check-in via `partner_overview()`) | — | — | `heartbeat` fn only |
| module_states | read, insert, update, delete | — (via `partner_modules()`) | — | — | direct |
| streak_counts | read, insert, update, delete | — (via `partner_modules()`) | — | — | direct |
| tamper_events | read | — (via `partner_tamper_events()`) | — | — | `tamper-report` / heartbeat / watchdog / trigger |
| sos_pings | read | — (`partner_overview().last_sos_at` + push) | — | — | `sos` fn only |
| notification_outbox | — | — | — | — | definer fns; service role drains |
| partner_notices | read own (recipient; also after unpairing) | — | — | — | `end_partnership` inserts; `dismiss_partner_notice` sets `dismissed_at`; cron deletes after 30 days |

Read RPCs (partner = active partner only, else `UG_NOT_FOUND`): `partner_overview()` (PA-4; threshold, always 36,
`partner_view`, `last_sos_at`), `partner_modules(p_user)` (PA-4/ST-4), `partner_tamper_events(p_user, p_limit)`
(TA-6), `partner_requests()` (UR-2, PA-8: pending requests to me, masked without consent), `my_partner_sharing()` (PA-8: the caller's own view and kinds, nobody else's), `unlock_request_counts(p_user)` (UR-6; self = all history; partner = current pairing only). All honour
`partner_view` and the current pairing's `accepted_at`. Own notices: `list_partner_notices()` (undismissed, newest
first: `id`, `kind`, `counterpart_name`, `occurred_at`) and `dismiss_partner_notice(p_id)` (own rows only,
idempotent; anything else → `UG_NOT_FOUND`). Partners therefore get no Realtime feed of tamper events
(push + refetch instead). Service-role only: `watchdog_scan()`, `claim_notifications()`, `finish_notifications()`, `limit_notification_platform()`,
`verify_cron_secret()`, `ungoon_private.prune_partner_notices()`, `ungoon_private.squad_queue_digest()`,
`ungoon_private.prune_squads()`.

## Squads (K1, vault "11 Squads" §5–§8)

One squad per user, 3–8 members, Forming below 3. Everything goes through the definer RPCs (no client grant on any
squad table, the stub's direct read grant is revoked). Display names reach other members only through
`squad_overview()`; there is deliberately no `profiles` policy based on squad membership.

- **Weeks and days.** The squad week is the ISO week in Europe/Zurich (`ungoon_private.squad_monday(squad_today())`).
  `squad_checkin` accepts the current week ±1 day (the device sends its local Monday) and never a week before the
  caller's join week. Check-ins have no timestamp; cheers and removals are day grain.
- **Mood only with consent (D5).** `squad_week_checkins.mood` is written only while `share_struggling_signal` is on;
  turning it off nulls every stored mood of the caller and withdraws their queued, undelivered `squad_rough_week`
  pushes. Reveal rule in the reader: another member's mood and `needs_encouragement` only after the caller answered
  this week (the digest push does not open the flag).
- **Week complete and next owner in the reader.** `last_complete_week` is the server's own signal for K1-WeekComplete,
  so a member who joined this week (exempt) does not delay the card; `next_owner_id` lets the owner's leave dialog name
  the next owner. Keep its `order by joined_at, user_id` identical to `tg_squad_member_deleted`.
- **Squad streak (D6, SQ-7), no cron.** `ungoon_private.squad_eval_week` runs in the check-in transaction, in the
  `squad_members` delete trigger (a leave can complete the week) and in the digest (safety net). Required = members
  who joined before that week (all members of a squad that is new this week). Once per (squad, week); the reader
  shows 0 when `last_complete_week` is older than the previous Monday. Forming freezes the streak: becoming Active
  sets `last_complete_week` to the previous Monday when an intact streak exists; a streak already broken when
  Forming begins is zeroed.
- **Push timing (D7 proof item 4).** Immediate: `squad_member_joined` (to existing members), `squad_removed` (to the
  removed person; subject = recipient, so the owner's Edge Function drain does not pick it up — K2 must drain it
  explicitly or the watchdog sends it within 15 min). Digest (18:00 Europe/Zurich): cheers (`squad_cheers.pushed`),
  the first Rough answer per member and week (`rough_pushed`; to the other members, subject = the Rough member, so
  push.ts can pick `push.squad_rough_week.discreet` from the subject's PR-5 setting), and completed weeks
  (`squad_week_complete` rows are written at completion but **held** with `claimed_at = 'infinity'`, which
  `claim_notifications` never claims; the digest releases them). Every `squad_*` outbox row is day-truncated by a
  trigger, carries no kind/level/change/minutes/ids (CHECK), and is deleted on delivery (`finish_notifications`).
- **Invites and joining (SQ-2, SQ-3, D13).** Any member invites; single-use; max 3 open; members + open ≤ 8; codes
  unique across partner and squad invites. `squad_join(p_hash)` takes the SHA-256 hex of the normalised code (the K2
  function hashes) and shares `accept_invite`'s advisory lock and 10/h + 300/h failure budget; expired, used,
  unknown, full, removed < 30 days and blocked-either-way all return the one `invalid_code`. Joins are serialised
  per squad with `pg_advisory_xact_lock(hashtext(squad_id::text))`; the unique index on `squad_members.user_id`
  backs one-squad-per-user.
- **Leave / remove / delete (SQ-10, SQ-11, SQ-15).** The AFTER DELETE trigger on `squad_members` deletes the member's
  check-ins, cheers (both ways), `squad_stats`, open invites and `squad_*` outbox rows, promotes the earliest-joined
  member when the owner goes, deletes an empty squad, syncs Forming/Active and re-checks the open weeks. It runs for
  leave, remove and account delete (cascade). `delete_my_account` is unchanged.
- **Report (SQ-12)** has no backend: the app opens Mail to the published support address with opaque ids.
- **Retention (`prune_squads`, daily):** check-ins < current Monday − 14 days, cheers 14 days, invites expiry +
  1 day, removals 30 days, sent `squad_*` outbox rows at once. Blocks stay until unblock or account delete.
- **Error codes (`errors.ts`, K2):** `UG_ALREADY_IN_SQUAD` → 409 `already_in_squad`, `UG_SQUAD_FULL` → 409
  `squad_full`, `UG_INVITE_LIMIT` → 409 `invite_limit`, `UG_INVALID_WEEK` → 400 `invalid_week`,
  `UG_UNVERIFIED_ACCOUNT` → 403 `unverified_account` (plus existing `UG_NOT_FOUND`, `UG_DAILY_LIMIT`, `UG_INVALID_INPUT`).
- **Edge Function `squad` (K2, deployed 2026-12-15):** one action per call (`create`, `invite`,
  `join`, `leave`, `remove`, `checkin`, `set_sharing`, `cheer`, `block`, `unblock`), unknown fields rejected, one RPC
  each. `join` sends only the SHA-256 of the normalised code (`squad_join(p_hash)`). Only `join` and `remove` drain
  the outbox at once (the two immediate pushes); `checkin` and `cheer` never drain, so a digest row is never sent at
  the moment someone answers (D7 item 4). `set_sharing` with neither flag reads the flags back (K6). Logs: action and
  error enum words only, never a code, hash, id or mood. `pairing` `lookup` returns `kind` (`partner` | `squad`).
- **Digest drain:** `ungoon-squad-digest` → `run_squad_digest()` queues and releases the rows, then
  `invoke_watchdog()` → `tamper-watchdog` drains them with the normal lease/settle path; `finish_notifications`
  deletes the delivered `squad_*` rows.
- Privacy label / policy draft rows: `docs/privacy/squads-label-and-policy-draft.md`.

## Edge Functions (`supabase/functions/`)

| Function | Stories | Does |
|---|---|---|
| `pairing` | PA-1..PA-6 | `create_invite` / `accept` / `end`; pushes the other side |
| `unlock-request` | UR-1, UR-4, LV-11 | validated create of an unlock or "Ask partner" weakening request (rate-limited in SQL); pushes the partner |
| `unlock-respond` | UR-2, LV-11 | approve (unlock: 5/15/30/60 min; weakening: no minutes) or deny; pushes the requester |
| `heartbeat` | TA-2, TA-3, TA-7, TA-1, plan 09 §8 | upsert; "back online" / "protection back on" / revocation pushes; optional `web_blocker_state` (passed to the RPC only when the app sent it): `off` → `web_blocker_off` push, `on` → "protection back on" |
| `tamper-report` | TA-1, TA-4, TA-5, LV-11, plan 09 §8 | store device-detected events (every `weaken_change`, weakening started/cancelled, `web_blocker_off` with the time only); push partner (not self-check) |
| `sos` | SO-4 | one-tap ping, opt-in module kind, 1 per 10 min; pushes the partner |
| `squad` | SQ-1..SQ-13 (11 Squads §7) | Squads K2: create / invite / join / leave / remove / checkin / set_sharing / cheer / block / unblock, one definer RPC each; drains only `join` (`squad_member_joined`) and `remove` (`squad_removed`); the rest of the squad pushes go out with the 18:00 digest (**local only**) |
| `revoke-apple` | PR-4, App Store 5.1.1(v) | "Delete account" for Apple users: swaps the app's fresh one-time Apple code for a token at Apple, checks it is the caller's own Apple ID, revokes it; stores and logs nothing personal; never blocks deletion (**deployed 2026-12-13**, v1) |
| `tamper-watchdog` | TA-3, UR-4 | cron-only; silence episodes, request expiry, retention, outbox drain/retries |

Each function = `index.ts` (wires real deps) + `handler.ts` (logic, tested with fakes). Shared modules in
`_shared/`: `validate.ts` (strict allowlisted input), `errors.ts` (`UG_*` → HTTP), `push.ts` (catalogue + fan-out),
`apns.ts` (APNs HTTP/2 ES256 provider token), `fcm.ts` (FCM HTTP v1 for Android), `apple.ts` (Sign in with Apple token exchange + revoke, ES256 client secret), `outbox.ts` (lease-based outbox drain), `log.ts` (privacy-safe
logs), `deps.ts` / `supabase.ts` (seam).

**Limits (all Proposed — owner to confirm, from the PRD):** invite 24 h single use; 10 failed codes/h → 1 h lock
(serialised per account with an advisory lock, so parallel calls cannot overshoot), plus a global brake of 300
failed codes/h across all accounts, and only verified accounts (confirmed email / Apple, not anonymous) may try codes
— hosted Auth must keep email confirmation on (locally it is off, so local accounts count as verified); SOS 1 per
10 min;
≤ 5 users per partner; unlock 5/15/30/60 min, ≤ 1 pending per module, ≥ 10 min apart, ≤ 6 per **rolling 24 h**
(PRD UR-4; no time zone needed, and UngoonCore's `UnlockRequestPolicy` uses the same window), requests expire after 30 min; client timestamps accepted from −30 days to +5 min (SC-6);
≤ 100 tamper reports per 24 h.

### Push (APNs)
`_shared/apns.ts` reads `APNS_KEY_ID`, `APNS_TEAM_ID`, `APNS_TOPIC` (bundle id — **final**
`ch.phish.ungoon`, brief D1, NFR-13) and `APNS_PRIVATE_KEY` (.p8 PEM). **Hosted (since 2026-12-04):** all four are set as function secrets (Key ID `2M6C6FQQCG`, team `<TEAM_ID>` (owner's, kept out of git), topic
`ch.phish.ungoon`); the key was probed against sandbox + production APNs (`400 BadDeviceToken` for a fake token =
key and team accepted). The .p8 lives only at `/mnt/data/ungoon/secrets/` (NUC, 600) and in the owner's password
manager. Locally they stay unset, so every push is logged as `push.skipped` and dropped. Never commit a key; in production set them as function secrets
(owner). Each device token carries its own `apns_env` (sandbox/production). 410/BadDeviceToken → token deleted.

### Push to Android (FCM) — B3, local only
`push.ts` reads `device_tokens.platform` per row: `ios` → `apns.ts`, unchanged; `android` → `fcm.ts`
(`POST https://fcm.googleapis.com/v1/projects/<id>/messages:send`, OAuth token from a service account, RS256).
One secret: `FCM_SERVICE_ACCOUNT`, the service-account JSON. Not set or unreadable → `push.skipped`, the outbox row is
done, iPhones are served as usual.

**What Google sees.** Google can read a push, so Android always gets the neutral variant (`buildAndroidPush`),
whatever the person shares with the partner: text key, message type, `request_id` / `event_id`, channel. No name, number,
module kind, level or change; a switched-off Safari list goes out as "a module". The app fetches the details after a
tap. The message type itself is visible to Google: e.g. `sos`, `auth_revoked`, `heartbeat_missing`,
`squad_rough_week` can be read as such (the privacy policy must say this plainly).

**Answers.** Only `UNREGISTERED`, or `INVALID_ARGUMENT` on the address field, deletes an address; a plain 404 or 403
can be our own wrong project and deletes nothing. 401 → one new OAuth token, one retry. 429 → pause (Retry-After, at
most 15 min). 5xx / network / OAuth → failed, pause of 60 s after three in a row. Only those outages count towards the
pause: an answer about one address (any other 4xx) never pauses the sender, so one account cannot hold up everybody
else's pushes (review 2 #3). `SENDER_ID_MISMATCH` (an address of another Firebase project, which anyone can register)
is final for that message (settled, no retry); the address is deleted only once a send with our credentials has worked
in this function instance, so a wrong project of our own never wipes every phone.
**Limit.** `register_android_push` keeps at most 10 Android addresses per account (this install and the 9 refreshed
last); iPhone rows are not touched. `register_device_token` (unchanged for iPhones) turns an install id that held an
Android row into a clean iPhone row instead of failing on the platform CHECK. Failed sends go back to the outbox; if only
one platform failed and the person has both, `limit_notification_platform` marks the row so that the other phone
does not ring twice.

**Priority** `high` only where a person is waiting: unlock / weakening requested, approved, denied, and hard moment.
**Channels** the app must create: `hard_moment`, `request`, `partner`, `squad` (also the four collapse keys).
TTL: requests 30 min, hard moment 1 h, everything else 24 h.

**Keys.** The iPhone key with dots → underscores; `_generic` is added where the iPhone text takes arguments. The list
the app must implement is [`android-push-keys.json`](android-push-keys.json), checked by `functions/tests/fcm_test.ts`.
Without arguments on the iPhone too, so they exist already: `push_sos_title`, `push_squad_rough_week_discreet`,
`push_squad_removed`. New for Android (*texts proposed, owner to confirm*):

| Key | Message type | English | German |
|---|---|---|---|
| `push_unlock_requested_discreet_generic` | unlock_requested | Someone you support asks to unlock a module. | Eine Person, die du unterstützt, bittet, ein Modul zu entsperren. |
| `push_unlock_approved_discreet_generic` | unlock_approved | Your request to unlock a module was approved. | Deine Anfrage, ein Modul zu entsperren, wurde bewilligt. |
| `push_unlock_denied_discreet_generic` | unlock_denied | Your request to unlock a module was denied. | Deine Anfrage, ein Modul zu entsperren, wurde abgelehnt. |
| `push_unlock_expired_discreet_generic` | unlock_expired | No answer to your unlock request. | Keine Antwort auf deine Entsperranfrage. |
| `push_weakening_requested_discreet_change_generic` | weakening_requested | Someone you support asks to make a module less strict. | Eine Person, die du unterstützt, bittet, ein Modul zu lockern. |
| `push_weakening_approved_discreet_generic` | weakening_approved | Your change was approved. | Deine Änderung wurde bewilligt. |
| `push_weakening_denied_discreet_generic` | weakening_denied | Your change was denied. Nothing changed. | Deine Änderung wurde abgelehnt. Nichts wurde geändert. |
| `push_weakening_expired_discreet_generic` | weakening_expired | No answer to your change request. Nothing changed. | Keine Antwort auf deine Änderungsanfrage. Nichts wurde geändert. |
| `push_partner_paired_generic` | partner_paired | You are now connected as partners. | Ihr seid jetzt als Partner verbunden. |
| `push_partner_back_requested_generic` | partner_back_requested | Someone you support asks you to be their partner too. | Eine Person, die du unterstützt, fragt, ob du auch Partner·in sein möchtest. |
| `push_partner_unpaired_generic` | partner_unpaired | Someone unpaired from you. You no longer see their modules or alerts. | Jemand hat die Verbindung mit dir beendet. Du siehst die Module und Warnungen nicht mehr. |
| `push_auth_revoked_generic` | auth_revoked | The protection of someone you support was switched off. | Der Schutz einer Person, die du unterstützt, wurde ausgeschaltet. |
| `push_module_weakened_discreet_change_generic` | module_weakened, web_blocker_off | Someone you support made a module less strict. | Eine Person, die du unterstützt, hat ein Modul gelockert. |
| `push_heartbeat_missing_generic` | heartbeat_missing | The phone of someone you support hasn't checked in for a while. It may be off or offline, or the app may have been stopped or removed. | Das Handy einer Person, die du unterstützt, hat sich länger nicht gemeldet. Vielleicht ist es aus oder offline, oder die App wurde gestoppt oder entfernt. |
| `push_back_online_generic` | back_online | Someone you support is back online. | Eine Person, die du unterstützt, ist wieder online. |
| `push_protection_restored_generic` | protection_restored | The protection of someone you support is back on. | Der Schutz einer Person, die du unterstützt, ist wieder an. |
| `push_weakening_started_discreet_change_generic` | weakening_started | Someone you support started a 24 h change to a module. | Eine Person, die du unterstützt, hat eine 24-h-Änderung an einem Modul gestartet. |
| `push_weakening_cancelled_discreet_change_generic` | weakening_cancelled | Someone you support cancelled a 24 h change to a module. | Eine Person, die du unterstützt, hat eine 24-h-Änderung an einem Modul abgebrochen. |
| `push_threshold_raised_generic` | threshold_raised (dormant) | Someone you support raised the check-in alert. | Eine Person, die du unterstützt, hat die Check-in-Warnung erhöht. |
| `push_sos_none_generic` | sos | Someone you support is having a hard moment. | Eine Person, die du unterstützt, hat es gerade schwer. |
| `push_squad_member_joined_generic` | squad_member_joined | Someone joined your squad. | Jemand ist deinem Squad beigetreten. |
| `push_squad_cheer_generic` | squad_cheer | Someone in your squad is cheering you on. | Jemand aus deinem Squad feuert dich an. |
| `push_squad_week_complete_generic` | squad_week_complete | Everyone in your squad did the Weekly check-in. | Alle in deinem Squad haben den Wochen-Check-in gemacht. |

### Sign in with Apple revocation (`revoke-apple`)
App Store guideline 5.1.1(v): deleting an account must also revoke the Sign in with Apple authorization. In T2
"Delete account" the app shows the Apple sheet once more and sends its one-time `authorization_code` here; the
order is Apple sheet, `revoke-apple`, `pairing` `end`, `rpc/delete_my_account`, sign out. The function:

1. reads the caller with their own JWT (`auth.getUser`, anon key; **no service-role client**) and finds their one
   Apple identity (none or more than one: `409 not_apple_user`);
2. makes a client secret (ES256 JWT, valid 5 minutes, made fresh on every call, so nothing to renew every 6 months);
3. swaps the code at `appleid.apple.com/auth/token` (never retried: the code works once);
4. checks the ID token's `sub` is the caller's Apple ID and `aud` / `iss` are this app and Apple (else `403`, nothing
   revoked);
5. revokes the refresh token at `/auth/revoke` (one retry on network trouble or Apple 5xx).

Nothing is stored. Logs carry only fixed codes (`revoke_apple.done` with `kind`, `revoke_apple.failed` with `code`,
Apple's error word and the HTTP status), never the code, a token, the client secret, the Apple account id or the
user id. A failure never blocks deletion: the app deletes the account anyway and shows how to remove Sign in with
Apple by hand. There is no rate limit: every call needs a fresh code from the user's own phone, so a caller can only
revoke their own authorization (junk codes cost one Apple call each and get `invalid_grant`).

Secrets: **no new secret is needed.** The function reuses the APNs secrets already set on the hosted project
(`APNS_KEY_ID`, `APNS_TEAM_ID`, `APNS_PRIVATE_KEY`, and `APNS_TOPIC` = `ch.phish.ungoon` as the client ID), because
one Apple key can carry both APNs and Sign in with Apple (key `2M6C6FQQCG`). The only check: is **Sign in with Apple**
ticked on that key (developer.apple.com → Keys)? If not, Apple answers `invalid_client`, the function logs
`exchange_rejected` and deletion still goes ahead. Optional overrides, only for a separate key with Sign in with
Apple ticked: `APPLE_SIWA_KEY_ID`, `APPLE_SIWA_PRIVATE_KEY` (the NUC sets them with the owner's OK), plus
`APPLE_TEAM_ID` / `APPLE_CLIENT_ID`. If no complete set exists, the function answers `503 not_configured` and deletion
still works (docs/APPLE-ACCOUNT-DAY.md step 8.2). A key that will not load (wrong file, wrong curve) also answers `503` and logs `code: key_invalid`.

**Push catalogue** (the app's String Catalog must define these keys; `<kind>` is a module kind, `discreet` when the
module owner enabled discreet notifications **or** the overall partner view, or `any` when no module applies;
`<change>` is a `weaken_change`, `lower_level.<from>_<to>` for level drops, or `change` under the overall view):
`push.unlock_requested.<kind>` (name, minutes; category `UNLOCK_REQUEST`), `push.unlock_approved.<kind>` (name,
minutes), `push.unlock_denied.<kind>` (name), `push.unlock_expired.<kind>`, `push.weakening_requested.<kind>.<change>`
(category `WEAKENING_REQUEST`), `push.weakening_approved|denied|expired.<kind>`, `push.partner_paired` (name),
`push.partner_back_requested` (name; build 8, PA-3: "{name} asks you to be their partner too."; thread `partner`, no
category, `request_id` = the partner-back request),
`push.partner_unpaired` (name; tamper-style like `push.auth_revoked`: thread `partner`, category `TAMPER_ALERT`, no
module, change or event id; English copy "{name} unpaired from you. You no longer see their modules or alerts.",
the same sentence as the app's P7-Unpaired row), `push.auth_revoked` (name), `push.web_blocker_off` (name; build 5,
tamper-style like `push.auth_revoked`: category `TAMPER_ALERT`, event id, no module; English copy "{name}'s Safari
website list was switched off."; its restore reuses `push.protection_restored`), `push.heartbeat_missing` (name, hours),
`push.module_weakened.<kind>.<change>`, `push.weakening_started.<kind>.<change>`,
`push.weakening_cancelled.<kind>.<change>` (name), `push.threshold_raised` (name, from h, to h; dormant),
`push.back_online` (name), `push.protection_restored` (name), `push.squad_member_joined` (name), `push.squad_rough_week` (name) / `push.squad_rough_week.discreet` (no loc-args,
when the subject has discreet notifications on), `push.squad_cheer` (name), `push.squad_removed` (no loc-args),
`push.squad_week_complete` (the squad streak count) — Squads K2: category `SQUAD` (no actions), thread `squad`, no
module kind, no ids; `push.sos.<kind|none>` (name; category `HARD_MOMENT`; title `push.sos.title` = "Hard moment": the partner sees "{name} is having a hard moment.", never "SOS",
Round 1 Step 3; the loc-keys keep the internal name).
Custom data: `ungoon.type` + `request_id` / `event_id` only.

### Watchdog schedule (TA-3)
Migration `20261203000400` schedules cron job `ungoon-tamper-watchdog` (`*/15 * * * *`) →
`ungoon_private.invoke_watchdog()` → `net.http_post` to `<ungoon_functions_url>/tamper-watchdog` with header
`x-ungoon-cron-secret`. The secret is generated **inside** the DB (Vault `ungoon_cron_secret`); the function asks
the DB to verify it, so the secret never sits in env or git. `ungoon_functions_url` is set by `seed.sql` locally
(`http://supabase_kong_ungoon:8000/functions/v1`); on a hosted project the owner sets it once:
`select vault.create_secret('https://<ref>.supabase.co/functions/v1', 'ungoon_functions_url');` — until then the
job is a no-op. Manual run (local): `select ungoon_private.invoke_watchdog();` then
`select status_code, content from net._http_response order by id desc limit 1;`.

Silence rule: a paired user whose newest heartbeat (server receive time; pairing time if none ever arrived) is
older than **36 h** (fixed, PRD TA-3, ✅ 2026-12-05) gets one `heartbeat_missing` episode, enforced by a partial
unique index (idempotent); the next heartbeat resolves it and sends "back online" if the alert went out (an alert
still queued is withdrawn instead). Users whose **newest** heartbeat reports 0 enabled modules are skipped
(decision 3a: no alert before protection); a paired user who never sent a heartbeat is still alerted.

**Several devices (B3, local only).** Android sends `platform: "android"` with **every** check-in; left out = iPhone.

*Reinstall or second phone?* Deleting and reinstalling gives a new `device_id`. The first check-in of an unknown
install therefore continues the newest install on the **same platform**: it is compared with that install's last state
and takes over its open episode and its watch. The older rows of that platform are marked
`heartbeats.install_role = replaced` and ignored until they check in themselves. So for a person with one iPhone nothing
changes: reinstalled without access = the partner is warned at once (PA-5, TA-1; phone test of build 7), reinstalled with
access = "protection is back on" at once. A first Android phone beside an iPhone is compared with nothing.
- **Trade-off:** a *second* phone of the same platform (iPhone + iPad) that starts without access looks like a reinstall
  and raises one alert, as today. It ends when the first phone checks in; after that the two are judged apart.

*Silence.* The check-in that counts is the one of the *watched* device: the device that last reported access **and** at
least one module on (`heartbeats.watched`, at most one per person). With no watched device (rows from before the
migration, or modules switched off there) the newest check-in of any device counts, as before. The partner view shows
the same check-in. Consequences:
- A phone that was put away, sold or signed out raises nothing once another phone protects.
- A second phone that protects nothing (no modules, or no access) neither hides nor ends the silence of the protecting
  phone. Losing access does not end the watch.
- The watched phone switches its modules off: the watch goes to the newest other phone that still protects and was heard
  from in the last 36 h. **Trade-off:** one that was already silent for longer raises nothing then, it may be in a drawer.
- **Trade-off:** if two phones both protect, only silence of both is noticed. A dead Android phone stays hidden while
  the iPhone with modules on keeps checking in. The other choice, an alert per device, would alarm for every old phone
  in a drawer. Owner to confirm.
- **Trade-off:** someone who moves to a phone of the other platform and switches nothing on there gets one alert after
  36 h: from the partner's side that is the same as protection that stopped.
- **The watch ends with the pairing (review 2 #1).** A watched device silent since *before* the active pairing began does
  not count once another device checked in after it; then the newest check-in counts, as before B3 (`watch_counts`,
  used by `watched_check_in(user, accepted_at)`, the scan and `partner_overview`). So a person who moved to a phone
  without modules and pairs with a new partner is not shown as silent and raises no alert. With one device nothing
  changes. If the old phone checks in again during the new pairing, it is watched again.

*Permission lost (`auth_revoked`).* Compared per device (`heartbeats.auth_lost`): only a device that was approved, or
continues an install that was, can lose it. The episode ends when the device that lost it is approved again; while
another device heard from in the last 36 h is still switched off it stays open. A lost device silent for longer no
longer holds it open; the episode then closes without "protection is back on", and if that device comes back still
switched off the partner is told again. A fresh loss on one phone while the open episode is about another one is told
too: the old episode ends silently, a new one starts. `report_tamper_event` carries no device, so after such a report
another device ends the episode only once every device has been heard from again, or 36 h after the **report** for a
device not heard from since (review 2 #6; before, the 36 h ran from that device's last check-in, so a phone silent for
36 h that sent the report caused a false "protection is back on"). An episode that ends only by time is closed
silently.
- **Told once (review 2 #2, owner to confirm).** A phone whose loss was told and whose episode then closed silently
  (it was away 36 h) is not told again when it wakes up still switched off, as long as another phone protects (access +
  modules on, heard from in the last 36 h): the partner already knows, and was never told "back on". It is told again
  when nothing else protects any more, or after it was approved in between. Before, an old iPhone in a drawer that
  woke every few days raised "protection was switched off" each time.
- **One phone (review 2 #7).** The "about another phone" branch (end silently, open a new episode) needs another
  non-replaced device, so a report stored while the same iPhone's approved check-in ran is joined, as before B3.

Known, not changed (pre-B3 behaviour, a fix would change what the installed iPhone app sees; owner to decide):
- **Retried reports (review 2 #5).** `report_tamper_event` (20261209000200) stores and pushes an identical retry twice,
  and a retry that arrives after access was approved again opens a new false episode. The Android TamperQueue asks the
  server first (`hasTamperReport`), which covers the normal case. Ready-made rule if wanted: per-user advisory lock
  (`ungoon:heartbeat:`), then return the existing event of this user with the same kind, detected_at, module, slot,
  change, levels, effective_at and mismatch_count (`is not distinct from`, also resolved ones) with `notify = false`,
  before the 100-per-day check. It changes the iPhone's answers only for such retries.
- **Scan race (review 2 #9).** A check-in that commits while `watchdog_scan` runs, after more than 36 h of silence,
  still produces a silence alert followed by "back online". Same before B3. Possible fix: take the per-user heartbeat
  lock in the scan and re-read `watched_check_in` before alerting.

Agent-only test hook (local stack only, never shipped): `supabase/snippets/move_heartbeat_37h.sql` moves one
`@ungoon.test` user's newest heartbeat (and pairing baseline) to 37 h ago and runs `watchdog_scan()`; usage in its
header.

## Tests

- pgTAP (`supabase test db`): 14 files, **992 assertions** (2026-12-15, local; `81_partner_view_consent` is PA-8; 947 before it, 936 after the build9 + squads merge, +11 for `last_complete_week` / `next_owner_id`). Components: R2-2 `71_streak_upload` adds 50 and `10_rls` 1 (no stale streaks for a new partner); Squads `80_squads.test.sql` 184 (grants/RLS, D7 column and reader checks, create/invite/lookup/join incl. single
  use, 3-open and 8-cap limits, one squad per user, reveal rule, mood consent and opt-out, join-week cut-off, week
  window, streak increment once / on leave / exempt joiners /
  `last_complete_week` and `next_owner_id` in the reader / 0 after a missed week / Forming freeze, stats and
  share_streak, cheer limits, digest queue + idempotence + held week-complete rows, outbox CHECKs, day truncation and
  delete-on-delivery, removal bar, block both ways, owner promotion, retention, export without blocks against me,
  delete). 709 assertions at build 8 (2026-12-12). The breakdown below covers the
  first 7 files (410 assertions); files `60_account_and_pairing`, `61_device_tokens`, `62_contract_gaps` (build 6)
  and `70_build8` (build 8) are not broken down yet — privacy/grants scan incl. the pinned column allowlist
  (14), constraints (39), RLS matrix positive + negative incl. other user, anon, ex-partner after unpairing, the
  overall partner view and a NEW partner who must not see the earlier pairing's history (90), state machines,
  outbox, fixed threshold, SOS, weakening requests, invite brakes, retention and watchdog (105), partner notices
  (PA-5 Home card: recipient-only RLS incl. ex-partner after unpairing, one notice for the counterpart and none for
  the caller in both roles, none for a withdrawn invite, list/dismiss, name snapshot, shape checks, 30-day retention
  + cron job, cascade on account deletion) (45), fixed 36 h threshold (CHECK, default, column grants, 42501 without
  a threshold_raised event, own-profile insert, `partner_overview` = 36, watchdog skips zero-module users but alerts
  never-checked-in ones, weakenings still notify, a no-module user can pair) (37), Safari content blocker
  (`50_web_blocker.test.sql`: enum / column / index / function shape and grants, one open `web_blocker_off` episode
  per user, heartbeat `off` → one episode + one partner alert, `on` → resolve + `protection_restored`, `not_set_up`
  → resolve silently, another device still `off` keeps the episode open, `fault` / no state → nothing, the 9-argument call of older app versions still works, device report and
  heartbeat share the episode, partner read as kind + times only, unpaired user, retention keeps an open episode)
  (80).
- Deno (`deno test`): **99 tests** with PA-8 (2026-12-15); 96 after Squads K2 (2026-12-15; `tests/squad_test.ts` 14: validation incl. no
  names / free text / module kind, one RPC per action, code hashing, join / remove drains, checkin / cheer / leave
  never drain, error mapping, log privacy, push keys without kindKey, the discreet Rough variant, `week_count`, the
  digest drain via tamper-watchdog). **60 tests** at build 8 (2026-12-12; the list below predates builds 6–8) — validation (unknown fields rejected, every weaken_change), error mapping, log
  sanitising (no module kinds), push payload allowlist + discreet / overall mode, `web_blocker_state` /
  `web_blocker_off` input rules and payload, outbox row mapping, APNs ES256
  token verified with a key generated at test time, sender status mapping, and every handler with fake deps
  (auth, limits, outbox drain/lease settlement/retry).

- **B3 Android (2026-12-17, local):** pgTAP 1205 assertions in 16 files (`91_android.test.sql`: iPhone calls
  unchanged, address validation and takeover, grants, iPhone + Android on one account and reinstalls for permission, silence and
  partner view, retry per platform, export and deletion with Google only and Apple + Google). Deno 119 tests
  (`tests/fcm_test.ts`: fake Google with success, unregistered, 401, 429, 5xx, no credentials; payload; mixed devices).
- **B3 second review (2026-12-18, local):** pgTAP 1231 assertions in 16 files (`91_android.test.sql` section 9b: watch
  ends with the pairing, no repeated alert from a phone in a drawer, report hold counted from the report, the one-iPhone
  race, at most 10 Android addresses, `register_device_token` over an Android row). Deno 121 tests (sender mismatch
  never pauses, settles without retry, deleted only after a working send). One-iPhone comparison of the old bodies
  against the new ones on random histories (check-ins, reinstalls, reports, time, scans, delivery, unpair / pair):
  see the report of that day; no difference.

## Android support: deploy steps (B3) — NOT DONE
Nothing of this is on the hosted project. The order is safe for the installed iPhone app; each step works without the
next one.
1. **NOT DONE** Database first: `20261217000100_android_support.sql`. Old calls keep working:
   `record_heartbeat` gets one optional argument, the others keep their signature. A person with one iPhone gets the same
   answers as before, also across a reinstall. With several iPhones on one account the answers change as described under
   "Several devices". The functions that are live today keep working on the new schema.
2. **NOT DONE** Then the functions that send pushes: `pairing`, `unlock-request`, `unlock-respond`, `heartbeat`,
   `tamper-report`, `sos`, `squad`, `tamper-watchdog` (and `revoke-apple`, refactor only). **Never before step 1:** the
   new sender reads the new columns and would fail for iPhones too.
3. **NOT DONE** Check with the iPhone app: one push arrives, one check-in is accepted. Android is still a no-op.
4. **NOT DONE** Firebase project and a service account of its own with the role Firebase Cloud Messaging API Admin, then
   the function secret `FCM_SERVICE_ACCOUNT` (the JSON; never in git or chat).
5. **NOT DONE** Auth: Google provider, linked to the same account by verified email. Privacy policy: Google as push and
   sign-in processor; Supabase copies the Google name and picture address into the auth record.
6. **NOT DONE** Only then an Android build that calls `register_android_push` and sends `platform: "android"` with every
   check-in (the live `heartbeat` function refuses that field until step 2).
Back out: deploy the previous functions again; the migration can stay (additive). With Android rows present, delete
those first, the old sender does not know them.

## Open items
- PR-4 account deletion/export: built in build 6 (`delete_my_account`, `export_my_data`, migration `20261210000100`,
  deployed 2026-12-10). Not yet proven on the hosted project: `delete_my_account` removing the `auth.users` row.
  Apple token revocation on account delete (App Store guideline 5.1.1(v)): `revoke-apple` deployed 2026-12-13
  (v1). It needs no new key or secret: it reuses the APNs key and secrets. Left: check that Sign in with
  Apple is ticked on key `2M6C6FQQCG`, TestFlight build 9 with the app side (owner uploads) and RT-18
  (docs/APPLE-ACCOUNT-DAY.md step 8.2).
- PA-5 (owner decision 2026-12-04): unpairing is always allowed and immediate for either side at every level, with
  no LV-11 gate; `end_partnership` ends at once, cancels pending requests and queues the tamper-style
  `partner_unpaired` push plus one `partner_notices` row for the other person (M1-UnpairedCard on Home).
  `unpair_with_lockdown` is retired: migration `20261204000100` rejects it in every
  `weaken_change` column (the enum value stays, Postgres cannot drop it cheaply), and the API, `validate.ts` and
  UngoonCore no longer know it.
- Port binding (above) — `lan-guard.sh` is ready; applying it is an owner decision.
