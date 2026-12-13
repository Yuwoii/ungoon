-- Squads K1, part 2a: schema (vault "11 Squads" §5; names frozen in the K0 spec pass 2026-12-13).
-- Replaces the v1.1 stubs `squads` / `squad_members` (core_schema.sql) with the v1.0 design and adds the squad tables.
--
-- ============================================================================================================
-- PRIVACY BOUNDARY (brief D7, 11 Squads §6): every new column is a uuid, enum, bool, bounded int, date,
-- timestamptz or hex hash. No squad table has module_kind, no squad name, no free text. Check-ins are stored at
-- WEEK grain (week_start, no timestamp), cheers and removals at DAY grain. The mood is stored only when the member
-- opted in (D5). Every column is pinned in backend/privacy-allowlist.json and pgTAP test 13.
-- No client grant on any squad table: everything goes through the SECURITY DEFINER functions in 20261214000300.
-- ============================================================================================================

-- ---------- squads ----------
-- SQ-15: created_by nullable + ON DELETE SET NULL. Before, deleting the creator's account cascaded and deleted the
-- squad for everyone (core_schema.sql: `on delete cascade`).
alter table public.squads alter column created_by drop not null;
alter table public.squads drop constraint squads_created_by_fkey;
alter table public.squads add constraint squads_created_by_fkey
  foreign key (created_by) references public.profiles (id) on delete set null;
alter table public.squads
  -- Monday (Europe/Zurich ISO week) from which the squad is Active (3+ members); null while Forming (SQ-4).
  add column active_since date
    constraint squads_active_since_monday check (active_since is null or extract(isodow from active_since) = 1),
  -- D6 / SQ-7: consecutive complete weeks. Updated in the same transaction as the answer / leave (no cron).
  add column streak_weeks smallint not null default 0
    constraint squads_streak_weeks_range check (streak_weeks between 0 and 5300),
  add column best_streak_weeks smallint not null default 0,
  -- Monday of the last complete week; the reader shows 0 when it is older than the previous Monday (D6).
  add column last_complete_week date
    constraint squads_last_complete_week_monday check (last_complete_week is null or extract(isodow from last_complete_week) = 1);
alter table public.squads add constraint squads_best_ge_current
  check (best_streak_weeks between streak_weeks and 5300);
comment on table public.squads is
  '11 Squads §5: one row per squad. No name, no free text (PR-2): the app shows "{owner}''s squad". Squad streak '
  'counts and coarse dates only (D7). No client grant; read through public.squad_overview().';

-- ---------- squad_members ----------
alter table public.squad_members
  add column share_streak boolean not null default true;          -- SQ-13 "Share my streak" (default on)
comment on column public.squad_members.share_struggling_signal is
  'K6 opt-in (default off, brief D6 / 11 Squads D5): "Let my squad see my weekly answer". On = the Weekly check-in '
  'mood is stored and a Rough answer is told to the squad once in the daily digest (SQ-8). Off = mood never stored.';
-- One squad per user (§1). Replaces the plain index from core_schema.sql.
drop index public.squad_members_user;
create unique index squad_members_one_squad_per_user on public.squad_members (user_id);
create unique index squad_members_one_owner on public.squad_members (squad_id) where role = 'owner';

-- ---------- squad_invites (SQ-2) ----------
create table public.squad_invites (
  id uuid primary key default gen_random_uuid(),
  squad_id uuid not null references public.squads (id) on delete cascade,
  created_by uuid not null references public.profiles (id) on delete cascade,
  -- SHA-256 (hex) of the normalised 8-character code (PA-1 alphabet). The plain code is never stored.
  code_sha256 text not null
    constraint squad_invites_code_hex check (code_sha256 ~ '^[0-9a-f]{64}$'),
  expires_at timestamptz not null,
  used_at timestamptz
);
create unique index squad_invites_code_unique on public.squad_invites (code_sha256);
create index squad_invites_open on public.squad_invites (squad_id) where used_at is null;
create index squad_invites_created_by on public.squad_invites (created_by);
create index squad_invites_expires on public.squad_invites (expires_at);
comment on table public.squad_invites is
  'SQ-2: single-use squad invite codes (hash only), 24 h, max 3 open per squad, members + open codes <= 8.';

-- ---------- squad_week_checkins (SQ-6) ----------
create table public.squad_week_checkins (
  user_id uuid not null references public.profiles (id) on delete cascade,
  squad_id uuid not null references public.squads (id) on delete cascade,
  week_start date not null
    constraint squad_week_checkins_monday check (extract(isodow from week_start) = 1),
  mood public.squad_week_mood,                       -- null unless the opt-in was on (D5); null = "Just checking in"
  rough_pushed boolean not null default false,       -- SQ-8: the Rough signal went out for this week (once)
  primary key (user_id, week_start)
);
create index squad_week_checkins_squad_week on public.squad_week_checkins (squad_id, week_start);
comment on table public.squad_week_checkins is
  'SQ-6: one Weekly check-in per member per ISO week, week grain only (no timestamp). Mood only with consent (D5).';

-- ---------- squad_stats (SQ-16, D7) ----------
create table public.squad_stats (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  overall_current integer not null
    constraint squad_stats_current_range check (overall_current between 0 and 36600),
  overall_best integer not null,
  as_of date not null,
  updated_at timestamptz not null default now(),
  constraint squad_stats_best_ge_current check (overall_best between overall_current and 36600)
);
comment on table public.squad_stats is
  'SQ-16 / 11 Squads D7: the member''s overall streak (max over all modules), kind-free. Never per module. '
  'Deleted when the member leaves. updated_at is never shown to other members.';

-- ---------- squad_cheers (SQ-9) ----------
create table public.squad_cheers (
  squad_id uuid not null references public.squads (id) on delete cascade,
  from_user uuid not null references public.profiles (id) on delete cascade,
  to_user uuid not null references public.profiles (id) on delete cascade,
  cheered_on date not null,                          -- Europe/Zurich day, day grain only
  pushed boolean not null default false,             -- queued into the outbox by the daily digest
  primary key (from_user, to_user, cheered_on),
  constraint squad_cheers_not_self check (from_user <> to_user)
);
create index squad_cheers_squad_day on public.squad_cheers (squad_id, cheered_on);
create index squad_cheers_to_user on public.squad_cheers (to_user);
create index squad_cheers_pending on public.squad_cheers (from_user) where not pushed;

-- ---------- squad_removals (SQ-11, D9) ----------
create table public.squad_removals (
  squad_id uuid not null references public.squads (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  removed_on date not null,                          -- day grain; 30-day rejoin bar
  primary key (squad_id, user_id)
);
create index squad_removals_user on public.squad_removals (user_id);

-- ---------- user_blocks (SQ-12) ----------
create table public.user_blocks (
  blocker_id uuid not null references public.profiles (id) on delete cascade,
  blocked_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  constraint user_blocks_not_self check (blocker_id <> blocked_id)
);
create index user_blocks_blocked on public.user_blocks (blocked_id);
comment on table public.user_blocks is
  'SQ-12: neither person can join a squad the other is in. The blocked person is never told; blocks against a '
  'user are never exported to that user.';

-- ---------- notification_outbox: squad rows ----------
-- week_count: typed count for squad_week_complete only (`minutes` is checked 1..72 and a jsonb payload would break
-- PR-1). Squad rows never carry a module kind, change, level, minutes, hours or deep-link id (D7 proof item 3).
alter table public.notification_outbox
  add column week_count smallint
    constraint notification_outbox_week_count_range check (week_count is null or week_count between 1 and 5300);
alter table public.notification_outbox add constraint notification_outbox_squad_shape check (
  case when type in ('squad_member_joined', 'squad_rough_week', 'squad_cheer', 'squad_removed', 'squad_week_complete')
    then module_kind is null and weaken_change is null and level_from is null and level_to is null
         and minutes is null and hours_from is null and hours_to is null and request_id is null and event_id is null
         and ((type = 'squad_week_complete') = (week_count is not null))
         and (type not in ('squad_removed', 'squad_week_complete')
              or (subject_id = recipient_id and module_owner_id = recipient_id))
    else week_count is null
  end);

-- D7 proof item 4: squad rows carry the DAY only (no time of day). Truncated in UTC, the database clock.
create function ungoon_private.tg_outbox_squad_day() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.type in ('squad_member_joined', 'squad_rough_week', 'squad_cheer', 'squad_removed', 'squad_week_complete') then
    new.created_at := date_trunc('day', new.created_at at time zone 'UTC') at time zone 'UTC';
  end if;
  return new;
end $$;
revoke all on function ungoon_private.tg_outbox_squad_day() from public, anon, authenticated;
create trigger notification_outbox_squad_day before insert or update of created_at, type on public.notification_outbox
  for each row execute function ungoon_private.tg_outbox_squad_day();

-- ---------- RLS: enabled + forced; NO client grants (11 Squads §5 "No direct DML anywhere") ----------
do $$
declare t text;
begin
  foreach t in array array['squad_invites', 'squad_week_checkins', 'squad_stats', 'squad_cheers', 'squad_removals',
                           'user_blocks'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('alter table public.%I force row level security', t);
    execute format('revoke all on public.%I from public, anon, authenticated', t);
    execute format('grant all on public.%I to service_role', t);
  end loop;
end $$;
-- The stub's direct read grant goes (rls.sql). The member policies and ungoon_private.is_squad_member stay as
-- defence in depth; display names come ONLY from public.squad_overview(). Never add a profiles policy based on
-- squad membership (profiles also holds partner_view, discreet_notifications and the heartbeat threshold).
revoke all on public.squads, public.squad_members from authenticated;
