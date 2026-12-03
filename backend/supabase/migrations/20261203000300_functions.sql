-- Ungoon server-side state machines (SECURITY DEFINER, search_path = '').
-- Called by the Edge Functions with the caller's JWT (auth.uid() is the caller) — see supabase/functions/.
-- Errors are raised as `UG_<CODE>` messages (SQLSTATE P0001); functions/_shared/errors.ts maps them to HTTP.
-- Every number marked "Proposed" comes from the PRD and is "Proposed — owner to confirm".
-- Privacy (D7): arguments and results are kinds, levels, counts, states, ids and timestamps only.
--
-- NOTIFICATIONS ARE DURABLE. Every state change that must reach the partner (or the requester) queues its push in
-- public.notification_outbox INSIDE THE SAME TRANSACTION. The Edge Function that made the call drains the queue at
-- once (low latency); tamper-watchdog drains whatever is left every 15 min. So calling any of these functions
-- directly via /rest/v1/rpc (skipping the Edge Function) can no longer suppress a tamper or unpairing alert.

-- ============================================================================================================
-- Outbox helpers (private; not executable by clients)
-- ============================================================================================================

-- One notification to one recipient.
create function ungoon_private.enqueue(
  p_type public.notification_type, p_recipient uuid, p_subject uuid, p_owner uuid,
  p_module_kind public.module_kind default null, p_weaken_change public.weaken_change default null,
  p_level_from public.protection_level default null, p_level_to public.protection_level default null,
  p_minutes smallint default null, p_request_id uuid default null, p_event_id uuid default null)
returns integer
language plpgsql security definer set search_path = '' as $$
begin
  if p_recipient is null then return 0; end if;
  insert into public.notification_outbox (type, recipient_id, subject_id, module_owner_id, module_kind, weaken_change,
                                          level_from, level_to, minutes, request_id, event_id)
  values (p_type, p_recipient, p_subject, p_owner, p_module_kind, p_weaken_change, p_level_from, p_level_to,
          p_minutes, p_request_id, p_event_id);
  return 1;
end $$;

-- A tamper event → every partner who was ACTIVE for p_ev.user_id when the event happened (accepted_at <= detected_at).
-- Recipients are fixed now, so a partner who pairs later never receives it (PA-5 / D7).
create function ungoon_private.alert_partners(p_ev public.tamper_events, p_type public.notification_type,
                                              p_minutes smallint default null)
returns integer
language sql security definer set search_path = '' as $$
  with i as (
    insert into public.notification_outbox (type, recipient_id, subject_id, module_owner_id, module_kind, weaken_change,
                                            level_from, level_to, minutes, hours_from, hours_to, event_id)
    select p_type, p.partner_id, p_ev.user_id, p_ev.user_id, p_ev.module_kind, p_ev.weaken_change,
           p_ev.level_from, p_ev.level_to, p_minutes, p_ev.hours_from, p_ev.hours_to, p_ev.id
      from public.partnerships p
     where p.requester_id = p_ev.user_id and p.status = 'active' and p.accepted_at <= p_ev.detected_at
    returning 1)
  select count(*)::int from i;
$$;

-- TA-3 effective threshold: after a RAISE, the previous (lower) value stays in force for one new-threshold window,
-- so raising it right before going silent does not delay the alert.
create function ungoon_private.effective_threshold_hours(p_hours smallint, p_prev smallint, p_raised_at timestamptz)
returns smallint
language sql stable set search_path = '' as $$
  select case when p_prev is not null and p_raised_at is not null and p_raised_at > now() - make_interval(hours => p_hours)
              then least(p_hours, p_prev) else p_hours end;
$$;

-- ============================================================================================================
-- Pairing (PA-1..PA-6)
-- ============================================================================================================

-- PA-1: 8-character code without ambiguous characters, valid 24 h (Proposed), single use; older invites revoked.
create function public.create_invite()
returns table (invite_code text, expires_at timestamptz)
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_alphabet constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';  -- no 0/O/1/I/L
  v_code text := '';
  v_bytes bytea;
  v_byte int;
  v_expires timestamptz := now() + interval '24 hours';           -- PA-1 Proposed
  i int;
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  if not exists (select 1 from public.profiles where id = v_uid) then raise exception 'UG_PROFILE_REQUIRED'; end if;
  if exists (select 1 from public.partnerships where requester_id = v_uid and status = 'active') then
    raise exception 'UG_ALREADY_HAS_PARTNER';                                                         -- PA-6
  end if;
  -- Unbiased rejection sampling over 31 symbols (bytes >= 248 are discarded).
  while char_length(v_code) < 8 loop
    v_bytes := extensions.gen_random_bytes(16);
    for i in 0 .. 15 loop
      v_byte := get_byte(v_bytes, i);
      if v_byte < 248 and char_length(v_code) < 8 then
        v_code := v_code || substr(v_alphabet, (v_byte % 31) + 1, 1);
      end if;
    end loop;
  end loop;

  update public.partnerships
     set status = 'ended', ended_at = now(), ended_by = v_uid, invite_code_sha256 = null
   where requester_id = v_uid and status = 'pending';                                                -- PA-1 revoke older

  insert into public.partnerships (requester_id, status, invite_code_sha256, invite_expires_at)
  values (v_uid, 'pending', encode(sha256(convert_to(v_code, 'UTF8')), 'hex'), v_expires);

  return query select v_code, v_expires;
end $$;

-- PA-2/PA-3/PA-6. Returns {ok:false,error} instead of raising so failed attempts are recorded (rate limit).
-- expired, used and unknown codes all give the same `invalid_code` (no enumeration).
-- Guessing brakes (PA-2): verified, non-anonymous accounts only; per-account 10 failures / 1 h, serialised per
-- account with an advisory lock (parallel calls cannot overshoot); and a global brake of 300 failures / 1 h across
-- all accounts (Proposed), so throwaway accounts do not scale the guess rate. 31^8 ≈ 8.5e11 codes.
create function public.accept_invite(p_code text)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_norm text;
  v_p public.partnerships;
  v_mutual boolean := false;
  c_user_failures constant int := 10;     -- PA-2 Proposed
  c_global_failures constant int := 300;  -- PA-2 hardening, Proposed
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  if not exists (select 1 from public.profiles where id = v_uid) then raise exception 'UG_PROFILE_REQUIRED'; end if;
  if not exists (select 1 from auth.users u
                  where u.id = v_uid and not coalesce(u.is_anonymous, false)
                    and (u.email_confirmed_at is not null or u.phone_confirmed_at is not null)) then
    return jsonb_build_object('ok', false, 'error', 'unverified_account');
  end if;

  perform pg_advisory_xact_lock(hashtextextended('ungoon:accept:' || v_uid::text, 0));
  if (select count(*) from public.invite_attempts
       where user_id = v_uid and not succeeded and attempted_at > now() - interval '1 hour') >= c_user_failures
     or (select count(*) from public.invite_attempts
          where not succeeded and attempted_at > now() - interval '1 hour') >= c_global_failures then
    return jsonb_build_object('ok', false, 'error', 'rate_limited');
  end if;

  v_norm := upper(regexp_replace(coalesce(p_code, ''), '[[:space:]-]', '', 'g'));
  if v_norm ~ '^[A-Z0-9]{8}$' then
    select * into v_p from public.partnerships
     where invite_code_sha256 = encode(sha256(convert_to(v_norm, 'UTF8')), 'hex')
       and status = 'pending' and invite_expires_at > now()
     for update;
  end if;

  if v_p.id is null then
    insert into public.invite_attempts (user_id, succeeded) values (v_uid, false);
    return jsonb_build_object('ok', false, 'error', 'invalid_code');
  end if;
  if v_p.requester_id = v_uid then
    return jsonb_build_object('ok', false, 'error', 'self_pairing');                                 -- PA-2
  end if;
  if exists (select 1 from public.partnerships where requester_id = v_p.requester_id and status = 'active') then
    return jsonb_build_object('ok', false, 'error', 'inviter_has_partner');                          -- PA-6
  end if;
  if (select count(*) from public.partnerships where partner_id = v_uid and status = 'active') >= 5 then
    return jsonb_build_object('ok', false, 'error', 'partner_limit');                                -- PA-6 Proposed: 5
  end if;

  -- PA-3: the reverse direction already active → both rows become mutual.
  v_mutual := exists (select 1 from public.partnerships
                       where requester_id = v_uid and partner_id = v_p.requester_id and status = 'active');

  update public.partnerships
     set status = 'active', partner_id = v_uid, accepted_at = now(),
         invite_code_sha256 = null, invite_expires_at = null, mutual = v_mutual
   where id = v_p.id;
  if v_mutual then
    update public.partnerships set mutual = true
     where requester_id = v_uid and partner_id = v_p.requester_id and status = 'active';
  end if;
  insert into public.invite_attempts (user_id, succeeded) values (v_uid, true);
  perform ungoon_private.enqueue('partner_paired', v_p.requester_id, v_uid, v_uid);                 -- PA-2 push

  return jsonb_build_object('ok', true, 'partnership_id', v_p.id, 'requester_id', v_p.requester_id,
                            'partner_id', v_uid, 'mutual', v_mutual);
end $$;

-- PA-5: either side ends an active pairing (or the requester withdraws a pending invite).
-- Pending requests of that pairing are cancelled; the former partner loses access at once (RLS + the partner read
-- functions); the other side is told (outbox, same transaction).
-- LV-11 (unpairing while a module is at Lockdown is a weakening) is enforced on the device by UngoonCore,
-- because only the device knows module levels; the device reports weakening_started / module_weakened with
-- weaken_change = unpair_with_lockdown.
create function public.end_partnership(p_partnership_id uuid)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_p public.partnerships;
  v_role text;
  v_counterpart uuid;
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
     set status = 'ended', ended_at = now(), ended_by = v_uid, invite_code_sha256 = null, mutual = false
   where id = v_p.id;
  if v_p.status = 'active' then
    update public.partnerships set mutual = false
     where requester_id = v_p.partner_id and partner_id = v_p.requester_id and status = 'active';
    update public.unlock_requests set status = 'cancelled'
     where partnership_id = v_p.id and status = 'pending';
    perform ungoon_private.enqueue('partner_unpaired', v_counterpart, v_uid, v_uid);               -- PA-5 push
  end if;

  return jsonb_build_object(
    'ok', true, 'was_active', v_p.status = 'active', 'ended_by_role', v_role,
    'counterpart_id', case when v_p.status = 'active' then v_counterpart end,
    'requester_id', v_p.requester_id, 'caller_id', v_uid);
end $$;

-- PA-4: everyone I am an ACTIVE partner for, with their last check-in (heartbeats themselves stay private), the
-- effective silence threshold, their partner_view choice and the last SOS ping of THIS pairing.
create function public.partner_overview()
returns table (
  partnership_id uuid, user_id uuid, display_name text, mutual boolean, accepted_at timestamptz,
  last_check_in_at timestamptz, auth_status public.auth_status, heartbeat_threshold_hours smallint, silent boolean,
  partner_view public.partner_view, last_sos_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select p.id, p.requester_id, pr.display_name, p.mutual, p.accepted_at,
         hb.received_at, hb.auth_status, eff.hours,
         coalesce(hb.received_at, p.accepted_at) < now() - make_interval(hours => eff.hours),
         pr.partner_view,
         (select max(s.created_at) from public.sos_pings s where s.user_id = p.requester_id and s.created_at >= p.accepted_at)
    from public.partnerships p
    join public.profiles pr on pr.id = p.requester_id
    cross join lateral (select ungoon_private.effective_threshold_hours(
                          pr.heartbeat_threshold_hours, pr.threshold_prev_hours, pr.threshold_raised_at) as hours) eff
    left join lateral (
      select h.received_at, h.auth_status from public.heartbeats h
       where h.user_id = p.requester_id order by h.received_at desc limit 1) hb on true
   where p.partner_id = (select auth.uid()) and p.status = 'active';
$$;

-- PA-4 / ST-4 / brief Q3: per module enabled, level, lock end, current + best streak — ONLY for the active partner.
-- partner_view = 'overall' → exactly one aggregate row: module_kind/slot/level/lock_until null, enabled = any module
-- on, modules_on = count, streaks = the best values (P5-OverallOnly: "✓ Protected · 3 modules on · best streak 41 d").
create function public.partner_modules(p_user uuid)
returns table (module_kind public.module_kind, module_slot smallint, enabled boolean, level public.protection_level,
               lock_until timestamptz, current_streak integer, best_streak integer, streak_as_of date,
               updated_at timestamptz, modules_on integer)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare
  v_view public.partner_view;
begin
  if auth.uid() is null or ungoon_private.active_partnership_since(p_user) is null then
    raise exception 'UG_NOT_FOUND';
  end if;
  select pr.partner_view into v_view from public.profiles pr where pr.id = p_user;
  if v_view = 'per_module' then
    return query
      select coalesce(m.module_kind, s.module_kind), coalesce(m.module_slot, s.module_slot), m.enabled, m.level,
             m.lock_until, s.current_streak, s.best_streak, s.as_of_date,
             greatest(m.updated_at, s.updated_at), case when m.enabled then 1 else 0 end
        from (select * from public.module_states x where x.user_id = p_user) m
        full join (select * from public.streak_counts y where y.user_id = p_user) s
          on s.module_kind = m.module_kind and s.module_slot = m.module_slot
       order by 1, 2;
  else
    return query
      select null::public.module_kind, null::smallint,
             exists (select 1 from public.module_states x where x.user_id = p_user and x.enabled),
             null::public.protection_level, null::timestamptz,
             (select max(y.current_streak) from public.streak_counts y where y.user_id = p_user),
             (select max(y.best_streak) from public.streak_counts y where y.user_id = p_user),
             (select max(y.as_of_date) from public.streak_counts y where y.user_id = p_user),
             greatest((select max(x.updated_at) from public.module_states x where x.user_id = p_user),
                      (select max(y.updated_at) from public.streak_counts y where y.user_id = p_user)),
             (select count(*)::int from public.module_states x where x.user_id = p_user and x.enabled);
  end if;
end $$;

-- TA-6 / PA-4: recent tamper events for the active partner — only events detected since THIS pairing was accepted
-- (a new partner never sees an earlier pairing's history), never self-check diagnostics (TA-5), and with module
-- kind, slot, levels and change kind dropped when partner_view = 'overall'.
create function public.partner_tamper_events(p_user uuid, p_limit integer default 50)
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
  select pr.partner_view = 'overall' into v_overall from public.profiles pr where pr.id = p_user;
  return query
    select t.id, t.kind,
           case when v_overall then null else t.module_kind end,
           case when v_overall then null else t.module_slot end,
           case when v_overall then null else t.weaken_change end,
           case when v_overall then null else t.level_from end,
           case when v_overall then null else t.level_to end,
           t.effective_at, t.hours_from, t.hours_to, t.detected_at, t.received_at, t.resolved_at
      from public.tamper_events t
     where t.user_id = p_user and t.kind <> 'selfcheck_mismatch' and t.detected_at >= v_since
     order by t.detected_at desc
     limit greatest(1, least(coalesce(p_limit, 50), 200));
end $$;

-- ============================================================================================================
-- Partner requests: unlock (UR-1..UR-6) and Lockdown weakening "Ask partner" (LV-11)
-- ============================================================================================================

-- Shared core. p_uid is passed by the public wrappers (= auth.uid()); NOT executable by clients.
-- UR-1 + UR-4: one pending per module (a new one replaces it, of either kind), max 6 per 24 h, at least 10 min
-- apart (Proposed). Deviation (documented in README): the PRD says "per local day"; the server uses a rolling 24 h
-- window so it never needs the user's time zone. UngoonCore mirrors the local-day rule for the UI.
create function ungoon_private.create_request(
  p_uid uuid, p_kind public.request_kind, p_module_kind public.module_kind, p_module_slot smallint,
  p_level public.protection_level, p_requested_minutes smallint, p_weaken_change public.weaken_change,
  p_level_to public.protection_level, p_reason_code public.unlock_reason_code)
returns public.unlock_requests
language plpgsql security definer set search_path = '' as $$
declare
  v_p public.partnerships;
  v_row public.unlock_requests;
  c_min_gap constant interval := interval '10 minutes';   -- UR-4 Proposed
  c_max_per_day constant int := 6;                        -- UR-4 Proposed
  c_ttl constant interval := interval '30 minutes';       -- UR-4 Proposed
begin
  if p_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  if p_module_kind is null or p_level is null or p_module_slot is null                                    -- MO-1
     or not (p_module_kind = 'custom' and p_module_slot between 1 and 3 or p_module_kind <> 'custom' and p_module_slot = 0) then
    raise exception 'UG_INVALID_MODULE';
  end if;
  if p_kind = 'unlock' then
    if p_requested_minutes is null or p_requested_minutes not in (5, 15, 30, 60) then raise exception 'UG_INVALID_MINUTES'; end if;
  else
    if p_weaken_change is null or p_weaken_change = 'unpair_with_lockdown' then raise exception 'UG_INVALID_CHANGE'; end if;
    if (p_weaken_change = 'lower_level') <> (p_level_to is not null) or p_level_to >= p_level then
      raise exception 'UG_INVALID_LEVEL';
    end if;
  end if;
  select * into v_p from public.partnerships where requester_id = p_uid and status = 'active';
  if v_p.id is null then raise exception 'UG_NO_PARTNER'; end if;

  perform pg_advisory_xact_lock(hashtextextended('ungoon:unlock:' || p_uid::text, 0));
  if exists (select 1 from public.unlock_requests
              where requester_id = p_uid and created_at > now() - c_min_gap) then
    raise exception 'UG_TOO_SOON';
  end if;
  if (select count(*) from public.unlock_requests
       where requester_id = p_uid and created_at > now() - interval '24 hours') >= c_max_per_day then
    raise exception 'UG_DAILY_LIMIT';
  end if;

  update public.unlock_requests set status = 'cancelled'
   where requester_id = p_uid and module_kind = p_module_kind and module_slot = p_module_slot and status = 'pending';

  insert into public.unlock_requests (requester_id, partner_id, partnership_id, request_kind, module_kind, module_slot,
                                      level, requested_minutes, weaken_change, level_to, reason_code, expires_at)
  values (p_uid, v_p.partner_id, v_p.id, p_kind, p_module_kind, p_module_slot, p_level,
          case when p_kind = 'unlock' then p_requested_minutes end,
          case when p_kind = 'weakening' then p_weaken_change end,
          case when p_kind = 'weakening' then p_level_to end,
          p_reason_code, now() + c_ttl)
  returning * into v_row;

  perform ungoon_private.enqueue(
    case when p_kind = 'unlock' then 'unlock_requested' else 'weakening_requested' end::public.notification_type,
    v_row.partner_id, p_uid, p_uid, v_row.module_kind, v_row.weaken_change,
    case when p_kind = 'weakening' then v_row.level end, v_row.level_to, v_row.requested_minutes, v_row.id);
  return v_row;
end $$;

-- UR-1: unlock request.
create function public.create_unlock_request(
  p_module_kind public.module_kind, p_module_slot smallint, p_level public.protection_level,
  p_requested_minutes smallint, p_reason_code public.unlock_reason_code default null)
returns public.unlock_requests
language sql security definer set search_path = '' as $$
  select * from ungoon_private.create_request(auth.uid(), 'unlock', p_module_kind, p_module_slot, p_level,
                                              p_requested_minutes, null, null, p_reason_code);
$$;

-- LV-11 "Ask partner": the KIND of weakening (never its target); level_to only for lower_level.
-- unpair_with_lockdown is not a request (it is reported as weakening_started / module_weakened).
create function public.create_weakening_request(
  p_module_kind public.module_kind, p_module_slot smallint, p_level public.protection_level,
  p_weaken_change public.weaken_change, p_level_to public.protection_level default null,
  p_reason_code public.unlock_reason_code default null)
returns public.unlock_requests
language sql security definer set search_path = '' as $$
  select * from ungoon_private.create_request(auth.uid(), 'weakening', p_module_kind, p_module_slot, p_level,
                                              null, p_weaken_change, p_level_to, p_reason_code);
$$;

-- UR-2 / LV-11: only the ACTIVE partner the request is addressed to may answer, only while pending and unexpired.
-- Touches only status, granted_minutes and responded_at (there is no UPDATE grant on the table).
-- Weakening requests are approved or denied without minutes.
create function public.respond_unlock_request(p_request_id uuid, p_approve boolean, p_granted_minutes smallint default null)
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
  return v_row;
end $$;

-- UR-6: unlock counts, last 7 and 30 days. Caller = the user (all history, per module) or their ACTIVE partner
-- (only requests of THEIR pairing; one aggregate row per window with module_kind null when partner_view = 'overall').
create function public.unlock_request_counts(p_user uuid)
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
    select pr.partner_view = 'overall' into v_overall from public.profiles pr where pr.id = p_user;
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

-- ============================================================================================================
-- Heartbeats + tamper events (TA-1..TA-7), SOS (SO-4)
-- ============================================================================================================

-- Client timestamps (queued offline, TA-1) are accepted from 30 days ago to 5 min in the future (SC-6).
create function ungoon_private.assert_client_time(p_at timestamptz) returns void
language plpgsql stable set search_path = '' as $$
begin
  if p_at is null or p_at < now() - interval '30 days' or p_at > now() + interval '5 minutes' then
    raise exception 'UG_BAD_TIMESTAMP';
  end if;
end $$;

-- TA-2: upsert the device's single heartbeat row and queue the partner notifications this check-in triggers:
--   back_online          — a silence episode ends whose alert already went out (or is in flight); an alert still
--                          waiting in the queue is withdrawn instead (no "silent" + "back" pair) (TA-3)
--   protection_restored  — authorisation is approved again after a revocation the partner was (or will be) told
--                          about — also when the revocation alert has not been delivered yet (TA-7)
--   auth_revoked         — first heartbeat reporting a non-approved state after an approved one (TA-1 backstop)
-- Returns the list for the response; delivery is via notification_outbox.
create function public.record_heartbeat(
  p_device_id uuid, p_sent_at timestamptz, p_auth_status public.auth_status,
  p_shields_expected_count smallint, p_shields_applied_count smallint,
  p_enabled_nudge_count smallint, p_enabled_commit_count smallint, p_enabled_lockdown_count smallint,
  p_app_version text)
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
                                      enabled_lockdown_count, app_version)
  values (v_uid, p_device_id, p_sent_at, now(), p_auth_status, p_shields_expected_count, p_shields_applied_count,
          coalesce(p_enabled_nudge_count, 0), coalesce(p_enabled_commit_count, 0), coalesce(p_enabled_lockdown_count, 0),
          p_app_version)
  on conflict (user_id, device_id) do update set
    sent_at = excluded.sent_at, received_at = excluded.received_at, auth_status = excluded.auth_status,
    shields_expected_count = excluded.shields_expected_count, shields_applied_count = excluded.shields_applied_count,
    enabled_nudge_count = excluded.enabled_nudge_count, enabled_commit_count = excluded.enabled_commit_count,
    enabled_lockdown_count = excluded.enabled_lockdown_count, app_version = excluded.app_version;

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
      on conflict (user_id, kind) where resolved_at is null and kind in ('auth_revoked', 'heartbeat_missing') do nothing
      returning *
    loop
      v_sent := ungoon_private.alert_partners(v_ev, 'auth_revoked');
      v_list := v_list || jsonb_build_object('type', 'auth_revoked', 'event_id', v_ev.id);
    end loop;
  end if;

  return jsonb_build_object('ok', true, 'user_id', v_uid, 'notifications', v_list);
end $$;

-- TA-1 / TA-4 / TA-5 / LV-11: device-reported tamper events. heartbeat_missing and threshold_raised are
-- server-only. Weakening kinds (module_weakened, weakening_started, weakening_cancelled) carry the weaken_change
-- kind; level_from/level_to only for lower_level; effective_at only for weakening_started.
-- Returns {event_id, notify}. A second auth_revoked while one is open returns the open one with notify=false.
create function public.report_tamper_event(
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
    on conflict (user_id, kind) where resolved_at is null and kind in ('auth_revoked', 'heartbeat_missing') do nothing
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

-- TA-3: raising the heartbeat threshold is a weakening (03 Tech Architecture §7.3). BEFORE UPDATE on profiles:
-- remember the previous effective value (the watchdog keeps it for one new-threshold window, see
-- effective_threshold_hours), record a threshold_raised event and queue the partner alert. Lowering is free.
create function ungoon_private.tg_profiles_threshold_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_old smallint;
  v_ev public.tamper_events;
begin
  -- The guard columns have no client UPDATE grant (migration 000200); only this trigger writes them.
  v_old := ungoon_private.effective_threshold_hours(old.heartbeat_threshold_hours, old.threshold_prev_hours,
                                                    old.threshold_raised_at);
  if new.heartbeat_threshold_hours > v_old then
    new.threshold_prev_hours := v_old;
    new.threshold_raised_at := now();
    insert into public.tamper_events (user_id, kind, detected_at, hours_from, hours_to)
    values (new.id, 'threshold_raised', now(), v_old, new.heartbeat_threshold_hours)
    returning * into v_ev;
    perform ungoon_private.alert_partners(v_ev, 'threshold_raised');
  end if;
  return new;
end $$;
create trigger profiles_threshold_guard before update of heartbeat_threshold_hours
  on public.profiles for each row execute function ungoon_private.tg_profiles_threshold_guard();

-- SO-4: one-tap "I'm having a hard moment" ping to the active partner. Payload = sender + time, plus the module
-- kind only if the user opts in (default null). At most 1 per 10 min (Proposed).
create function public.send_sos(p_module_kind public.module_kind default null)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_id uuid;
  v_n int;
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  if not exists (select 1 from public.partnerships where requester_id = v_uid and status = 'active') then
    raise exception 'UG_NO_PARTNER';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('ungoon:sos:' || v_uid::text, 0));
  if exists (select 1 from public.sos_pings where user_id = v_uid and created_at > now() - interval '10 minutes') then
    raise exception 'UG_TOO_SOON';
  end if;
  insert into public.sos_pings (user_id, module_kind) values (v_uid, p_module_kind) returning id into v_id;
  insert into public.notification_outbox (type, recipient_id, subject_id, module_owner_id, module_kind)
  select 'sos', p.partner_id, v_uid, v_uid, p_module_kind
    from public.partnerships p where p.requester_id = v_uid and p.status = 'active';
  get diagnostics v_n = row_count;
  return jsonb_build_object('ok', true, 'user_id', v_uid, 'sos_id', v_id, 'partners', v_n);
end $$;

-- ============================================================================================================
-- Service-role only: watchdog (TA-3, UR-4, retention) and outbox draining
-- ============================================================================================================

-- TA-3 + UR-4 + retention. Idempotent and safe to run concurrently (advisory lock + one-open-episode index):
--  1. pending requests past expires_at → 'expired'; the requester is told "No answer" (outbox).
--  2. paired users silent longer than their EFFECTIVE threshold (server receive time; baseline = pairing time when
--     no heartbeat was ever received) get ONE open heartbeat_missing episode until a heartbeat arrives; the partners
--     of that moment are queued an alert.
--  3. retention (Proposed): tamper events, requests and SOS pings older than 90 days; invite attempts older than
--     1 h; delivered or dead outbox rows older than 30 / 7 days (kept while their episode is still open).
-- Pushes are then sent by tamper-watchdog via claim_notifications / finish_notifications.
create function public.watchdog_scan()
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
    )
    insert into public.tamper_events (user_id, kind, detected_at)
    select user_id, 'heartbeat_missing', now() from last_seen
     where last_at < now() - make_interval(hours => threshold_hours)
    on conflict (user_id, kind) where resolved_at is null and kind in ('auth_revoked', 'heartbeat_missing') do nothing
    returning *
  loop
    perform ungoon_private.alert_partners(v_ev, 'heartbeat_missing',
      (select ungoon_private.effective_threshold_hours(pr.heartbeat_threshold_hours, pr.threshold_prev_hours,
                                                       pr.threshold_raised_at)
         from public.profiles pr where pr.id = v_ev.user_id));
    v_new := v_new + 1;
  end loop;

  delete from public.tamper_events
   where received_at < now() - interval '90 days' and (resolved_at is not null or kind not in ('auth_revoked', 'heartbeat_missing'));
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

-- Claim unsent notifications with a 5-minute lease (FOR UPDATE SKIP LOCKED), so concurrent drainers (an Edge
-- Function's immediate drain, overlapping watchdog runs) never send the same row twice. p_subject = only rows whose
-- subject is that user (the Edge Function's own caller); null = everything (watchdog). Rows are dropped after 10
-- attempts or 7 days.
create function public.claim_notifications(p_subject uuid default null, p_limit integer default 200)
returns setof public.notification_outbox
language sql security definer set search_path = '' as $$
  update public.notification_outbox o
     set claimed_at = now(), attempts = o.attempts + 1
   where o.id in (
     select x.id from public.notification_outbox x
      where x.sent_at is null and (x.claimed_at is null or x.claimed_at < now() - interval '5 minutes')
        and x.attempts < 10 and x.created_at > now() - interval '7 days'
        and (p_subject is null or x.subject_id = p_subject)
      order by x.id
      limit greatest(1, least(coalesce(p_limit, 200), 500))
      for update skip locked)
  returning o.*;
$$;

-- Settle claimed rows: p_sent → delivered (or nothing to deliver); p_retry → lease released for the next drain.
create function public.finish_notifications(p_sent bigint[], p_retry bigint[] default '{}')
returns integer
language plpgsql security definer set search_path = '' as $$
declare
  v_a int;
  v_b int;
begin
  update public.notification_outbox set sent_at = now()
   where id = any (coalesce(p_sent, '{}')) and sent_at is null and claimed_at is not null;
  get diagnostics v_a = row_count;
  update public.notification_outbox set claimed_at = null
   where id = any (coalesce(p_retry, '{}')) and sent_at is null;
  get diagnostics v_b = row_count;
  return v_a + v_b;
end $$;

-- ---------- execute grants (functions are revoked from public by default in migration 000200) ----------
revoke all on function public.create_invite(), public.accept_invite(text), public.end_partnership(uuid),
  public.partner_overview(), public.partner_modules(uuid), public.partner_tamper_events(uuid, integer),
  public.create_unlock_request(public.module_kind, smallint, public.protection_level, smallint, public.unlock_reason_code),
  public.create_weakening_request(public.module_kind, smallint, public.protection_level, public.weaken_change, public.protection_level, public.unlock_reason_code),
  public.respond_unlock_request(uuid, boolean, smallint), public.unlock_request_counts(uuid),
  public.record_heartbeat(uuid, timestamptz, public.auth_status, smallint, smallint, smallint, smallint, smallint, text),
  public.report_tamper_event(public.tamper_kind, timestamptz, public.module_kind, smallint, public.weaken_change, public.protection_level, public.protection_level, timestamptz, smallint),
  public.send_sos(public.module_kind),
  public.watchdog_scan(), public.claim_notifications(uuid, integer), public.finish_notifications(bigint[], bigint[])
  from public, anon, authenticated;
revoke all on function ungoon_private.assert_client_time(timestamptz),
  ungoon_private.enqueue(public.notification_type, uuid, uuid, uuid, public.module_kind, public.weaken_change, public.protection_level, public.protection_level, smallint, uuid, uuid),
  ungoon_private.alert_partners(public.tamper_events, public.notification_type, smallint),
  ungoon_private.effective_threshold_hours(smallint, smallint, timestamptz),
  ungoon_private.create_request(uuid, public.request_kind, public.module_kind, smallint, public.protection_level, smallint, public.weaken_change, public.protection_level, public.unlock_reason_code),
  ungoon_private.tg_profiles_threshold_guard()
  from public, anon, authenticated;

grant execute on function public.create_invite(), public.accept_invite(text), public.end_partnership(uuid),
  public.partner_overview(), public.partner_modules(uuid), public.partner_tamper_events(uuid, integer),
  public.create_unlock_request(public.module_kind, smallint, public.protection_level, smallint, public.unlock_reason_code),
  public.create_weakening_request(public.module_kind, smallint, public.protection_level, public.weaken_change, public.protection_level, public.unlock_reason_code),
  public.respond_unlock_request(uuid, boolean, smallint), public.unlock_request_counts(uuid),
  public.record_heartbeat(uuid, timestamptz, public.auth_status, smallint, smallint, smallint, smallint, smallint, text),
  public.report_tamper_event(public.tamper_kind, timestamptz, public.module_kind, smallint, public.weaken_change, public.protection_level, public.protection_level, timestamptz, smallint),
  public.send_sos(public.module_kind)
  to authenticated, service_role;
grant execute on function public.watchdog_scan(), public.claim_notifications(uuid, integer),
  public.finish_notifications(bigint[], bigint[]) to service_role;
grant execute on function ungoon_private.assert_client_time(timestamptz) to authenticated, service_role;
