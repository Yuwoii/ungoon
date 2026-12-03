-- Ungoon row-level security (deny by default). RLS is ENABLED and FORCED on every table.
-- Matrix: backend/README.md "RLS matrix". Tests: supabase/tests/10_rls_*.test.sql.
-- Write model: clients write directly only to profiles, device_tokens, module_states and streak_counts (own
-- rows). Everything else (pairing, unlock requests, heartbeats, tamper events, SOS) goes through SECURITY DEFINER
-- functions (migration 000300), so state machines and rate limits cannot be bypassed with a raw PostgREST write;
-- those functions also queue the pushes (notification_outbox), so calling them directly via /rest/v1/rpc still
-- notifies.
-- Partner reads (PA-4, ST-4, TA-6, UR-6): the partner has NO direct SELECT on module_states, streak_counts or
-- tamper_events. They read through definer functions (partner_modules, partner_tamper_events,
-- unlock_request_counts) that (1) only return rows from the CURRENT pairing's accepted_at onward and (2) drop module
-- kinds and levels when the user chose profiles.partner_view = 'overall'.

create schema if not exists ungoon_private;
revoke all on schema ungoon_private from public, anon;
grant usage on schema ungoon_private to authenticated, service_role;

-- ---------- helpers used inside policies (SECURITY DEFINER so they can see partnerships regardless of RLS) ----------
-- True when the caller is the ACTIVE partner of p_user (PA-4, PA-5: ex-partners lose access at once).
create function ungoon_private.is_active_partner_of(p_user uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.partnerships p
    where p.requester_id = p_user and p.partner_id = (select auth.uid()) and p.status = 'active');
$$;
-- True when the caller and p_user share an active partnership in either direction (display names, PA-2).
create function ungoon_private.is_active_counterpart(p_user uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.partnerships p
    where p.status = 'active'
      and ((p.requester_id = p_user and p.partner_id = (select auth.uid()))
        or (p.partner_id = p_user and p.requester_id = (select auth.uid()))));
$$;
-- accepted_at of the ACTIVE partnership in which the caller is p_user's partner, or null. Partner reads of history
-- (tamper events, unlock counts) start here, so a new partner never sees an earlier pairing's data.
create function ungoon_private.active_partnership_since(p_user uuid) returns timestamptz
language sql stable security definer set search_path = '' as $$
  select p.accepted_at from public.partnerships p
   where p.requester_id = p_user and p.partner_id = (select auth.uid()) and p.status = 'active';
$$;
-- Squad membership (stub, v1.1).
create function ungoon_private.is_squad_member(p_squad uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.squad_members m where m.squad_id = p_squad and m.user_id = (select auth.uid()));
$$;
revoke all on all functions in schema ungoon_private from public, anon;
grant execute on function ungoon_private.is_active_partner_of(uuid), ungoon_private.is_active_counterpart(uuid),
  ungoon_private.active_partnership_since(uuid), ungoon_private.is_squad_member(uuid) to authenticated;

-- ---------- enable + force RLS everywhere ----------
do $$
declare t text;
begin
  foreach t in array array['profiles', 'device_tokens', 'partnerships', 'invite_attempts', 'squads', 'squad_members',
                           'unlock_requests', 'heartbeats', 'module_states', 'streak_counts', 'tamper_events',
                           'sos_pings', 'notification_outbox'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('alter table public.%I force row level security', t);
  end loop;
end $$;

-- ---------- grants: nothing for anon; minimal, column-scoped for authenticated ----------
revoke all on all tables in schema public from anon, authenticated;
revoke all on all sequences in schema public from anon, authenticated;
revoke all on all functions in schema public from public, anon, authenticated;
alter default privileges in schema public revoke all on tables from anon, authenticated;
alter default privileges in schema public revoke all on sequences from anon, authenticated;
alter default privileges in schema public revoke all on functions from public, anon, authenticated;
alter default privileges for role postgres in schema public revoke all on tables from anon, authenticated;
alter default privileges for role postgres in schema public revoke all on sequences from anon, authenticated;
alter default privileges for role postgres in schema public revoke all on functions from public, anon, authenticated;
grant all on all tables in schema public to service_role;

grant select on public.profiles to authenticated;
grant insert (id, display_name, heartbeat_threshold_hours, discreet_notifications, partner_view) on public.profiles to authenticated;
-- Raising heartbeat_threshold_hours is allowed but treated as a weakening by trigger profiles_threshold_guard.
grant update (display_name, heartbeat_threshold_hours, discreet_notifications, partner_view) on public.profiles to authenticated;
grant select, delete on public.device_tokens to authenticated;
grant insert (user_id, device_id, apns_token, apns_env) on public.device_tokens to authenticated;
grant update (apns_token, apns_env) on public.device_tokens to authenticated;
grant select on public.partnerships to authenticated;
grant select on public.squads, public.squad_members to authenticated;
grant select on public.unlock_requests to authenticated;
grant select on public.heartbeats to authenticated;
grant select, delete on public.module_states to authenticated;
grant insert (user_id, module_kind, module_slot, enabled, level, lock_until) on public.module_states to authenticated;
grant update (enabled, level, lock_until) on public.module_states to authenticated;
grant select, delete on public.streak_counts to authenticated;
grant insert (user_id, module_kind, module_slot, current_streak, best_streak, as_of_date) on public.streak_counts to authenticated;
grant update (current_streak, best_streak, as_of_date) on public.streak_counts to authenticated;
grant select on public.tamper_events to authenticated;
grant select on public.sos_pings to authenticated;
-- invite_attempts, notification_outbox: no client grant at all.
grant execute on function public.tg_touch_updated_at() to authenticated, service_role;

-- ---------- policies ----------
-- profiles: own row; the active counterpart can read the display name etc. (PA-2, PA-4).
create policy profiles_select_own on public.profiles for select to authenticated using (id = (select auth.uid()));
create policy profiles_select_counterpart on public.profiles for select to authenticated
  using (ungoon_private.is_active_counterpart(id));
create policy profiles_insert_own on public.profiles for insert to authenticated with check (id = (select auth.uid()));
create policy profiles_update_own on public.profiles for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));

-- device_tokens: owner only (partners never see tokens; pushes are sent by the service role).
create policy device_tokens_own on public.device_tokens for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

-- partnerships: the requester sees all of their rows; the partner sees only ACTIVE rows (PA-5).
create policy partnerships_select_requester on public.partnerships for select to authenticated
  using (requester_id = (select auth.uid()));
create policy partnerships_select_active_partner on public.partnerships for select to authenticated
  using (partner_id = (select auth.uid()) and status = 'active');

-- invite_attempts: no policy → nobody but the definer functions / service role.

-- squads (stub): members only.
create policy squads_select_member on public.squads for select to authenticated
  using (ungoon_private.is_squad_member(id));
create policy squad_members_select_member on public.squad_members for select to authenticated
  using (ungoon_private.is_squad_member(squad_id));

-- unlock_requests: requester sees own; the ACTIVE partner sees PENDING requests addressed to them (UR-2).
-- Responses go only through public.respond_unlock_request (no UPDATE grant at all).
create policy unlock_requests_select_own on public.unlock_requests for select to authenticated
  using (requester_id = (select auth.uid()));
create policy unlock_requests_select_partner_pending on public.unlock_requests for select to authenticated
  using (partner_id = (select auth.uid()) and status = 'pending'
         and created_at >= ungoon_private.active_partnership_since(requester_id));

-- heartbeats: owner only. The partner gets the last check-in time via public.partner_overview() (PA-4).
create policy heartbeats_select_own on public.heartbeats for select to authenticated
  using (user_id = (select auth.uid()));

-- module_states + streak_counts: owner full. NO partner policy: the partner reads them only through
-- public.partner_modules() (PA-4, ST-4), which honours profiles.partner_view.
create policy module_states_own on public.module_states for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy streak_counts_own on public.streak_counts for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

-- tamper_events: owner read. NO partner policy: the partner reads them only through
-- public.partner_tamper_events() (TA-6): current pairing only, module data dropped for partner_view = 'overall'.
-- Writes only via the definer functions / watchdog.
create policy tamper_events_select_own on public.tamper_events for select to authenticated
  using (user_id = (select auth.uid()));

-- sos_pings: owner read; the partner learns of a ping by push and partner_overview().last_sos_at (SO-4).
create policy sos_pings_select_own on public.sos_pings for select to authenticated
  using (user_id = (select auth.uid()));

-- notification_outbox: no policy, no grant → definer functions and the service role only.
