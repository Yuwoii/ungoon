-- TA-3 (PRD; brief D6; ✅ Decided 2026-12-05, owner): the heartbeat threshold is FIXED at 36 h. No setting in the
-- app, and the server rejects any change. 03 Tech Architecture §6.3, §7.3, §8.2; api/openapi.yaml (threshold is
-- read-only, always 36).
--
-- Also decision 3a (overnight, orchestrator, owner may overturn): no "hasn't checked in" alert before protection —
-- watchdog_scan() skips a user whose NEWEST heartbeat reports 0 enabled modules.
--
-- What stays (dormant, nothing writes it any more):
--  * profiles.threshold_prev_hours, profiles.threshold_raised_at — cleared here, no client grant, always null.
--  * tamper_kind / notification_type value 'threshold_raised' — Postgres has no ALTER TYPE … DROP VALUE.
--    report_tamper_event still rejects it (UG_FORBIDDEN_KIND), unchanged.
--  * ungoon_private.effective_threshold_hours(smallint, smallint, timestamptz) — same signature, now a constant 36,
--    so partner_overview() and watchdog_scan() keep compiling and calling it unchanged.
--
-- Never edit the 20261203*/20261204* migrations; this file only layers on top of them.

-- ---------- 1. trigger + guard function: dropped FIRST ----------
-- The guard must go before the data update below: with it in place, moving a 24 h profile up to 36 h would count as
-- a "raise" and write a threshold_raised event + partner alert.
drop trigger profiles_threshold_guard on public.profiles;
drop function ungoon_private.tg_profiles_threshold_guard();

-- ---------- 2. data + constraint ----------
update public.profiles
   set heartbeat_threshold_hours = 36, threshold_prev_hours = null, threshold_raised_at = null
 where heartbeat_threshold_hours <> 36 or threshold_prev_hours is not null or threshold_raised_at is not null;

alter table public.profiles
  drop constraint profiles_threshold_allowed,
  add constraint profiles_threshold_allowed check (heartbeat_threshold_hours = 36),
  alter column heartbeat_threshold_hours set default 36;

comment on column public.profiles.heartbeat_threshold_hours is
  'TA-3: fixed 36 h since 2026-12-05 (CHECK = 36, no client grant). Kept as a column so partner_overview and the API keep their shape.';
comment on column public.profiles.threshold_prev_hours is 'Dormant since 2026-12-05 (fixed 36 h threshold): always null, no client grant.';
comment on column public.profiles.threshold_raised_at is 'Dormant since 2026-12-05 (fixed 36 h threshold): always null, no client grant.';

-- ---------- 3. grants: authenticated loses the threshold column ----------
-- 20261203000200_rls.sql:75-77 granted insert (id, display_name, heartbeat_threshold_hours, discreet_notifications,
-- partner_view) and update (display_name, heartbeat_threshold_hours, discreet_notifications, partner_view): the
-- PostgREST path to 72 h. Revoking the table-level privilege also revokes every column-level one, then the same
-- lists are re-granted WITHOUT heartbeat_threshold_hours. `id` stays in the insert grant: the app creates its own
-- profile row (policy profiles_insert_own checks id = auth.uid()). SELECT is untouched.
revoke insert, update on public.profiles from authenticated;
grant insert (id, display_name, discreet_notifications, partner_view) on public.profiles to authenticated;
grant update (display_name, discreet_notifications, partner_view) on public.profiles to authenticated;

-- ---------- 4. effective threshold: a constant ----------
-- Same signature and return type as 20261203000300, so callers compile unchanged; the arguments are ignored.
-- CREATE OR REPLACE keeps the existing ACL (revoked from public, anon, authenticated).
create or replace function ungoon_private.effective_threshold_hours(p_hours smallint, p_prev smallint, p_raised_at timestamptz)
returns smallint
language sql stable set search_path = '' as $$
  select 36::smallint;
$$;
comment on function ungoon_private.effective_threshold_hours(smallint, smallint, timestamptz) is
  'TA-3: fixed 36 h since 2026-12-05. Arguments are ignored; kept so partner_overview / watchdog_scan compile unchanged.';

-- ---------- 5. watchdog: skip users with no protection on (decision 3a) ----------
-- Body copied from 20261203000300_functions.sql unchanged, except the one filter in last_seen marked "decision 3a".
-- Risk note (07 Improvement Round 1, Step 2): someone who turns every module off and then deletes the app is not
-- alerted for silence. Acceptable because turning modules off already notifies the partner (module_weakened /
-- weakening_started, report_tamper_event, unchanged); pgTAP 40_fixed_threshold checks both.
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
