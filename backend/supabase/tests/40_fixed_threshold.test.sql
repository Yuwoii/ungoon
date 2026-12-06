-- TA-3 fixed 36 h (✅ Decided 2026-12-05) + decision 3a "no silence alert before protection".
-- Migration 20261205000100_fixed_heartbeat_threshold.sql. 03 Tech Architecture §6.3, §7.3, §8.2.
-- Seed: alice (11111111) has bob (22222222) as ACTIVE partner; cleo (33333333) is unpaired.
-- Extra users (40000000-…-0000000000xx):
--   a1 = new account without a profile (creates its own)     a2 = new account, tries to set the threshold on insert
--   w0 = supporter of z1, z2, z3, n1, n2
--   z1 = paired, newest heartbeat 0 modules, 37 h old         z2 = newest heartbeat 0 modules; an OLDER device had 2
--   z3 = newest heartbeat 3 modules (37 h); an older one 0    n1 = paired 37 h ago, never sent a heartbeat
--   n2 = paired 1 h ago, never sent a heartbeat               p1 / q1 = no modules at all; p1 invites, q1 accepts
begin;
create extension if not exists pgtap with schema extensions;
select * from no_plan();

insert into auth.users (id, email, aud, role, email_confirmed_at) select id, email, 'authenticated', 'authenticated', now() from (values
  ('40000000-0000-4000-8000-0000000000a1'::uuid, 'a1@ungoon.test'),
  ('40000000-0000-4000-8000-0000000000a2'::uuid, 'a2@ungoon.test'),
  ('40000000-0000-4000-8000-0000000000b0'::uuid, 'w0@ungoon.test'),
  ('40000000-0000-4000-8000-0000000000c1'::uuid, 'z1@ungoon.test'),
  ('40000000-0000-4000-8000-0000000000c2'::uuid, 'z2@ungoon.test'),
  ('40000000-0000-4000-8000-0000000000c3'::uuid, 'z3@ungoon.test'),
  ('40000000-0000-4000-8000-0000000000d1'::uuid, 'n1@ungoon.test'),
  ('40000000-0000-4000-8000-0000000000d2'::uuid, 'n2@ungoon.test'),
  ('40000000-0000-4000-8000-0000000000e1'::uuid, 'p1@ungoon.test'),
  ('40000000-0000-4000-8000-0000000000e2'::uuid, 'q1@ungoon.test')) v(id, email);
insert into public.profiles (id, display_name) values
  ('40000000-0000-4000-8000-0000000000b0', 'W0'), ('40000000-0000-4000-8000-0000000000c1', 'Z1'),
  ('40000000-0000-4000-8000-0000000000c2', 'Z2'), ('40000000-0000-4000-8000-0000000000c3', 'Z3'),
  ('40000000-0000-4000-8000-0000000000d1', 'N1'), ('40000000-0000-4000-8000-0000000000d2', 'N2'),
  ('40000000-0000-4000-8000-0000000000e1', 'P1'), ('40000000-0000-4000-8000-0000000000e2', 'Q1');

-- ======================= schema: CHECK = 36, default 36, dormant columns =======================
select results_eq($$select column_default from information_schema.columns where table_schema = 'public' and table_name = 'profiles' and column_name = 'heartbeat_threshold_hours'$$,
  array['36'::information_schema.character_data], 'TA-3: default stays 36');
select throws_ok($$update public.profiles set heartbeat_threshold_hours = 72 where id = '33333333-3333-4333-8333-333333333333'$$, '23514', null, 'TA-3: threshold 72 fails the CHECK');
select throws_ok($$update public.profiles set heartbeat_threshold_hours = 24 where id = '33333333-3333-4333-8333-333333333333'$$, '23514', null, 'TA-3: lowering to 24 fails too (fixed, not a minimum)');
select throws_ok($$insert into public.profiles (id, display_name, heartbeat_threshold_hours) values ('40000000-0000-4000-8000-0000000000a2', 'A2', 48)$$, '23514', null, 'TA-3: insert with 48 fails the CHECK');
select results_eq($$select count(*)::int from public.profiles where heartbeat_threshold_hours <> 36 or threshold_prev_hours is not null or threshold_raised_at is not null$$,
  array[0], 'TA-3: every profile is 36 and the dormant columns are null');
select hasnt_trigger('public', 'profiles', 'profiles_threshold_guard', 'TA-3: the threshold guard trigger is gone');
select hasnt_function('ungoon_private', 'tg_profiles_threshold_guard', 'TA-3: the guard trigger function is gone');
select results_eq($$select ungoon_private.effective_threshold_hours(72::smallint, 24::smallint, now())$$, array[36::smallint], 'TA-3: effective_threshold_hours = 36 whatever the arguments');
select results_eq($$select ungoon_private.effective_threshold_hours(null, null, null)$$, array[36::smallint], 'TA-3: effective_threshold_hours = 36 for nulls');
select ok('threshold_raised' = any (enum_range(null::public.tamper_kind)::text[]), 'TA-3: tamper_kind threshold_raised stays (dormant)');

-- ======================= grants: no client privilege on the threshold =======================
select ok(not has_column_privilege('authenticated', 'public.profiles', 'heartbeat_threshold_hours', 'INSERT'), 'TA-3: authenticated cannot insert the threshold');
select ok(not has_column_privilege('authenticated', 'public.profiles', 'heartbeat_threshold_hours', 'UPDATE'), 'TA-3: authenticated cannot update the threshold');
select ok(not has_table_privilege('authenticated', 'public.profiles', 'INSERT') and not has_table_privilege('authenticated', 'public.profiles', 'UPDATE'),
  'TA-3: no table-level insert/update on profiles');
select set_eq($$select privilege_type || ':' || column_name from information_schema.column_privileges
   where grantee = 'authenticated' and table_schema = 'public' and table_name = 'profiles' and privilege_type in ('INSERT', 'UPDATE')$$,
  array['INSERT:id', 'INSERT:display_name', 'INSERT:discreet_notifications', 'INSERT:partner_view',
        'UPDATE:display_name', 'UPDATE:discreet_notifications', 'UPDATE:partner_view'],
  'TA-3: profiles insert/update grants are exactly id (insert) + display_name, discreet_notifications, partner_view');
select ok(has_table_privilege('authenticated', 'public.profiles', 'SELECT'), 'profiles: SELECT grant unchanged');

-- ======================= authenticated: threshold write → 42501, no threshold_raised =======================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select throws_ok($$update public.profiles set heartbeat_threshold_hours = 72 where id = '11111111-1111-4111-8111-111111111111'$$, '42501', null, 'TA-3: raising the threshold via PostgREST → 42501');
select throws_ok($$update public.profiles set heartbeat_threshold_hours = 36 where id = '11111111-1111-4111-8111-111111111111'$$, '42501', null, 'TA-3: even writing 36 → 42501 (no column grant)');
select throws_ok($$update public.profiles set threshold_prev_hours = null where id = '11111111-1111-4111-8111-111111111111'$$, '42501', null, 'TA-3: dormant columns are not client-writable');
reset role;
select results_eq($$select count(*)::int from public.tamper_events where kind = 'threshold_raised'$$, array[0], 'TA-3: no threshold_raised tamper event');
select results_eq($$select count(*)::int from public.notification_outbox where type = 'threshold_raised'$$, array[0], 'TA-3: no threshold_raised push queued');

-- ======================= authenticated: own profile insert + the three editable columns =======================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"40000000-0000-4000-8000-0000000000a1","role":"authenticated"}';
select lives_ok($$insert into public.profiles (id, display_name, discreet_notifications, partner_view) values ('40000000-0000-4000-8000-0000000000a1', 'A1', true, 'per_module')$$,
  'ON-5: the app can still create its own profile (id, display_name, discreet_notifications, partner_view)');
select lives_ok($$update public.profiles set display_name = 'A one', discreet_notifications = false, partner_view = 'overall' where id = '40000000-0000-4000-8000-0000000000a1'$$,
  'profiles: display_name, discreet_notifications and partner_view stay editable');
select results_eq($$select (display_name, discreet_notifications, partner_view, heartbeat_threshold_hours) from public.profiles where id = '40000000-0000-4000-8000-0000000000a1'$$,
  $$values (('A one'::text, false, 'overall'::public.partner_view, 36::smallint))$$, 'profiles: new row gets 36 from the default');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"40000000-0000-4000-8000-0000000000a2","role":"authenticated"}';
select throws_ok($$insert into public.profiles (id, display_name, heartbeat_threshold_hours) values ('40000000-0000-4000-8000-0000000000a2', 'A2', 36)$$, '42501', null,
  'TA-3: an insert that names the threshold → 42501');
reset role;

-- ======================= partner_overview shows 36 =======================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select results_eq($$select heartbeat_threshold_hours from public.partner_overview() where user_id = '11111111-1111-4111-8111-111111111111'$$, array[36::smallint], 'PA-4: partner_overview returns 36');
reset role;

-- ======================= a user with no modules can pair and be read =======================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"40000000-0000-4000-8000-0000000000e1","role":"authenticated"}';
select set_config('t.code', (select invite_code from public.create_invite()), true);
select ok(current_setting('t.code') ~ '^[A-Z2-9]{8}$', 'PA-1: user with no modules and no heartbeat can create an invite');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"40000000-0000-4000-8000-0000000000e2","role":"authenticated"}';
select results_eq($$select public.accept_invite(current_setting('t.code'))->>'ok'$$, array['true'], 'PA-2: supporter with no modules accepts');
select results_eq($$select (heartbeat_threshold_hours, last_check_in_at is null, silent) from public.partner_overview() where user_id = '40000000-0000-4000-8000-0000000000e1'$$,
  $$values ((36::smallint, true, false))$$, 'PA-4: supporter reads partner_overview: 36 h, no check-in yet, not silent');
reset role;

-- ======================= watchdog_skips_zero_module_users (decision 3a) =======================
update public.partnerships set accepted_at = now() - interval '40 days' where requester_id = '11111111-1111-4111-8111-111111111111' and status = 'active';
insert into public.partnerships (requester_id, partner_id, status, accepted_at) values
  ('40000000-0000-4000-8000-0000000000c1', '40000000-0000-4000-8000-0000000000b0', 'active', now() - interval '40 days'),
  ('40000000-0000-4000-8000-0000000000c2', '40000000-0000-4000-8000-0000000000b0', 'active', now() - interval '40 days'),
  ('40000000-0000-4000-8000-0000000000c3', '40000000-0000-4000-8000-0000000000b0', 'active', now() - interval '40 days'),
  ('40000000-0000-4000-8000-0000000000d1', '40000000-0000-4000-8000-0000000000b0', 'active', now() - interval '37 hours'),
  ('40000000-0000-4000-8000-0000000000d2', '40000000-0000-4000-8000-0000000000b0', 'active', now() - interval '1 hour');
insert into public.heartbeats (user_id, device_id, sent_at, received_at, auth_status, shields_expected_count, shields_applied_count,
                               enabled_nudge_count, enabled_commit_count, enabled_lockdown_count, app_version) values
  -- alice: protection on, silent 37 h → alert
  ('11111111-1111-4111-8111-111111111111', gen_random_uuid(), now() - interval '37 hours', now() - interval '37 hours', 'approved', 3, 3, 1, 0, 2, '0.1.0 (1)'),
  -- z1: newest (only) heartbeat 0 modules, 37 h → skipped
  ('40000000-0000-4000-8000-0000000000c1', gen_random_uuid(), now() - interval '37 hours', now() - interval '37 hours', 'approved', 0, 0, 0, 0, 0, '0.1.0 (1)'),
  -- z2: an older device had 2 modules (50 h), the newest one reports 0 (37 h) → skipped (newest wins)
  ('40000000-0000-4000-8000-0000000000c2', gen_random_uuid(), now() - interval '50 hours', now() - interval '50 hours', 'approved', 2, 2, 0, 2, 0, '0.1.0 (1)'),
  ('40000000-0000-4000-8000-0000000000c2', gen_random_uuid(), now() - interval '37 hours', now() - interval '37 hours', 'approved', 0, 0, 0, 0, 0, '0.1.0 (1)'),
  -- z3: an older device reported 0 (60 h), the newest has 3 modules (37 h) → alert
  ('40000000-0000-4000-8000-0000000000c3', gen_random_uuid(), now() - interval '60 hours', now() - interval '60 hours', 'approved', 0, 0, 0, 0, 0, '0.1.0 (1)'),
  ('40000000-0000-4000-8000-0000000000c3', gen_random_uuid(), now() - interval '37 hours', now() - interval '37 hours', 'approved', 3, 3, 3, 0, 0, '0.1.0 (1)');

reset role; set local role service_role; set local request.jwt.claims = '{"role":"service_role"}';
select results_eq($$select (public.watchdog_scan()->>'new_silence_events')::int$$, array[3], 'watchdog_skips_zero_module_users: 3 new episodes (alice, z3, n1)');
reset role;
select set_eq($$select user_id::text from public.tamper_events where kind = 'heartbeat_missing'$$,
  array['11111111-1111-4111-8111-111111111111', '40000000-0000-4000-8000-0000000000c3', '40000000-0000-4000-8000-0000000000d1'],
  'watchdog: alerted = modules on and silent 37 h (alice, z3) + paired 37 h ago and never checked in (n1)');
select results_eq($$select count(*)::int from public.tamper_events where kind = 'heartbeat_missing' and user_id in ('40000000-0000-4000-8000-0000000000c1', '40000000-0000-4000-8000-0000000000c2')$$,
  array[0], 'watchdog_skips_zero_module_users: newest heartbeat with 0 modules, 37 h old → no heartbeat_missing');
select results_eq($$select count(*)::int from public.tamper_events where kind = 'heartbeat_missing' and user_id = '40000000-0000-4000-8000-0000000000d2'$$,
  array[0], 'watchdog: paired 1 h ago without a heartbeat → not yet');
select results_eq($$select array_agg(distinct minutes) from public.notification_outbox where type = 'heartbeat_missing'$$,
  $$values (array[36::smallint])$$, 'watchdog: every silence alert carries 36 h');
select results_eq($$select count(*)::int from public.notification_outbox where type = 'heartbeat_missing' and recipient_id = '22222222-2222-4222-8222-222222222222' and subject_id = '11111111-1111-4111-8111-111111111111'$$,
  array[1], 'watchdog: alice''s partner bob is queued the alert');

-- ======================= risk note: turning modules off still notifies the partner =======================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"40000000-0000-4000-8000-0000000000c1","role":"authenticated"}';
select results_eq($$select (public.report_tamper_event('module_weakened', now(), 'gambling', 0::smallint, 'disable_module'))->>'notify'$$, array['true'],
  'TA-4: a zero-module user switching a module off still notifies the partner');
select results_eq($$select (public.report_tamper_event('weakening_started', now(), 'porn', 0::smallint, 'disable_module', p_effective_at => now() + interval '24 hours'))->>'notify'$$, array['true'],
  'TA-4/LV-11: a 24 h weakening start still notifies the partner');
reset role;
select results_eq($$select array_agg(type::text order by type::text) from public.notification_outbox where recipient_id = '40000000-0000-4000-8000-0000000000b0' and subject_id = '40000000-0000-4000-8000-0000000000c1'$$,
  $$values (array['module_weakened', 'weakening_started'])$$, 'TA-4: both weakening alerts queued for z1''s partner');

select * from finish();
rollback;
