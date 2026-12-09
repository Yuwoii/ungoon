-- Build 5 / Step 7 Safari content blocker (note 09 §7.2, §7.3, §8). Migrations 20261209000100 + 20261209000200.
-- Enum + column + one-open-episode + heartbeat-derived episode and restore + report_tamper_event + retention.
-- Seed: alice (11111111) has bob (22222222) as ACTIVE partner; cleo (33333333) is unpaired.
begin;
create extension if not exists pgtap with schema extensions;
select * from no_plan();

-- ======================= schema =======================
select enum_has_labels('public', 'web_blocker_state', array['not_set_up', 'on', 'off', 'fault'],
  'Step 7: web_blocker_state = not_set_up, on, off, fault (same values as UngoonCore SafariBlockerState)');
select ok('web_blocker_off' = any (enum_range(null::public.tamper_kind)::text[]), 'Step 7: tamper_kind has web_blocker_off');
select ok('web_blocker_off' = any (enum_range(null::public.notification_type)::text[]), 'Step 7: notification_type has web_blocker_off');
select col_type_is('public', 'heartbeats', 'web_blocker_state', 'web_blocker_state', 'heartbeats.web_blocker_state is the enum');
select col_is_null('public', 'heartbeats', 'web_blocker_state', 'heartbeats.web_blocker_state is nullable (old app versions)');
select col_hasnt_default('public', 'heartbeats', 'web_blocker_state', 'heartbeats.web_blocker_state has no default');
select ok((select indexdef from pg_indexes where schemaname = 'public' and indexname = 'tamper_events_one_open_episode')
          ~ 'web_blocker_off', 'Step 7: one-open-episode index covers web_blocker_off');
select results_eq($$select count(*)::int from pg_proc where proname = 'record_heartbeat' and pronamespace = 'public'::regnamespace$$,
  array[1], 'record_heartbeat has exactly one signature (old 9-arg overload dropped)');
select ok(has_function_privilege('authenticated',
  'public.record_heartbeat(uuid,timestamptz,auth_status,smallint,smallint,smallint,smallint,smallint,text,web_blocker_state)', 'execute'),
  'authenticated may call the new record_heartbeat');
select ok(not has_function_privilege('anon',
  'public.record_heartbeat(uuid,timestamptz,auth_status,smallint,smallint,smallint,smallint,smallint,text,web_blocker_state)', 'execute'),
  'anon may not call record_heartbeat');
select ok(not has_column_privilege('authenticated', 'public.heartbeats', 'web_blocker_state', 'UPDATE')
          and not has_column_privilege('authenticated', 'public.heartbeats', 'web_blocker_state', 'INSERT'),
  'authenticated cannot write web_blocker_state directly');

-- ======================= heartbeat-derived rule (alice) =======================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '1.1.0 (5)')->'notifications'$$,
  array['[]'::jsonb], 'old client (no state argument) still works, nothing to notify');
select results_eq($$select web_blocker_state::text from public.heartbeats where user_id = '11111111-1111-4111-8111-111111111111'$$,
  array[null::text], 'no state sent → stored as null');
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '1.1.0 (5)', 'not_set_up')->'notifications'$$,
  array['[]'::jsonb], 'not_set_up → nothing (never set up, partner not told)');
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '1.1.0 (5)', 'on')->'notifications'$$,
  array['[]'::jsonb], 'on without an open episode → nothing');
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '1.1.0 (5)', 'fault')->'notifications'$$,
  array['[]'::jsonb], 'fault → nothing (user only, owner rule: fault never alerts the partner)');
reset role;
select results_eq($$select count(*)::int from public.tamper_events where user_id = '11111111-1111-4111-8111-111111111111' and kind = 'web_blocker_off'$$,
  array[0], 'fault / not_set_up / on / null opened no episode');
select results_eq($$select count(*)::int from public.notification_outbox where subject_id = '11111111-1111-4111-8111-111111111111'$$,
  array[0], 'fault / not_set_up / on / null queued no push');
select results_eq($$select web_blocker_state::text from public.heartbeats where user_id = '11111111-1111-4111-8111-111111111111'$$,
  array['fault'], 'the latest state is stored (one row per device, overwritten)');

set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '1.1.0 (5)', 'off')->'notifications'->0->>'type'$$,
  array['web_blocker_off'], 'off → web_blocker_off episode opened and announced');
select results_eq($$select jsonb_array_length(public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '1.1.0 (5)', 'off')->'notifications')$$,
  array[0], 'still off → no second alert (one open episode)');
reset role;
select results_eq($$select count(*)::int from public.tamper_events where user_id = '11111111-1111-4111-8111-111111111111' and kind = 'web_blocker_off' and resolved_at is null$$,
  array[1], 'exactly one open web_blocker_off episode');
select results_eq($$select count(*)::int from public.tamper_events where user_id = '11111111-1111-4111-8111-111111111111' and kind = 'web_blocker_off'
                     and module_kind is null and module_slot is null and weaken_change is null and level_from is null and level_to is null and mismatch_count is null$$,
  array[1], 'the episode carries no module, change, level or count');
select results_eq($$select type::text || ':' || recipient_id::text from public.notification_outbox where subject_id = '11111111-1111-4111-8111-111111111111'$$,
  array['web_blocker_off:22222222-2222-4222-8222-222222222222'], 'one web_blocker_off push queued for bob, the active partner');
select results_eq($$select count(*)::int from public.notification_outbox where subject_id = '11111111-1111-4111-8111-111111111111'
                     and (module_kind is not null or weaken_change is not null or level_from is not null or level_to is not null or minutes is not null)$$,
  array[0], 'the queued push carries name + time only (no module, change, level, number)');
select throws_ok($$insert into public.tamper_events (user_id, kind, detected_at) values ('11111111-1111-4111-8111-111111111111', 'web_blocker_off', now())$$,
  '23505', null, 'a second OPEN web_blocker_off episode is rejected by the unique index');

-- device report while the episode is open: same event, no push
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select (public.report_tamper_event('web_blocker_off', now()))->>'notify'$$,
  array['false'], 'report_tamper_event(web_blocker_off) while open → notify false');
select results_eq($$select (public.report_tamper_event('web_blocker_off', now()))->>'event_id'$$,
  $$select id::text from public.tamper_events where kind = 'web_blocker_off' and resolved_at is null$$,
  'report_tamper_event(web_blocker_off) while open → returns the open event');
select results_eq($$select jsonb_array_length(public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '1.1.0 (5)', 'fault')->'notifications')$$,
  array[0], 'fault while switched off → nothing, the episode stays open');
select results_eq($$select count(*)::int from public.tamper_events where kind = 'web_blocker_off' and resolved_at is null$$,
  array[1], 'fault does not resolve the episode');

-- back on → resolve + protection_restored
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '1.1.0 (5)', 'on')->'notifications'->0->>'type'$$,
  array['protection_restored'], 'on after off → protection_restored (reused, quiet "restored")');
select results_eq($$select jsonb_array_length(public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '1.1.0 (5)', 'on')->'notifications')$$,
  array[0], 'still on → nothing');
reset role;
select results_eq($$select count(*)::int from public.tamper_events where user_id = '11111111-1111-4111-8111-111111111111' and kind = 'web_blocker_off' and resolved_at is not null and resolved_at >= detected_at$$,
  array[1], 'the episode is resolved');
select results_eq($$select type::text from public.notification_outbox where subject_id = '11111111-1111-4111-8111-111111111111' order by id$$,
  array['web_blocker_off', 'protection_restored'], 'bob gets web_blocker_off then protection_restored');

-- device-reported off (the app's own report, at once) → new episode, partner told; the heartbeat 'on' restores it
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select (public.report_tamper_event('web_blocker_off', now()))->>'notify'$$,
  array['true'], 'report_tamper_event accepts web_blocker_off and alerts the partner');
select throws_ok($$select public.report_tamper_event('web_blocker_off', now(), 'porn', 0::smallint)$$,
  'P0001', 'UG_INVALID_EVENT', 'web_blocker_off carries no module');
select throws_ok($$select public.report_tamper_event('web_blocker_off', now(), null, null, 'web_filter_off')$$,
  'P0001', 'UG_INVALID_EVENT', 'web_blocker_off carries no weaken_change');
select throws_ok($$select public.report_tamper_event('web_blocker_off', now(), null, null, null, null, null, null, 3::smallint)$$,
  'P0001', 'UG_INVALID_EVENT', 'web_blocker_off carries no mismatch_count');
select results_eq($$select jsonb_array_length(public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '1.1.0 (5)', 'off')->'notifications')$$,
  array[0], 'heartbeat off after the device report → no duplicate alert');
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '1.1.0 (5)', 'on')->'notifications'->0->>'type'$$,
  array['protection_restored'], 'heartbeat on resolves a device-reported episode too');

-- both kinds of episode at once: auth revoked AND Safari switch off in one heartbeat
select results_eq($$select (select jsonb_agg(x->>'type' order by x->>'type') from jsonb_array_elements(public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'denied', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '1.1.0 (5)', 'off')->'notifications') x)$$,
  array['["auth_revoked", "web_blocker_off"]'::jsonb], 'denied + off → auth_revoked and web_blocker_off, independent episodes');
select results_eq($$select (select jsonb_agg(x->>'type' order by x->>'type') from jsonb_array_elements(public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '1.1.0 (5)', 'on')->'notifications') x)$$,
  array['["protection_restored", "protection_restored"]'::jsonb], 'approved + on → both episodes restored');

-- blocker removed (not_set_up) while switched off → the episode is resolved SILENTLY (no push, no
-- protection_restored; the removal reaches the partner via the weakening gate). fault keeps it open.
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '1.1.0 (5)', 'off')->'notifications'->0->>'type'$$,
  array['web_blocker_off'], 'off again → a new web_blocker_off episode, partner told');
reset role;
create temp table wb_ep on commit drop as
  select id from public.tamper_events
   where user_id = '11111111-1111-4111-8111-111111111111' and kind = 'web_blocker_off' and resolved_at is null;
select results_eq($$select count(*)::int from wb_ep$$, array[1], 'one open episode to follow');
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '1.1.0 (5)', 'fault')->'notifications'$$,
  array['[]'::jsonb], 'fault after off → nothing');
reset role;
select results_eq($$select count(*)::int from public.tamper_events t join wb_ep using (id) where t.resolved_at is null$$,
  array[1], 'fault keeps the off episode open');
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '1.1.0 (5)', 'not_set_up')->'notifications'$$,
  array['[]'::jsonb], 'not_set_up after off → no notification in the response');
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '1.1.0 (5)', 'not_set_up')->'notifications'$$,
  array['[]'::jsonb], 'not_set_up again → still nothing');
reset role;
select results_eq($$select count(*)::int from public.tamper_events t join wb_ep using (id) where t.resolved_at is not null and t.resolved_at >= t.detected_at$$,
  array[1], 'not_set_up resolves the open web_blocker_off episode');
select results_eq($$select count(*)::int from public.tamper_events where user_id = '11111111-1111-4111-8111-111111111111' and kind = 'web_blocker_off' and resolved_at is null$$,
  array[0], 'no web_blocker_off episode left open');
select results_eq($$select o.type::text from public.notification_outbox o join wb_ep e on e.id = o.event_id$$,
  array['web_blocker_off'], 'only the original off alert is queued for this episode: no protection_restored, no new push');
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '1.1.0 (5)', 'on')->'notifications'$$,
  array['[]'::jsonb], 'on after a silently resolved episode → nothing to restore');

-- Review M3: two devices. The episode is per user, the state per device: device B's 'on' / 'not_set_up' must not
-- close an episode while device A is still 'off' (else A re-alerts every cycle). A = aaaaaaaa, B = dddddddd.
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select public.record_heartbeat('dddddddd-dddd-4ddd-8ddd-dddddddddddd'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '1.1.0 (5)', 'on')->'notifications'$$,
  array['[]'::jsonb], 'M3: device B on, no open episode → nothing');
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '1.1.0 (5)', 'off')->'notifications'->0->>'type'$$,
  array['web_blocker_off'], 'M3: device A off → episode opened, partner told once');
reset role;
create temp table md_ep on commit drop as
  select id from public.tamper_events
   where user_id = '11111111-1111-4111-8111-111111111111' and kind = 'web_blocker_off' and resolved_at is null;
select results_eq($$select count(*)::int from md_ep$$, array[1], 'M3: one open episode to follow');
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select public.record_heartbeat('dddddddd-dddd-4ddd-8ddd-dddddddddddd'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '1.1.0 (5)', 'on')->'notifications'$$,
  array['[]'::jsonb], 'M3: device B on while A is off → nothing, no protection_restored');
select results_eq($$select public.record_heartbeat('dddddddd-dddd-4ddd-8ddd-dddddddddddd'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '1.1.0 (5)', 'not_set_up')->'notifications'$$,
  array['[]'::jsonb], 'M3: device B not_set_up while A is off → nothing');
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '1.1.0 (5)', 'off')->'notifications'$$,
  array['[]'::jsonb], 'M3: device A off again → no duplicate alert (episode was not closed by B)');
select results_eq($$select public.record_heartbeat('dddddddd-dddd-4ddd-8ddd-dddddddddddd'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '1.1.0 (5)', 'on')->'notifications'$$,
  array['[]'::jsonb], 'M3: device B on again while A is off → still nothing');
reset role;
select results_eq($$select count(*)::int from public.tamper_events t join md_ep using (id) where t.resolved_at is null$$,
  array[1], 'M3: B on / not_set_up did not resolve the episode while A is off');
select results_eq($$select o.type::text from public.notification_outbox o join md_ep e on e.id = o.event_id order by o.id$$,
  array['web_blocker_off'], 'M3: exactly one alert queued so far (no flapping)');
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '1.1.0 (5)', 'on')->'notifications'->0->>'type'$$,
  array['protection_restored'], 'M3: device A on (B on) → episode resolved with protection_restored');
select results_eq($$select public.record_heartbeat('dddddddd-dddd-4ddd-8ddd-dddddddddddd'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '1.1.0 (5)', 'on')->'notifications'$$,
  array['[]'::jsonb], 'M3: device B on after the restore → nothing');
reset role;
select results_eq($$select count(*)::int from public.tamper_events t join md_ep using (id) where t.resolved_at is null$$,
  array[0], 'M3: the episode is resolved once A is on');
select results_eq($$select o.type::text from public.notification_outbox o join md_ep e on e.id = o.event_id order by o.id$$,
  array['web_blocker_off', 'protection_restored'], 'M3: one web_blocker_off then one protection_restored, no duplicates');

-- M3, silent path: both devices off, A comes back on (B still off) → stays open; B not_set_up → silent resolve.
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '1.1.0 (5)', 'off')->'notifications'->0->>'type'$$,
  array['web_blocker_off'], 'M3: A off → new episode, partner told');
select results_eq($$select public.record_heartbeat('dddddddd-dddd-4ddd-8ddd-dddddddddddd'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '1.1.0 (5)', 'off')->'notifications'$$,
  array['[]'::jsonb], 'M3: B off too → no second alert');
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '1.1.0 (5)', 'on')->'notifications'$$,
  array['[]'::jsonb], 'M3: A on while B is off → nothing, episode stays open');
reset role;
create temp table md_ep2 on commit drop as
  select id from public.tamper_events
   where user_id = '11111111-1111-4111-8111-111111111111' and kind = 'web_blocker_off' and resolved_at is null;
select results_eq($$select count(*)::int from public.tamper_events t join md_ep2 using (id) where t.resolved_at is null$$,
  array[1], 'M3: A on did not resolve while B is off');
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select public.record_heartbeat('dddddddd-dddd-4ddd-8ddd-dddddddddddd'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '1.1.0 (5)', 'not_set_up')->'notifications'$$,
  array['[]'::jsonb], 'M3: B not_set_up (A on) → silent resolve, no notification');
reset role;
select results_eq($$select count(*)::int from public.tamper_events t join md_ep2 using (id) where t.resolved_at is null$$,
  array[0], 'M3: B not_set_up resolved the episode once no device is off');
select results_eq($$select o.type::text from public.notification_outbox o join md_ep2 e on e.id = o.event_id order by o.id$$,
  array['web_blocker_off'], 'M3: silent path queued only the one off alert (no protection_restored)');

-- the partner sees the kind (no site, no list) through partner_tamper_events; the user's own view too
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select ok((select count(*) from public.partner_tamper_events('11111111-1111-4111-8111-111111111111') where kind = 'web_blocker_off') >= 1,
  'bob sees web_blocker_off events via partner_tamper_events');
select results_eq($$select public.record_heartbeat('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'::uuid, now(), 'approved', 0::smallint, 0::smallint, 0::smallint, 0::smallint, 0::smallint, '1.1.0 (5)', 'on')->'notifications'$$,
  array['[]'::jsonb], 'bob''s own on heartbeat does not touch alice''s episodes');

-- unpaired user: the episode is recorded, nobody is pushed
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select lives_ok($$select public.record_heartbeat('cccccccc-cccc-4ccc-8ccc-cccccccccccc'::uuid, now(), 'approved', 0::smallint, 0::smallint, 0::smallint, 0::smallint, 0::smallint, '1.1.0 (5)', 'off')$$,
  'cleo (unpaired): off is accepted');
reset role;
select results_eq($$select count(*)::int from public.notification_outbox where subject_id = '33333333-3333-4333-8333-333333333333'$$,
  array[0], 'cleo (unpaired): no push queued');
select results_eq($$select count(*)::int from public.tamper_events where user_id = '33333333-3333-4333-8333-333333333333' and kind = 'web_blocker_off' and resolved_at is null$$,
  array[1], 'cleo (unpaired): one open episode');

-- retention: an OPEN web_blocker_off episode survives the 90-day prune (like auth_revoked); a resolved one does not
update public.tamper_events set detected_at = now() - interval '100 days', received_at = now() - interval '100 days'
 where user_id = '33333333-3333-4333-8333-333333333333' and kind = 'web_blocker_off';
update public.tamper_events set detected_at = now() - interval '100 days', received_at = now() - interval '100 days',
       resolved_at = now() - interval '99 days'
 where user_id = '11111111-1111-4111-8111-111111111111' and kind = 'web_blocker_off';
set local role service_role; set local request.jwt.claims = '{"role":"service_role"}';
select lives_ok($$select public.watchdog_scan()$$, 'watchdog_scan runs');
reset role;
select results_eq($$select count(*)::int from public.tamper_events where user_id = '33333333-3333-4333-8333-333333333333' and kind = 'web_blocker_off'$$,
  array[1], 'retention: an open web_blocker_off episode is kept after 90 days');
select results_eq($$select count(*)::int from public.tamper_events where user_id = '11111111-1111-4111-8111-111111111111' and kind = 'web_blocker_off'$$,
  array[0], 'retention: resolved web_blocker_off episodes older than 90 days are pruned');

select * from finish();
rollback;
