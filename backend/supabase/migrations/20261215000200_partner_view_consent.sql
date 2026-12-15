-- PA-8 (owner decision 2026-12-15): the partner sees module kinds only after the user said yes.
--
-- `profiles.partner_view` is the consent as the server knows it: `per_module` = the user agreed, anything else = no.
-- Everyone starts at `overall`, also the people who are paired today: nobody was ever asked. The app asks, stores the
-- answer and the agreed kinds on the phone only, and writes `per_module` after a yes.
--
-- Closed here, next to the readers that already masked (partner_modules, unlock_request_counts, pushes):
--   1. the partner's direct read of pending unlock_requests returned the kind, slot and level whatever the view was;
--      it now returns rows only while kinds are shared, and partner_requests() returns every request, masked;
--   2. respond_unlock_request() returned the full row to the partner;
--   3. partner_tamper_events() said `web_blocker_off`, which only modules with a Safari list can cause (and its
--      `resolved_at` gave it away: a real module_weakened never has one); record_heartbeat() pushed its end;
--   4. partner_modules() showed module rows left over from an earlier pairing until the app published again, also
--      kinds the new yes never named.
-- New: my_partner_sharing(), what the server would show of the caller's kinds, so the app can ask about every kind
-- (also those sent before an update or a reinstall) before it writes `per_module`.
-- Older app builds (8, 9) never write partner_view, so their users stay at `overall`.

alter table public.profiles alter column partner_view set default 'overall';
update public.profiles set partner_view = 'overall' where partner_view is distinct from 'overall';

comment on column public.profiles.partner_view is
  'PA-8: per_module = the user agreed that their partner sees module kinds; overall (default) = no kind, slot, level '
  'or change reaches the partner. Reset to overall when the pairing ends.';

-- Fails closed: no profile, no value or any other value = no kinds.
create function ungoon_private.shows_kinds(p_user uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((select pr.partner_view = 'per_module' from public.profiles pr where pr.id = p_user), false);
$$;
revoke all on function ungoon_private.shows_kinds(uuid) from public, anon;
grant execute on function ungoon_private.shows_kinds(uuid) to authenticated, service_role;   -- used by a policy
comment on function ungoon_private.shows_kinds(uuid) is
  'PA-8: true only while the user shares module kinds with their partner (profiles.partner_view = per_module).';

-- ================= 1. pending requests, partner side =================
drop policy unlock_requests_select_partner_pending on public.unlock_requests;
create policy unlock_requests_select_partner_pending on public.unlock_requests for select to authenticated
  using (partner_id = (select auth.uid()) and status = 'pending'
         and created_at >= ungoon_private.active_partnership_since(requester_id)
         and ungoon_private.shows_kinds(requester_id));

create function public.partner_requests()
returns table (id uuid, requester_id uuid, request_kind public.request_kind, module_kind public.module_kind,
               module_slot smallint, level public.protection_level, requested_minutes smallint,
               weaken_change public.weaken_change, level_to public.protection_level, reason_code public.unlock_reason_code,
               status public.unlock_status, created_at timestamptz, expires_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select r.id, r.requester_id, r.request_kind,
         case when v.shown then r.module_kind end,
         case when v.shown then r.module_slot end,
         case when v.shown then r.level end,
         r.requested_minutes,
         case when v.shown then r.weaken_change end,
         case when v.shown then r.level_to end,
         r.reason_code, r.status, r.created_at, r.expires_at
    from public.unlock_requests r
    cross join lateral (select ungoon_private.shows_kinds(r.requester_id) as shown) v
   where r.partner_id = (select auth.uid()) and r.status = 'pending'
     and r.created_at >= ungoon_private.active_partnership_since(r.requester_id)
   order by r.created_at desc;
$$;
revoke all on function public.partner_requests() from public, anon;
grant execute on function public.partner_requests() to authenticated, service_role;
comment on function public.partner_requests() is
  'UR-2 / LV-11 / PA-8: pending requests addressed to me since the pairing began, newest first. module_kind, '
  'module_slot, level, weaken_change and level_to are null while the requester does not share module kinds.';

-- ================= 2. the answer =================
-- Body of 20261203000300; only the mask before the return is new.
create or replace function public.respond_unlock_request(p_request_id uuid, p_approve boolean, p_granted_minutes smallint default null)
returns public.unlock_requests
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_row public.unlock_requests;
  v_minutes smallint;
  v_type public.notification_type;
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  if p_approve is null then raise exception 'UG_INVALID_DECISION'; end if;
  select * into v_row from public.unlock_requests where id = p_request_id and partner_id = v_uid for update;
  if v_row.id is null or not exists (
       select 1 from public.partnerships
        where id = v_row.partnership_id and status = 'active' and partner_id = v_uid) then
    raise exception 'UG_NOT_FOUND';                       -- same answer for "not yours" and "unknown"
  end if;
  if v_row.status <> 'pending' then raise exception 'UG_NOT_PENDING'; end if;
  if v_row.expires_at <= now() then raise exception 'UG_EXPIRED'; end if;

  if p_approve and v_row.request_kind = 'unlock' then
    v_minutes := coalesce(p_granted_minutes, v_row.requested_minutes);
    if v_minutes not in (5, 15, 30, 60) then raise exception 'UG_INVALID_MINUTES'; end if;
    update public.unlock_requests set status = 'approved', granted_minutes = v_minutes, responded_at = now()
     where id = v_row.id returning * into v_row;
    v_type := 'unlock_approved';
  elsif p_approve then
    if p_granted_minutes is not null then raise exception 'UG_INVALID_MINUTES'; end if;
    update public.unlock_requests set status = 'approved', responded_at = now()
     where id = v_row.id returning * into v_row;
    v_type := 'weakening_approved';
  else
    update public.unlock_requests set status = 'denied', granted_minutes = null, responded_at = now()
     where id = v_row.id returning * into v_row;
    v_type := case when v_row.request_kind = 'unlock' then 'unlock_denied' else 'weakening_denied' end;
  end if;
  -- Name shown = the partner who answered; discreet / overall flags = the requester's (module owner).
  perform ungoon_private.enqueue(v_type, v_row.requester_id, v_uid, v_row.requester_id, v_row.module_kind,
                                 v_row.weaken_change, null, null, v_row.granted_minutes, v_row.id);
  -- PA-8: the answer goes back to the partner, so it carries the module only while the requester shares kinds. The
  -- row in the table and the requester's own push keep it.
  if not ungoon_private.shows_kinds(v_row.requester_id) then
    v_row.module_kind := null;
    v_row.module_slot := null;
    v_row.level := null;
    v_row.weaken_change := null;
    v_row.level_to := null;
  end if;
  return v_row;
end $$;

-- ================= 3. alerts and counts =================
-- Body of 20261203000300; the view check fails closed and web_blocker_off is told as module_weakened.
create or replace function public.partner_tamper_events(p_user uuid, p_limit integer default 50)
returns table (id uuid, kind public.tamper_kind, module_kind public.module_kind, module_slot smallint,
               weaken_change public.weaken_change, level_from public.protection_level, level_to public.protection_level,
               effective_at timestamptz, hours_from smallint, hours_to smallint,
               detected_at timestamptz, received_at timestamptz, resolved_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare
  v_since timestamptz := ungoon_private.active_partnership_since(p_user);
  v_overall boolean;
begin
  if auth.uid() is null or v_since is null then raise exception 'UG_NOT_FOUND'; end if;
  v_overall := not ungoon_private.shows_kinds(p_user);
  return query
    select t.id,
           -- The Safari list only exists for some kinds, so its switch-off is told as a neutral weakening.
           case when v_overall and t.kind = 'web_blocker_off' then 'module_weakened'::public.tamper_kind else t.kind end,
           case when v_overall then null else t.module_kind end,
           case when v_overall then null else t.module_slot end,
           case when v_overall then null else t.weaken_change end,
           case when v_overall then null else t.level_from end,
           case when v_overall then null else t.level_to end,
           t.effective_at, t.hours_from, t.hours_to, t.detected_at, t.received_at,
           -- A real module_weakened is never resolved: the time would tell the two apart.
           case when v_overall and t.kind = 'web_blocker_off' then null else t.resolved_at end
      from public.tamper_events t
     where t.user_id = p_user and t.kind <> 'selfcheck_mismatch' and t.detected_at >= v_since
     order by t.detected_at desc
     limit greatest(1, least(coalesce(p_limit, 50), 200));
end $$;

-- Body of 20261203000300; only the view check changed (fails closed).
create or replace function public.unlock_request_counts(p_user uuid)
returns table (module_kind public.module_kind, window_days integer, requested integer, approved integer, denied integer)
language plpgsql stable security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_pid uuid;
  v_overall boolean := false;
begin
  if v_uid is null then raise exception 'UG_NOT_FOUND'; end if;
  if p_user <> v_uid then
    select p.id into v_pid from public.partnerships p
     where p.requester_id = p_user and p.partner_id = v_uid and p.status = 'active';
    if v_pid is null then raise exception 'UG_NOT_FOUND'; end if;
    v_overall := not ungoon_private.shows_kinds(p_user);
  end if;
  return query
    select case when v_overall then null else r.module_kind end, w.days,
           count(*)::int,
           count(*) filter (where r.status = 'approved')::int,
           count(*) filter (where r.status = 'denied')::int
      from (values (7), (30)) as w(days)
      join public.unlock_requests r
        on r.requester_id = p_user and r.request_kind = 'unlock'
       and r.created_at > now() - make_interval(days => w.days)
       and (v_pid is null or r.partnership_id = v_pid)
     group by 1, w.days
     order by 1, 2;
end $$;

-- ================= 4. the answer ends with the pairing =================
-- Body of 20261213000100 plus the partner_view reset.
create or replace function public.end_partnership(p_partnership_id uuid)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_p public.partnerships;
  v_role text;
  v_counterpart uuid;
  v_now timestamptz := now();
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  select * into v_p from public.partnerships where id = p_partnership_id for update;
  if v_p.id is null or v_p.status = 'ended'
     or not (v_p.requester_id = v_uid or (v_p.partner_id = v_uid and v_p.status = 'active')) then
    raise exception 'UG_NOT_FOUND';
  end if;
  v_role := case when v_p.requester_id = v_uid then 'requester' else 'partner' end;
  v_counterpart := case when v_role = 'requester' then v_p.partner_id else v_p.requester_id end;

  update public.partnerships
     set status = 'ended', ended_at = v_now, ended_by = v_uid, invite_code_sha256 = null, mutual = false
   where id = v_p.id;
  if v_p.status = 'active' then
    update public.partnerships set mutual = false
     where requester_id = v_p.partner_id and partner_id = v_p.requester_id and status = 'active';
    update public.unlock_requests set status = 'cancelled'
     where partnership_id = v_p.id and status = 'pending';
    -- Build 8: open partner-back requests between the two (either direction) end with the pairing.
    with ended as (
      update public.partnerships
         set status = 'ended', ended_at = v_now, ended_by = v_uid
       where status = 'pending' and invite_code_sha256 is null
         and ((requester_id = v_p.requester_id and partner_id = v_p.partner_id)
           or (requester_id = v_p.partner_id and partner_id = v_p.requester_id))
      returning id)
    delete from public.notification_outbox o
     using ended e
     where o.request_id = e.id and o.type = 'partner_back_requested' and o.sent_at is null;
    -- R2-2 (D7 retention): the requester's per-kind streak counts exist only for this partner (ST-3); they go
    -- with the pairing, so nothing stays on the server and a later partner never sees stale rows.
    delete from public.streak_counts where user_id = v_p.requester_id;
    -- PA-8: one answer per partner. The next partner sees the overall state until the requester says yes again.
    update public.profiles set partner_view = 'overall' where id = v_p.requester_id;
    perform ungoon_private.enqueue('partner_unpaired', v_counterpart, v_uid, v_uid);               -- PA-5 push
    insert into public.partner_notices (recipient_id, kind, counterpart_name, occurred_at)          -- PA-5 Home card
    select v_counterpart, 'partner_unpaired', pr.display_name, v_now
      from public.profiles pr
     where pr.id = v_uid and v_counterpart is not null;
  end if;

  return jsonb_build_object(
    'ok', true, 'was_active', v_p.status = 'active', 'ended_by_role', v_role,
    'counterpart_id', case when v_p.status = 'active' then v_counterpart end,
    'requester_id', v_p.requester_id, 'caller_id', v_uid);
end $$;

-- ================= 5. the end of a switched-off Safari list =================
-- Body of 20261209000200; only the line marked "PA-8" is new. Without consent the partner was told "a module is less
-- strict"; a "protection is back on" for the same event would say that it was the Safari list. Nothing is sent then.
create or replace function public.record_heartbeat(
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

-- ================= 6. module rows of an earlier pairing =================
-- Body of 20261203000300 plus `updated_at >= v_since` and the view check that fails closed. Every publish stamps the
-- whole set, so the rows of this pairing are complete.
create or replace function public.partner_modules(p_user uuid)
returns table (module_kind public.module_kind, module_slot smallint, enabled boolean, level public.protection_level,
               lock_until timestamptz, current_streak integer, best_streak integer, streak_as_of date,
               updated_at timestamptz, modules_on integer)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare
  v_since timestamptz := ungoon_private.active_partnership_since(p_user);
begin
  if auth.uid() is null or v_since is null then raise exception 'UG_NOT_FOUND'; end if;
  if ungoon_private.shows_kinds(p_user) then
    return query
      select coalesce(m.module_kind, s.module_kind), coalesce(m.module_slot, s.module_slot), m.enabled, m.level,
             m.lock_until, s.current_streak, s.best_streak, s.as_of_date,
             greatest(m.updated_at, s.updated_at), case when m.enabled then 1 else 0 end
        from (select * from public.module_states x where x.user_id = p_user and x.updated_at >= v_since) m
        full join (select * from public.streak_counts y where y.user_id = p_user and y.updated_at >= v_since) s
          on s.module_kind = m.module_kind and s.module_slot = m.module_slot
       order by 1, 2;
  else
    return query
      select null::public.module_kind, null::smallint,
             exists (select 1 from public.module_states x where x.user_id = p_user and x.updated_at >= v_since and x.enabled),
             null::public.protection_level, null::timestamptz,
             (select max(y.current_streak) from public.streak_counts y where y.user_id = p_user and y.updated_at >= v_since),
             (select max(y.best_streak) from public.streak_counts y where y.user_id = p_user and y.updated_at >= v_since),
             (select max(y.as_of_date) from public.streak_counts y where y.user_id = p_user and y.updated_at >= v_since),
             greatest((select max(x.updated_at) from public.module_states x where x.user_id = p_user and x.updated_at >= v_since),
                      (select max(y.updated_at) from public.streak_counts y where y.user_id = p_user and y.updated_at >= v_since)),
             (select count(*)::int from public.module_states x where x.user_id = p_user and x.updated_at >= v_since and x.enabled);
  end if;
end $$;

-- ================= 7. what the server would show of my kinds =================
create function public.my_partner_sharing()
returns table (partner_view public.partner_view, published_kinds public.module_kind[], earlier_kinds public.module_kind[])
language sql stable security definer set search_path = '' as $$
  with me as (select pr.id, pr.partner_view from public.profiles pr where pr.id = (select auth.uid())),
       pairing as (select p.id, p.accepted_at from public.partnerships p
                    where p.requester_id = (select auth.uid()) and p.status = 'active')
  select me.partner_view,
         array(select m.module_kind from public.module_states m, pairing
                where m.user_id = me.id and m.updated_at >= pairing.accepted_at
               union
               select s.module_kind from public.streak_counts s, pairing
                where s.user_id = me.id and s.updated_at >= pairing.accepted_at
               order by 1),
         array(select r.module_kind from public.unlock_requests r, pairing
                where r.requester_id = me.id and r.partnership_id = pairing.id
               union
               select t.module_kind from public.tamper_events t, pairing
                where t.user_id = me.id and t.module_kind is not null and t.kind <> 'selfcheck_mismatch'
                  and t.detected_at >= pairing.accepted_at
               order by 1)
    from me;
$$;
revoke all on function public.my_partner_sharing() from public, anon;
grant execute on function public.my_partner_sharing() to authenticated, service_role;
comment on function public.my_partner_sharing() is
  'PA-8: the caller''s own partner_view and the module kinds my partner could read with per_module: published_kinds '
  '(module states and streaks) and earlier_kinds (requests and alerts), both of the current pairing only; empty '
  'without an active partner. Own data only; nothing is stored.';
