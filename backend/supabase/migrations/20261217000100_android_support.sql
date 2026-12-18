-- B3: Android support. Additive: the installed iPhone app keeps calling register_device_token,
-- unregister_device_token, claim_device and record_heartbeat with the same arguments. A person with one iPhone gets
-- the same answers as before, also across delete + reinstall (new device_id).
--
--   1. device_tokens: platform + a neutral push address for Android; register_android_push()
--   2. notification_outbox.only_platform: a retry goes only to the platform that failed
--   3. heartbeats: each device is judged on its own (platform, install_role, auth_lost, watched); record_heartbeat
--      gets one optional argument, p_platform (left out = iPhone)
--   4. partner_overview: shows the same check-in the silence watch uses
--   5. export_my_data: the new columns and the sign-in methods
--
-- Privacy (brief D7): new columns are states, plus one push address (a Firebase Installation ID, random per install,
-- never readable by any client). No name, count or time about what was blocked.
-- Every replaced function starts from its newest body; changed lines are marked "B3".

-- ============================================================================================================
-- 1. Push address
-- ============================================================================================================
create type public.device_platform as enum ('ios', 'android');
-- fid = Firebase Installation ID. fcm_token = the older registration id that phones with an old Google Play services
-- may still hand out. The two go into different fields of the FCM request, so the app says which one it has.
create type public.push_address_kind as enum ('fid', 'fcm_token');

alter table public.device_tokens
  add column platform public.device_platform not null default 'ios',
  add column push_address text,
  add column push_address_kind public.push_address_kind,
  alter column apns_token drop not null,
  alter column apns_env drop not null;

alter table public.device_tokens
  -- No dot, slash or space: neither a package name nor a web address fits.
  add constraint device_tokens_push_address_shape check (
    push_address ~ '^[A-Za-z0-9_:-]+$' and length(push_address) between 16 and 512),
  -- Exactly the fields of the platform, nothing of the other one.
  add constraint device_tokens_platform_fields check (
    case platform
      when 'ios' then apns_token is not null and apns_env is not null
                      and push_address is null and push_address_kind is null
      when 'android' then apns_token is null and apns_env is null
                          and push_address is not null and push_address_kind is not null
    end);

create unique index device_tokens_push_address on public.device_tokens (push_address) where push_address is not null;

comment on table public.device_tokens is
  'Push addresses, one row per install: an APNs token (ios) or a Firebase address (android). Written only by '
  'register_device_token / register_android_push / unregister_device_token / claim_device; sent to by the service role.';
comment on column public.device_tokens.push_address is
  'Android only: Firebase Installation ID (or legacy FCM registration id, see push_address_kind). Opaque; never '
  'logged, exported or readable by a client.';

-- The new columns are not readable by clients, not even for the own row. The five old columns stay as they were.
revoke select on public.device_tokens from authenticated;
grant select (user_id, device_id, apns_token, apns_env, updated_at) on public.device_tokens to authenticated;

-- Register or refresh this Android install. The address survives sign-out on the phone, so a row of another account
-- with the same install or the same address is removed first: otherwise its pushes would reach the new person.
create function public.register_android_push(p_device_id uuid, p_address text,
                                             p_address_kind public.push_address_kind default 'fid')
returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  if p_device_id is null or p_address_kind is null or p_address is null
     or p_address !~ '^[A-Za-z0-9_:-]+$' or length(p_address) not between 16 and 512 then
    raise exception 'UG_INVALID_INPUT';
  end if;
  if not exists (select 1 from public.profiles where id = v_uid) then raise exception 'UG_PROFILE_REQUIRED'; end if;

  -- Two accounts registering the same address at the same moment: the later one wins, none gets a unique violation.
  perform pg_advisory_xact_lock(hashtextextended('ungoon:push:' || p_address, 0));

  delete from public.device_tokens
   where (user_id <> v_uid and (device_id = p_device_id or push_address = p_address))
      or (user_id = v_uid and device_id <> p_device_id and push_address = p_address);

  insert into public.device_tokens (user_id, device_id, platform, apns_token, apns_env, push_address, push_address_kind)
  values (v_uid, p_device_id, 'android', null, null, p_address, p_address_kind)
  on conflict (user_id, device_id) do update
     set platform = excluded.platform, apns_token = null, apns_env = null,
         push_address = excluded.push_address, push_address_kind = excluded.push_address_kind;
  -- At most 10 Android installs per account (this one and the 9 refreshed last): the sender works through them one
  -- by one, so an endless list would hold up everybody else's pushes. iPhone rows are not touched.
  delete from public.device_tokens d
   where d.user_id = v_uid and d.platform = 'android' and d.device_id <> p_device_id
     and d.device_id not in (select k.device_id from public.device_tokens k
                              where k.user_id = v_uid and k.platform = 'android' and k.device_id <> p_device_id
                              order by k.updated_at desc, k.device_id desc limit 9);
end $$;

comment on function public.register_android_push(uuid, text, public.push_address_kind) is
  'Android: register or refresh this install''s Firebase push address for auth.uid(). Removes rows of other accounts '
  'with the same device_id or address, then upserts (user_id, device_id) and keeps at most 10 Android rows per '
  'account (the ones refreshed last). Caller only; returns nothing. Sign-out: '
  'unregister_device_token; after every sign-in: claim_device (both work for either platform).';
revoke all on function public.register_android_push(uuid, text, public.push_address_kind) from public, anon, authenticated;
grant execute on function public.register_android_push(uuid, text, public.push_address_kind) to authenticated, service_role;

-- Body of 20261210000100. Only the ON CONFLICT line is new: an install id that held an Android row becomes a clean
-- iPhone row (before, the platform CHECK failed with an error whose detail quoted the whole row, push address
-- included). Same signature and grants (CREATE OR REPLACE); iPhone rows behave exactly as before.
create or replace function public.register_device_token(p_device_id uuid, p_apns_token text,
                                                        p_apns_env public.apns_environment default 'sandbox')
returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  if p_device_id is null or p_apns_env is null or p_apns_token is null
     or p_apns_token !~ '^[0-9a-f]{64,200}$' then
    raise exception 'UG_INVALID_INPUT';
  end if;
  if not exists (select 1 from public.profiles where id = v_uid) then raise exception 'UG_PROFILE_REQUIRED'; end if;

  delete from public.device_tokens
   where user_id <> v_uid and (device_id = p_device_id or apns_token = p_apns_token);

  insert into public.device_tokens (user_id, device_id, apns_token, apns_env)
  values (v_uid, p_device_id, p_apns_token, p_apns_env)
  on conflict (user_id, device_id) do update
     set apns_token = excluded.apns_token, apns_env = excluded.apns_env,
         platform = 'ios', push_address = null, push_address_kind = null;                          -- B3
  -- The caller's OTHER installs that still hold this same token (reinstall gives a new device_id, same token):
  -- keep only this install's row so one token never gets the same push twice.
  delete from public.device_tokens
   where user_id = v_uid and device_id <> p_device_id and apns_token = p_apns_token;
end $$;

-- ============================================================================================================
-- 2. Retry only where it failed
-- ============================================================================================================
-- A row is one message to one PERSON. If Google is down and Apple is not, retrying the whole row every 15 min would
-- ring the iPhone again each time.
alter table public.notification_outbox add column only_platform public.device_platform;
comment on column public.notification_outbox.only_platform is
  'Null = every device of the recipient. Set after a partly failed send: the retry goes to this platform only.';

create function public.limit_notification_platform(p_ids bigint[], p_platform public.device_platform)
returns integer
language plpgsql security definer set search_path = '' as $$
declare
  v_n int;
begin
  update public.notification_outbox set only_platform = p_platform
   where id = any (coalesce(p_ids, '{}')) and sent_at is null and claimed_at is not null;
  get diagnostics v_n = row_count;
  return v_n;
end $$;
revoke all on function public.limit_notification_platform(bigint[], public.device_platform) from public, anon, authenticated;
grant execute on function public.limit_notification_platform(bigint[], public.device_platform) to service_role;

-- ============================================================================================================
-- 3. Heartbeats: each device on its own
-- ============================================================================================================
-- A reinstall has a new device_id and the old row stays behind, so "per device" alone would let a deleted install hold
-- an episode open and would miss a reinstall without access. Hence: the FIRST check-in of an unknown install continues
-- the newest install on the same platform, and the older rows of that platform count as replaced until they check in.
create type public.install_role as enum ('current', 'stand_in', 'replaced');

alter table public.heartbeats
  add column platform public.device_platform not null default 'ios',
  add column install_role public.install_role not null default 'current',
  add column auth_lost boolean not null default false,
  add column watched boolean not null default false;
comment on column public.heartbeats.platform is 'ios / android, as reported with the check-in (left out = ios).';
comment on column public.heartbeats.install_role is
  'replaced = a newer install on the same platform appeared and this one has not checked in since: ignored. '
  'stand_in = first seen without access, taken as the reinstall of an earlier one; current again once it is approved, '
  'or once an earlier install checks in (then it was a second phone, not a reinstall).';
comment on column public.heartbeats.auth_lost is
  'This device (or the install it continues) was approved and then reported another state. False for a first phone that was never set up.';
comment on column public.heartbeats.watched is
  'Silence watch (TA-3): the device that last reported access and modules on. At most one per user.';

-- Rows from before: the old rule only ever looked at the newest check-in, so only that row counts.
update public.heartbeats h set install_role = 'replaced'
 where exists (select 1 from public.heartbeats n
                where n.user_id = h.user_id and (n.received_at, n.device_id) > (h.received_at, h.device_id));
-- Keep an episode that is open right now attached to the device that is switched off.
update public.heartbeats h set auth_lost = true
  from public.tamper_events t
 where t.user_id = h.user_id and t.kind = 'auth_revoked' and t.resolved_at is null and h.auth_status <> 'approved'
   and h.install_role = 'current';

-- Which check-in does the 36 h rule look at? Replaced installs never count.
--   * The watched device: the one that last reported access AND modules on. A phone that protects nothing (no modules,
--     or no access) neither hides its silence nor ends it. Losing access does not end the watch.
--   * The watched device switches its modules off: the watch goes to the newest other phone that still protects and
--     was heard from in the last 36 h. One silent for longer may be in a drawer and is not dug up.
--   * Nobody watched (all modules switched off, or rows from before this migration): the rule as before, i.e. the
--     newest check-in of any device, not watched when it reports 0 modules (decision 3a).
--   * Never checked in: watched, last_at null (the caller counts from the pairing).
--   * p_since (start of the active pairing): a watched device silent since BEFORE it does not count when another
--     device checked in after it; then the newest check-in counts, as before B3 (review 2 #1). With one device
--     nothing changes.
-- The trade-off: protection moving to a new phone moves the watch, so an old phone that was put away, sold or signed
-- out raises nothing. The price: while two phones both have modules on, one of them going silent is not noticed as
-- long as the other checks in. And an old phone given away BEFORE the new one has any module on raises one alert,
-- which is true: nothing is protecting this person.
create function ungoon_private.watch_counts(p_watched boolean, p_user uuid, p_received_at timestamptz,
                                            p_since timestamptz)
returns boolean
language sql stable security definer set search_path = '' as $$
  select p_watched and not (p_since is not null and p_received_at < p_since and exists (
    select 1 from public.heartbeats n
     where n.user_id = p_user and n.install_role <> 'replaced' and n.received_at > p_received_at));
$$;
revoke all on function ungoon_private.watch_counts(boolean, uuid, timestamptz, timestamptz) from public, anon, authenticated;

create function ungoon_private.watched_check_in(p_user uuid, p_since timestamptz default null)
returns table (watched boolean, last_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select coalesce(r.on_watch, true), r.received_at
    from (select 1) one
    left join lateral (
      select h.watched or h.enabled_nudge_count + h.enabled_commit_count + h.enabled_lockdown_count > 0 as on_watch,
             h.received_at
        from public.heartbeats h
       where h.user_id = p_user and h.install_role <> 'replaced'
       -- Ties on received_at: the device with more modules on (the careful side: keep watching).
       order by ungoon_private.watch_counts(h.watched, h.user_id, h.received_at, p_since) desc, h.received_at desc,
                h.enabled_nudge_count + h.enabled_commit_count + h.enabled_lockdown_count desc
       limit 1) r on true;
$$;
revoke all on function ungoon_private.watched_check_in(uuid, timestamptz) from public, anon, authenticated;

-- Body of 20261215000200 (PA-8) with one more argument, LAST and optional: existing calls keep working. Dropped first
-- (an overload would make /rpc/record_heartbeat ambiguous), so the grants are repeated below.
drop function public.record_heartbeat(uuid, timestamptz, public.auth_status, smallint, smallint, smallint, smallint, smallint, text, public.web_blocker_state);
create function public.record_heartbeat(
  p_device_id uuid, p_sent_at timestamptz, p_auth_status public.auth_status,
  p_shields_expected_count smallint, p_shields_applied_count smallint,
  p_enabled_nudge_count smallint, p_enabled_commit_count smallint, p_enabled_lockdown_count smallint,
  p_app_version text, p_web_blocker_state public.web_blocker_state default null,
  p_platform public.device_platform default null)                                                     -- B3
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_prev public.auth_status;
  -- B3 (down to v_tell)
  v_own public.heartbeats;
  v_known boolean;
  v_platform public.device_platform;
  v_role public.install_role := 'current';
  v_prev_at timestamptz;
  v_prev_lost boolean := false;
  v_prev_watched boolean := false;
  v_modules int := coalesce(p_enabled_nudge_count, 0) + coalesce(p_enabled_commit_count, 0)
                   + coalesce(p_enabled_lockdown_count, 0);
  v_watch boolean;
  v_revoked_at timestamptz;
  v_hold boolean;
  v_tell boolean;
  v_since timestamptz;                                                                                -- review 2 #1
  v_list jsonb := '[]'::jsonb;
  v_ev public.tamper_events;
  v_sent int;
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  if not exists (select 1 from public.profiles where id = v_uid) then raise exception 'UG_PROFILE_REQUIRED'; end if;
  if p_device_id is null or p_auth_status is null then raise exception 'UG_INVALID_INPUT'; end if;
  perform ungoon_private.assert_client_time(p_sent_at);

  -- B3: two devices of one person take turns (the flags below are written on each other's rows).
  perform pg_advisory_xact_lock(hashtextextended('ungoon:heartbeat:' || v_uid::text, 0));
  -- B3: compare with what THIS device said last, not with the newest check-in of any device.
  select * into v_own from public.heartbeats h where h.user_id = v_uid and h.device_id = p_device_id;
  v_known := found;
  v_platform := coalesce(p_platform, v_own.platform, 'ios');
  if v_known then
    v_prev := v_own.auth_status;
    v_prev_at := v_own.received_at;
    v_prev_lost := v_own.auth_lost;
    v_prev_watched := v_own.watched;
    if v_own.install_role = 'stand_in' and p_auth_status <> 'approved' then v_role := 'stand_in'; end if;
    if v_own.install_role = 'replaced' then
      -- This install is alive, so the newer one was a second phone, not a reinstall: it lost nothing itself.
      update public.heartbeats h set install_role = 'current', auth_lost = false
       where h.user_id = v_uid and h.platform = v_platform and h.install_role = 'stand_in';
    end if;
  else
    -- Unknown install: continue the newest one on this platform (delete + reinstall). Another platform is another phone.
    select h.auth_status, h.received_at into v_prev, v_prev_at from public.heartbeats h
     where h.user_id = v_uid and h.platform = v_platform and h.install_role <> 'replaced'
     order by h.received_at desc limit 1;
    if found then
      select bool_or(h.auth_lost), bool_or(h.watched) into v_prev_lost, v_prev_watched from public.heartbeats h
       where h.user_id = v_uid and h.platform = v_platform and h.install_role <> 'replaced';
      if p_auth_status <> 'approved' then v_role := 'stand_in'; end if;
      update public.heartbeats h set install_role = 'replaced', watched = false
       where h.user_id = v_uid and h.platform = v_platform;
    end if;
  end if;
  -- Taking the watch needs access; keeping it does not.
  v_watch := v_modules > 0 and (p_auth_status = 'approved' or v_prev_watched);

  insert into public.heartbeats as h (user_id, device_id, sent_at, received_at, auth_status, shields_expected_count,
                                      shields_applied_count, enabled_nudge_count, enabled_commit_count,
                                      enabled_lockdown_count, app_version, web_blocker_state,
                                      platform, install_role, auth_lost, watched)                    -- B3
  values (v_uid, p_device_id, p_sent_at, now(), p_auth_status, p_shields_expected_count, p_shields_applied_count,
          coalesce(p_enabled_nudge_count, 0), coalesce(p_enabled_commit_count, 0), coalesce(p_enabled_lockdown_count, 0),
          p_app_version, p_web_blocker_state,                                                        -- note 09
          v_platform, v_role,                                                                        -- B3
          p_auth_status <> 'approved' and (v_prev_lost or coalesce(v_prev = 'approved', false)),     -- B3
          v_watch)                                                                                   -- B3
  on conflict (user_id, device_id) do update set
    sent_at = excluded.sent_at, received_at = excluded.received_at, auth_status = excluded.auth_status,
    shields_expected_count = excluded.shields_expected_count, shields_applied_count = excluded.shields_applied_count,
    enabled_nudge_count = excluded.enabled_nudge_count, enabled_commit_count = excluded.enabled_commit_count,
    enabled_lockdown_count = excluded.enabled_lockdown_count, app_version = excluded.app_version,
    web_blocker_state = excluded.web_blocker_state,                                                  -- note 09
    platform = excluded.platform, install_role = excluded.install_role,                              -- B3
    auth_lost = excluded.auth_lost, watched = excluded.watched;                                      -- B3
  -- B3: at most one watched device (rules: see watched_check_in).
  if v_watch then
    update public.heartbeats h set watched = false
     where h.user_id = v_uid and h.device_id <> p_device_id and h.watched;
  elsif v_prev_watched then
    update public.heartbeats h set watched = true
     where h.user_id = v_uid and h.device_id = (
       select o.device_id from public.heartbeats o
        where o.user_id = v_uid and o.device_id <> p_device_id and o.install_role <> 'replaced'
          and o.auth_status = 'approved' and o.received_at > now() - interval '36 hours'
          and o.enabled_nudge_count + o.enabled_commit_count + o.enabled_lockdown_count > 0
        order by o.received_at desc limit 1);
  end if;

  select p.accepted_at into v_since from public.partnerships p                                      -- review 2 #1
   where p.requester_id = v_uid and p.status = 'active';
  for v_ev in
    update public.tamper_events set resolved_at = greatest(now(), detected_at)
     where user_id = v_uid and kind = 'heartbeat_missing' and resolved_at is null
       -- B3: a second phone without modules does not end the silence of the phone that was protecting.
       and not exists (select 1 from ungoon_private.watched_check_in(v_uid, v_since) w
                        where w.watched and w.last_at < now() - interval '36 hours')
    returning *
  loop
    delete from public.notification_outbox
     where event_id = v_ev.id and sent_at is null and claimed_at is null;
    if exists (select 1 from public.notification_outbox where event_id = v_ev.id) then
      if ungoon_private.alert_partners(v_ev, 'back_online') > 0 then
        v_list := v_list || jsonb_build_object('type', 'back_online', 'event_id', v_ev.id);
      end if;
    end if;
  end loop;

  select t.received_at into v_revoked_at from public.tamper_events t                                 -- B3
   where t.user_id = v_uid and t.kind = 'auth_revoked' and t.resolved_at is null;
  if p_auth_status = 'approved' then
    -- B3: 'approved' from this device says nothing about another one. The episode stays open while another device
    -- that still checks in (36 h) is switched off, or, when the report came without a device (report_tamper_event),
    -- has not been heard since. A device silent for longer cannot hold it open for ever; the episode then ends, but
    -- without "protection is back on", because nothing came back.
    -- Review 2 #6: a device not heard from since a report without a device (it may be the one that sent it) holds
    -- the episode for 36 h after the REPORT, not after its own last check-in; if it ends only by time, nothing is
    -- told. A device that was already switched off (auth_lost) is not such a candidate.
    v_tell := v_prev_lost or (not exists (
      select 1 from public.heartbeats h
       where h.user_id = v_uid and h.device_id <> p_device_id and h.install_role <> 'replaced' and h.auth_lost
         and h.received_at >= v_revoked_at)    -- lost in THIS episode, not a phone switched off long ago
      and not exists (
      select 1 from public.heartbeats h
       where h.user_id = v_uid and h.device_id <> p_device_id and h.install_role <> 'replaced' and not h.auth_lost
         and h.received_at < v_revoked_at and v_revoked_at <= now() - interval '36 hours'));
    v_hold := exists (
      select 1 from public.heartbeats h
       where h.user_id = v_uid and h.device_id <> p_device_id and h.install_role <> 'replaced'
         and ((h.auth_lost and h.received_at > now() - interval '36 hours')
              or (v_tell and not v_prev_lost and h.received_at < v_revoked_at
                  and (h.received_at > now() - interval '36 hours'
                       or (not h.auth_lost and v_revoked_at > now() - interval '36 hours')))));
    for v_ev in
      update public.tamper_events set resolved_at = greatest(now(), detected_at)
       where user_id = v_uid and kind = 'auth_revoked' and resolved_at is null and not v_hold         -- B3
      returning *
    loop
      if v_tell and exists (select 1 from public.notification_outbox where event_id = v_ev.id) then
        if ungoon_private.alert_partners(v_ev, 'protection_restored') > 0 then
          v_list := v_list || jsonb_build_object('type', 'protection_restored', 'event_id', v_ev.id);
        end if;
      end if;
    end loop;
  elsif v_prev = 'approved' or (v_prev_lost and not exists (
          -- Review 2 #2: a phone that was away and comes back still switched off is not told again while another
          -- phone protects (access + modules on, heard in 36 h): the partner already knows. Told again when nothing
          -- else protects any more, or after this phone was approved in between (then v_prev = 'approved').
          select 1 from public.heartbeats h
           where h.user_id = v_uid and h.device_id <> p_device_id and h.install_role <> 'replaced'
             and h.auth_status = 'approved' and h.received_at > now() - interval '36 hours'
             and h.enabled_nudge_count + h.enabled_commit_count + h.enabled_lockdown_count > 0)) then
    -- B3: v_prev_lost without an open episode = it was closed while this phone was away; it is back, still off.
    -- A fresh loss while the open episode is about ANOTHER phone is news: end that episode silently, open a new one.
    -- It is about another phone when this one was fine after it began, or another one is switched off in it.
    -- (Otherwise this phone reported the loss itself a moment ago, report_tamper_event: same episode, no second alert.)
    -- Review 2 #7: "fine after it began" only counts with another device; with one phone that is a report stored
    -- while its approved check-in ran, and the episode is joined as before B3.
    if v_prev = 'approved' and ((v_prev_at > v_revoked_at and exists (
         select 1 from public.heartbeats h
          where h.user_id = v_uid and h.device_id <> p_device_id and h.install_role <> 'replaced')) or exists (
         select 1 from public.heartbeats h
          where h.user_id = v_uid and h.device_id <> p_device_id and h.install_role <> 'replaced' and h.auth_lost
            and h.received_at >= v_revoked_at)) then
      update public.tamper_events set resolved_at = greatest(now(), detected_at)
       where user_id = v_uid and kind = 'auth_revoked' and resolved_at is null;
    end if;
    for v_ev in
      insert into public.tamper_events (user_id, kind, detected_at)
      values (v_uid, 'auth_revoked', least(p_sent_at, now()))
      on conflict (user_id, kind)
        where resolved_at is null and kind in ('auth_revoked', 'heartbeat_missing', 'web_blocker_off') do nothing
      returning *
    loop
      v_sent := ungoon_private.alert_partners(v_ev, 'auth_revoked');
      v_list := v_list || jsonb_build_object('type', 'auth_revoked', 'event_id', v_ev.id);
    end loop;
  end if;

  -- note 09 §8: Safari content blocker. 'fault' and null fall through: nothing happens, and an open episode stays
  -- open (a fault is not a restore). 'not_set_up' closes an open episode silently (decision 2026-12-09). A
  -- web_blocker_off alert still queued stays queued (the switch really did go off).
  -- The episode is per USER, the state per DEVICE: 'on' / 'not_set_up' close it only when no other device of the
  -- user still reports 'off' on its heartbeat row (one row per (user_id, device_id), overwritten above, so that row
  -- IS the device's latest state). This device's own row was just overwritten, hence <>.
  if p_web_blocker_state in ('on', 'not_set_up') and exists (
       select 1 from public.heartbeats h
        where h.user_id = v_uid and h.device_id <> p_device_id and h.web_blocker_state = 'off') then
    null;  -- another device is still switched off: the episode stays open, nothing is sent
  elsif p_web_blocker_state = 'on' then
    for v_ev in
      update public.tamper_events set resolved_at = greatest(now(), detected_at)
       where user_id = v_uid and kind = 'web_blocker_off' and resolved_at is null
      returning *
    loop
      if exists (select 1 from public.notification_outbox where event_id = v_ev.id)
         and ungoon_private.shows_kinds(v_uid) then                                                   -- PA-8
        if ungoon_private.alert_partners(v_ev, 'protection_restored') > 0 then
          v_list := v_list || jsonb_build_object('type', 'protection_restored', 'event_id', v_ev.id);
        end if;
      end if;
    end loop;
  elsif p_web_blocker_state = 'not_set_up' then
    update public.tamper_events set resolved_at = greatest(now(), detected_at)
     where user_id = v_uid and kind = 'web_blocker_off' and resolved_at is null;
  elsif p_web_blocker_state = 'off' then
    for v_ev in
      insert into public.tamper_events (user_id, kind, detected_at)
      values (v_uid, 'web_blocker_off', least(p_sent_at, now()))
      on conflict (user_id, kind)
        where resolved_at is null and kind in ('auth_revoked', 'heartbeat_missing', 'web_blocker_off') do nothing
      returning *
    loop
      v_sent := ungoon_private.alert_partners(v_ev, 'web_blocker_off');
      v_list := v_list || jsonb_build_object('type', 'web_blocker_off', 'event_id', v_ev.id);
    end loop;
  end if;

  return jsonb_build_object('ok', true, 'user_id', v_uid, 'notifications', v_list);
end $$;

revoke all on function public.record_heartbeat(uuid, timestamptz, public.auth_status, smallint, smallint, smallint, smallint, smallint, text, public.web_blocker_state, public.device_platform)
  from public, anon, authenticated;
grant execute on function public.record_heartbeat(uuid, timestamptz, public.auth_status, smallint, smallint, smallint, smallint, smallint, text, public.web_blocker_state, public.device_platform)
  to authenticated, service_role;
comment on function public.record_heartbeat(uuid, timestamptz, public.auth_status, smallint, smallint, smallint, smallint, smallint, text, public.web_blocker_state, public.device_platform) is
  'TA-2 check-in, one row per device, overwritten. Ends silence (TA-3) and revocation (TA-7) episodes, opens '
  'auth_revoked (TA-1 backstop) and web_blocker_off (note 09 §8). Each device is compared with itself; the first '
  'check-in of an unknown install continues the newest install on the same platform. p_platform left out = iPhone.';

-- Body of 20261209000200. CREATE OR REPLACE keeps the grants (service_role only).
create or replace function public.watchdog_scan()
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_expired int := 0;
  v_new int := 0;
  v_pruned int := 0;
  v_n int;
  v_r public.unlock_requests;
  v_ev public.tamper_events;
begin
  perform pg_advisory_xact_lock(hashtextextended('ungoon:watchdog', 0));

  for v_r in
    update public.unlock_requests set status = 'expired'
     where status = 'pending' and expires_at <= now()
    returning *
  loop
    perform ungoon_private.enqueue(
      case when v_r.request_kind = 'unlock' then 'unlock_expired' else 'weakening_expired' end::public.notification_type,
      v_r.requester_id, v_r.requester_id, v_r.requester_id, v_r.module_kind, v_r.weaken_change,
      null, null, null, v_r.id);
    v_expired := v_expired + 1;
  end loop;

  for v_ev in
    with last_seen as (
      select p.requester_id as user_id,
             ungoon_private.effective_threshold_hours(pr.heartbeat_threshold_hours, pr.threshold_prev_hours,
                                                      pr.threshold_raised_at) as threshold_hours,
             greatest(p.accepted_at, w.last_at) as last_at                                           -- B3
        from public.partnerships p
        join public.profiles pr on pr.id = p.requester_id
        cross join lateral ungoon_private.watched_check_in(p.requester_id, p.accepted_at) w          -- B3
       where p.status = 'active'
         -- TA-3 decision 3a (2026-12-05), per device since B3: no silence alert before protection. Which check-in
         -- counts, and when nobody is watched, is decided in ungoon_private.watched_check_in().
         and w.watched
    )
    insert into public.tamper_events (user_id, kind, detected_at)
    select user_id, 'heartbeat_missing', now() from last_seen
     where last_at < now() - make_interval(hours => threshold_hours)
    on conflict (user_id, kind)
      where resolved_at is null and kind in ('auth_revoked', 'heartbeat_missing', 'web_blocker_off') do nothing  -- note 09
    returning *
  loop
    perform ungoon_private.alert_partners(v_ev, 'heartbeat_missing',
      (select ungoon_private.effective_threshold_hours(pr.heartbeat_threshold_hours, pr.threshold_prev_hours,
                                                       pr.threshold_raised_at)
         from public.profiles pr where pr.id = v_ev.user_id));
    v_new := v_new + 1;
  end loop;

  delete from public.tamper_events
   where received_at < now() - interval '90 days'
     and (resolved_at is not null or kind not in ('auth_revoked', 'heartbeat_missing', 'web_blocker_off'));     -- note 09
  get diagnostics v_n = row_count; v_pruned := v_pruned + v_n;
  delete from public.unlock_requests where created_at < now() - interval '90 days' and status <> 'pending';
  get diagnostics v_n = row_count; v_pruned := v_pruned + v_n;
  delete from public.sos_pings where created_at < now() - interval '90 days';
  get diagnostics v_n = row_count; v_pruned := v_pruned + v_n;
  delete from public.invite_attempts where attempted_at < now() - interval '1 hour';
  get diagnostics v_n = row_count; v_pruned := v_pruned + v_n;
  delete from public.notification_outbox o
   where ((o.sent_at is not null and o.created_at < now() - interval '30 days')
          or (o.sent_at is null and o.created_at < now() - interval '7 days'))
     and not exists (select 1 from public.tamper_events t where t.id = o.event_id and t.resolved_at is null);
  get diagnostics v_n = row_count; v_pruned := v_pruned + v_n;

  return jsonb_build_object('expired_unlocks', v_expired, 'new_silence_events', v_new, 'pruned', v_pruned);
end $$;

-- ============================================================================================================
-- 4. partner_overview: last check-in, state and `silent` from the watched device
-- ============================================================================================================
-- Body of 20261210000200. Before, a new phone that was never set up showed the partner "not allowed" and a fresh
-- check-in time while the protecting phone was silent.
create or replace function public.partner_overview()
returns table (
  partnership_id uuid, user_id uuid, display_name text, mutual boolean, accepted_at timestamptz,
  last_check_in_at timestamptz, auth_status public.auth_status, heartbeat_threshold_hours smallint, silent boolean,
  partner_view public.partner_view, last_sos_at timestamptz, sos_count_30d integer)
language sql stable security definer set search_path = '' as $$
  select p.id, p.requester_id, pr.display_name, p.mutual, p.accepted_at,
         hb.received_at, hb.auth_status, eff.hours,
         coalesce(hb.received_at, p.accepted_at) < now() - make_interval(hours => eff.hours),
         pr.partner_view,
         (select max(s.created_at) from public.sos_pings s where s.user_id = p.requester_id and s.created_at >= p.accepted_at),
         (select count(*)::int from public.sos_pings s
           where s.user_id = p.requester_id and s.created_at >= greatest(p.accepted_at, now() - interval '30 days'))
    from public.partnerships p
    join public.profiles pr on pr.id = p.requester_id
    cross join lateral (select ungoon_private.effective_threshold_hours(
                          pr.heartbeat_threshold_hours, pr.threshold_prev_hours, pr.threshold_raised_at) as hours) eff
    left join lateral (
      select h.received_at, h.auth_status from public.heartbeats h
       where h.user_id = p.requester_id and h.install_role <> 'replaced'                            -- B3
       order by ungoon_private.watch_counts(h.watched, h.user_id, h.received_at, p.accepted_at) desc,  -- B3
                h.received_at desc limit 1) hb on true
   where p.partner_id = (select auth.uid()) and p.status = 'active';
$$;

-- ============================================================================================================
-- 5. export_my_data: the new columns, and how the person signs in
-- ============================================================================================================
-- Body of 20261214000300. delete_my_account needs no change: every new column sits in a table that already cascades,
-- and auth.identities (Apple, Google, email) cascades from auth.users.
create or replace function public.export_my_data()
returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;

  return jsonb_build_object(
    'format', 'ungoon-export-1',
    'exported_at', now(),
    'account', (select jsonb_build_object('id', u.id, 'email', u.email, 'created_at', u.created_at,
                                          'last_sign_in_at', u.last_sign_in_at,
                                          -- B3: Apple, Google, email code. `name` / `picture` = what Google sent.
                                          'sign_in_methods', coalesce((select jsonb_agg(jsonb_build_object(
                                              'provider', i.provider, 'email', i.identity_data->>'email',
                                              'name', coalesce(i.identity_data->>'full_name', i.identity_data->>'name'),
                                              'picture', coalesce(i.identity_data->>'picture', i.identity_data->>'avatar_url'),
                                              'created_at', i.created_at, 'last_sign_in_at', i.last_sign_in_at)
                                              order by i.created_at, i.provider)
                                            from auth.identities i where i.user_id = v_uid), '[]'::jsonb))
                  from auth.users u where u.id = v_uid),
    'profile', (select jsonb_build_object(
                         'display_name', pr.display_name,
                         'heartbeat_threshold_hours', pr.heartbeat_threshold_hours,
                         'discreet_notifications', pr.discreet_notifications,
                         'partner_view', pr.partner_view,
                         'created_at', pr.created_at, 'updated_at', pr.updated_at)
                  from public.profiles pr where pr.id = v_uid),
    -- APNs token and Android push address deliberately left out (a push credential, not user data).
    'devices', coalesce((select jsonb_agg(jsonb_build_object(
                         'device_id', d.device_id, 'platform', d.platform, 'apns_env', d.apns_env,
                         'push_address_kind', d.push_address_kind, 'updated_at', d.updated_at)
                         order by d.updated_at, d.device_id)
                  from public.device_tokens d where d.user_id = v_uid), '[]'::jsonb),
    -- Invite-code hash deliberately left out.
    'partnerships', coalesce((select jsonb_agg(jsonb_build_object(
                         'id', p.id,
                         'role', case when p.requester_id = v_uid then 'requester' else 'partner' end,
                         'counterpart_id', case when p.requester_id = v_uid then p.partner_id else p.requester_id end,
                         'status', p.status, 'mutual', p.mutual, 'created_at', p.created_at,
                         'invite_expires_at', p.invite_expires_at, 'accepted_at', p.accepted_at,
                         'ended_at', p.ended_at, 'ended_by_me', p.ended_by is not distinct from v_uid)
                         order by p.created_at, p.id)
                  from public.partnerships p where p.requester_id = v_uid or p.partner_id = v_uid), '[]'::jsonb),
    'invite_attempts', coalesce((select jsonb_agg(jsonb_build_object(
                         'attempted_at', a.attempted_at, 'succeeded', a.succeeded) order by a.attempted_at, a.id)
                  from public.invite_attempts a where a.user_id = v_uid), '[]'::jsonb),
    'unlock_requests', coalesce((select jsonb_agg(jsonb_build_object(
                         'id', r.id, 'partnership_id', r.partnership_id, 'request_kind', r.request_kind,
                         'module_kind', r.module_kind, 'module_slot', r.module_slot, 'level', r.level,
                         'requested_minutes', r.requested_minutes, 'weaken_change', r.weaken_change,
                         'level_to', r.level_to, 'reason_code', r.reason_code, 'status', r.status,
                         'granted_minutes', r.granted_minutes, 'created_at', r.created_at,
                         'expires_at', r.expires_at, 'responded_at', r.responded_at)
                         order by r.created_at, r.id)
                  from public.unlock_requests r where r.requester_id = v_uid), '[]'::jsonb),
    'answered_requests', coalesce((select jsonb_agg(jsonb_build_object(
                         'id', r.id, 'partnership_id', r.partnership_id, 'request_kind', r.request_kind,
                         'status', r.status, 'granted_minutes', r.granted_minutes,
                         'created_at', r.created_at, 'responded_at', r.responded_at)
                         order by r.created_at, r.id)
                  from public.unlock_requests r where r.partner_id = v_uid), '[]'::jsonb),
    'heartbeats', coalesce((select jsonb_agg(jsonb_build_object(
                         'device_id', h.device_id, 'sent_at', h.sent_at, 'received_at', h.received_at,
                         'auth_status', h.auth_status, 'shields_expected_count', h.shields_expected_count,
                         'shields_applied_count', h.shields_applied_count,
                         'enabled_nudge_count', h.enabled_nudge_count, 'enabled_commit_count', h.enabled_commit_count,
                         'enabled_lockdown_count', h.enabled_lockdown_count, 'app_version', h.app_version,
                         'web_blocker_state', h.web_blocker_state,
                         'platform', h.platform, 'install_role', h.install_role,
                         'auth_lost', h.auth_lost, 'watched', h.watched)
                         order by h.received_at, h.device_id)
                  from public.heartbeats h where h.user_id = v_uid), '[]'::jsonb),
    'module_states', coalesce((select jsonb_agg(jsonb_build_object(
                         'module_kind', m.module_kind, 'module_slot', m.module_slot, 'enabled', m.enabled,
                         'level', m.level, 'lock_until', m.lock_until, 'updated_at', m.updated_at)
                         order by m.module_kind, m.module_slot)
                  from public.module_states m where m.user_id = v_uid), '[]'::jsonb),
    'streak_counts', coalesce((select jsonb_agg(jsonb_build_object(
                         'module_kind', s.module_kind, 'module_slot', s.module_slot,
                         'current_streak', s.current_streak, 'best_streak', s.best_streak,
                         'as_of_date', s.as_of_date, 'updated_at', s.updated_at)
                         order by s.module_kind, s.module_slot)
                  from public.streak_counts s where s.user_id = v_uid), '[]'::jsonb),
    'tamper_events', coalesce((select jsonb_agg(jsonb_build_object(
                         'id', t.id, 'kind', t.kind, 'module_kind', t.module_kind, 'module_slot', t.module_slot,
                         'weaken_change', t.weaken_change, 'level_from', t.level_from, 'level_to', t.level_to,
                         'effective_at', t.effective_at, 'hours_from', t.hours_from, 'hours_to', t.hours_to,
                         'mismatch_count', t.mismatch_count, 'detected_at', t.detected_at,
                         'received_at', t.received_at, 'resolved_at', t.resolved_at)
                         order by t.detected_at, t.id)
                  from public.tamper_events t where t.user_id = v_uid), '[]'::jsonb),
    'sos_pings', coalesce((select jsonb_agg(jsonb_build_object(
                         'id', s.id, 'module_kind', s.module_kind, 'created_at', s.created_at)
                         order by s.created_at, s.id)
                  from public.sos_pings s where s.user_id = v_uid), '[]'::jsonb),
    'partner_notices', coalesce((select jsonb_agg(jsonb_build_object(
                         'id', n.id, 'kind', n.kind, 'counterpart_name', n.counterpart_name,
                         'occurred_at', n.occurred_at, 'dismissed_at', n.dismissed_at, 'created_at', n.created_at)
                         order by n.occurred_at, n.id)
                  from public.partner_notices n where n.recipient_id = v_uid), '[]'::jsonb),
    -- SQ-15: membership and opt-in flags.
    'squads', coalesce((select jsonb_agg(jsonb_build_object(
                         'squad_id', sm.squad_id, 'role', sm.role, 'share_streak', sm.share_streak,
                         'share_struggling_signal', sm.share_struggling_signal, 'joined_at', sm.joined_at)
                         order by sm.joined_at, sm.squad_id)
                  from public.squad_members sm where sm.user_id = v_uid), '[]'::jsonb),
    'squad_week_checkins', coalesce((select jsonb_agg(jsonb_build_object(
                         'squad_id', c.squad_id, 'week_start', c.week_start, 'mood', c.mood,
                         'rough_pushed', c.rough_pushed)
                         order by c.week_start)
                  from public.squad_week_checkins c where c.user_id = v_uid), '[]'::jsonb),
    -- An array of 0 or 1 rows, so no section is ever null (like every other section).
    'squad_stats', coalesce((select jsonb_agg(jsonb_build_object(
                         'overall_current', st.overall_current, 'overall_best', st.overall_best,
                         'as_of', st.as_of, 'updated_at', st.updated_at))
                  from public.squad_stats st where st.user_id = v_uid), '[]'::jsonb),
    -- Invites I created, without the code hash (like partner invites).
    'squad_invites', coalesce((select jsonb_agg(jsonb_build_object(
                         'id', i.id, 'squad_id', i.squad_id, 'expires_at', i.expires_at, 'used_at', i.used_at)
                         order by i.expires_at, i.id)
                  from public.squad_invites i where i.created_by = v_uid), '[]'::jsonb),
    'squad_removals', coalesce((select jsonb_agg(jsonb_build_object(
                         'squad_id', r.squad_id, 'removed_on', r.removed_on) order by r.removed_on, r.squad_id)
                  from public.squad_removals r where r.user_id = v_uid), '[]'::jsonb),
    -- Only blocks I made. Blocks against me are never exported.
    'user_blocks', coalesce((select jsonb_agg(jsonb_build_object(
                         'blocked_id', b.blocked_id, 'created_at', b.created_at) order by b.created_at, b.blocked_id)
                  from public.user_blocks b where b.blocker_id = v_uid), '[]'::jsonb),
    'squad_cheer_counts', jsonb_build_object(
                         'sent', (select count(*) from public.squad_cheers c where c.from_user = v_uid),
                         'received', (select count(*) from public.squad_cheers c where c.to_user = v_uid)),
    -- Push queue rows that are about the caller or addressed to the caller (kept at most 7 days; squad rows are
    -- deleted when delivered): type, direction and timing only.
    'notifications', coalesce((select jsonb_agg(jsonb_build_object(
                         'type', o.type,
                         'direction', case when o.recipient_id = v_uid then 'received' else 'about_me' end,
                         'created_at', o.created_at, 'sent_at', o.sent_at)
                         order by o.id)
                  from public.notification_outbox o
                 where o.recipient_id = v_uid or o.subject_id = v_uid or o.module_owner_id = v_uid), '[]'::jsonb)
  );
end $$;
