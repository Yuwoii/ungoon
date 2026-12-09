-- Build 5 / note "09 Step 7 Safari blocker" §7.3 + §8: the heartbeat carries the Safari content blocker's STATE, and
-- "switched off in Settings" becomes a partner-alerting episode like auth_revoked.
-- Needs 20261209000100_web_blocker_enums.sql (the new enum values must be committed before they are used here).
--
-- Privacy (brief D7 / PRD PR-1): one enum column and one enum argument. No site, domain, list or category; the
-- partner push says only that the list was switched off ("{name}'s Safari website list was switched off.").
--
-- Server rule (record_heartbeat, same pattern as auth_status → auth_revoked, 03 Tech §7.3):
--   off          → open ONE web_blocker_off episode (partial unique index) + partner alert
--   on           → resolve the open episode; "protection_restored" if the partner was (or will be) told
--   not_set_up   → resolve the open episode SILENTLY, no push (orchestrator decision 2026-12-09, Mac log question
--                  5: the device says not_set_up once the Safari list is no longer wanted, a change the partner
--                  already hears about through the weakening gate; otherwise the episode would stay open forever)
--   fault / null → nothing (owner rule: a fault is never a partner alert; null = older app versions)
--   Several devices (heartbeats PK (user_id, device_id), one row per device = its latest state): on / not_set_up
--   resolve the episode only while NO OTHER device of the user still has web_blocker_state = 'off'.
-- The device may also report the kind itself (report_tamper_event); both paths share the one open episode.
--
-- Never edit the 20261203* / 20261204* / 20261205* migrations; this file only layers on top of them.

-- ---------- 1. heartbeats.web_blocker_state ----------
-- Nullable, no default: rows written by app versions before build 5 stay null (= "unknown", never an alert).
alter table public.heartbeats add column web_blocker_state public.web_blocker_state;
comment on column public.heartbeats.web_blocker_state is
  'Note 09 §8: state of the Safari content blocker (not_set_up / on / off / fault); null = app version before '
  'build 5. A state only, never a site, list or category (D7).';

-- ---------- 2. tamper_events: web_blocker_off is an episode (it can be resolved) ----------
alter table public.tamper_events drop constraint tamper_events_resolution;
alter table public.tamper_events add constraint tamper_events_resolution check (
  resolved_at is null
  or (kind in ('auth_revoked', 'heartbeat_missing', 'web_blocker_off') and resolved_at >= detected_at));

-- At most one OPEN episode per user and kind, now for three kinds. Same name, dropped and recreated in this
-- migration; every function with `on conflict … where …` on this index is replaced below with the same predicate.
drop index public.tamper_events_one_open_episode;
create unique index tamper_events_one_open_episode
  on public.tamper_events (user_id, kind)
  where resolved_at is null and kind in ('auth_revoked', 'heartbeat_missing', 'web_blocker_off');

comment on type public.tamper_kind is
  'TA-1 / TA-3 / TA-4 / TA-5 + note 09 §8. Episodes (one open per user, resolvable): auth_revoked, '
  'heartbeat_missing, web_blocker_off. threshold_raised is dormant since 2026-12-05.';

-- ---------- 3. record_heartbeat: one more argument ----------
-- The argument list changes, so the old function is dropped (a second overload would make PostgREST's
-- /rpc/record_heartbeat ambiguous) and the grants are repeated. The new argument is LAST and defaults to null, so
-- every existing caller (9 arguments, positional or named) keeps working unchanged.
-- Body copied from 20261203000300_functions.sql; the only changes are marked "note 09".
drop function public.record_heartbeat(uuid, timestamptz, public.auth_status, smallint, smallint, smallint, smallint, smallint, text);

-- TA-2: upsert the device's single heartbeat row and queue the partner notifications this check-in triggers:
--   back_online          — a silence episode ends whose alert already went out (or is in flight); an alert still
--                          waiting in the queue is withdrawn instead (no "silent" + "back" pair) (TA-3)
--   protection_restored  — authorisation is approved again after a revocation the partner was (or will be) told
--                          about — also when the revocation alert has not been delivered yet (TA-7); the same for
--                          the Safari content blocker reported on again after a web_blocker_off episode (note 09)
--   auth_revoked         — first heartbeat reporting a non-approved state after an approved one (TA-1 backstop)
--   web_blocker_off      — a heartbeat reporting the Safari content blocker off while no episode is open (note 09)
-- web_blocker_state 'not_set_up' resolves an open web_blocker_off episode without any notification (note 09);
-- 'on' / 'not_set_up' resolve it only when no other device of the user still reports 'off'.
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
          p_app_version, p_web_blocker_state)                                                        -- note 09
  on conflict (user_id, device_id) do update set
    sent_at = excluded.sent_at, received_at = excluded.received_at, auth_status = excluded.auth_status,
    shields_expected_count = excluded.shields_expected_count, shields_applied_count = excluded.shields_applied_count,
    enabled_nudge_count = excluded.enabled_nudge_count, enabled_commit_count = excluded.enabled_commit_count,
    enabled_lockdown_count = excluded.enabled_lockdown_count, app_version = excluded.app_version,
    web_blocker_state = excluded.web_blocker_state;                                                  -- note 09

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

revoke all on function public.record_heartbeat(uuid, timestamptz, public.auth_status, smallint, smallint, smallint, smallint, smallint, text, public.web_blocker_state)
  from public, anon, authenticated;
grant execute on function public.record_heartbeat(uuid, timestamptz, public.auth_status, smallint, smallint, smallint, smallint, smallint, text, public.web_blocker_state)
  to authenticated, service_role;

comment on function public.record_heartbeat(uuid, timestamptz, public.auth_status, smallint, smallint, smallint, smallint, smallint, text, public.web_blocker_state) is
  'TA-2 heartbeat (one row per device, overwritten). Ends silence (TA-3) and revocation (TA-7) episodes, opens '
  'auth_revoked (TA-1 backstop), and since build 5 (note 09 §8) opens / resolves the web_blocker_off episode from '
  'p_web_blocker_state: off opens it once, on resolves it (protection_restored), not_set_up resolves it silently, '
  'fault / null do nothing; on / not_set_up resolve only while no other device of the user reports off. States '
  'only (D7).';

-- ---------- 4. report_tamper_event: same signature, the new index predicate ----------
-- Body copied from 20261203000300_functions.sql unchanged, except the `on conflict` predicate (it must match the
-- recreated index). web_blocker_off needs no other change: only heartbeat_missing / threshold_raised are refused,
-- the CHECK constraints reject any module, level or count on it (UG_INVALID_EVENT), and the partner alert uses the
-- notification_type of the same name. A second web_blocker_off while one is open (from the device or from the
-- heartbeat) returns the open episode with notify = false.
-- CREATE OR REPLACE keeps the existing ACL (authenticated, service_role).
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
    on conflict (user_id, kind)
      where resolved_at is null and kind in ('auth_revoked', 'heartbeat_missing', 'web_blocker_off') do nothing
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
  'TA-1 / TA-4 / TA-5: device-reported tamper event. Weakening kinds always carry the module and a weaken_change; '
  'unpairing is never reported here (PA-5). Note 09 §8: web_blocker_off (Safari content blocker switched off in '
  'Settings) is an episode like auth_revoked and carries nothing but the time.';

-- ---------- 5. watchdog_scan: the new index predicate + retention keeps an open web_blocker_off ----------
-- Body copied from 20261205000100_fixed_heartbeat_threshold.sql unchanged, except the two predicates marked
-- "note 09" (the `on conflict` predicate must match the recreated index; an OPEN web_blocker_off episode is kept
-- past 90 days like an open auth_revoked one, so its restore can still be announced).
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
