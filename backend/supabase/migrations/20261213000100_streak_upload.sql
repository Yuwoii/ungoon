-- R2-2 streak upload (PRD ST-3 / ST-4; vault "10 Round 2 to release" §R2-2):
--   public.publish_streak_counts(p_counts jsonb) — the app publishes its full set of per-module streak counts after a
--   day closes, right after pairing and once per launch, the way it publishes module states (build 8). Before this,
--   no client wrote streak_counts and the partner's P5 always showed 0.
--
-- Mirrors public.publish_module_states (20261212000100_build8.sql): replaces the caller's whole set with ONE
-- updated_at, refuses unknown keys, validates kinds / slots / ranges, security definer, search_path = ''.
-- One difference on purpose: the caller must have an ACTIVE partner of their own (requester of an active pairing)
-- to publish a non-empty list. ST-3 limits the per-kind upload to paired users; until now that gate was only
-- client-side. Retention: end_partnership (redefined below) deletes the requester's streak_counts when an active
-- pairing ends, so a later partner never sees stale counts and nothing stays on the server after unpairing.
--
-- Privacy (brief D7): no new table or column. Accepted keys: module_kind, module_slot, current_streak, best_streak,
-- as_of_date (all existing streak_counts columns) and optionally user_id, which only the client's typed
-- StreakCountPayload carries (StreakCountUpsert) and which must equal auth.uid(); it is never trusted for the write.
-- Nothing about opens, reasons, targets or minutes can be sent. Squads do NOT read streak_counts (11 Squads D7).

-- ============================================================================================================
-- publish_streak_counts (ST-3, ST-4)
-- ============================================================================================================
-- p_counts: JSON array (0..15) of objects with EXACTLY the keys module_kind, module_slot, current_streak,
-- best_streak, as_of_date ('yyyy-MM-dd', the local day the counts were closed for) and optionally user_id (must be
-- the caller). Replaces the caller's full set: upserts every element for auth.uid() (every row gets the same
-- updated_at = now()) and deletes the caller's rows whose (kind, slot) is not in the list. An empty array deletes all.
-- Errors: UG_AUTH_REQUIRED, UG_PROFILE_REQUIRED, UG_NO_PARTNER (non-empty list and no active partner of the caller's
-- own; an empty list needs no partner),
-- UG_INVALID_INPUT (not an array, > 15, not an object, unknown or missing key, wrong type, duplicate (kind, slot),
-- streak not an integer in 0..36600, best < current, bad or implausible date, user_id not the caller),
-- UG_INVALID_MODULE (bad kind or slot, MO-1). The whole call is atomic.
create function public.publish_streak_counts(p_counts jsonb)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_el jsonb;
  v_kind text;
  v_slot int;
  v_cur int;
  v_best int;
  v_day date;
  v_seen text[] := '{}';
  v_key text;
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  if not exists (select 1 from public.profiles where id = v_uid) then raise exception 'UG_PROFILE_REQUIRED'; end if;
  if p_counts is null or jsonb_typeof(p_counts) <> 'array' or jsonb_array_length(p_counts) > 15 then
    raise exception 'UG_INVALID_INPUT';
  end if;
  -- ST-3: only people with a partner of their own share per-kind streaks (a supporter-only user has nobody to show
  -- them to). Same rule as create_request. An EMPTY list is always allowed: it only deletes the caller's own rows,
  -- so an unpaired user can still clear what they published earlier (D7: less data on the server, never more).
  if jsonb_array_length(p_counts) > 0
     and not exists (select 1 from public.partnerships where requester_id = v_uid and status = 'active') then
    raise exception 'UG_NO_PARTNER';
  end if;

  -- Validate everything first (no partial writes on a bad element; the raise would roll back anyway).
  for v_el in select e from jsonb_array_elements(p_counts) e loop
    if jsonb_typeof(v_el) <> 'object' then raise exception 'UG_INVALID_INPUT'; end if;
    if exists (select 1 from jsonb_object_keys(v_el) k
                where k not in ('module_kind', 'module_slot', 'current_streak', 'best_streak', 'as_of_date',
                                'user_id')) then
      raise exception 'UG_INVALID_INPUT';                                                     -- D7 allowlist
    end if;
    if jsonb_typeof(v_el -> 'module_kind') is distinct from 'string'
       or jsonb_typeof(v_el -> 'module_slot') is distinct from 'number'
       or jsonb_typeof(v_el -> 'current_streak') is distinct from 'number'
       or jsonb_typeof(v_el -> 'best_streak') is distinct from 'number'
       or jsonb_typeof(v_el -> 'as_of_date') is distinct from 'string'
       or (v_el ? 'user_id' and jsonb_typeof(v_el -> 'user_id') is distinct from 'string') then
      raise exception 'UG_INVALID_INPUT';
    end if;
    if v_el ? 'user_id' and lower(v_el ->> 'user_id') is distinct from v_uid::text then
      raise exception 'UG_INVALID_INPUT';                                                     -- never someone else
    end if;
    v_kind := v_el ->> 'module_kind';
    if (v_el ->> 'module_slot') !~ '^[0-9]$' then raise exception 'UG_INVALID_MODULE'; end if;
    v_slot := (v_el ->> 'module_slot')::int;
    if v_kind not in (select unnest(enum_range(null::public.module_kind))::text)
       or not (v_kind = 'custom' and v_slot between 1 and 3 or v_kind <> 'custom' and v_slot = 0) then   -- MO-1
      raise exception 'UG_INVALID_MODULE';
    end if;
    -- Whole numbers only (no fraction, exponent or sign), then the table's range (ST-1, StreakCountPayload).
    if (v_el ->> 'current_streak') !~ '^[0-9]{1,5}$' or (v_el ->> 'best_streak') !~ '^[0-9]{1,5}$' then
      raise exception 'UG_INVALID_INPUT';
    end if;
    v_cur := (v_el ->> 'current_streak')::int;
    v_best := (v_el ->> 'best_streak')::int;
    if v_cur > 36600 or v_best > 36600 or v_best < v_cur then raise exception 'UG_INVALID_INPUT'; end if;
    -- A plain local day; at most one day ahead of the server's UTC day (time zones up to UTC+14).
    if (v_el ->> 'as_of_date') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then raise exception 'UG_INVALID_INPUT'; end if;
    begin
      v_day := (v_el ->> 'as_of_date')::date;
    exception when others then
      raise exception 'UG_INVALID_INPUT';
    end;
    if v_day is null or v_day > (now() at time zone 'utc')::date + 1
       or v_day < (now() at time zone 'utc')::date - 36600 then
      raise exception 'UG_INVALID_INPUT';
    end if;
    v_key := v_kind || ':' || v_slot;
    if v_key = any (v_seen) then raise exception 'UG_INVALID_INPUT'; end if;                  -- duplicate
    v_seen := v_seen || v_key;
  end loop;

  delete from public.streak_counts s
   where s.user_id = v_uid and not ((s.module_kind::text || ':' || s.module_slot) = any (v_seen));

  insert into public.streak_counts (user_id, module_kind, module_slot, current_streak, best_streak, as_of_date)
  select v_uid, (e ->> 'module_kind')::public.module_kind, (e ->> 'module_slot')::smallint,
         (e ->> 'current_streak')::int, (e ->> 'best_streak')::int, (e ->> 'as_of_date')::date
    from jsonb_array_elements(p_counts) e
  -- Privacy (D7): every publish stamps ALL rows with the same updated_at on purpose (as publish_module_states).
  on conflict (user_id, module_kind, module_slot) do update
     set current_streak = excluded.current_streak, best_streak = excluded.best_streak,
         as_of_date = excluded.as_of_date, updated_at = now();
end $$;

comment on function public.publish_streak_counts(jsonb) is
  'ST-3 / ST-4 (R2-2): replaces the caller''s streak_counts with the given list (<= 15 objects with exactly '
  'module_kind, module_slot, current_streak, best_streak, as_of_date, user_id? = caller); rows not listed are '
  'deleted; updated_at = now(). A non-empty list needs an active partner of the caller''s own (UG_NO_PARTNER); '
  'an empty list (clear) does not. The partner reads them via partner_modules. end_partnership deletes the '
  'requester''s rows when an active pairing ends.';

-- ---------- grants ----------
revoke all on function public.publish_streak_counts(jsonb) from public, anon, authenticated;
grant execute on function public.publish_streak_counts(jsonb) to authenticated, service_role;

-- ============================================================================================================
-- end_partnership: also delete the requester's streak_counts (R2-2 retention, D7)
-- ============================================================================================================
-- Same body as 20261212000100_build8.sql plus one delete in the active branch. Grants are kept by create or replace.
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

comment on function public.end_partnership(uuid) is
  'PA-5: either side ends an active pairing (or the requester withdraws a pending invite), always and at once, at '
  'every level (owner decision 2026-12-04: no LV-11 gate, not a weakening). Pending unlock and weakening requests '
  'of that pairing are cancelled, the former partner loses access at once (RLS + partner read functions), and the '
  'other side gets a tamper-style partner_unpaired push (name and time only) plus one partner_notices row '
  '(M1-UnpairedCard: display-name snapshot, kind, time), both queued in the same transaction. R2-2: the '
  'requester''s streak_counts are deleted with an active pairing (they exist only for that partner, ST-3).';
