-- App Review check 2026-12-16 (guidelines 1.2 and 5.1.1; vault 10 R2-9, 12 §1).
--   1. end_partnership also deletes the requester's module_states (kinds stayed until account deletion before).
--   2. Ended pairings are deleted after 90 days (the same period as requests and tamper events).
--   3. Display names: the only text another user sees. A small EN/DE word list, web addresses and invisible or
--      direction-changing characters are refused when a name is set or changed. Existing names are not touched.
-- No new table or column (D7, PR-1 unchanged).

-- ================= 1. module states end with the pairing =================
-- Body of 20261215000200 plus one delete.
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
    -- R2-9 (2026-12-16): module kinds, levels and lock ends exist only for this partner too; they go the same way.
    delete from public.module_states where user_id = v_p.requester_id;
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

-- Rows left behind by pairings that ended before this migration.
delete from public.module_states m
 where not exists (select 1 from public.partnerships p where p.requester_id = m.user_id and p.status = 'active');

-- ================= 2. ended pairings =================
create function ungoon_private.prune_partnerships()
returns integer
language plpgsql security definer set search_path = '' as $$
declare v_n integer;
begin
  delete from public.partnerships where status = 'ended' and ended_at < now() - interval '90 days';
  get diagnostics v_n = row_count;
  return v_n;
end $$;
revoke all on function ungoon_private.prune_partnerships() from public, anon, authenticated;
select cron.schedule('ungoon-partnerships-retention', '27 3 * * *', $$select ungoon_private.prune_partnerships()$$);

-- ================= 3. display names =================
create function ungoon_private.is_name_allowed(p_name text)
returns boolean
language plpgsql immutable set search_path = '' as $$
declare
  -- Look-alike digits and signs read as letters ("h1tler"); a name without letters passes unchanged.
  v_words text := translate(lower(p_name), '013457@$!', 'oieastasi');
  v_joined text := regexp_replace(v_words, '[^a-zäöüß]', '', 'g');
begin
  if p_name is null then return false; end if;
  -- Zero-width, bidi control and other invisible characters.
  if p_name ~ '[\u00AD\u034F\u061C\u115F\u1160\u17B4\u17B5\u180E\u200B\u200E\u200F\u202A-\u202E\u2060-\u206F\u3164\uFEFF\uFFA0]' then
    return false;
  end if;
  -- Web addresses.
  if lower(p_name) ~ '(https?:|www\.|[a-z0-9-]\.(com|net|org|ch|de|io|app|info|xyz|me|tv|gg|ru)([^a-z]|$))' then
    return false;
  end if;
  -- Never part of an ordinary name: refused anywhere, also with spaces or dots between the letters.
  if v_joined ~ '(nigger|nigga|faggot|hitler|siegheil|kinderporn|childporn|motherfuck|cocksuck|hurensohn|missgeburt|wichser|arschloch|fotze)' then
    return false;
  end if;
  -- Short words that also occur inside ordinary names: refused only as a whole word.
  if v_words || ' ' || lower(p_name) ~ '(^|[^a-zäöüß])(nazi|fag|cunt|kike|spic|slut|whore|fuck|fucker|rapist|pedo|paedo|neger|kanake|hure|schlampe|fick|ficker|spast)([^a-zäöüß]|$)' then
    return false;
  end if;
  return true;
end $$;
revoke all on function ungoon_private.is_name_allowed(text) from public, anon, authenticated;

create function ungoon_private.check_display_name()
returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if not ungoon_private.is_name_allowed(new.display_name) then raise exception 'UG_NAME_NOT_ALLOWED'; end if;
  return new;
end $$;
revoke all on function ungoon_private.check_display_name() from public, anon, authenticated;

create trigger profiles_display_name_allowed_insert before insert on public.profiles
  for each row execute function ungoon_private.check_display_name();
create trigger profiles_display_name_allowed_update before update of display_name on public.profiles
  for each row when (new.display_name is distinct from old.display_name)
  execute function ungoon_private.check_display_name();
