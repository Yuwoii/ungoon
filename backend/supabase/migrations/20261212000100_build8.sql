-- Build 8 backend changes (owner-approved after the build 7 phone test, docs/log/2026-12-11-build7-phone-test.md):
--   1. public.publish_module_states(p_modules jsonb) — the app publishes its full module set (PA-4, ST-4). No client
--      ever wrote module_states: a PostgREST upsert needs UPDATE on every inserted column (user_id, module_kind,
--      module_slot have no UPDATE grant, migration 000200), so it failed. This RPC replaces the caller's set.
--   2. UR-4 gap rule (owner decision 2026-12-12): the 10-minute gap applies only to UNLOCK requests and counts only
--      earlier unlock requests (all modules). Weakening ("Ask partner") requests have no gap. 6 per rolling 24 h
--      (all requests, all modules) is unchanged.
--   3. Partner-back request (extends PA-3 mutual pairing): B, the active partner of A, asks A to become B's partner
--      without an invite code. A pending partnerships row requester = B, partner_id = A, no code, 7-day expiry.
--      request_partner_back / respond_partner_back / cancel_partner_back / pending_partner_back; push
--      `partner_back_requested` to A; accept → partner_paired to B and both rows mutual. end_partnership ends open
--      partner-back rows between the two people when their active pairing ends.
--
-- Privacy (brief D7): no new table or column. publish_module_states accepts exactly the 5 module_states fields
-- (kind, slot, enabled, level, lock_until); any other key is refused. Partner-back results are ids, a display name,
-- states and timestamps.
--
-- ONE FILE ON PURPOSE (owner brief): the new notification_type value is added first and only used inside plpgsql
-- bodies (not validated at CREATE time) and at runtime by later transactions, never in a CHECK, index or SQL-language
-- function in this file — so it is not "used in the transaction that added it".

alter type public.notification_type add value if not exists 'partner_back_requested';

-- ============================================================================================================
-- 1. publish_module_states (PA-4, ST-4)
-- ============================================================================================================
-- p_modules: JSON array (0..15) of objects with EXACTLY the keys module_kind, module_slot, enabled, level and
-- optionally lock_until (string timestamp or null). Replaces the caller's full set: upserts every element for
-- auth.uid() (updated_at = now() via trigger module_states_touch) and deletes the caller's rows whose (kind, slot)
-- is not in the list. An empty array deletes all. Duplicate (kind, slot) pairs are refused.
-- Errors: UG_AUTH_REQUIRED, UG_PROFILE_REQUIRED, UG_INVALID_INPUT (not an array, > 15, not an object, unknown or
-- missing key, wrong type, duplicate, bad timestamp), UG_INVALID_MODULE (bad kind or slot, MO-1),
-- UG_INVALID_LEVEL (not nudge/commit/lockdown). The whole call is atomic.
create function public.publish_module_states(p_modules jsonb)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_el jsonb;
  v_kind text;
  v_slot int;
  v_level text;
  v_lock timestamptz;
  v_seen text[] := '{}';
  v_key text;
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  if not exists (select 1 from public.profiles where id = v_uid) then raise exception 'UG_PROFILE_REQUIRED'; end if;
  if p_modules is null or jsonb_typeof(p_modules) <> 'array' or jsonb_array_length(p_modules) > 15 then
    raise exception 'UG_INVALID_INPUT';
  end if;

  -- Validate everything first (no partial writes on a bad element; the raise would roll back anyway).
  for v_el in select e from jsonb_array_elements(p_modules) e loop
    if jsonb_typeof(v_el) <> 'object' then raise exception 'UG_INVALID_INPUT'; end if;
    if exists (select 1 from jsonb_object_keys(v_el) k
                where k not in ('module_kind', 'module_slot', 'enabled', 'level', 'lock_until')) then
      raise exception 'UG_INVALID_INPUT';                                                     -- D7 allowlist
    end if;
    if jsonb_typeof(v_el -> 'module_kind') is distinct from 'string'
       or jsonb_typeof(v_el -> 'module_slot') is distinct from 'number'
       or jsonb_typeof(v_el -> 'enabled') is distinct from 'boolean'
       or jsonb_typeof(v_el -> 'level') is distinct from 'string'
       or (v_el ? 'lock_until' and jsonb_typeof(v_el -> 'lock_until') not in ('string', 'null')) then
      raise exception 'UG_INVALID_INPUT';
    end if;
    v_kind := v_el ->> 'module_kind';
    if (v_el ->> 'module_slot') !~ '^[0-9]$' then raise exception 'UG_INVALID_MODULE'; end if;
    v_slot := (v_el ->> 'module_slot')::int;
    if v_kind not in (select unnest(enum_range(null::public.module_kind))::text)
       or not (v_kind = 'custom' and v_slot between 1 and 3 or v_kind <> 'custom' and v_slot = 0) then   -- MO-1
      raise exception 'UG_INVALID_MODULE';
    end if;
    v_level := v_el ->> 'level';
    if v_level not in (select unnest(enum_range(null::public.protection_level))::text) then
      raise exception 'UG_INVALID_LEVEL';
    end if;
    if jsonb_typeof(v_el -> 'lock_until') = 'string' then
      begin
        v_lock := (v_el ->> 'lock_until')::timestamptz;
      exception when others then
        raise exception 'UG_INVALID_INPUT';
      end;
      if v_lock is null or not isfinite(v_lock) then raise exception 'UG_INVALID_INPUT'; end if;
    end if;
    v_key := v_kind || ':' || v_slot;
    if v_key = any (v_seen) then raise exception 'UG_INVALID_INPUT'; end if;                  -- duplicate
    v_seen := v_seen || v_key;
  end loop;

  delete from public.module_states m
   where m.user_id = v_uid and not ((m.module_kind::text || ':' || m.module_slot) = any (v_seen));

  insert into public.module_states (user_id, module_kind, module_slot, enabled, level, lock_until)
  select v_uid, (e ->> 'module_kind')::public.module_kind, (e ->> 'module_slot')::smallint, (e ->> 'enabled')::boolean,
         (e ->> 'level')::public.protection_level,
         case when jsonb_typeof(e -> 'lock_until') = 'string' then (e ->> 'lock_until')::timestamptz end
    from jsonb_array_elements(p_modules) e
  -- Privacy (D7): every publish stamps ALL rows with the same updated_at on purpose. Do not switch to per-row
  -- change timestamps: those would let the server reconstruct when each module was edited.
  on conflict (user_id, module_kind, module_slot) do update
     set enabled = excluded.enabled, level = excluded.level, lock_until = excluded.lock_until,
         updated_at = now();
end $$;

comment on function public.publish_module_states(jsonb) is
  'PA-4 / ST-4 (build 8): replaces the caller''s module_states with the given list (<= 15 objects with exactly '
  'module_kind, module_slot, enabled, level, lock_until?); rows not listed are deleted; updated_at = now(). The '
  'active partner reads them via partner_modules. Caller only.';

-- ============================================================================================================
-- 2. UR-4 gap rule: unlock requests only (owner decision 2026-12-12)
-- ============================================================================================================
-- Same function as migration 000300 except the gap check. `create or replace` keeps the grants (service-only).
create or replace function ungoon_private.create_request(
  p_uid uuid, p_kind public.request_kind, p_module_kind public.module_kind, p_module_slot smallint,
  p_level public.protection_level, p_requested_minutes smallint, p_weaken_change public.weaken_change,
  p_level_to public.protection_level, p_reason_code public.unlock_reason_code)
returns public.unlock_requests
language plpgsql security definer set search_path = '' as $$
declare
  v_p public.partnerships;
  v_row public.unlock_requests;
  c_min_gap constant interval := interval '10 minutes';   -- UR-4 Proposed; unlock → unlock only (2026-12-12)
  c_max_per_day constant int := 6;                        -- UR-4 Proposed; all requests, all modules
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
  -- UR-4 (2026-12-12): an UNLOCK request needs 10 min since the caller's last UNLOCK request (any module).
  -- Weakening requests are never gap-limited and do not start a gap.
  if p_kind = 'unlock' and exists (select 1 from public.unlock_requests
              where requester_id = p_uid and request_kind = 'unlock' and created_at > now() - c_min_gap) then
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

-- ============================================================================================================
-- 3. Partner-back request (PA-3 extension)
-- ============================================================================================================
-- Shape: a partner-back request is a `pending` partnerships row WITH partner_id (the person asked) and WITHOUT an
-- invite code; a code invite is a `pending` row without partner_id and with a code. Both expire via
-- invite_expires_at; an expired pending row is ignored everywhere and replaced by the next invite/request.
-- partnerships_one_pending_per_requester still holds: one open invite OR partner-back request per user (a new
-- one of either kind ends the older one, as create_invite always did).
alter table public.partnerships drop constraint partnerships_pending_shape;
alter table public.partnerships add constraint partnerships_pending_shape check (
  status <> 'pending' or (accepted_at is null and ended_at is null and invite_expires_at is not null
                          and ((partner_id is null and invite_code_sha256 is not null)
                               or (partner_id is not null and invite_code_sha256 is null))));
create index partnerships_partner_pending on public.partnerships (partner_id) where status = 'pending';

-- Caller = B, the ACTIVE partner of A in p_partnership_id (requester A, partner B), when B is not yet A's partner
-- the other way round. Creates (or returns the open) pending row requester = B, partner_id = A, valid 7 days, and
-- queues the push partner_back_requested to A. B's older pending invite / expired request is ended.
-- Returns {ok, request_id, created, expires_at, caller_id}; created = false when an open request to A already exists.
-- Errors: UG_AUTH_REQUIRED, UG_PROFILE_REQUIRED, UG_NOT_FOUND (not an active pairing where the caller is the
-- partner), UG_ALREADY_MUTUAL (B→A is already active), UG_ALREADY_HAS_PARTNER (B already has
-- an active partner of their own, PA-6), UG_PARTNER_LIMIT (A already supports 5 people, PA-6 Proposed).
create function public.request_partner_back(p_partnership_id uuid)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_p public.partnerships;
  v_open public.partnerships;
  v_id uuid;
  v_expires timestamptz := now() + interval '7 days';   -- Proposed
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  if not exists (select 1 from public.profiles where id = v_uid) then raise exception 'UG_PROFILE_REQUIRED'; end if;
  perform pg_advisory_xact_lock(hashtextextended('ungoon:pairback:' || v_uid::text, 0));
  select * into v_p from public.partnerships
   where id = p_partnership_id and partner_id = v_uid and status = 'active' for update;
  if v_p.id is null then raise exception 'UG_NOT_FOUND'; end if;
  if v_p.mutual or exists (select 1 from public.partnerships
                            where requester_id = v_uid and partner_id = v_p.requester_id and status = 'active') then
    raise exception 'UG_ALREADY_MUTUAL';
  end if;
  if exists (select 1 from public.partnerships where requester_id = v_uid and status = 'active') then
    raise exception 'UG_ALREADY_HAS_PARTNER';                                                       -- PA-6
  end if;

  select * into v_open from public.partnerships where requester_id = v_uid and status = 'pending' for update;
  if v_open.id is not null and v_open.partner_id = v_p.requester_id and v_open.invite_expires_at > now() then
    return jsonb_build_object('ok', true, 'request_id', v_open.id, 'created', false,
                              'expires_at', v_open.invite_expires_at, 'caller_id', v_uid);         -- idempotent
  end if;
  if (select count(*) from public.partnerships where partner_id = v_p.requester_id and status = 'active') >= 5 then
    raise exception 'UG_PARTNER_LIMIT';                                                             -- PA-6 Proposed: 5
  end if;

  if v_open.id is not null then                                                  -- one open invite/request per user
    update public.partnerships
       set status = 'ended', ended_at = now(), ended_by = v_uid, invite_code_sha256 = null
     where id = v_open.id;
  end if;
  insert into public.partnerships (requester_id, partner_id, status, invite_expires_at)
  values (v_uid, v_p.requester_id, 'pending', v_expires)
  returning id into v_id;
  perform ungoon_private.enqueue('partner_back_requested'::public.notification_type, v_p.requester_id, v_uid, v_uid,
                                 p_request_id => v_id);
  return jsonb_build_object('ok', true, 'request_id', v_id, 'created', true, 'expires_at', v_expires,
                            'caller_id', v_uid);
end $$;

-- Caller = A, the person asked. Accept → the row becomes active (accepted_at = now) and BOTH rows (A→B, B→A)
-- mutual = true; push partner_paired to B. Decline → the row is ended (ended_by = A), no push.
-- Returns {ok, accepted, request_id, mutual, caller_id}.
-- Errors: UG_AUTH_REQUIRED, UG_INVALID_DECISION (null), UG_NOT_FOUND (not a partner-back request addressed to the
-- caller, or the caller's own pairing with B is gone), UG_NOT_PENDING (already answered/cancelled), UG_EXPIRED,
-- UG_ALREADY_HAS_PARTNER (B got another partner meanwhile), UG_PARTNER_LIMIT (the caller already supports 5).
create function public.respond_partner_back(p_request_id uuid, p_accept boolean)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_r public.partnerships;
  v_rev public.partnerships;
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  if p_accept is null then raise exception 'UG_INVALID_DECISION'; end if;
  select * into v_r from public.partnerships
   where id = p_request_id and partner_id = v_uid and invite_code_sha256 is null
   for update;
  if v_r.id is null then raise exception 'UG_NOT_FOUND'; end if;
  if v_r.status <> 'pending' then raise exception 'UG_NOT_PENDING'; end if;
  if v_r.invite_expires_at <= now() then raise exception 'UG_EXPIRED'; end if;
  select * into v_rev from public.partnerships
   where requester_id = v_uid and partner_id = v_r.requester_id and status = 'active' for update;
  if v_rev.id is null then raise exception 'UG_NOT_FOUND'; end if;

  if not p_accept then
    update public.partnerships set status = 'ended', ended_at = now(), ended_by = v_uid where id = v_r.id;
    return jsonb_build_object('ok', true, 'accepted', false, 'request_id', v_r.id, 'mutual', false,
                              'caller_id', v_uid);
  end if;

  if exists (select 1 from public.partnerships where requester_id = v_r.requester_id and status = 'active') then
    raise exception 'UG_ALREADY_HAS_PARTNER';                                                       -- PA-6
  end if;
  if (select count(*) from public.partnerships where partner_id = v_uid and status = 'active') >= 5 then
    raise exception 'UG_PARTNER_LIMIT';                                                             -- PA-6 Proposed
  end if;
  update public.partnerships
     set status = 'active', accepted_at = now(), invite_expires_at = null, mutual = true
   where id = v_r.id;
  update public.partnerships set mutual = true where id = v_rev.id;                                 -- PA-3
  perform ungoon_private.enqueue('partner_paired', v_r.requester_id, v_uid, v_uid);                 -- PA-2 push → B
  return jsonb_build_object('ok', true, 'accepted', true, 'request_id', v_r.id, 'mutual', true, 'caller_id', v_uid);
end $$;

-- Caller = B, who asked. pending → ended; A's push is dropped if it has not gone out yet.
-- Returns {ok, request_id, partner_push_withdrawn}. Errors: UG_AUTH_REQUIRED, UG_NOT_FOUND, UG_NOT_PENDING.
-- (end_partnership on the same id does the same, without dropping the push.)
create function public.cancel_partner_back(p_request_id uuid)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_r public.partnerships;
  v_dropped int;
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  select * into v_r from public.partnerships
   where id = p_request_id and requester_id = v_uid and partner_id is not null and invite_code_sha256 is null
   for update;
  if v_r.id is null then raise exception 'UG_NOT_FOUND'; end if;
  if v_r.status <> 'pending' then raise exception 'UG_NOT_PENDING'; end if;
  update public.partnerships set status = 'ended', ended_at = now(), ended_by = v_uid where id = v_r.id;
  delete from public.notification_outbox
   where request_id = v_r.id and type = 'partner_back_requested' and sent_at is null
     and (claimed_at is null or claimed_at < now() - interval '5 minutes');
  get diagnostics v_dropped = row_count;
  return jsonb_build_object('ok', true, 'request_id', v_r.id, 'partner_push_withdrawn', v_dropped > 0);
end $$;

-- Open (pending, unexpired) partner-back requests that involve the caller:
--   direction 'incoming' — someone asked the caller (A's P-card "Alex asks you to be their partner too");
--   direction 'outgoing' — the caller's own open request (B's "Request sent").
-- Only requests whose underlying active pairing still exists. Names only, no further identity.
create function public.pending_partner_back()
returns table (request_id uuid, direction text, display_name text, created_at timestamptz, expires_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  return query
    select r.id, case when r.partner_id = v_uid then 'incoming' else 'outgoing' end,
           pr.display_name, r.created_at, r.invite_expires_at
      from public.partnerships r
      join public.profiles pr on pr.id = case when r.partner_id = v_uid then r.requester_id else r.partner_id end
     where r.status = 'pending' and r.partner_id is not null and r.invite_expires_at > now()
       and (r.partner_id = v_uid or r.requester_id = v_uid)
       and exists (select 1 from public.partnerships a
                    where a.requester_id = r.partner_id and a.partner_id = r.requester_id and a.status = 'active')
     order by r.created_at desc, r.id;
end $$;

-- ============================================================================================================
-- end_partnership: also ends open partner-back requests between the two people (PA-5 cleanup)
-- ============================================================================================================
-- Identical to migration 20261204000300 plus the partner-back cleanup when an ACTIVE pairing ends. Their unsent
-- partner_back_requested push is dropped. `create or replace` keeps the grants.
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

comment on function public.request_partner_back(uuid) is
  'PA-3 (build 8): the active partner B of A asks A to be B''s partner too, without a code. Pending row requester=B, '
  'partner_id=A, 7-day expiry, push partner_back_requested to A. Idempotent (created=false).';
comment on function public.respond_partner_back(uuid, boolean) is
  'PA-3 (build 8): A accepts (row active, both rows mutual, push partner_paired to B) or declines (row ended, no push).';
comment on function public.cancel_partner_back(uuid) is
  'PA-3 (build 8): B withdraws their own open partner-back request; an unsent push to A is dropped.';
comment on function public.pending_partner_back() is
  'PA-3 (build 8): the caller''s open partner-back requests: incoming (asked of me) and outgoing (asked by me). '
  'request_id, direction, counterpart display_name, created_at, expires_at.';

-- ---------- grants ----------
revoke all on function public.publish_module_states(jsonb), public.request_partner_back(uuid),
  public.respond_partner_back(uuid, boolean), public.cancel_partner_back(uuid), public.pending_partner_back()
  from public, anon, authenticated;
grant execute on function public.publish_module_states(jsonb), public.request_partner_back(uuid),
  public.respond_partner_back(uuid, boolean), public.cancel_partner_back(uuid), public.pending_partner_back()
  to authenticated, service_role;
