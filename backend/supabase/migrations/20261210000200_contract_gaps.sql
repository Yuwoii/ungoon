-- Build 6 contract gaps found while wiring the live app (WP-B), each backed by the spec:
--   1. P4-Confirm "Be Alex's partner?" (PA-2): public.lookup_invite(p_code) names the inviter before accepting.
--   2. S9-Waiting "Withdraw" (UR-2/UR-4) and M2-RequestSent "Withdraw request" (LV-11, decided 2026-12-04):
--      public.withdraw_request(p_request_id) cancels the caller's own pending unlock or weakening request.
--   3. P5 counts card "30 DAYS … hard moments 3" (SO-4, PA-4): partner_overview gains sos_count_30d.
-- Privacy (brief D7): no new table or column. Results are a display name, states, counts and timestamps.

-- ============================================================================================================
-- 1. lookup_invite (PA-2, P4-Confirm)
-- ============================================================================================================
-- Same guards and the SAME failure budget as accept_invite, so lookup is never a cheaper guessing oracle:
-- verified non-anonymous accounts only; per-account 10 failures / 1 h and global 300 failures / 1 h (Proposed),
-- serialised per account with the same advisory lock; every unknown, expired or used code records a failed
-- attempt in invite_attempts and returns the one generic `invalid_code` (no enumeration). A found code records
-- nothing (it is not a failure, and the later accept records its own success).
-- Returns jsonb: {ok:true, status, display_name, expires_at} where status is
--   'ok' (can accept) | 'self_pairing' (P4-Self) | 'inviter_has_partner' (P4-AlreadyPaired) | 'partner_limit' (P4-PartnerCap);
-- or {ok:false, error, retry_at?} with error 'invalid_code' | 'rate_limited' (retry_at = when the per-account
-- window frees a slot, P4-RateLimited "Try again at 15:20"; null for the global brake) | 'unverified_account'.
-- Nothing is written to partnerships and no push is queued.
create function public.lookup_invite(p_code text)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_norm text;
  v_p public.partnerships;
  v_name text;
  v_status text := 'ok';
  v_user_fails int;
  c_user_failures constant int := 10;     -- PA-2 Proposed (same as accept_invite)
  c_global_failures constant int := 300;  -- PA-2 hardening, Proposed (same as accept_invite)
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  if not exists (select 1 from public.profiles where id = v_uid) then raise exception 'UG_PROFILE_REQUIRED'; end if;
  if not exists (select 1 from auth.users u
                  where u.id = v_uid and not coalesce(u.is_anonymous, false)
                    and (u.email_confirmed_at is not null or u.phone_confirmed_at is not null)) then
    return jsonb_build_object('ok', false, 'error', 'unverified_account');
  end if;

  perform pg_advisory_xact_lock(hashtextextended('ungoon:accept:' || v_uid::text, 0));
  select count(*) into v_user_fails from public.invite_attempts
   where user_id = v_uid and not succeeded and attempted_at > now() - interval '1 hour';
  if v_user_fails >= c_user_failures then
    return jsonb_build_object('ok', false, 'error', 'rate_limited', 'retry_at',
      (select a.attempted_at + interval '1 hour' from public.invite_attempts a
        where a.user_id = v_uid and not a.succeeded and a.attempted_at > now() - interval '1 hour'
        order by a.attempted_at desc offset c_user_failures - 1 limit 1));
  end if;
  if (select count(*) from public.invite_attempts
       where not succeeded and attempted_at > now() - interval '1 hour') >= c_global_failures then
    return jsonb_build_object('ok', false, 'error', 'rate_limited', 'retry_at', null);
  end if;

  v_norm := upper(regexp_replace(coalesce(p_code, ''), '[[:space:]-]', '', 'g'));
  if v_norm ~ '^[A-Z0-9]{8}$' then
    select * into v_p from public.partnerships
     where invite_code_sha256 = encode(sha256(convert_to(v_norm, 'UTF8')), 'hex')
       and status = 'pending' and invite_expires_at > now();
  end if;
  if v_p.id is null then
    insert into public.invite_attempts (user_id, succeeded) values (v_uid, false);
    return jsonb_build_object('ok', false, 'error', 'invalid_code');
  end if;

  select pr.display_name into v_name from public.profiles pr where pr.id = v_p.requester_id;
  if v_p.requester_id = v_uid then
    v_status := 'self_pairing';                                                                   -- PA-2
  elsif exists (select 1 from public.partnerships where requester_id = v_p.requester_id and status = 'active') then
    v_status := 'inviter_has_partner';                                                            -- PA-6
  elsif (select count(*) from public.partnerships where partner_id = v_uid and status = 'active') >= 5 then
    v_status := 'partner_limit';                                                                  -- PA-6 Proposed: 5
  end if;
  return jsonb_build_object('ok', true, 'status', v_status, 'display_name', v_name,
                            'expires_at', v_p.invite_expires_at);
end $$;

comment on function public.lookup_invite(text) is
  'PA-2 / P4-Confirm: names the inviter of a valid code (display name, status, expiry) without accepting it. Shares '
  'accept_invite''s guards and failure budget (bad codes count as failed attempts, one generic invalid_code).';

-- ============================================================================================================
-- 2. withdraw_request (UR-2/UR-4 S9-Waiting "Withdraw"; LV-11 M2-RequestSent "Withdraw request")
-- ============================================================================================================
-- Caller = the requester. pending → cancelled (the existing state for "replaced or pairing ended"; responded_at
-- stays null). The partner's request push is withdrawn if it has not gone out yet (unsent, unclaimed outbox row
-- for this request); if it was already delivered, the partner's P6 re-read no longer finds it (partner RLS shows
-- pending rows only) and shows P6-Expired
-- ("This request expired at 14:32 or was withdrawn"). No new push is sent (nothing for the partner to do).
-- Errors: UG_NOT_FOUND (unknown id or not the caller's request, no existence leak), UG_NOT_PENDING (already
-- answered, expired or cancelled).
create function public.withdraw_request(p_request_id uuid)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_r public.unlock_requests;
  v_dropped int;
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  select * into v_r from public.unlock_requests where id = p_request_id and requester_id = v_uid for update;
  if v_r.id is null then raise exception 'UG_NOT_FOUND'; end if;
  if v_r.status <> 'pending' or v_r.expires_at <= now() then raise exception 'UG_NOT_PENDING'; end if;

  update public.unlock_requests set status = 'cancelled' where id = v_r.id;
  delete from public.notification_outbox
   where request_id = v_r.id and sent_at is null
     and (claimed_at is null or claimed_at < now() - interval '5 minutes');
  get diagnostics v_dropped = row_count;

  return jsonb_build_object('ok', true, 'id', v_r.id, 'request_kind', v_r.request_kind, 'status', 'cancelled',
                            'partner_push_withdrawn', v_dropped > 0);
end $$;

comment on function public.withdraw_request(uuid) is
  'UR-2/UR-4 S9-Waiting and LV-11 M2-RequestSent: the requester cancels their own pending unlock or weakening '
  'request; an unsent partner push for it is dropped. UG_NOT_FOUND for anyone else''s id, UG_NOT_PENDING otherwise.';

-- ============================================================================================================
-- 3. partner_overview + sos_count_30d (P5 counts card, SO-4)
-- ============================================================================================================
-- Hard-moment messages of the supported user in the last 30 days, counted only from the CURRENT pairing's
-- accepted_at onward (like last_sos_at: a new partner never learns about an earlier pairing's messages). A count
-- only; the partner already got each one as a push. The return type changes, so the function is dropped and
-- recreated with the same body plus the new column and the same grants.
drop function public.partner_overview();
create function public.partner_overview()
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
       where h.user_id = p.requester_id order by h.received_at desc limit 1) hb on true
   where p.partner_id = (select auth.uid()) and p.status = 'active';
$$;

comment on function public.partner_overview() is
  'PA-4: everyone I am the ACTIVE partner for: last check-in, effective silence threshold, partner_view, last SOS '
  'of this pairing and sos_count_30d (P5 "hard moments", this pairing only, count only).';

-- ---------- grants ----------
revoke all on function public.lookup_invite(text), public.withdraw_request(uuid), public.partner_overview()
  from public, anon, authenticated;
grant execute on function public.lookup_invite(text), public.withdraw_request(uuid), public.partner_overview()
  to authenticated, service_role;
