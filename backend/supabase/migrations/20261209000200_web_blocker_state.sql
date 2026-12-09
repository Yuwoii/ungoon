-- Build 5 / Step 7 Safari content blocker, backend part (note 09 §7.2, §7.3, §8; brief D6/D7; PRD PR-1 / AR-8).
-- Uses the enum values added in 20261209000100_web_blocker_enums.sql (separate file: a new enum value cannot be
-- used in the transaction that adds it).
--
-- Privacy (D7): the backend learns ONE state of Ungoon's own Safari extension (not_set_up / on / off / fault) and
-- one tamper kind. Never a site, domain, list, category or count of sites.
--
-- Rules (owner, note 09 §7.2, decided 2026-12-08):
--   * Partner is alerted only when the main "Allow Extension" switch goes off: tamper kind web_blocker_off,
--     device-reported (report_tamper_event) AND heartbeat-derived (record_heartbeat, web_blocker_state = 'off'),
--     one open episode per user, like auth_revoked.
--   * Back 'on' resolves the episode and reuses protection_restored (only if the partner was / will be told).
--   * 'not_set_up' (the user removed / never added the Safari blocker) resolves an open web_blocker_off episode
--     SILENTLY: no partner push, no protection_restored (orchestrator decision 2026-12-09). The removal itself
--     already reaches the partner through the weakening gate; without this the episode would stay open forever.
--   * Several devices (review M3, 2026-12-09): 'on' / 'not_set_up' resolve the episode only when NO OTHER device of
--     the user still has web_blocker_state = 'off' on its heartbeat row (one row per device = its latest state).
--     Otherwise device B's 'on' would close device A's episode and A's next 'off' would alert again every cycle.
--   * 'fault' never alerts the partner (user only) and leaves an open episode untouched.
--   * null web_blocker_state = an app version without the Safari blocker: nothing happens.
--
-- Never edit earlier migrations; this file only layers on top of them.

-- ---------- 1. heartbeats: the state column (one row per device, overwritten; no timeline) ----------
alter table public.heartbeats add column web_blocker_state public.web_blocker_state;
comment on column public.heartbeats.web_blocker_state is
  'Step 7 (note 09 §7.3): Safari content blocker state from the device classifier. null = app version without the '
  'Safari blocker. A state only, never a site, list or category (D7).';

-- ---------- 2. tamper_events: web_blocker_off is an episode (resolvable, one open per user) ----------
alter table public.tamper_events drop constraint tamper_events_resolution;
alter table public.tamper_events add constraint tamper_events_resolution check (
  resolved_at is null or (kind in ('auth_revoked', 'heartbeat_missing', 'web_blocker_off') and resolved_at >= detected_at));

-- TA-1 / TA-3 / Step 7: at most one OPEN episode per user and kind. Every ON CONFLICT below names this predicate.
drop index public.tamper_events_one_open_episode;
create unique index tamper_events_one_open_episode
  on public.tamper_events (user_id, kind)
  where resolved_at is null and kind in ('auth_revoked', 'heartbeat_missing', 'web_blocker_off');

-- ---------- 3. record_heartbeat: + p_web_blocker_state (trailing, default null → old clients unchanged) ----------
-- Signature change = drop + create (two overloads would make PostgREST calls ambiguous).
drop function public.record_heartbeat(uuid, timestamptz, public.auth_status, smallint, smallint, smallint, smallint, smallint, text);

-- TA-2: upsert the device's single heartbeat row and queue the partner notifications this check-in triggers:
--   back_online          — a silence episode ends whose alert already went out (or is in flight); an alert still
--                          waiting in the queue is withdrawn instead (no "silent" + "back" pair) (TA-3)
--   protection_restored  — authorisation is approved again after a revocation the partner was (or will be) told
--                          about (TA-7), or the Safari blocker is 'on' again after a web_blocker_off episode the
--                          partner was (or will be) told about (Step 7)
--   auth_revoked         — first heartbeat reporting a non-approved state after an approved one (TA-1 backstop)
--   web_blocker_off      — heartbeat reports web_blocker_state 'off' and no episode is open (Step 7 backstop for
--                          the device's own tamper report)
-- web_blocker_state 'not_set_up' resolves an open web_blocker_off episode without any notification (Step 7).
-- 'on' / 'not_set_up' resolve it only when no other device of the user is still 'off' (review M3).
-- Returns the list for the response; delivery is via notification_outbox.
create function public.record_heartbeat(
  p_device_id uuid, p_sent_at timestamptz, p_auth_status public.auth_status,
  p_shields_expected_count smallint, p_shields_applied_count smallint,
  p_enabled_nudge_count smallint, p_enabled_commit_count smallint, p_enabled_lockdown_count smallint,
  p_app_version text, p_web_blocker_state public.web_blocker_state default null)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_prev public.auth_status;
  v_list jsonb := '[]'::jsonb;
  v_ev public.tamper_events;
  v_sent int;
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  if not exists (select 1 from public.profiles where id = v_uid) then raise exception 'UG_PROFILE_REQUIRED'; end if;
  if p_device_id is null or p_auth_status is null then raise exception 'UG_INVALID_INPUT'; end if;
  perform ungoon_private.assert_client_time(p_sent_at);

  select h.auth_status into v_prev from public.heartbeats h
   where h.user_id = v_uid order by h.received_at desc limit 1;

  insert into public.heartbeats as h (user_id, device_id, sent_at, received_at, auth_status, shields_expected_count,
                                      shields_applied_count, enabled_nudge_count, enabled_commit_count,
                                      enabled_lockdown_count, app_version, web_blocker_state)
  values (v_uid, p_device_id, p_sent_at, now(), p_auth_status, p_shields_expected_count, p_shields_applied_count,
          coalesce(p_enabled_nudge_count, 0), coalesce(p_enabled_commit_count, 0), coalesce(p_enabled_lockdown_count, 0),
          p_app_version, p_web_blocker_state)
  on conflict (user_id, device_id) do update set
    sent_at = excluded.sent_at, received_at = excluded.received_at, auth_status = excluded.auth_status,
    shields_expected_count = excluded.shields_expected_count, shields_applied_count = excluded.shields_applied_count,
    enabled_nudge_count = excluded.enabled_nudge_count, enabled_commit_count = excluded.enabled_commit_count,
    enabled_lockdown_count = excluded.enabled_lockdown_count, app_version = excluded.app_version,
    web_blocker_state = excluded.web_blocker_state;

  for v_ev in
    update public.tamper_events set resolved_at = greatest(now(), detected_at)
     where user_id = v_uid and kind = 'heartbeat_missing' and resolved_at is null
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

  if p_auth_status = 'approved' then
    for v_ev in
      update public.tamper_events set resolved_at = greatest(now(), detected_at)
       where user_id = v_uid and kind = 'auth_revoked' and resolved_at is null
      returning *
    loop
      if exists (select 1 from public.notification_outbox where event_id = v_ev.id) then
        if ungoon_private.alert_partners(v_ev, 'protection_restored') > 0 then
          v_list := v_list || jsonb_build_object('type', 'protection_restored', 'event_id', v_ev.id);
        end if;
      end if;
    end loop;
  elsif v_prev = 'approved' then
    for v_ev in
      insert into public.tamper_events (user_id, kind, detected_at)
      values (v_uid, 'auth_revoked', least(p_sent_at, now()))
      on conflict (user_id, kind) where resolved_at is null and kind in ('auth_revoked', 'heartbeat_missing', 'web_blocker_off') do nothing
      returning *
    loop
      v_sent := ungoon_private.alert_partners(v_ev, 'auth_revoked');
      v_list := v_list || jsonb_build_object('type', 'auth_revoked', 'event_id', v_ev.id);
    end loop;
  end if;

  -- Step 7 (note 09 §7.2 / §8): only 'off' alerts and only 'on' restores with a push; 'not_set_up' closes an open
  -- episode silently (blocker removed: the removal reaches the partner via the weakening gate); 'fault' and null do
  -- nothing. A web_blocker_off alert still queued stays queued (the switch really did go off).
  -- Review M3: the episode is per USER, the state per DEVICE. 'on' / 'not_set_up' close it only when no other
  -- device of the user still reports 'off' on its heartbeat row (one row per (user_id, device_id), overwritten
  -- above, so that row IS the device's latest state). This device's own row was just overwritten, hence <>.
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
      if exists (select 1 from public.notification_outbox where event_id = v_ev.id) then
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
      on conflict (user_id, kind) where resolved_at is null and kind in ('auth_revoked', 'heartbeat_missing', 'web_blocker_off') do nothing
      returning *
    loop
      v_sent := ungoon_private.alert_partners(v_ev, 'web_blocker_off');
      v_list := v_list || jsonb_build_object('type', 'web_blocker_off', 'event_id', v_ev.id);
    end loop;
  end if;

  return jsonb_build_object('ok', true, 'user_id', v_uid, 'notifications', v_list);
end $$;

revoke all on function public.record_heartbeat(uuid, timestamptz, public.auth_status, smallint, smallint, smallint, smallint, smallint, text, public.web_blocker_state)
  from public, anon, authenticated;
grant execute on function public.record_heartbeat(uuid, timestamptz, public.auth_status, smallint, smallint, smallint, smallint, smallint, text, public.web_blocker_state)
  to authenticated, service_role;
comment on function public.record_heartbeat(uuid, timestamptz, public.auth_status, smallint, smallint, smallint, smallint, smallint, text, public.web_blocker_state) is
  'TA-2 check-in (one row per device, overwritten). Side effects: back_online, protection_restored, auth_revoked, '
  'and Step 7 web_blocker_off (state off) / protection_restored (state on after an off episode). not_set_up resolves '
  'an open web_blocker_off episode silently; fault and null leave it open; none of the three alerts (note 09 §7.2). '
  'on / not_set_up resolve only when no other device of the user still reports off (review M3).';

-- ---------- 4. report_tamper_event: accepts web_blocker_off (it already rejected only heartbeat_missing /
-- threshold_raised); only the ON CONFLICT predicate changes so it names the extended index. Body otherwise copied
-- from 20261203000300_functions.sql. CREATE OR REPLACE keeps the ACL (authenticated, service_role). ----------
create or replace function public.report_tamper_event(
  p_kind public.tamper_kind, p_detected_at timestamptz,
  p_module_kind public.module_kind default null, p_module_slot smallint default null,
  p_weaken_change public.weaken_change default null,
  p_level_from public.protection_level default null, p_level_to public.protection_level default null,
  p_effective_at timestamptz default null, p_mismatch_count smallint default null)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_ev public.tamper_events;
  v_id uuid;
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  if not exists (select 1 from public.profiles where id = v_uid) then raise exception 'UG_PROFILE_REQUIRED'; end if;
  if p_kind is null or p_kind in ('heartbeat_missing', 'threshold_raised') then raise exception 'UG_FORBIDDEN_KIND'; end if;
  perform ungoon_private.assert_client_time(p_detected_at);
  if (select count(*) from public.tamper_events
       where user_id = v_uid and received_at > now() - interval '24 hours') >= 100 then
    raise exception 'UG_RATE_LIMITED';
  end if;

  begin
    insert into public.tamper_events (user_id, kind, detected_at, module_kind, module_slot, weaken_change,
                                      level_from, level_to, effective_at, mismatch_count)
    values (v_uid, p_kind, p_detected_at, p_module_kind, p_module_slot, p_weaken_change,
            p_level_from, p_level_to, p_effective_at, p_mismatch_count)
    on conflict (user_id, kind) where resolved_at is null and kind in ('auth_revoked', 'heartbeat_missing', 'web_blocker_off') do nothing
    returning * into v_ev;
  exception when check_violation then
    raise exception 'UG_INVALID_EVENT';
  end;

  if v_ev.id is null then
    select id into v_id from public.tamper_events
     where user_id = v_uid and kind = p_kind and resolved_at is null;
    return jsonb_build_object('ok', true, 'user_id', v_uid, 'event_id', v_id, 'notify', false);
  end if;
  if p_kind = 'selfcheck_mismatch' then                                                              -- TA-5: never pushed
    return jsonb_build_object('ok', true, 'user_id', v_uid, 'event_id', v_ev.id, 'notify', false);
  end if;
  return jsonb_build_object('ok', true, 'user_id', v_uid, 'event_id', v_ev.id,
                            'notify', ungoon_private.alert_partners(v_ev, p_kind::text::public.notification_type) > 0);
end $$;
comment on function public.report_tamper_event(public.tamper_kind, timestamptz, public.module_kind, smallint, public.weaken_change, public.protection_level, public.protection_level, timestamptz, smallint) is
  'TA-1 / TA-4 / TA-5 / Step 7: device-reported tamper event. Weakening kinds always carry the module and a '
  'weaken_change; unpairing is never reported here (PA-5). web_blocker_off (Safari main switch off, note 09 §7.2) '
  'carries nothing else, alerts the partner, and a second one while an episode is open returns the open event with '
  'notify=false (like auth_revoked).';

-- ---------- 5. watchdog_scan: retention keeps OPEN web_blocker_off episodes (like auth_revoked) ----------
-- Body copied from 20261205000100_fixed_heartbeat_threshold.sql; only the two kind lists gain 'web_blocker_off'.
-- CREATE OR REPLACE keeps the existing ACL (service_role only).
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
             greatest(p.accepted_at, (select max(h.received_at) from public.heartbeats h where h.user_id = p.requester_id)) as last_at
        from public.partnerships p
        join public.profiles pr on pr.id = p.requester_id
       where p.status = 'active'
         -- TA-3 decision 3a (2026-12-05): no silence alert before protection. Skip the user when their NEWEST
         -- heartbeat (any device) reports 0 enabled modules. No heartbeat at all → coalesce(…, 1) keeps them
         -- watched, so a paired user who never checked in is still alerted 36 h after pairing. Ties on
         -- received_at resolve to the device with more modules on (the conservative side: keep watching).
         and coalesce((select h.enabled_nudge_count + h.enabled_commit_count + h.enabled_lockdown_count
                         from public.heartbeats h
                        where h.user_id = p.requester_id
                        order by h.received_at desc,
                                 h.enabled_nudge_count + h.enabled_commit_count + h.enabled_lockdown_count desc
                        limit 1), 1) > 0
    )
    insert into public.tamper_events (user_id, kind, detected_at)
    select user_id, 'heartbeat_missing', now() from last_seen
     where last_at < now() - make_interval(hours => threshold_hours)
    on conflict (user_id, kind) where resolved_at is null and kind in ('auth_revoked', 'heartbeat_missing', 'web_blocker_off') do nothing
    returning *
  loop
    perform ungoon_private.alert_partners(v_ev, 'heartbeat_missing',
      (select ungoon_private.effective_threshold_hours(pr.heartbeat_threshold_hours, pr.threshold_prev_hours,
                                                       pr.threshold_raised_at)
         from public.profiles pr where pr.id = v_ev.user_id));
    v_new := v_new + 1;
  end loop;

  delete from public.tamper_events
   where received_at < now() - interval '90 days' and (resolved_at is not null or kind not in ('auth_revoked', 'heartbeat_missing', 'web_blocker_off'));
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
