---
type: plan
status: draft
created: 2026-12-13
updated: 2026-12-15
project: Ungoon
aliases: ["Squads", "Squads v1.0", "Step R2-11"]
tags: [ungoon, roadmap, round-2, squads, privacy]
---
# Squads (v1.0)

> [!success] ✅ 2026-12-13: Squads move before the first App Store release
> Owner decision in the planning session of 2026-12-13 (recorded 2026-12-13 night by the K0 spec pass in the brief §2 callout and [[research/weekly-log]]). It overrides [[00 Product Brief]] §2 "Later" ("Squads (v1.1)"), [[04 PRD]] §8 ("v1.1 … stub only") and [[03 Tech Architecture]] §6.3/§9 ("v1.1, no API"). The owner also said the roadmap fillers come first: Squads are step **R2-11** in [[10 Round 2 to release]].

> [!success] ✅ 2026-12-15: the squad screen is live; only pushes wait for the 18:00 digest
> Owner decision of 2026-12-15. `squad_overview()` returns the **current** state every time K1 is opened or refreshed: Weekly check-in ✓, shared moods (after my own answer, D5), "could use some encouragement this week", overall streaks and the squad streak appear as soon as the server has them. There is no daily snapshot of the screen. **Only the three wellbeing pushes** (`squad_rough_week`, `squad_cheer`, `squad_week_complete`) wait for the 18:00 Europe/Zurich digest. Consequence, stated honestly in §6 item 4: a member who opens K1 often can narrow down roughly when a friend answered; the server still stores no time of day for an answer, and no push fires at the moment of an answer.
> Recorded the same day (2026-12-15, R2 batch 2): D14 (`share_streak` default on is intended) and D15 (unpairing deletes the requester's per-kind streak counts, ST-3).
> Later the same day (2026-12-15, batch 3): **D16** no `squad_stats` upload while "Share my streak" is off (our recommendation, adopted by the owner).

> [!summary] What this is
> The final Squads design: stories, screens, data model, privacy proof (D7), API, push keys, slices, tests, safety, Free/Pro, risks, one owner question, and a hand-off prompt. It merges two design passes and three reviews (see [Review notes](#review-notes)).
> **Brief D6** ([[00 Product Brief]] §D6): "Squad (3–8 friends): shared streaks, a weekly check-in, group challenges and a light 'who's struggling' signal (only if the person opts in)."
> **D7 is a hard rule:** the backend never learns which app, site, domain or category was blocked or opened. Squads share counts, states and coarse dates only.
> Written read-only on 2026-12-13 (another agent was working in `~/ungoon`, branch `feat/apple-revoke` @ `64a3bf4`). Repo paths are relative to `~/ungoon`. Claims are **verified** (source) or **UNVERIFIED**.

---

## 1. Scope in plain words

- **One squad per user.** 3–8 members. Below 3 the squad is **Forming** (names and "Invite N more" only).
- **No squad name** (no free text): the app shows "{owner}'s squad".
- **Shared streaks:**
  - Each member's **own overall streak**: the longest current streak across all their modules, as a plain number, no module kind. It is the same rule as the partner `partner_view='overall'` branch, which takes `max()` over all of the user's `streak_counts` rows with no `enabled` filter (`backend/supabase/migrations/20261203000300_functions.sql:265-268`). Shown only if the member keeps "Share my streak" on.
  - A **squad streak**: consecutive ISO weeks in which every member who was in the squad since that Monday did the Weekly check-in. A relapse never breaks it.
- **Weekly check-in:** Good / Mixed / Rough / Just checking in. One per ISO week, changeable within the week. Always called "**Weekly** check-in" so it never collides with the 36 h check-in (D6, [[04 PRD]] TA-3).
- **"Rough week" signal:** opt-in, default off. With it on, a Rough answer tells the squad once that week. Never derived from resets, unlocks, silence or SOS.
- **Cheer:** one preset push to a member.
- **Leave / Remove (owner) / Block / Report.**
- **Not in v1.0:** group challenges (owner question 1), chat, free text, leaderboard, Realtime, and any partner power (unlock approval, weakening approval, tamper, silence or hard-moment alerts stay partner-only, D5/D6). The partner stays 1:1 ([[04 PRD]] PA-6).

## 2. Decisions taken in the design (defaults; the owner may overturn any)

| # | Topic | Decision | Why |
|---|---|---|---|
| D1 | Screen prefix | **K1–K6** | K is free (grep of vault and repo); C reads like the Commit level |
| D2 | Invites | **Any member invites; codes single-use; max 3 open codes per squad; members + open codes ≤ 8** | Cold start is the biggest risk. Single-use stops a leaked code from letting strangers in. Every member gets a "joined" push, so nobody joins unseen; the owner can Remove |
| D3 | Code lookup | **Shows the inviter's name only** | A member count would reveal squad size to anyone holding a code. Matches PA-2 |
| D4 | Rough signal | **A Rough answer with the opt-in on → one `push.squad_rough_week` per member per week, delivered in the daily digest slot (§7). No button on X.** The "could use some encouragement this week" line on K1 shows **live** as soon as the answer is stored (✅ owner 2026-12-15); only the push waits for the digest | No real-time "struggling now" moment, and Get help (FL-08) stays one path. Crisis contact stays X5 "Message {partner}" plus helplines. Decoupled from `send_sos` / `sos_pings` |
| D5 | Mood visibility | **The mood is stored on the server only if the member opted in. Others see it only after they answered themselves.** K4-Done offers the toggle once ("Let your squad see how your week went?") | Brief D6: "only if the person opts in". One toggle covers the whole answer, so a hidden Rough cannot be inferred from a gap |
| D6 | Squad-streak engine | **No streak cron.** `squads.streak_weeks` and `last_complete_week` update in the same transaction as the answer, and are re-checked on leave/remove (a leave can complete a week). The reader shows 0 if `last_complete_week` < previous Monday. On Forming→Active, set `last_complete_week` = previous Monday when `streak_weeks > 0`, so Forming weeks freeze the streak | Fewer moving parts; idempotent per `(squad, week)` |
| D7 | Overall-streak source | **Kind-free `squad_stats` row**, not `streak_counts` | [[04 PRD]] ST-3 limits the per-kind upload to paired users. Squad-only users must not start uploading module kinds |
| D8 | Push set | **5 values:** `squad_member_joined`, `squad_rough_week`, `squad_cheer`, `squad_removed`, `squad_week_complete` | Week-complete is the main positive loop. Enum values are permanent; frozen in K0 |
| D9 | Removal | **`squad_removals(removed_on date)`, 30-day rejoin bar** | Day grain is enough |
| D10 | Check-in retention | **Delete rows with `week_start` < current Monday − 14 days** | Only the current and previous week are read |
| D11 | Mood enum | **`squad_week_mood` ('good','mixed','rough')**, null = "Just checking in" (or not shared) | Low effort ritual |
| D12 | Age | **✅ Owner 2026-12-13: no separate Squad age gate.** Squads follow the app's own minimum age (set in R2-9). No `p_adult`, no K2-AgeConfirm | Nothing in the design needs it: invite-only, no free text besides display names, report/block present |
| D13 | Lookup errors | Expired, used, full, removed < 30 days, or blocked either way → one generic `invalid_code` | Reveals neither size nor blocks |
| D14 | `share_streak` default | **✅ Owner 2026-12-15: default ON is intended** (SQ-13). Brief D6's "only if the person opts in" refers to the "who's struggling" signal (the Rough-week opt-in, D4/D5, default off), not to the shared streak number. Turning "Share my streak" off hides the number at once | Brief D6 lists "shared streaks" as the squad's core; the opt-in clause belongs to the struggling signal |
| D15 | Unpairing and server streak counts | **✅ Owner 2026-12-15 (recorded):** when an active pairing ends, the **requester's** per-kind `streak_counts` rows are deleted in the same transaction (`end_partnership`, R2-2 migration `20261213000100_streak_upload.sql`, built on the build-9 branch; hosted deploy status not checked here). Squads are unaffected: they read only the kind-free `squad_stats` (D7) | [[04 PRD]] ST-3: per-kind counts exist only for the partner; nothing stays on the server after unpairing, and a later partner never sees stale rows |
| D16 | Squad stats upload while "Share my streak" is off | **✅ Owner 2026-12-15 (our recommendation adopted; the owner deferred to it):** the app does **not** call `publish_squad_stats` while `share_streak` is off. When it is switched back on, the app publishes at once (same call as SQ-16, not waiting for the day close). Already in the app code on branch `nuc/squads` (`AppModel.squadSharesStreak`, `AppModel.swift:109-112`; read-only check 2026-12-15, not yet proven on a phone). What happens to the last row already on the server when it is switched off is not decided: it stays hidden by the reader (`squad_overview()` shows the number only with `share_streak` on) and is deleted on leave or account delete as today; deleting it at switch-off in `squad_set_sharing` is a possible extra (**Proposed — owner to confirm**) | Data minimisation: nothing is sent that no one may see; the privacy policy can say the number is sent only while sharing is on ([[12 Legal and review pack]] §1) |
| D17 | Notification ask after create or join | **✅ Owner 2026-12-15:** after a successful squad create or join the existing one-button pre-prompt is offered **once**, only if the system was never asked (`O7-Squad`; timing and EN + DE copy in [[06 Wireframes]] O7, flow FL-11 step 6a; copy Proposed) | Without permission neither squad pushes nor the Sunday reminder (SQ-6) arrive |

## 3. User stories (new [[04 PRD]] §6 "F6b · Epic SQ: Squads")

All v1 · backend · iOS unless noted.
- **SQ-1 Create.** Given I am signed in and not anonymous (ON-5), in no squad, when I tap "Start a squad" on K2, then a Forming squad exists with me as owner. In a squad, "Start" is hidden. Without an account, P2 runs first.
- **SQ-2 Invite.** Any member of a squad with (members + open codes) < 8 gets an 8-character code and a link: PA-1 alphabet, stored as sha256 only, 24 h, single-use, max 3 open per squad. Codes are unique across `partnerships` and `squad_invites`. A full squad shows K3-Full.
- **SQ-3 Join via P4.** `lookup_invite` (`backend/supabase/migrations/20261210000200_contract_gaps.sql:21`) gains `kind: partner|squad`. For a squad code I see only "{inviter} invites you to their squad", and the K2 shared-data list. D13 errors → P4-Error. Already in a squad → P4-InSquad (client-side first). Brakes shared with PA-2 via `invite_attempts` (10 failures per hour per account, 300 per hour globally; `functions.sql:115-133`). Existing members get `push.squad_member_joined`.
- **SQ-4 Forming/Active.** Below 3: names and "Invite N more" only. At 3: Active from the current week. Below 3 again: Forming, streak frozen (D6).
- **SQ-5 What members see** (enforced in the reader; **live**, ✅ owner 2026-12-15: K1 shows the current state each time it is opened or refreshed, no daily snapshot). Per member: display name, role, "Weekly check-in ✓ / not yet", the mood (D5), the overall streak ("—" if `as_of` is older than 7 days or the member shares no streak), and "could use some encouragement this week" (opt-in and Rough). Sorted by name. **Never shown:** module kind, slot, level, lock end, modules-on count, protection or authorisation state, heartbeat or "active", unlocks, tamper, SOS, any time of day, anything from before my join week. *The 7-day staleness is deliberate and differs from ST-4's 36 h partner rule: squads are a weekly ritual, not a tamper channel.*
- **SQ-6 Weekly check-in.** Stored as `week_start` (a Monday), never a time. The server accepts only the current ISO week ±1 day against `now()`. With the opt-in off, the server stores the check-in **without** the mood; the device keeps my own answer locally. Local `UNCalendarNotificationTrigger`s remind me Sunday 18:00 if I have not answered (no server involved). Built 2026-12-15: the next **4** unanswered Sundays are scheduled, because one repeating trigger cannot skip an answered week; a member removed while the app stays closed can still get up to 4 reminders. My own answer on the phone is part of the erase set in T7, and its confirmation names it (✅ owner 2026-12-15, [[04 PRD]] PR-4).
- **SQ-7 Squad streak.** Incremented once per `(squad, week)` when the last required member answers, or when a leave/remove completes the week. Members who joined during week W are exempt for W. Each member then gets one `push.squad_week_complete` with the count, in the next digest slot.
- **SQ-8 Rough-week signal.** Toggle off by default. On + Rough → one `push.squad_rough_week` per member per week (digest slot). Turning it on applies from the next answer (K4-Done may resend the current week once). Turning it off nulls my stored mood for the current and previous week at once and hides the flag. Never derived from resets, unlocks, silence or SOS. `send_sos` unchanged (SO-4).
- **SQ-9 Cheer.** `push.squad_cheer`, digest slot. Limits: 1 per sender→recipient per day, 20 per squad per day.
- **SQ-10 Leave.** Silent and immediate. My check-ins, cheers and `squad_*` outbox rows (as subject or recipient) are deleted. An AFTER DELETE trigger on `squad_members` promotes the member with the earliest `joined_at` when the owner leaves and deletes an empty squad. `squad_stats` is deleted when I leave. Also runs on account delete.
- **SQ-11 Remove (owner).** Immediate loss of access (as PA-5), a neutral `push.squad_removed` (sent at once), and a 30-day rejoin bar for that squad.
- **SQ-12 Block and report.** Block: neither person can join a squad the other is in (generic error); the blocker is offered "Leave the squad"; the blocked person is not told. Report: opens Mail to the published support address with opaque ids; T7 lists the contact (App Review 1.2, see §11).
- **SQ-13 Share my streak.** `share_streak` defaults to on (D6 "shared streaks"; intended, ✅ owner 2026-12-15, D14). Off hides the number at once, and the app stops uploading `squad_stats` until it is on again; switching it on publishes at once (D16, ✅ owner 2026-12-15).
- **SQ-14 No partner powers.** A squad never approves unlocks or weakening and never gets tamper, silence or hard-moment alerts. Squads never touch a partnership. A partner who is also in my squad sees a strict subset of P5 there.
- **SQ-15 Account.** Delete runs SQ-10. `squads.created_by` becomes nullable `on delete set null` (fixes the cascade at `core_schema.sql:146`, which today deletes the squad for everyone when its creator deletes their account). Export (PR-4) includes: membership, my check-ins (incl. `rough_pushed`), opt-in flags, my `squad_stats`, invites I created (without hashes, like partner invites), blocks **I** made, counts of cheers sent and received. Blocks **against** me are never exported (that would reveal them; documented in PR-4).
- **SQ-16 Squad stats upload.** Squad members **with "Share my streak" on** call `publish_squad_stats(current, best, as_of)`, kind-free, from the same day-close hook as R2-2's `publish_streak_counts` (`AppModel.swift:300-302, 473-475`), after joining, once per launch and right after "Share my streak" is switched on (D16). With it off, no upload. The server refuses callers who are in no squad. (The per-kind `publish_streak_counts` is roadmap step R2-2, not part of Squads.)

## 4. Screens (new [[05 User Flows]] §1 block "K · Squads", flow **FL-11**; [[06 Wireframes]] adds a section after P)

| ID | Screen | States |
|---|---|---|
| K1 | Squad home | K1-None (Start → K2 · Join → P4), K1-Forming (prominent Invite), K1-Active, K1-WeekComplete (Reduce Motion aware), K1-Removed, K1-Offline, K1-Error |
| K2 | Start a squad | K2-Explain (shared-data list from the same allowlist as T7, and plain copy: "Everyone in your squad will know you use {{APP}}." plus "Your streak can show that a relapse happened, never which vice"), K2-NeedsAccount (→ P2), K2-Creating |
| K3 | Squad invite (clone of P3) | K3-Ready, K3-Expired, K3-Full, K3-Offline, K3-Error |
| K4 | Weekly check-in sheet | K4-Ask, K4-Confirm ("Your squad will see: …"), K4-Done (one-time share offer, D5) |
| K5 | Member sheet | K5-Default (Cheer · Block · Report; + Remove for the owner), K5-CheerSent, K5-CheerLimit, K5-ConfirmRemove, K5-ConfirmBlock |
| K6 | Squad settings | K6-Default (Share my streak; "Let my squad see my weekly answer. A Rough answer shows on the squad screen and sends them one notification that evening." (copy changed 2026-12-15 for the live screen; was "…tells them once that evening."); what is shared; Leave; Report), K6-ConfirmLeave, K6-ConfirmLeaveOwner ("{name} becomes owner") |

- P4 gains **P4-Squad** (confirm, with the same "will know you use {{APP}}" line) and **P4-InSquad**. Full, banned and blocked reuse P4-Error.
- T1 gets a live row, replacing the stub at `SettingsViews.swift:55-62` and its strings in `Localizable.xcstrings` (around :9943-9970).
- P1 gets a "Squad" section.
- Push taps open K1 (one squad per user, no id needed). X is unchanged (D4).

## 5. Data model

Two migrations: first enum-only (`alter type … add value if not exists`, as in `20261212000100_build8.sql:22` and `20261209000100_web_blocker_enums.sql`), then the schema. Closed types only.

**Enums**
- `notification_type` += the 5 values in D8 (permanent).
- New `squad_week_mood` ('good', 'mixed', 'rough').

**`squads`** (stub at `core_schema.sql:143-157`)
- `created_by` nullable, `on delete set null`.
- Add `active_since date`, `streak_weeks smallint not null default 0 check (streak_weeks between 0 and 5300)`, `best_streak_weeks smallint` (≥ current), `last_complete_week date`.

**`squad_members`**
- Add `share_streak bool not null default true`. Keep `share_struggling_signal bool default false` (the K6 opt-in).
- Unique index on `user_id` (one squad per user). Partial unique index: one owner per squad.
- AFTER DELETE promote/delete trigger (SQ-10).
- The 8 cap (members + open codes) is enforced in definer functions under `pg_advisory_xact_lock(hashtext(squad_id::text))`.

**New tables** (RLS on, no client grants, **every user FK `on delete cascade`**)
- `squad_invites`: `id`, `squad_id` (cascade), `created_by` (cascade), `code_sha256 text check (code_sha256 ~ '^[0-9a-f]{64}$')` unique, `expires_at`, `used_at`.
- `squad_week_checkins`: `user_id` (cascade), `squad_id` (cascade), `week_start date check (extract(isodow from week_start) = 1)`, `mood squad_week_mood null` (null unless the opt-in was on), `rough_pushed bool not null default false`. PK `(user_id, week_start)`. No timestamp.
- `squad_stats`: `user_id` pk (cascade), `overall_current int check 0..36600`, `overall_best int` (≥ current), `as_of date`, `updated_at`. No kind.
- `squad_cheers`: `squad_id` (cascade), `from_user` (cascade), `to_user` (cascade), `cheered_on date`, `pushed bool default false`. PK `(from_user, to_user, cheered_on)`. CHECK from ≠ to.
- `squad_removals`: `squad_id` (cascade), `user_id` (cascade), `removed_on date`. PK of both.
- `user_blocks`: `blocker_id` (cascade), `blocked_id` (cascade), `created_at`. PK of both. CHECK they differ.

**`notification_outbox`** (`core_schema.sql:318-340`)
- New typed column **`week_count smallint check (week_count between 1 and 5300)`**, null unless `type = 'squad_week_complete'`. (`minutes` cannot be reused: it is checked 1..72, `:337-339`. A jsonb payload would break PR-1.)
- CHECK: `squad_*` types require `module_kind`, `weaken_change`, `level_from`, `level_to` and `minutes` to be null.
- `squad_removed` uses `subject_id = module_owner_id = recipient` (both NOT NULL, `:322-323`).
- For `squad_*` rows, `created_at` is truncated to the day. **Sent `squad_*` rows are deleted right after delivery**, not kept the usual 30 days (`functions.sql:736-738`).

**RLS**
- Revoke the direct `grant select on squads, squad_members` (`rls.sql:82`). Keep the policies (`:117-121`) and `is_squad_member` (`:42`) as defence in depth.
- Update `tests/10_rls.test.sql` (:21-22, 51, 105-106, 120).
- No direct DML anywhere. **Display names come only from `squad_overview()`.** Never add a `profiles` policy based on `is_squad_member` (`profiles` also holds `partner_view`, `discreet_notifications` and the heartbeat threshold).

**Retention** — a new `ungoon_private.prune_squads()` function (not inside `prune_partner_notices()`, which only deletes notices; its job is `ungoon-partner-notices-retention`, `partner_notices.sql:107`), on the same daily schedule:
- check-ins: D10 rule · cheers: 14 days · invites: expiry + 1 day · removals: 30 days · blocks: until unblock or delete · stats: deleted on leaving (always) · sent `squad_*` outbox rows: at once (belt and braces).

**Allowlist:** every new column in `backend/privacy-allowlist.json`, the pgTAP `00_privacy_and_grants` test-13 list, and [[03 Tech Architecture]] §6.4. `$notes`: `code_sha256` is a hash only. §6.4 Exception 1: display names now reach up to 7 people.

## 6. D7 proof

1. Every new column is a uuid, enum, bool, bounded int, date, timestamptz or hex hash. None can carry an app, site, domain, category, token, Custom label or free text. pgTAP tests 2/3/13 enforce this.
2. No squad table has `module_kind`. The reader never selects `streak_counts`, `module_states`, heartbeats, `sos_pings`, `unlock_requests` or `tamper_events`; its return columns are pinned in pgTAP.
3. The outbox CHECK keeps kinds out of squad rows; squad push keys are built without `kindKey` (`functions/_shared/push.ts:65-67`).
4. **Timing (reworded 2026-12-15 for the live screen, ✅ owner):** check-ins are **stored** at week grain (no timestamp column); cheers and removals at day grain; `squad_*` outbox rows day-truncated and deleted on delivery. Cheer, rough-week and week-complete **pushes** go out in **one daily digest slot** (§7), so no push reveals the moment someone answered or cheered, and the stored data holds no time of day. **The squad screen itself is live** (SQ-5): a member who opens K1 before and after a friend's answer learns that it happened in between. That is accepted by the owner; we do not claim that members cannot learn roughly when someone answered. The server's request logs (Supabase edge, IP and time, [[03 Tech Architecture]] §6.4 layer 5) are outside the schema and are covered by the privacy policy. Only `squad_member_joined` and `squad_removed` pushes are immediate; they carry no wellbeing information. `squad_stats.updated_at` is never shown to members.
5. **The mood is stored only with consent** (SQ-6/SQ-8), revocable, and nulled when revoked.
6. Join-week cut-off, immediate loss of access on removal, a lookup that names only the inviter.
7. Squad-only users upload no module kinds (D7 table; today's uploads are gated on `hasPartner`, `AppModel.swift:2019, 2036`; `publish_streak_counts` gets a server-side pairing check in R2-2).
8. **Nothing claims anonymity.** At n = 3 everything is named, honestly. What a squad *does* learn, by design: that you use {{APP}} (the app name and the fixed module set `social, gaming, gambling, porn, custom`, `core_schema.sql:23`, hint at the vice), and from a streak drop that a relapse happened, not which vice. K2 and P4-Squad say so plainly.

## 7. API

**Reader:** `squad_overview()`, `security definer`, `stable`, `search_path = ''`, called through `PartnerTransport.rpc`. **Live** (✅ owner 2026-12-15): it reads the current rows on every call (K1 open, pull to refresh, push tap); it never serves a daily snapshot. Returns `state`, `role`, `member_count`, `streak_weeks` (computed, D6), `best_streak_weeks`, `last_complete_week` (a Monday; this or last week only, never from before my join week; drives K1-WeekComplete, which stays until "Nice"), `next_owner_id` (owner only, no join time; built 2026-12-15, migration `20261215000100`), and per member `user_id`, `display_name`, `role`, `is_me`, `checked_in`, `mood | null`, `overall_current | null`, `needs_encouragement bool`. Stats are null while Forming. Non-members get `UG_NOT_FOUND`.

**Edge Function `squad`:** action-switched, cloned from `functions/pairing/handler.ts` (`handle` at :20-105). Each action calls one RPC, then `drainOutbox`. Unknown fields rejected ([[03 Tech Architecture]] §6.4 layer 4). Logs are enum-only.

| Action | RPC |
|---|---|
| create | `squad_create()` |
| invite | `squad_invite_create()` |
| join | `squad_join(p_hash)` — same lock and brake as `accept_invite` |
| leave | `squad_leave()` |
| remove | `squad_remove_member(p_user)` |
| checkin | `squad_checkin(p_week_start, p_mood)` (stores the mood only if the opt-in is on) |
| set_sharing | `squad_set_sharing(p_share_streak, p_signal)` |
| cheer | `squad_cheer(p_user)` |
| block / unblock | `user_block(p_user)` / `user_unblock(p_user)` |

**Plain RPC:** `publish_squad_stats(p_current, p_best, p_as_of)` (refuses non-members).

**Digest:** a scheduled job at 18:00 Europe/Zurich, following the existing heartbeat-cron Edge Function pattern ([[00 Product Brief]] F8): `ungoon_private.squad_queue_digest()` turns pending cheers (`pushed = false`), first Rough answers (`rough_pushed = false`, opt-in on) and newly completed weeks into outbox rows, then drains them and deletes the sent rows. Exact wiring settled in K1/K2.

**Other changes:** extend `export_my_data` and `delete_my_account` (`account_rpcs.sql:25, 174-178`); OpenAPI `/functions/v1/squad`, `squad_overview`, the lookup `kind`, export rows (`api/openapi.yaml:1855, 1918`); remove "Squads endpoints (v1.1)" from [[03 Tech Architecture]] §9.

**Push keys** (`functions/_shared/push.ts` + `validate.ts`, en + de, `scripts/check-push-keys.sh`)

| Key | Recipient | Args | Delivery |
|---|---|---|---|
| `push.squad_member_joined` | existing members | name | immediate |
| `push.squad_rough_week` | other members | name | digest |
| `push.squad_rough_week.discreet` | other members, when the subject has PR-5 discreet notifications on | none ("Someone in your squad could use encouragement") | digest |
| `push.squad_cheer` | recipient | name | digest |
| `push.squad_removed` | removed person | none | immediate |
| `push.squad_week_complete` | all members | `week_count` | digest |

No push for leave, owner change or a normal check-in. APNs category `SQUAD`, no actions.

## 8. Privacy label and policy (done in K1, not only at release)

Brief D7 and [[04 PRD]] PR-6 require label and policy to change with the schema. In K1, update the draft in `docs/APPLE-ACCOUNT-DAY.md` §12 step 5:
- **Usage Data → Other:** Weekly check-ins, cheers, squad streak counts.
- **Weekly mood:** declare conservatively under Sensitive Info or Health; which category Apple expects is **UNVERIFIED**. Likely health-adjacent data under GDPR Art. 9 / revFADP (**UNVERIFIED**, legal reading).
- **Name:** now shown to up to 7 other users.
- **Policy:** names other squad members as recipients of display name, check-in state, shared mood and shared streak.
- Add "squad memberships and Weekly check-ins (mood only with consent)" to the Brief D7 list and PRD PR-1 (K0).

## 9. UngoonCore, iOS and tests

**UngoonCore** (Foundation only, Linux `swift test`)
- `SquadRules`: overall = max current streak over all modules; ISO week start in local time (DST and New Year safe); "—" after 7 days stale; Forming below 3; the reveal gate.
- Payloads `SquadCheckInPayload`, `SquadCheerPayload`, `SquadStatsPayload`, added to the `PayloadPrivacyTests` allowlists.

**App**
- A separate `SquadService` protocol (do not widen `PartnerService`). `LiveSquadService` on `PartnerTransport`, wire structs in `LiveWire.swift`, errors in `LiveErrorMapping.swift`. `FakeSquadService` (NFR-6) with a debug clock for week boundaries.
- `@Observable SquadStore`: None → Forming → Active.
- Views K1–K6, P4/T1/P1 changes, en + de strings, NFR-8 (44 pt, VoiceOver labels for moods, Reduce Motion). The own mood is kept on the device (App Group defaults), not read back from the server.
- `publish_squad_stats` registered as the second publisher in R2-2's day-close hook; skipped while `share_streak` is off, called at once when it is switched on (D16).

**pgTAP `80_squads.test.sql`** (`70_build8.test.sql` already exists) plus edits to 00/10/60:
- no direct access; anon and non-members denied; a squad member cannot `select` another member's `profiles` row
- pinned reader columns; stats null while Forming; reveal gate; mood stored null with the opt-in off; opt-out nulls current and previous week; `share_streak` off
- join-week cut-off
- cap under concurrent joins; one squad per user
- invites: single-use, 3 open, no collision with partner codes, shared brake, generic errors
- week window ±1 day; increment once; increment on leave; freeze across Forming; 0 after a missed week; one outbox row per recipient
- Rough push once per week; discreet key when the subject is discreet
- outbox CHECK; `week_count` typed and bounded; `squad_*` `created_at` day-truncated; sent rows deleted
- digest queue: cheers, rough, week-complete
- cheer limits
- promote/delete trigger on leave and on delete; `created_by` regression
- 30-day removal bar; block both ways
- `publish_squad_stats` refuses non-members; stats deleted on leave
- retention (`prune_squads`); export (no blocks against me) and delete: after `delete_my_account` no squad table and no `squad_*` outbox row references the user; test 13

**Deno:** unknown-field reject, drain called, no `kindKey` for squad types, discreet variant, `check-push-keys.sh`.

**Swift:** rules, payload privacy, `LiveSquadServiceTests` with `FakePartnerTransport`, store transitions.

**Device (K6):** at least 3 iPhones, each with its own Apple ID: create → invite → join → active → check-in reveal → week complete (across a real Sunday→Monday) → Rough push in the digest → cheer → remove, leave, block → account delete.

## 10. Safety and App Review

- **App Review 1.2** (user-generated content): filter, report, block and a published contact. Verified by the design scout at https://developer.apple.com/app-store/review/guidelines/ on 2026-12-13 (not re-fetched here). Squads have no free text, so there is nothing to filter; Report and Block are built anyway, and the contact goes into T7 and the listing. Whether display names alone count as UGC is **UNVERIFIED**.
- **Age:** no Squad-only gate (D12, ✅ owner 2026-12-13). The app's age rating comes from Apple's questionnaire in R2-9; how it treats invite-only groups is **UNVERIFIED**. **Squads are free in v1.0** (✅ owner 2026-12-13).
- **No crisis duty on the squad:** the Rough signal is encouragement, not an emergency channel. Get help (X) is unchanged and offers the partner and helplines.
- **Review demo:** reviewers need 2–3 Sign in with Apple accounts to see a squad; covered in [[10 Round 2 to release]] R2-9.

## 11. Free vs Pro

- Squads are **free in v1.0** (✅ owner 2026-12-13, [[10 Round 2 to release]] R2-0 Q1). No StoreKit dependency, no entitlement column.
- If a later Pro comes, it may gate only *creating* extras (for example a second squad). Joining is never gated.

## 12. Slices

| # | Slice | Size | Host | When |
|---|---|---|---|---|
| K0 | **Vault part done 2026-12-13 (night)**; OpenAPI, INDEX and ADR-0002 left for the repo pass. Spec pass (spec-keeper), in 07 rule 2 order: 05 K block + FL-11 + P4/T1/P1 → PRD F6b, §7, §8 (delete :821), PR-1/PR-4/PR-6 → 06 → 03 §6.3/§6.4/§8.2/§9 → Brief §2 "Later" (keep Spielsperre at v1.1), D6, D7, D10 → OpenAPI → INDEX (:39, :60) → ADR-0002 (:9, :20) → weekly-log. **Freeze the 5 enum names.** | M | NUC | after R2-0 |
| K1 | Migrations, revoke, trigger, RPCs, digest queue, `prune_squads`, allowlist, label/policy draft, pgTAP, `privacy-reviewer` | L | NUC local stack, then `supabase stop` | after K0 |
| K2 | `squad` Edge Function, lookup `kind`, push keys, digest wiring, Deno tests | M | NUC | after K1 |
| K3 | `SquadRules` + payloads | S | NUC | after K0, parallel to K1 |
| K4 | Service Live/Fake + store + hook registration | M | NUC (`scripts/app-typecheck-linux.sh`) | after R2-2 … R2-6 are closed |
| K5 | Views K1–K6, P4/T1/P1, strings, reminder | L | NUC → about 3–5 GitHub Mac runs | after K4; app name known |
| K6 | ~~Hosted deploy~~ ✅ 2026-12-15 (4 migrations + `squad` and 7 updated functions), TestFlight, 3-phone test across a week boundary | S | Owner | TestFlight by a Friday |

Total about L (roughly 1.5–2× Step 2D). About 5–8 Mac runs, inside the R2-0 budget. Hosted deploy only with owner approval.

## 13. Risks

- **Release slips by about L plus one calendar week** (week-boundary test). The privacy label and policy are final only after Squads.
- **Testers:** 3 phones with their own Apple IDs are needed; 2 today. The owner adds testers in R2-0 week.
- **Cold start:** squads may stall in Forming. Mitigation: any member invites; Invite is prominent on K1-Forming.
- **Any-member invites widen exposure:** a member can bring in people the owner does not know; they then learn the newcomer uses {{APP}} and vice versa. Mitigations: everyone gets the "joined" push, the owner can Remove, Block works both ways. The owner may switch to "only the owner invites" (design default, not a question).
- **Permanent enums:** the 5 values can never be dropped.
- **RLS test churn** from the revoke.
- **Week-edge and DST bugs:** tests and the ±1-day window.
- **n = 3:** a drop in a shared overall streak reveals that a relapse happened, not the kind. `share_streak` off and honest K2/K6 copy.
- **Lock screen:** the Rough push names the person but no vice, and they opted in; discreet mode sends the unnamed key.
- **The app name itself hints at the vice** to up to 7 people (privacy review). Input to the open app-name decision (batch 2), not a new question.
- **Supabase free-tier idle pause** ([[03 Tech Architecture]] R-13, UNVERIFIED) matters more once real squads exist.

## 14. Owner question (asked only when R2-11 is next)

1. **Group challenges:** cut to the first update (**default**), or ship one preset "everyone checked in this week" goal at about +M? (Brief D6 lists challenges.)

Already covered elsewhere, not asked again here: Squads free, no Squad age gate, F5 after release: all ✅ owner 2026-12-13 (R2-0).

## Review notes

Three reviews ran on the merged design (privacy, facts, sequencing). Fixed:
- **High (privacy 1):** the "week grain / no real-time push" claim was false (outbox `created_at` second-precision, 30-day retention, immediate drain). Fix (a) taken: cheer, rough-week and week-complete pushes go out in a daily 18:00 Europe/Zurich digest; `squad_*` outbox rows are day-truncated and deleted on delivery; leave and delete remove the user's `squad_*` outbox rows; pgTAP checks added.
- **High (facts H1, sequencing H1–H3):** roadmap and design now agree; the design is the single source ([[10 Round 2 to release]] R2-11 only summarises it). The streak fix (old "S0") is roadmap R2-2 and ships `publish_streak_counts` only; `publish_squad_stats` is SQ-16 in K1/K4. Owner questions reduced to one; pricing, age and F5 moved to R2-0.
- **Med-high (privacy 2):** the mood is stored only when the member opted in; opting out nulls it; Brief D7 / PR-1 additions listed for K0.
- **Med (privacy 3):** K2 and P4-Squad say plainly that the squad will know you use {{APP}}; app-name factor noted as a risk. Kept any-member invites (cold start), mitigated by the joined push, Remove and Block; listed as an overturnable default.
- **Med (privacy 4):** label/policy rows drafted in K1 (§8).
- **Med (privacy 5):** typed `week_count` column; `minutes` not reused; no jsonb.
- **Low-med/low (privacy 6–9):** cascade on every user FK; export adds stats, created invites and `rough_pushed`, never blocks against me; `squad_stats` deleted on leave always; publish RPCs refuse callers outside a squad/pairing; profiles RLS rule + test; discreet rough-week key.
- **Facts/naming:** `80_squads.test.sql`; `prune_squads()` instead of extending `prune_partner_notices`; "max over all modules" matches `functions.sql:265-268`; 7-day staleness marked deliberate; `handler.ts:20-105`; `SettingsViews.swift:55-62`; Spielsperre stays at v1.1 in the Brief edit.
- **Rejected:** privacy 3's "owner-only invites" as a hard change — kept as a stated default and risk because cold start is the top risk in both design passes; the owner can flip it without a new question.

---

## Hand-off prompt (Opus orchestrator + subagents)

Use only after [[10 Round 2 to release]] R2-0 is answered. Paste the block for the host you are on. **There are three hosts; only the NUC runs an agent.**

### HOST GUARD (first thing, every prompt)

```
Before anything else run:  hostname
- If it prints exactly "adguard-srv" (the NUC): continue with PROMPT A.
- Anything else (the MacBook 100.123.44.113, a GitHub runner, a laptop, a VM): STOP.
  Reply "Wrong host: this hand-off runs only on the NUC (adguard-srv)." and do nothing else.
  The MacBook is broken since about 2026-12-10 and is not used. iOS builds run only on
  GitHub Actions macOS runners, dispatched from the NUC with `gh workflow run`.
```

### PROMPT A — NUC (`adguard-srv`) — orchestrator

```
You are the Opus orchestrator for Ungoon Squads (step R2-11). Run the HOST GUARD above first.

READ FIRST (do not read large specs whole; use the spec-lookup skill):
- ~/ungoon/CLAUDE.md (hosts, hard rules, build/test commands)
- /mnt/data/samba/shared/obsidian/Personal/05_Projects/Ungoon/11 Squads.md  (THE design; it wins over your ideas)
- .../10 Round 2 to release.md (order, R2-0 answers, what must be closed first)
- .../00 Product Brief.md D6, D7, D10; .../research/weekly-log.md latest entries

PRECONDITIONS (check, report, stop if not met):
1. R2-0 is answered in the weekly log. If not: stop and say so.
2. Another agent may be working in ~/ungoon. Never switch, stash or reset its checkout.
   `git -C ~/ungoon status` and branch; work in your own worktree:
   git -C ~/ungoon worktree add ~/ungoon-squads -b feat/squads origin/main   (or main if no remote ref)
3. K4, K5, any GitHub Mac run and any hosted deploy only after R2-2 ... R2-6 are closed
   (check the 10 Round 2 overview table). K0-K3 may run before.

HARD RULES:
- D7: the backend never learns which app, site, domain or category. Squad data = uuids, enums, bools,
  bounded ints, dates, hashes. No module_kind in any squad table, no free text, no squad names.
- Never `supabase start` without `supabase stop` at the end; never deploy to the hosted project
  without the owner's explicit OK in this session. Never touch secrets.
- GitHub Mac runs only within the budget the owner approved in R2-0; log each run (minutes) in docs/log.
- `-f upload=true` (TestFlight) is OWNER ONLY. Never sign in to Apple portals.
- Never edit docs/specs/ (mirror); spec changes go to the vault, then scripts/sync-specs.sh.
- One squad per user, 3-8 members, enums frozen in K0: squad_member_joined, squad_rough_week,
  squad_cheer, squad_removed, squad_week_complete (permanent; get them right once).
- pgTAP file is backend/supabase/tests/80_squads.test.sql.

SLICES AND SUBAGENTS (11 Squads §12):
- K0 spec-keeper: apply 11 Squads §12 K0 list and 10 Round 2 "Proposed edits" (keep Spielsperre at v1.1
  in the Brief "Later" line); record the 2026-12-13 Squads decision in the weekly log; sync-specs.
- K1 backend-engineer: enum migration, schema migration, revoke rls.sql:82 grant, trigger, RPCs,
  digest queue, prune_squads, outbox week_count + CHECK + day-truncation + delete-on-send,
  privacy-allowlist.json, label/policy draft rows, pgTAP 80 + edits to 00/10/60. Local stack only.
- K2 backend-engineer: Edge Function `squad`, lookup kind, push keys (en+de, incl. .discreet),
  digest wiring, Deno tests, check-push-keys.sh.
- K3 swift-core-engineer (parallel to K1): SquadRules + payloads + PayloadPrivacyTests, Linux swift test.
- K4 ios-engineer: SquadService/Live/Fake, SquadStore, register publish_squad_stats in the day-close
  hook; scripts/app-typecheck-linux.sh.
- K5 ios-engineer + ios-ui-verifier: K1-K6, P4/T1/P1, strings, Sunday reminder; then
  `gh workflow run ci.yml --ref feat/squads -f ios=true` (and sign_check when ready).
- After K1, K2 and K5: privacy-reviewer pass (D7 proof §6 must still hold) and app-review-auditor
  pass (Guideline 1.2 report/block/contact).
- Gate per slice: scripts/verify.sh green; no Supabase containers left (`docker ps`).

OUTPUT: per slice a log in docs/log/, the 10 Round 2 row updated (via spec-keeper), a weekly-log
entry, and a final message listing: what is done, Mac minutes used, and the exact owner actions
left (hosted deploy OK, TestFlight upload, 3-phone test). Ask the owner at most the one open
question in 11 Squads §14, and only if it is not answered yet.
```

### PROMPT B — GitHub Actions macOS runner (no agent runs here)

```
Nothing to paste. The NUC orchestrator dispatches:
  gh workflow run ci.yml --ref feat/squads -f ios=true          # compile + Simulator tests
  gh workflow run ci.yml --ref feat/squads -f sign_check=true   # signed export, never uploads
and reads results with `gh run watch` / `gh run view --log`. Upload (-f upload=true) is owner only.
```

### PROMPT C — Owner (phone + accounts), after the NUC says K5 is green

```
1. ~~Approve the hosted deploy of the Squads migrations + `squad` function.~~ ✅ 2026-12-15, deployed the same day.
2. Upload the TestFlight build (`-f upload=true`) on a Thursday or Friday.
3. With 3 iPhones, each with its own Apple ID (internal testers):
   create -> invite -> join (all 3) -> Active -> everyone does the Weekly check-in ->
   check the mood is hidden until you answer -> wait for the 18:00 digest pushes ->
   cross one Sunday->Monday -> week-complete push -> cheer -> remove one, block one, leave ->
   delete the throwaway account. Note what you saw (screenshots are fine) in a reply.
```

### Not used: MacBook (`100.123.44.113`)

Broken since about 2026-12-10. Do not run any part of this hand-off there (the HOST GUARD refuses).

## Related
[[10 Round 2 to release]] · [[00 Product Brief]] · [[03 Tech Architecture]] · [[04 PRD]] · [[05 User Flows]] · [[06 Wireframes]] · [[07 Improvement Round 1]] · [[research/weekly-log]]
