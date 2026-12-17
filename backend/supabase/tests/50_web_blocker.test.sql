-- Build 5 / note "09 Step 7 Safari blocker" §7.3, §8, §10 (Backend row): the Safari content blocker's STATE in the
-- heartbeat and the web_blocker_off episode. Migrations 20261209000100_web_blocker_enums.sql +
-- 20261209000200_web_blocker_state.sql.
-- Seed: alice (11111111) has bob (22222222) as ACTIVE partner; cleo (33333333) is unpaired.
-- All timestamps are now() = the transaction start, like the other test files.
begin;
create extension if not exists pgtap with schema extensions;
select * from no_plan();

-- ======================= schema: enums, column, index, function shape =======================
select results_eq($$select enum_range(null::public.web_blocker_state)::text[]$$,
  $$values (array['not_set_up', 'on', 'off', 'fault'])$$, 'web_blocker_state = not_set_up, on, off, fault (exactly)');
select ok('web_blocker_off' = any (enum_range(null::public.tamper_kind)::text[]), 'tamper_kind has web_blocker_off');
select ok('web_blocker_off' = any (enum_range(null::public.notification_type)::text[]), 'notification_type has web_blocker_off');
select ok(not ('web_blocker_on' = any (enum_range(null::public.notification_type)::text[])
               or 'web_blocker_restored' = any (enum_range(null::public.notification_type)::text[])),
  'the restore has no notification type of its own (it reuses protection_restored)');
-- Compared INSIDE the query (boolean result), like the default check below: information_schema's udt_name and
-- is_nullable are COLLATE "C" (also after ::text), the expected array is not, and results_eq's row comparison then
-- raises 42P22 ("could not determine which collation to use") instead of reporting ok / not ok.
select results_eq($$select udt_schema = 'public' and udt_name = 'web_blocker_state' from information_schema.columns where table_schema = 'public' and table_name = 'heartbeats' and column_name = 'web_blocker_state'$$,
  array[true], 'heartbeats.web_blocker_state is the enum (never text)');
select results_eq($$select is_nullable = 'YES' from information_schema.columns where table_schema = 'public' and table_name = 'heartbeats' and column_name = 'web_blocker_state'$$,
  array[true], 'heartbeats.web_blocker_state is nullable (null = app version before build 5)');
select results_eq($$select column_default is null from information_schema.columns where table_schema = 'public' and table_name = 'heartbeats' and column_name = 'web_blocker_state'$$,
  array[true], 'heartbeats.web_blocker_state has no default');
select results_eq($$select count(*)::int from information_schema.columns where table_schema in ('public', 'ungoon_private') and udt_name = 'web_blocker_state'$$,
  array[1], 'D7: the state is stored in exactly one column');
select matches(pg_get_indexdef('public.tamper_events_one_open_episode'::regclass), 'UNIQUE', 'one-open-episode index is still unique');
select matches(pg_get_indexdef('public.tamper_events_one_open_episode'::regclass), 'resolved_at IS NULL', 'one-open-episode index: open episodes only');
select matches(pg_get_indexdef('public.tamper_events_one_open_episode'::regclass), 'auth_revoked.*heartbeat_missing.*web_blocker_off',
  'one-open-episode index covers auth_revoked, heartbeat_missing and web_blocker_off');
select results_eq($$select count(*)::int from pg_proc where pronamespace = 'public'::regnamespace and proname = 'record_heartbeat'$$,
  array[1], 'exactly one record_heartbeat (no second overload for /rpc/record_heartbeat to trip over)');
-- D7: the argument name contains "web", so pgTAP test 00/5 exempts it, for exactly this function signature and the
-- enum type (pinned there on its own). Second pin, kept on purpose: the name exists on record_heartbeat only and its
-- type is the enum (the regprocedure below names the full argument list).
select results_eq(
  $$select p.oid from pg_proc p
     where p.pronamespace in ('public'::regnamespace, 'ungoon_private'::regnamespace)
       and 'p_web_blocker_state' = any (coalesce(p.proargnames, '{}'))$$,
  $$select 'public.record_heartbeat(uuid,timestamptz,public.auth_status,smallint,smallint,smallint,smallint,smallint,text,public.web_blocker_state,public.device_platform)'::regprocedure::oid$$,
  'D7: p_web_blocker_state exists only on record_heartbeat, typed web_blocker_state');
select ok(has_function_privilege('authenticated', 'public.record_heartbeat(uuid,timestamptz,public.auth_status,smallint,smallint,smallint,smallint,smallint,text,public.web_blocker_state,public.device_platform)'::regprocedure, 'execute'),
  'record_heartbeat: authenticated may execute');
select ok(has_function_privilege('service_role', 'public.record_heartbeat(uuid,timestamptz,public.auth_status,smallint,smallint,smallint,smallint,smallint,text,public.web_blocker_state,public.device_platform)'::regprocedure, 'execute'),
  'record_heartbeat: service_role may execute');
select ok(not has_function_privilege('anon', 'public.record_heartbeat(uuid,timestamptz,public.auth_status,smallint,smallint,smallint,smallint,smallint,text,public.web_blocker_state,public.device_platform)'::regprocedure, 'execute'),
  'record_heartbeat: anon may not execute');
select ok((select prosecdef from pg_proc where oid = 'public.record_heartbeat(uuid,timestamptz,public.auth_status,smallint,smallint,smallint,smallint,smallint,text,public.web_blocker_state,public.device_platform)'::regprocedure),
  'record_heartbeat is still SECURITY DEFINER');
select ok(exists (select 1 from pg_proc p, unnest(p.proconfig) c
                   where p.oid = 'public.record_heartbeat(uuid,timestamptz,public.auth_status,smallint,smallint,smallint,smallint,smallint,text,public.web_blocker_state,public.device_platform)'::regprocedure
                     and c like 'search_path=%'),
  'record_heartbeat still pins search_path');
select ok(not has_table_privilege('authenticated', 'public.heartbeats', 'INSERT') and not has_table_privilege('authenticated', 'public.heartbeats', 'UPDATE'),
  'the state is written through record_heartbeat only (no client DML on heartbeats)');

-- ======================= table rules: one open episode, resolvable, nothing but the time =======================
-- bob has no tamper events in the seed; cleaned up again below.
select throws_ok($$insert into public.tamper_events (user_id, kind, detected_at, module_kind, module_slot)
  values ('22222222-2222-4222-8222-222222222222', 'web_blocker_off', now(), 'porn', 0)$$, '23514', null, 'D7: web_blocker_off carries no module');
select throws_ok($$insert into public.tamper_events (user_id, kind, detected_at, mismatch_count)
  values ('22222222-2222-4222-8222-222222222222', 'web_blocker_off', now(), 3)$$, '23514', null, 'web_blocker_off carries no count');
select throws_ok($$insert into public.tamper_events (user_id, kind, detected_at, effective_at)
  values ('22222222-2222-4222-8222-222222222222', 'web_blocker_off', now(), now() + interval '1 hour')$$, '23514', null, 'web_blocker_off carries no effective_at');
select lives_ok($$insert into public.tamper_events (user_id, kind, detected_at)
  values ('22222222-2222-4222-8222-222222222222', 'web_blocker_off', now())$$, 'open web_blocker_off episode');
select throws_ok($$insert into public.tamper_events (user_id, kind, detected_at)
  values ('22222222-2222-4222-8222-222222222222', 'web_blocker_off', now())$$, '23505', null, 'one open web_blocker_off episode per user');
select lives_ok($$insert into public.tamper_events (user_id, kind, detected_at)
  values ('22222222-2222-4222-8222-222222222222', 'auth_revoked', now()), ('22222222-2222-4222-8222-222222222222', 'heartbeat_missing', now())$$,
  'the three episode kinds can be open side by side');
select throws_ok($$insert into public.tamper_events (user_id, kind, detected_at)
  values ('22222222-2222-4222-8222-222222222222', 'auth_revoked', now())$$, '23505', null, 'TA-1: still one open auth_revoked per user (index recreated)');
select throws_ok($$insert into public.tamper_events (user_id, kind, detected_at)
  values ('22222222-2222-4222-8222-222222222222', 'heartbeat_missing', now())$$, '23505', null, 'TA-3: still one open heartbeat_missing per user (index recreated)');
select throws_ok($$update public.tamper_events set resolved_at = detected_at - interval '1 second'
  where user_id = '22222222-2222-4222-8222-222222222222' and kind = 'web_blocker_off'$$, '23514', null, 'an episode cannot end before it started');
select lives_ok($$update public.tamper_events set resolved_at = now()
  where user_id = '22222222-2222-4222-8222-222222222222' and kind = 'web_blocker_off'$$, 'web_blocker_off is an episode: it can be resolved');
select lives_ok($$insert into public.tamper_events (user_id, kind, detected_at)
  values ('22222222-2222-4222-8222-222222222222', 'web_blocker_off', now())$$, 'a new episode can open once the old one is resolved');
select throws_ok($$insert into public.tamper_events (user_id, kind, detected_at, mismatch_count, resolved_at)
  values ('22222222-2222-4222-8222-222222222222', 'selfcheck_mismatch', now(), 1, now())$$, '23514', null, 'still only episodes can be resolved');
delete from public.tamper_events where user_id = '22222222-2222-4222-8222-222222222222';

-- ======================= heartbeat: not sent / not_set_up / fault / on without an episode → nothing =======================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)')->'notifications'$$,
  array['[]'::jsonb], 'app version before build 5 (9 arguments, no state) → still works, nothing to notify');
reset role;
select results_eq($$select web_blocker_state is null from public.heartbeats where user_id = '11111111-1111-4111-8111-111111111111'$$, array[true], 'no state sent → null stored');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)', 'not_set_up')->'notifications'$$,
  array['[]'::jsonb], 'not_set_up → nothing');
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)', 'fault')->'notifications'$$,
  array['[]'::jsonb], 'fault → nothing (owner rule: a fault is never a partner alert)');
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)', 'on')->'notifications'$$,
  array['[]'::jsonb], 'on with no open episode → nothing');
select throws_ok($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)', 'paused')$$,
  '22P02', null, 'D7: the state is an enum — any other word is rejected');
reset role;
select results_eq($$select count(*)::int from public.tamper_events where kind = 'web_blocker_off'$$, array[0], 'no web_blocker_off episode so far');
select results_eq($$select count(*)::int from public.notification_outbox where type = 'web_blocker_off'$$, array[0], 'no web_blocker_off push so far');
select results_eq($$select web_blocker_state::text from public.heartbeats where user_id = '11111111-1111-4111-8111-111111111111'$$, array['on'], 'the last state is stored (one row per device, overwritten)');
select results_eq($$select count(*)::int from public.heartbeats where user_id = '11111111-1111-4111-8111-111111111111'$$, array[1], 'TA-2: still one row per device');

-- ======================= heartbeat: off → ONE episode + partner alert =======================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)', 'off')->'notifications'->0->>'type'$$,
  array['web_blocker_off'], 'off → opens web_blocker_off');
select results_eq($$select jsonb_array_length(public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)', 'off')->'notifications')$$,
  array[0], 'still off → no second episode, no second alert');
select results_eq($$select jsonb_array_length(public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)', 'fault')->'notifications')$$,
  array[0], 'fault while the episode is open → nothing (a fault is not a restore)');
select results_eq($$select jsonb_array_length(public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)')->'notifications')$$,
  array[0], 'no state (older app version) while the episode is open → nothing');
reset role;
select results_eq($$select count(*)::int from public.tamper_events where kind = 'web_blocker_off' and user_id = '11111111-1111-4111-8111-111111111111' and resolved_at is null$$,
  array[1], 'exactly one open web_blocker_off episode');
select results_eq($$select count(*)::int from public.tamper_events where kind = 'web_blocker_off' and user_id = '11111111-1111-4111-8111-111111111111'
   and (module_kind is not null or module_slot is not null or weaken_change is not null or level_from is not null or level_to is not null
        or effective_at is not null or hours_from is not null or hours_to is not null or mismatch_count is not null)$$,
  array[0], 'D7: the episode row holds the kind and times only');
select results_eq($$select count(*)::int from public.notification_outbox where type = 'web_blocker_off' and recipient_id = '22222222-2222-4222-8222-222222222222' and subject_id = '11111111-1111-4111-8111-111111111111'$$,
  array[1], 'the partner is queued exactly one web_blocker_off alert');
select results_eq($$select count(*)::int from public.notification_outbox where type = 'web_blocker_off'
   and (module_kind is not null or weaken_change is not null or level_from is not null or level_to is not null or minutes is not null
        or hours_from is not null or hours_to is not null or request_id is not null)$$,
  array[0], 'D7: the alert row holds who, the type and the event id only');
select results_eq($$select count(*)::int from public.notification_outbox where type = 'protection_restored'$$, array[0], 'no restore yet');
select set_config('t.wb', (select id::text from public.tamper_events where kind = 'web_blocker_off' and user_id = '11111111-1111-4111-8111-111111111111' and resolved_at is null), true);

-- the device's own report while the heartbeat-derived episode is open → the same episode, no second alert
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select (public.report_tamper_event('web_blocker_off', now()))->>'notify'$$, array['false'], 'device report while one is open → notify false');
select results_eq($$select (public.report_tamper_event('web_blocker_off', now()))->>'event_id'$$, array[current_setting('t.wb')], 'device report while one is open → returns the open episode');

-- ======================= heartbeat: on → resolve + protection_restored =======================
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)', 'on')->'notifications'->0->>'type'$$,
  array['protection_restored'], 'on → the episode ends and the restore is announced (also before the alert went out)');
select results_eq($$select jsonb_array_length(public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)', 'on')->'notifications')$$,
  array[0], 'still on → no second restore');
reset role;
select results_eq($$select array_agg(type::text order by id) from public.notification_outbox where event_id = current_setting('t.wb')::uuid$$,
  $$values (array['web_blocker_off', 'protection_restored'])$$, 'switch-off + restore queue BOTH partner alerts, in order');
select results_eq($$select count(*)::int from public.tamper_events where id = current_setting('t.wb')::uuid and resolved_at is not null$$, array[1], 'the episode is resolved');
select results_eq($$select count(*)::int from public.tamper_events where kind = 'web_blocker_off' and resolved_at is null$$, array[0], 'no open episode left');

-- ======================= report_tamper_event accepts the kind (device-reported path) =======================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select throws_ok($$select public.report_tamper_event('web_blocker_off', now(), 'porn', 0::smallint)$$, 'P0001', 'UG_INVALID_EVENT', 'D7: a device report with a module is refused');
select throws_ok($$select public.report_tamper_event('web_blocker_off', now(), p_mismatch_count => 2::smallint)$$, 'P0001', 'UG_INVALID_EVENT', 'a device report with a count is refused');
select throws_ok($$select public.report_tamper_event('web_blocker_off', now() - interval '40 days')$$, 'P0001', 'UG_BAD_TIMESTAMP', 'queued reports up to 30 days only');
select results_eq($$select (public.report_tamper_event('web_blocker_off', now()))->>'notify'$$, array['true'], 'device report → new episode, partner notified');
select results_eq($$select jsonb_array_length(public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)', 'off')->'notifications')$$,
  array[0], 'a heartbeat reporting off after the device report → no second episode');
reset role;
select results_eq($$select count(*)::int from public.tamper_events where kind = 'web_blocker_off' and user_id = '11111111-1111-4111-8111-111111111111' and resolved_at is null$$,
  array[1], 'device report + heartbeat share the one open episode');
select results_eq($$select count(*)::int from public.notification_outbox where type = 'web_blocker_off' and recipient_id = '22222222-2222-4222-8222-222222222222'$$,
  array[2], 'two episodes so far → two alerts, never more');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)', 'on')->'notifications'->0->>'type'$$,
  array['protection_restored'], 'on resolves a device-reported episode too');

-- ======================= both episode kinds from one heartbeat (auth + Safari blocker are independent) =======================
select results_eq($$select array_agg(n->>'type' order by n->>'type') from jsonb_array_elements(public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'denied', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)', 'off')->'notifications') n$$,
  $$values (array['auth_revoked', 'web_blocker_off'])$$, 'denied + off in one heartbeat → both episodes open');
select results_eq($$select array_agg(n->>'type' order by n->>'type') from jsonb_array_elements(public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)', 'off')->'notifications') n$$,
  $$values (array['protection_restored'])$$, 'approved + still off → only the authorisation episode ends');
reset role;
select results_eq($$select array_agg(kind::text order by kind::text) from public.tamper_events where user_id = '11111111-1111-4111-8111-111111111111' and resolved_at is null$$,
  $$values (array['web_blocker_off'])$$, 'the web_blocker_off episode stays open until the state is on');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)', 'on')->'notifications'->0->>'type'$$,
  array['protection_restored'], 'on → the last episode ends');

-- ======================= TA-6: what the partner reads =======================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select results_eq($$select count(*)::int from public.partner_tamper_events('11111111-1111-4111-8111-111111111111') where kind = 'web_blocker_off'$$,
  array[3], 'TA-6: the partner sees the three web_blocker_off episodes');
select results_eq($$select count(*)::int from public.partner_tamper_events('11111111-1111-4111-8111-111111111111') where kind = 'web_blocker_off'
   and (resolved_at is null or module_kind is not null or module_slot is not null or weaken_change is not null or level_from is not null or level_to is not null)$$,
  array[0], 'TA-6 / D7: as kind + times only, all resolved');
select results_eq($$select count(*)::int from public.heartbeats$$, array[0], 'the partner cannot read the heartbeat row (state included)');
reset role;

-- ======================= B1 (decision 2026-12-09): not_set_up resolves an open episode SILENTLY =======================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)', 'off')->'notifications'->0->>'type'$$,
  array['web_blocker_off'], 'off → a new episode (for the not_set_up case)');
select set_config('t.wb2', (select id::text from public.tamper_events where kind = 'web_blocker_off' and user_id = '11111111-1111-4111-8111-111111111111' and resolved_at is null), true);
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)', 'not_set_up')->'notifications'$$,
  array['[]'::jsonb], 'not_set_up while the episode is open → nothing to notify');
reset role;
select results_eq($$select count(*)::int from public.tamper_events where kind = 'web_blocker_off' and user_id = '11111111-1111-4111-8111-111111111111' and resolved_at is null$$,
  array[0], 'not_set_up resolved the episode');
select results_eq($$select array_agg(type::text order by id) from public.notification_outbox where event_id = current_setting('t.wb2')::uuid$$,
  $$values (array['web_blocker_off'])$$, 'not_set_up queued no protection_restored (the switch-off alert stays queued)');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)', 'not_set_up')->'notifications'$$,
  array['[]'::jsonb], 'not_set_up without an open episode → nothing');
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)', 'fault')->'notifications'$$,
  array['[]'::jsonb], 'fault without an open episode → nothing');

-- ======================= B2: several devices, the episode per user, the state per device =======================
-- Device A ('aaaa…') and device B ('bbbb…') of alice. Each has ONE heartbeat row (PK user_id, device_id).
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)', 'off')->'notifications'->0->>'type'$$,
  array['web_blocker_off'], 'device A off → episode opens');
select results_eq($$select public.record_heartbeat('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)', 'on')->'notifications'$$,
  array['[]'::jsonb], 'device B on while A is still off → nothing (no restore)');
reset role;
select results_eq($$select count(*)::int from public.tamper_events where kind = 'web_blocker_off' and user_id = '11111111-1111-4111-8111-111111111111' and resolved_at is null$$,
  array[1], 'device B on does not close the episode while A is off');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select public.record_heartbeat('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)', 'not_set_up')->'notifications'$$,
  array['[]'::jsonb], 'device B not_set_up while A is still off → nothing');
reset role;
select results_eq($$select count(*)::int from public.tamper_events where kind = 'web_blocker_off' and user_id = '11111111-1111-4111-8111-111111111111' and resolved_at is null$$,
  array[1], 'device B not_set_up does not close the episode while A is off');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select public.record_heartbeat('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)', 'off')->'notifications'$$,
  array['[]'::jsonb], 'device B off too → same episode, no second alert');
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)', 'on')->'notifications'$$,
  array['[]'::jsonb], 'device A on while B is off → still open, nothing');
reset role;
select results_eq($$select count(*)::int from public.tamper_events where kind = 'web_blocker_off' and user_id = '11111111-1111-4111-8111-111111111111' and resolved_at is null$$,
  array[1], 'A on does not close the episode while B is off');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select public.record_heartbeat('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)', 'on')->'notifications'->0->>'type'$$,
  array['protection_restored'], 'device B on, no device off any more → resolved + protection_restored');
reset role;
select results_eq($$select count(*)::int from public.tamper_events where kind = 'web_blocker_off' and user_id = '11111111-1111-4111-8111-111111111111' and resolved_at is null$$,
  array[0], 'no open episode once every device is on');
select results_eq($$select count(*)::int from public.heartbeats where user_id = '11111111-1111-4111-8111-111111111111'$$,
  array[2], 'TA-2: one row per device (two devices)');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
-- A device that is off, then not_set_up on the OTHER device: the episode stays; not_set_up on the off device itself
-- (it no longer wants the list) closes it silently once no other device is off.
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)', 'off')->'notifications'->0->>'type'$$,
  array['web_blocker_off'], 'device A off again → new episode');
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)', 'not_set_up')->'notifications'$$,
  array['[]'::jsonb], 'device A not_set_up (B is on) → closed silently');
reset role;
select results_eq($$select count(*)::int from public.tamper_events where kind = 'web_blocker_off' and user_id = '11111111-1111-4111-8111-111111111111' and resolved_at is null$$,
  array[0], 'closed by A''s own not_set_up');
delete from public.heartbeats where user_id = '11111111-1111-4111-8111-111111111111' and device_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

-- ======================= no partner: the episode is kept, nothing is queued =======================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select results_eq($$select public.record_heartbeat('cccccccc-cccc-4ccc-8ccc-cccccccccccc'::uuid, now(), 'approved', 1::smallint, 1::smallint, 1::smallint, 0::smallint, 0::smallint, '0.1.0 (1)', 'off')->'notifications'->0->>'type'$$,
  array['web_blocker_off'], 'unpaired user: off still opens the episode (same as auth_revoked)');
reset role;
select results_eq($$select count(*)::int from public.notification_outbox where subject_id = '33333333-3333-4333-8333-333333333333'$$, array[0], 'unpaired user: nothing queued');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select results_eq($$select jsonb_array_length(public.record_heartbeat('cccccccc-cccc-4ccc-8ccc-cccccccccccc'::uuid, now(), 'approved', 1::smallint, 1::smallint, 1::smallint, 0::smallint, 0::smallint, '0.1.0 (1)', 'on')->'notifications')$$,
  array[0], 'unpaired user: on resolves it without a restore push (nobody was told)');
reset role;
select results_eq($$select count(*)::int from public.tamper_events where user_id = '33333333-3333-4333-8333-333333333333' and kind = 'web_blocker_off' and resolved_at is not null$$,
  array[1], 'unpaired user: the episode is resolved');

-- ======================= watchdog: runs with the recreated index; retention keeps an OPEN episode =======================
update public.tamper_events set received_at = now() - interval '91 days', detected_at = now() - interval '92 days'
 where user_id = '33333333-3333-4333-8333-333333333333' and kind = 'web_blocker_off';
insert into public.tamper_events (user_id, kind, detected_at, received_at)
values ('33333333-3333-4333-8333-333333333333', 'web_blocker_off', now() - interval '91 days', now() - interval '91 days');
reset role; set local role service_role; set local request.jwt.claims = '{"role":"service_role"}';
select ok((public.watchdog_scan()->>'pruned')::int >= 1, 'watchdog_scan runs and prunes');
reset role;
select results_eq($$select count(*)::int from public.tamper_events where user_id = '33333333-3333-4333-8333-333333333333' and kind = 'web_blocker_off' and resolved_at is not null$$,
  array[0], 'retention: a resolved web_blocker_off episode older than 90 days is deleted');
select results_eq($$select count(*)::int from public.tamper_events where user_id = '33333333-3333-4333-8333-333333333333' and kind = 'web_blocker_off' and resolved_at is null$$,
  array[1], 'retention: an OPEN web_blocker_off episode is kept (like an open auth_revoked one)');

select * from finish();
rollback;
