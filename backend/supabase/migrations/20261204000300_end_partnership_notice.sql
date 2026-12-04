-- Owner decision 2026-12-04 (PRD PA-5): end_partnership also writes one partner_notices row (M1-UnpairedCard) for
-- the counterpart, i.e. the person who did NOT unpair, in the same transaction as the partner_unpaired push. The
-- caller never gets a notice. Everything else is unchanged from migration 20261203000300 (+ the comment of
-- 20261204000100). `create or replace` keeps the existing grants (authenticated, service_role).
-- The notice is written only when an ACTIVE pairing ends (a withdrawn pending invite has nobody to tell), and only
-- when the caller has a profile (create_invite / accept_invite require one, so an active pairing always has it).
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
  '(M1-UnpairedCard: display-name snapshot, kind, time), both queued in the same transaction.';
