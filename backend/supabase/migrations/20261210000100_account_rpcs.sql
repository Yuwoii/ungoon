-- Build 6 WP-A (PRD PR-4, T2 "Export my data" / "Delete account", ON-7 push tokens): caller-only account RPCs.
--
--   public.delete_my_account()  → void (PostgREST: 204 No Content)
--   public.export_my_data()     → jsonb (every row the server holds about the caller, secrets excluded)
--   public.register_device_token(p_device_id, p_apns_token, p_apns_env) → void
--   public.unregister_device_token(p_device_id) → void
--   public.claim_device(p_device_id) → void
-- and authenticated loses every direct write privilege on public.device_tokens (SELECT of own rows stays).
--
-- All are SECURITY DEFINER with search_path = '', act ONLY on auth.uid() (no argument can name another user),
-- and are executable by authenticated + service_role only (never anon).
--
-- Privacy (brief D7): no new table or column. The export returns the caller's own rows; it never contains the APNs
-- token (device_tokens.apns_token), the invite-code hash (partnerships.invite_code_sha256), auth secrets
-- (passwords, refresh tokens, identity provider tokens) or another user's module data.

-- ============================================================================================================
-- delete_my_account (PR-4)
-- ============================================================================================================
-- 1. Ends every open pairing of the caller through public.end_partnership (the PA-5 path): active pairings in
--    either role and a pending invite. For each active one, end_partnership cancels the pending requests, queues
--    the partner_unpaired push and writes the partner_notices row (M1-UnpairedCard) for the counterpart.
--    A mutual pairing is two rows with the same counterpart: the counterpart keeps exactly ONE notice.
-- 2. Deletes auth.users for the caller. Everything else goes by ON DELETE CASCADE (profiles → device_tokens,
--    partnerships, invite_attempts, squads, squad_members, unlock_requests, heartbeats, module_states,
--    streak_counts, tamper_events, sos_pings, notification_outbox, partner_notices; auth identities/sessions).
--    The counterpart's partner_notices row survives (recipient = the counterpart, name = snapshot).
--
-- KNOWN LIMIT: notification_outbox.subject_id references the deleted profile, so the partner_unpaired PUSH queued
-- in step 1 is removed by the cascade in step 2 (the push needs the subject's display name, which is gone). The
-- partner still gets the Home card. To deliver the push too, the client unpairs first through the `pairing`
-- Edge Function (which drains the push at once, with the name) and then calls this RPC; see api/openapi.yaml.
--
-- Idempotent: a caller whose auth.users row is already gone (stale JWT) gets the same empty success.
create function public.delete_my_account()
returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_now timestamptz := now();
  v_id uuid;
  v_before uuid[];
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  -- Notices that already carry this transaction's timestamp were not written by this call (matters only when the
  -- RPC runs inside a larger transaction); the dedupe below never touches them.
  v_before := array(select n.id from public.partner_notices n where n.occurred_at = v_now);

  -- Serialise against a concurrent accept/end on the same rows.
  for v_id in
    select p.id from public.partnerships p
     where (p.requester_id = v_uid and p.status in ('pending', 'active'))
        or (p.partner_id = v_uid and p.status = 'active')
     order by p.created_at, p.id
     for update
  loop
    perform public.end_partnership(v_id);   -- PA-5 path (auth.uid() is still the caller inside it)
  end loop;

  -- Mutual pairing: two rows ended in this transaction → two notices for the same counterpart. Keep one.
  -- now() is fixed for the transaction, so occurred_at = v_now minus v_before marks exactly the notices written above.
  delete from public.partner_notices n
   where n.occurred_at = v_now and n.kind = 'partner_unpaired' and n.id <> all (v_before)
     and exists (select 1 from public.partner_notices o
                  where o.recipient_id = n.recipient_id and o.occurred_at = v_now and o.kind = 'partner_unpaired'
                    and o.id <> all (v_before) and o.id < n.id);

  delete from auth.users where id = v_uid;
end $$;

comment on function public.delete_my_account() is
  'PR-4 / T2 "Delete account": ends every open pairing of the caller via end_partnership (counterpart gets one '
  'partner_notices row; the queued push is removed by the cascade unless the client unpaired via the pairing '
  'function first), then deletes auth.users for auth.uid(); all Ungoon rows of the caller go by ON DELETE CASCADE. '
  'Caller only, idempotent, returns void (204).';

-- ============================================================================================================
-- export_my_data (PR-4)
-- ============================================================================================================
-- One JSON object, every section always present (empty array / null when there is nothing). Rows where the caller
-- is the OTHER side of someone else's data (unlock requests they answered as partner) carry only the caller's own
-- part: ids, state, the answer and timestamps, never the other user's module kind, level or reason.
create function public.export_my_data()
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
                                          'last_sign_in_at', u.last_sign_in_at)
                  from auth.users u where u.id = v_uid),
    'profile', (select jsonb_build_object(
                         'display_name', pr.display_name,
                         'heartbeat_threshold_hours', pr.heartbeat_threshold_hours,
                         'discreet_notifications', pr.discreet_notifications,
                         'partner_view', pr.partner_view,
                         'created_at', pr.created_at, 'updated_at', pr.updated_at)
                  from public.profiles pr where pr.id = v_uid),
    -- APNs token deliberately left out (a push credential, not user data).
    'devices', coalesce((select jsonb_agg(jsonb_build_object(
                         'device_id', d.device_id, 'apns_env', d.apns_env, 'updated_at', d.updated_at)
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
                         'web_blocker_state', h.web_blocker_state)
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
    'squads', coalesce((select jsonb_agg(jsonb_build_object(
                         'squad_id', sm.squad_id, 'role', sm.role,
                         'share_struggling_signal', sm.share_struggling_signal, 'joined_at', sm.joined_at)
                         order by sm.joined_at, sm.squad_id)
                  from public.squad_members sm where sm.user_id = v_uid), '[]'::jsonb),
    -- Push queue rows that are about the caller or addressed to the caller (kept at most 7 days): type, direction
    -- and timing only.
    'notifications', coalesce((select jsonb_agg(jsonb_build_object(
                         'type', o.type,
                         'direction', case when o.recipient_id = v_uid then 'received' else 'about_me' end,
                         'created_at', o.created_at, 'sent_at', o.sent_at)
                         order by o.id)
                  from public.notification_outbox o
                 where o.recipient_id = v_uid or o.subject_id = v_uid or o.module_owner_id = v_uid), '[]'::jsonb)
  );
end $$;

comment on function public.export_my_data() is
  'PR-4 / T2 "Export my data": one JSON object with every row the server holds about auth.uid(). Excludes the APNs '
  'token, the invite-code hash and all auth secrets; answered requests carry only the caller''s own answer. Caller only.';

-- ---------- grants: authenticated + service_role, never anon / public ----------
revoke all on function public.delete_my_account(), public.export_my_data() from public, anon, authenticated;
grant execute on function public.delete_my_account(), public.export_my_data() to authenticated, service_role;

-- ============================================================================================================
-- Device token registration (ON-7, Tech Architecture §8.3) — build 6 WP-C follow-up
-- ============================================================================================================
-- Why an RPC instead of the PostgREST upsert on /rest/v1/device_tokens:
--   1. authenticated has UPDATE only on (apns_token, apns_env) (migration 000200), so a `merge-duplicates` upsert
--      that re-registers the same install can fail with 42501 (PostgREST's ON CONFLICT DO UPDATE sets every
--      posted column, including user_id and device_id).
--   2. A row left by a PREVIOUS account on the same phone (offline sign-out, account switch) would keep sending
--      that account's pushes to this phone. RLS lets a user delete only their own rows, so only a definer function
--      can remove another user's row.
-- register_device_token: validates the input (same shape as the table CHECK and the DeviceTokenUpsert schema),
-- deletes every row of OTHER users with the same device_id or the same apns_token (one install / one APNs token
-- belongs to exactly one account at a time), then upserts the caller's (user_id, device_id) row.
-- The token value is never returned, logged, or copied into any other table.
create function public.register_device_token(p_device_id uuid, p_apns_token text,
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
     set apns_token = excluded.apns_token, apns_env = excluded.apns_env;
  -- The caller's OTHER installs that still hold this same token (reinstall gives a new device_id, same token):
  -- keep only this install's row so one token never gets the same push twice.
  delete from public.device_tokens
   where user_id = v_uid and device_id <> p_device_id and apns_token = p_apns_token;
end $$;

-- Sign-out: remove the caller's row for this install. No row = success (idempotent).
create function public.unregister_device_token(p_device_id uuid)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  if p_device_id is null then raise exception 'UG_INVALID_INPUT'; end if;
  delete from public.device_tokens where user_id = v_uid and device_id = p_device_id;
end $$;

comment on function public.register_device_token(uuid, text, public.apns_environment) is
  'ON-7 / §8.3: register or refresh this install''s APNs token for auth.uid(). Removes rows of other accounts with '
  'the same device_id or token (account switch on the same phone), then upserts (user_id, device_id). Caller only.';
comment on function public.unregister_device_token(uuid) is
  'Sign-out: deletes the caller''s token row for this install; no row = success. Caller only.';

revoke all on function public.register_device_token(uuid, text, public.apns_environment),
  public.unregister_device_token(uuid) from public, anon, authenticated;
grant execute on function public.register_device_token(uuid, text, public.apns_environment),
  public.unregister_device_token(uuid) to authenticated, service_role;

-- ============================================================================================================
-- claim_device + device_tokens write lockdown (build 6 review fix)
-- ============================================================================================================
-- claim_device: called by the app after EVERY sign-in, whatever the partner or notification-permission state
-- (register_device_token runs only once a token exists). It removes rows of OTHER accounts for this install, so
-- an account that signed out offline on this phone stops getting pushes here even if the new account never
-- registers a token. It never touches the caller's own rows and never returns anything.
create function public.claim_device(p_device_id uuid)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  if p_device_id is null then raise exception 'UG_INVALID_INPUT'; end if;
  delete from public.device_tokens where device_id = p_device_id and user_id <> v_uid;
end $$;

comment on function public.claim_device(uuid) is
  'Called after every sign-in: deletes other accounts'' device_tokens rows for this install id (offline sign-out / '
  'account switch). Caller only; returns nothing.';

revoke all on function public.claim_device(uuid) from public, anon, authenticated;
grant execute on function public.claim_device(uuid) to authenticated, service_role;

-- Clients no longer write device_tokens directly (migration 000200 granted column-scoped INSERT/UPDATE and DELETE):
-- every write goes through register_device_token / unregister_device_token / claim_device above, which enforce
-- one account per install and per token. Revoking the table privilege also revokes the column privileges.
-- SELECT of own rows (RLS policy device_tokens_own) stays; service_role keeps everything (push sender cleanup).
revoke insert, update, delete, truncate, references, trigger on public.device_tokens from authenticated;
