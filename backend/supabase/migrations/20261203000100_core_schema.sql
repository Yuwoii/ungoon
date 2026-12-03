-- Ungoon core schema (Phase 0, local Supabase only).
--
-- ============================================================================================================
-- PRIVACY BOUNDARY — Brief D7 / PRD PR-1, PR-2, ST-3, TA-2, UR-1
-- The backend must NEVER receive which app, site, domain or Screen Time category/activity token was blocked or
-- opened. No browsing data, no app identity, no screenshots, no per-app usage timelines, no user free text except
-- the display name (PR-2). Shared data = counts, levels, states, timestamps only.
-- Every column below is on that allowlist. A column that could carry app/site identity is a DEFECT, even if
-- "optional". Enforced by: tests/00_privacy_columns.test.sql (information_schema scan for forbidden names and
-- free-form types) and .claude/hooks/privacy-guard.sh (migration text scan).
--
-- DECISION (documented in backend/README.md "Privacy decisions"): `module_kind` (social/gaming/gambling/porn/
-- custom) IS stored. It names the user's own vice category, never an app/site, and the partner needs it to act
-- (D6: unlock requests, streaks per module, "changed Gambling from Lockdown to Commit" in TA-4; PR-5 allows
-- module kind in pushes). It is still sensitive (it reveals e.g. a gambling problem), so it is readable only by
-- the user and their ACTIVE partner (only rows from the CURRENT pairing onward), the partner reads it only through
-- definer functions that drop it when the user chose profiles.partner_view = 'overall' (PA-4 / Q3), and pushes
-- replace it with a neutral word when the user enables discreet notifications or the overall view (PR-5).
-- The user's Custom module LABEL never leaves the device (MO-4): the backend only sees `custom` plus a slot.
-- ============================================================================================================

-- ---------- enums ----------
create type public.module_kind as enum ('social', 'gaming', 'gambling', 'porn', 'custom');           -- MO-1
-- Declared weakest → strongest, so `<` means "weaker" (LV-9, LV-10, TA-4).
create type public.protection_level as enum ('nudge', 'commit', 'lockdown');                         -- LV-1
create type public.partnership_status as enum ('pending', 'active', 'ended');                        -- PA-1..PA-5
-- 'cancelled' = replaced by a newer request for the same module (UR-4) or pairing ended (PA-5).
create type public.unlock_status as enum ('pending', 'approved', 'denied', 'expired', 'cancelled');  -- UR-1..UR-4
create type public.unlock_reason_code as enum ('work', 'talking', 'other');                          -- UR-1 preset codes, never free text
create type public.auth_status as enum ('approved', 'denied', 'not_determined');                    -- TA-2
-- LV-11: what a partner request asks for. 'weakening' = "Ask partner" instead of waiting 24 h.
create type public.request_kind as enum ('unlock', 'weakening');
-- LV-10 / LV-11 / TA-4: the KIND of weakening, mirroring UngoonCore `WeakeningReason` in snake_case. It says
-- THAT e.g. targets were removed, never WHICH (D7).
create type public.weaken_change as enum (
  'lower_level', 'disable_module', 'delete_module', 'remove_targets', 'raise_allowance', 'raise_open_cap',
  'narrow_schedule', 'shorten_pause', 'shorten_cooldown', 'web_filter_off', 'remove_custom_domain',
  'unpair_with_lockdown'
);
-- PA-4 / brief Q3: what the partner may see. 'overall' = no module kinds or levels, only aggregates.
create type public.partner_view as enum ('per_module', 'overall');
create type public.tamper_kind as enum (                                                            -- TA-1, TA-3, TA-4, TA-5
  'auth_revoked', 'heartbeat_missing',
  'module_weakened',      -- TA-4: a weakening was applied (any weaken_change)
  'weakening_started',    -- TA-4 / LV-11: a 24 h weakening started (partner told at start)
  'weakening_cancelled',  -- LV-11: the user cancelled a pending 24 h weakening
  'threshold_raised',     -- TA-3: heartbeat threshold raised (a weakening, written by a trigger, never by a client)
  'selfcheck_mismatch'
);
-- Durable partner/requester notifications (outbox). Written in the SAME transaction as the state change by the
-- SECURITY DEFINER functions, drained by the Edge Functions (immediately) and by tamper-watchdog (retries).
create type public.notification_type as enum (
  'unlock_requested', 'unlock_approved', 'unlock_denied', 'unlock_expired',
  'weakening_requested', 'weakening_approved', 'weakening_denied', 'weakening_expired',
  'partner_paired', 'partner_unpaired',
  'auth_revoked', 'heartbeat_missing', 'back_online', 'protection_restored',
  'module_weakened', 'weakening_started', 'weakening_cancelled', 'threshold_raised',
  'sos'
);
create type public.apns_environment as enum ('sandbox', 'production');
create type public.squad_role as enum ('owner', 'member');

-- ---------- profiles (ON-5, PR-2, TA-3, PR-5) ----------
create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  -- PR-2: the ONLY user-typed text the backend stores.
  display_name text not null
    constraint profiles_display_name_len check (char_length(btrim(display_name)) between 1 and 30)
    constraint profiles_display_name_single_line check (display_name !~ '[[:cntrl:]]'),
  -- TA-3: Proposed — owner to confirm (brief §4 Q2). Default 36 h; allowed 24/36/48/72 h.
  heartbeat_threshold_hours smallint not null default 36
    constraint profiles_threshold_allowed check (heartbeat_threshold_hours in (24, 36, 48, 72)),
  -- TA-3: raising the threshold is a weakening. The trigger profiles_threshold_guard (migration 000300) records
  -- the previous value; the watchdog keeps using the LOWER value for one old-threshold window, and the partner is
  -- told (tamper kind threshold_raised). Not client-writable.
  threshold_prev_hours smallint
    constraint profiles_threshold_prev_allowed check (threshold_prev_hours is null or threshold_prev_hours in (24, 36, 48, 72)),
  threshold_raised_at timestamptz,
  -- PR-5: replace the module kind with a neutral word in pushes ABOUT this user.
  discreet_notifications boolean not null default false,
  -- PA-4 / brief Q3: 'overall' = the partner sees no module kinds or levels (only aggregates); also neutral pushes.
  partner_view public.partner_view not null default 'per_module',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
comment on table public.profiles is 'Brief D7 allowlist: display name (PR-2, only free text), heartbeat threshold, notification style, partner view.';

-- ---------- device_tokens (APNs; owned by the user; never readable by the partner) ----------
create table public.device_tokens (
  user_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  device_id uuid not null,  -- opaque per-install UUID generated by the app; not a hardware identifier
  apns_token text not null
    constraint device_tokens_apns_token_hex check (apns_token ~ '^[0-9a-f]{64,200}$'),
  apns_env public.apns_environment not null default 'sandbox',
  updated_at timestamptz not null default now(),
  primary key (user_id, device_id)
);
comment on table public.device_tokens is 'APNs push tokens (PR-1 allowlist). Read only by the owner and the service role.';

-- ---------- partnerships (PA-1..PA-6) ----------
-- requester = the protected user who created the invite; partner = the accountability partner who accepted.
-- Mutual pairing (PA-3) = two rows in opposite directions, both flagged mutual = true.
create table public.partnerships (
  id uuid primary key default gen_random_uuid(),
  requester_id uuid not null references public.profiles (id) on delete cascade,
  partner_id uuid references public.profiles (id) on delete cascade,
  status public.partnership_status not null default 'pending',
  -- PA-1: SHA-256 (hex) of the normalised 8-character invite code. The plain code is never stored.
  invite_code_sha256 text
    constraint partnerships_invite_hash_hex check (invite_code_sha256 ~ '^[0-9a-f]{64}$'),
  invite_expires_at timestamptz,
  mutual boolean not null default false,
  created_at timestamptz not null default now(),
  accepted_at timestamptz,
  ended_at timestamptz,
  ended_by uuid references public.profiles (id) on delete set null,
  constraint partnerships_not_self check (partner_id is null or partner_id <> requester_id),            -- PA-2
  constraint partnerships_pending_shape check (
    status <> 'pending' or (partner_id is null and invite_code_sha256 is not null
                            and invite_expires_at is not null and accepted_at is null and ended_at is null)),
  constraint partnerships_active_shape check (
    status <> 'active' or (partner_id is not null and invite_code_sha256 is null
                           and accepted_at is not null and ended_at is null)),
  constraint partnerships_ended_shape check (status <> 'ended' or (ended_at is not null and invite_code_sha256 is null)),
  constraint partnerships_mutual_needs_active check (not mutual or status = 'active')
);
-- PA-1: one open invite per user (creating a new one ends the old one).
create unique index partnerships_one_pending_per_requester on public.partnerships (requester_id) where status = 'pending';
-- PA-6: one partner per user in v1.
create unique index partnerships_one_active_per_requester on public.partnerships (requester_id) where status = 'active';
create unique index partnerships_invite_hash_unique on public.partnerships (invite_code_sha256) where invite_code_sha256 is not null;
create index partnerships_partner_active on public.partnerships (partner_id) where status = 'active';

-- PA-2: failed-code attempts for the 10-per-hour rate limit. Server-internal (no client access).
create table public.invite_attempts (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles (id) on delete cascade,
  attempted_at timestamptz not null default now(),
  succeeded boolean not null
);
create index invite_attempts_user_time on public.invite_attempts (user_id, attempted_at desc);

-- ---------- squads (v1.1 STUB, brief "Later"; no names/free text by design, PR-2) ----------
create table public.squads (
  id uuid primary key default gen_random_uuid(),
  created_by uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now()
);
create table public.squad_members (
  squad_id uuid not null references public.squads (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  role public.squad_role not null default 'member',
  share_struggling_signal boolean not null default false,  -- brief D6: only if the person opts in
  joined_at timestamptz not null default now(),
  primary key (squad_id, user_id)
);
create index squad_members_user on public.squad_members (user_id);

-- ---------- unlock_requests (UR-1..UR-6, LV-11 "Ask partner" weakening requests) ----------
create table public.unlock_requests (
  id uuid primary key default gen_random_uuid(),
  requester_id uuid not null references public.profiles (id) on delete cascade,
  partner_id uuid not null references public.profiles (id) on delete cascade,
  partnership_id uuid not null references public.partnerships (id) on delete cascade,
  request_kind public.request_kind not null default 'unlock',
  module_kind public.module_kind not null,           -- coarse kind only; see the D7 decision at the top
  module_slot smallint not null default 0,           -- distinguishes several Custom modules without their labels (MO-4)
  level public.protection_level not null,            -- the module's current level
  requested_minutes smallint,                        -- unlock only
  weaken_change public.weaken_change,                -- weakening only: the kind of change (never its target)
  level_to public.protection_level,                  -- weakening + lower_level only
  reason_code public.unlock_reason_code,             -- UR-1 preset code; free-text reasons stay on device (LV-5, PR-2)
  status public.unlock_status not null default 'pending',
  granted_minutes smallint,                          -- unlock only
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,                   -- UR-4: created_at + 30 min (Proposed)
  responded_at timestamptz,
  constraint unlock_requests_not_self check (partner_id <> requester_id),
  constraint unlock_requests_slot check ((module_kind = 'custom' and module_slot between 1 and 3 or module_kind <> 'custom' and module_slot = 0)),  -- MO-1
  constraint unlock_requests_minutes check (requested_minutes is null or requested_minutes in (5, 15, 30, 60)),   -- UR-1
  constraint unlock_requests_granted_minutes check (granted_minutes is null or granted_minutes in (5, 15, 30, 60)),
  constraint unlock_requests_kind_shape check (
    case request_kind
      when 'unlock' then requested_minutes is not null and weaken_change is null and level_to is null
      else requested_minutes is null and granted_minutes is null and weaken_change is not null
           and weaken_change <> 'unpair_with_lockdown'
           and ((weaken_change = 'lower_level') = (level_to is not null))
           and (level_to is null or level_to < level)
    end),
  constraint unlock_requests_expiry_after_create check (expires_at > created_at),
  constraint unlock_requests_response_shape check (
    case status
      when 'approved' then responded_at is not null and ((request_kind = 'unlock') = (granted_minutes is not null))
      when 'denied' then granted_minutes is null and responded_at is not null
      else granted_minutes is null and responded_at is null
    end)
);
-- UR-4: at most one pending request per module.
create unique index unlock_requests_one_pending_per_module
  on public.unlock_requests (requester_id, module_kind, module_slot) where status = 'pending';
create index unlock_requests_requester_time on public.unlock_requests (requester_id, created_at desc);
create index unlock_requests_partner_pending on public.unlock_requests (partner_id) where status = 'pending';
create index unlock_requests_pending_expiry on public.unlock_requests (expires_at) where status = 'pending';
create index unlock_requests_partnership on public.unlock_requests (partnership_id);

-- ---------- heartbeats (TA-2): ONE row per device, overwritten (no timeline is kept) ----------
create table public.heartbeats (
  user_id uuid not null references public.profiles (id) on delete cascade,
  device_id uuid not null,                           -- opaque per-install UUID
  sent_at timestamptz not null,                      -- device clock (informational)
  received_at timestamptz not null default now(),    -- server clock; the watchdog uses ONLY this (SC-6)
  auth_status public.auth_status not null,
  shields_expected_count smallint not null,          -- TA-5 self-check, counts only
  shields_applied_count smallint not null,
  enabled_nudge_count smallint not null default 0,   -- TA-2: enabled modules per level
  enabled_commit_count smallint not null default 0,
  enabled_lockdown_count smallint not null default 0,
  app_version text not null,
  primary key (user_id, device_id),
  constraint heartbeats_counts check (
    shields_expected_count between 0 and 1000 and shields_applied_count between 0 and 1000
    and enabled_nudge_count between 0 and 50 and enabled_commit_count between 0 and 50
    and enabled_lockdown_count between 0 and 50),
  constraint heartbeats_app_version_format check (app_version ~ '^[0-9]{1,4}(\.[0-9]{1,4}){0,3}( \([0-9]{1,8}\))?$')
);
create index heartbeats_user_received on public.heartbeats (user_id, received_at desc);

-- ---------- module_states (PA-4, ST-4): per module enabled / level / lock end. Owner writes, partner reads ONLY
-- through public.partner_modules(), which aggregates when profiles.partner_view = 'overall'. ----------
create table public.module_states (
  user_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  module_kind public.module_kind not null,
  module_slot smallint not null default 0,
  enabled boolean not null,
  level public.protection_level not null,
  lock_until timestamptz,                            -- LV-8 lock period end, if any
  updated_at timestamptz not null default now(),
  primary key (user_id, module_kind, module_slot),
  constraint module_states_slot check ((module_kind = 'custom' and module_slot between 1 and 3 or module_kind <> 'custom' and module_slot = 0))  -- MO-1
);

-- ---------- streak_counts (ST-1, ST-3, ST-4) ----------
create table public.streak_counts (
  user_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  module_kind public.module_kind not null,
  module_slot smallint not null default 0,
  current_streak integer not null,
  best_streak integer not null,
  as_of_date date not null,                          -- ST-3: the local day the counts were closed for
  updated_at timestamptz not null default now(),
  primary key (user_id, module_kind, module_slot),
  constraint streak_counts_slot check ((module_kind = 'custom' and module_slot between 1 and 3 or module_kind <> 'custom' and module_slot = 0)),
  constraint streak_counts_range check (current_streak between 0 and 36600 and best_streak between 0 and 36600),
  constraint streak_counts_best_ge_current check (best_streak >= current_streak)
);

-- ---------- tamper_events (TA-1, TA-3, TA-4, TA-5, TA-6) ----------
-- Partner notifications are NOT tracked here: they are queued in notification_outbox in the same transaction.
create table public.tamper_events (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  kind public.tamper_kind not null,
  module_kind public.module_kind,                    -- weakening kinds only
  module_slot smallint,
  weaken_change public.weaken_change,                -- weakening kinds only: the kind of change, never its target
  level_from public.protection_level,                -- lower_level only
  level_to public.protection_level,
  effective_at timestamptz,                          -- weakening_started only: when the 24 h change applies (LV-11)
  hours_from smallint,                               -- threshold_raised only
  hours_to smallint,
  mismatch_count smallint,                           -- selfcheck_mismatch only (TA-5: "never anything but a count")
  detected_at timestamptz not null,                  -- device time for client events (queued offline, TA-1), server time otherwise
  received_at timestamptz not null default now(),
  resolved_at timestamptz,                           -- episode end: heartbeat back (TA-3) / authorisation back (TA-7)
  constraint tamper_events_weakening_shape check (
    case when kind in ('module_weakened', 'weakening_started', 'weakening_cancelled')
      then weaken_change is not null
           and (case when weaken_change = 'unpair_with_lockdown' then module_kind is null and module_slot is null
                     else module_kind is not null and module_slot is not null
                          and (module_kind = 'custom' and module_slot between 1 and 3 or module_kind <> 'custom' and module_slot = 0) end)
           and (case when weaken_change = 'lower_level' then level_from is not null and level_to is not null and level_to < level_from
                     else level_from is null and level_to is null end)
      else module_kind is null and module_slot is null and weaken_change is null and level_from is null and level_to is null
    end),
  constraint tamper_events_effective_shape check (
    case when kind = 'weakening_started'
      then effective_at is not null and effective_at > detected_at and effective_at <= detected_at + interval '25 hours'
      else effective_at is null end),
  constraint tamper_events_threshold_shape check (
    case when kind = 'threshold_raised'
      then hours_from in (24, 36, 48, 72) and hours_to in (24, 36, 48, 72) and hours_to > hours_from
      else hours_from is null and hours_to is null end),
  constraint tamper_events_mismatch_shape check (
    case when kind = 'selfcheck_mismatch' then coalesce(mismatch_count between 1 and 1000, false) else mismatch_count is null end),
  constraint tamper_events_resolution check (
    resolved_at is null or (kind in ('auth_revoked', 'heartbeat_missing') and resolved_at >= detected_at))
);
-- TA-3 "one alert per silence episode" and TA-1 one open revocation: at most one OPEN episode per user and kind.
create unique index tamper_events_one_open_episode
  on public.tamper_events (user_id, kind) where resolved_at is null and kind in ('auth_revoked', 'heartbeat_missing');
create index tamper_events_user_time on public.tamper_events (user_id, detected_at desc);
create index tamper_events_received on public.tamper_events (received_at);

-- ---------- sos_pings (SO-4): sender + time, module kind only if the user opts in (default null) ----------
create table public.sos_pings (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  module_kind public.module_kind,
  created_at timestamptz not null default now()
);
create index sos_pings_user_time on public.sos_pings (user_id, created_at desc);

-- ---------- notification_outbox (TA-6, UR-2, PA-2, PA-5, SO-4): server-internal, no client grant ----------
-- One row per recipient, written by the definer functions in the same transaction as the state change, so a
-- direct /rest/v1/rpc call (bypassing the Edge Function) still notifies. Recipients are fixed at write time (the
-- partner at that moment), so a later partner never receives an earlier pairing's alerts. Drained with a lease
-- (claimed_at) by public.claim_notifications; sent_at marks delivery settled.
create table public.notification_outbox (
  id bigint generated always as identity primary key,
  type public.notification_type not null,
  recipient_id uuid not null references public.profiles (id) on delete cascade,
  subject_id uuid not null references public.profiles (id) on delete cascade,      -- whose display name is shown
  module_owner_id uuid not null references public.profiles (id) on delete cascade, -- whose discreet / partner_view applies
  module_kind public.module_kind,
  weaken_change public.weaken_change,
  level_from public.protection_level,
  level_to public.protection_level,
  minutes smallint,                                  -- unlock minutes or heartbeat threshold hours (heartbeat_missing)
  hours_from smallint,                               -- threshold_raised
  hours_to smallint,
  request_id uuid,                                   -- deep link (unlock_requests.id)
  event_id uuid,                                     -- deep link (tamper_events.id)
  created_at timestamptz not null default now(),
  claimed_at timestamptz,
  attempts smallint not null default 0,
  sent_at timestamptz,
  constraint notification_outbox_numbers check (
    (minutes is null or minutes between 1 and 72) and (hours_from is null or hours_from in (24, 36, 48, 72))
    and (hours_to is null or hours_to in (24, 36, 48, 72)) and attempts between 0 and 100)
);
create index notification_outbox_unsent on public.notification_outbox (subject_id, id) where sent_at is null;
create index notification_outbox_created on public.notification_outbox (created_at);

-- ---------- updated_at maintenance ----------
create function public.tg_touch_updated_at() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.updated_at := now();
  return new;
end $$;
create trigger profiles_touch before update on public.profiles for each row execute function public.tg_touch_updated_at();
create trigger device_tokens_touch before insert or update on public.device_tokens for each row execute function public.tg_touch_updated_at();
create trigger streak_counts_touch before insert or update on public.streak_counts for each row execute function public.tg_touch_updated_at();
create trigger module_states_touch before insert or update on public.module_states for each row execute function public.tg_touch_updated_at();

comment on schema public is 'Ungoon. Brief D7: counts, levels, states and timestamps only — never app/site/domain/token identity.';
