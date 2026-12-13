-- Build 8 (migration 20261212000100):
--   publish_module_states (PA-4, ST-4): replace-the-set upsert, D7 key allowlist, caller only, partner reads it;
--   UR-4 gap rule: 10 min between UNLOCK requests only (weakening never gap-limited), 6 per 24 h unchanged;
--   partner-back request (PA-3): request / respond / cancel / pending list / cleanup on unpair and account deletion.
-- Seed: alice (11111111) has bob (22222222) as ACTIVE partner (alice = requester); cleo (33333333) is unpaired.
-- Everything runs in one transaction, so now() is fixed: every request below is "0 minutes" after the previous one.
begin;
create extension if not exists pgtap with schema extensions;
select * from no_plan();

-- ================= grants / definer =================
select ok(not has_function_privilege('anon', f::regprocedure, 'execute'), 'anon: no execute on ' || f)
  from unnest(array['public.publish_module_states(jsonb)', 'public.request_partner_back(uuid)',
                    'public.respond_partner_back(uuid,boolean)', 'public.cancel_partner_back(uuid)',
                    'public.pending_partner_back()']) f;
select ok(has_function_privilege('authenticated', f::regprocedure, 'execute'), 'authenticated: execute on ' || f)
  from unnest(array['public.publish_module_states(jsonb)', 'public.request_partner_back(uuid)',
                    'public.respond_partner_back(uuid,boolean)', 'public.cancel_partner_back(uuid)',
                    'public.pending_partner_back()']) f;
select results_eq($$select count(*)::int from pg_proc where oid in ('public.publish_module_states(jsonb)'::regprocedure,
                     'public.request_partner_back(uuid)'::regprocedure, 'public.respond_partner_back(uuid,boolean)'::regprocedure,
                     'public.cancel_partner_back(uuid)'::regprocedure, 'public.pending_partner_back()'::regprocedure)
                     and prosecdef and proconfig @> array['search_path=""']$$,
                  array[5], 'all five: security definer, empty search_path');
select ok(not has_function_privilege('authenticated', 'ungoon_private.create_request(uuid,request_kind,module_kind,smallint,protection_level,smallint,weaken_change,protection_level,unlock_reason_code)', 'execute'),
          'create_request (replaced) is still closed to authenticated');
select ok('partner_back_requested' = any (enum_range(null::public.notification_type)::text[]), 'notification_type has partner_back_requested');

-- ================= 1. publish_module_states =================
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select lives_ok($$select public.publish_module_states('[
  {"module_kind":"gambling","module_slot":0,"enabled":true,"level":"lockdown","lock_until":"2026-12-20T10:00:00Z"},
  {"module_kind":"porn","module_slot":0,"enabled":true,"level":"commit"},
  {"module_kind":"custom","module_slot":2,"enabled":false,"level":"nudge","lock_until":null}]'::jsonb)$$, 'insert: three modules');
select results_eq($$select module_kind::text || ':' || module_slot || ':' || enabled || ':' || level || ':' || (lock_until is not null)
                      from public.module_states order by module_kind, module_slot$$,
                  array['gambling:0:true:lockdown:true', 'porn:0:true:commit:false', 'custom:2:false:nudge:false'],
                  'insert: rows stored for the caller (own RLS read)');
reset role;
update public.module_states set updated_at = now() - interval '1 hour' where user_id = '11111111-1111-4111-8111-111111111111';
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select lives_ok($$select public.publish_module_states('[
  {"module_kind":"gambling","module_slot":0,"enabled":true,"level":"commit","lock_until":null},
  {"module_kind":"social","module_slot":0,"enabled":true,"level":"nudge"}]'::jsonb)$$, 'update + delete-missing: second publish');
select results_eq($$select module_kind::text || ':' || level || ':' || (lock_until is null) || ':' || (updated_at = now())
                      from public.module_states order by module_kind, module_slot$$,
                  array['social:nudge:true:true', 'gambling:commit:true:true'],
                  'update: gambling lowered + lock cleared + updated_at = now(); porn and custom deleted; social added');

-- validation (D7 key allowlist and shapes)
select throws_ok($$select public.publish_module_states('[{"module_kind":"porn","module_slot":0,"enabled":true,"level":"commit","app":"x"}]'::jsonb)$$,
                 'P0001', 'UG_INVALID_INPUT', 'extra key → UG_INVALID_INPUT (D7)');
select throws_ok($$select public.publish_module_states('[{"module_kind":"porn","module_slot":0,"enabled":true}]'::jsonb)$$,
                 'P0001', 'UG_INVALID_INPUT', 'missing level → UG_INVALID_INPUT');
select throws_ok($$select public.publish_module_states('{"module_kind":"porn"}'::jsonb)$$, 'P0001', 'UG_INVALID_INPUT', 'not an array');
select throws_ok($$select public.publish_module_states((select jsonb_agg('{"module_kind":"porn","module_slot":0,"enabled":true,"level":"commit"}'::jsonb) from generate_series(1, 16)))$$,
                 'P0001', 'UG_INVALID_INPUT', '16 elements → UG_INVALID_INPUT');
select throws_ok($$select public.publish_module_states('[{"module_kind":"porn","module_slot":0,"enabled":true,"level":"commit"},{"module_kind":"porn","module_slot":0,"enabled":false,"level":"nudge"}]'::jsonb)$$,
                 'P0001', 'UG_INVALID_INPUT', 'duplicate (kind, slot) → UG_INVALID_INPUT');
select throws_ok($$select public.publish_module_states('[{"module_kind":"tiktok","module_slot":0,"enabled":true,"level":"commit"}]'::jsonb)$$,
                 'P0001', 'UG_INVALID_MODULE', 'unknown kind → UG_INVALID_MODULE');
select throws_ok($$select public.publish_module_states('[{"module_kind":"custom","module_slot":0,"enabled":true,"level":"commit"}]'::jsonb)$$,
                 'P0001', 'UG_INVALID_MODULE', 'custom slot 0 → UG_INVALID_MODULE');
select throws_ok($$select public.publish_module_states('[{"module_kind":"porn","module_slot":1,"enabled":true,"level":"commit"}]'::jsonb)$$,
                 'P0001', 'UG_INVALID_MODULE', 'porn slot 1 → UG_INVALID_MODULE');
select throws_ok($$select public.publish_module_states('[{"module_kind":"porn","module_slot":0,"enabled":true,"level":"max"}]'::jsonb)$$,
                 'P0001', 'UG_INVALID_LEVEL', 'bad level → UG_INVALID_LEVEL');
select throws_ok($$select public.publish_module_states('[{"module_kind":"porn","module_slot":0,"enabled":"yes","level":"commit"}]'::jsonb)$$,
                 'P0001', 'UG_INVALID_INPUT', 'enabled not boolean → UG_INVALID_INPUT');
select throws_ok($$select public.publish_module_states('[{"module_kind":"porn","module_slot":0,"enabled":true,"level":"commit","lock_until":"soon"}]'::jsonb)$$,
                 'P0001', 'UG_INVALID_INPUT', 'bad timestamp → UG_INVALID_INPUT');
select results_eq($$select count(*)::int from public.module_states$$, array[2], 'refused calls changed nothing');

-- other users: bob publishes his own set, which never touches alice's rows
set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select lives_ok($$select public.publish_module_states('[{"module_kind":"gaming","module_slot":0,"enabled":true,"level":"nudge"}]'::jsonb)$$, 'bob publishes his own');
select results_eq($$select count(*)::int from public.module_states$$, array[1], 'bob sees only his own row');
select throws_ok($$insert into public.module_states (user_id, module_kind, module_slot, enabled, level)
                   values ('11111111-1111-4111-8111-111111111111', 'porn', 0, true, 'nudge')$$,
                 '42501', null, 'bob cannot write alice''s module_states directly (RLS)');
-- supporter view: bob (alice's partner) reads alice's modules
select results_eq($$select module_kind::text || ':' || level || ':' || enabled from public.partner_modules('11111111-1111-4111-8111-111111111111')
                      where level is not null order by 1$$,
                  array['gambling:commit:true', 'social:nudge:true'], 'partner_modules shows alice''s published modules with levels');
reset role;
update public.profiles set partner_view = 'overall' where id = '11111111-1111-4111-8111-111111111111';
set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select results_eq($$select enabled::text || ':' || modules_on from public.partner_modules('11111111-1111-4111-8111-111111111111')$$,
                  array['true:2'], 'overall view: hasEnabledModules = true, modules_on = 2');
reset role;
update public.profiles set partner_view = 'per_module' where id = '11111111-1111-4111-8111-111111111111';
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select lives_ok($$select public.publish_module_states('[]'::jsonb)$$, 'empty list');
select results_eq($$select count(*)::int from public.module_states$$, array[0], 'empty list deletes all of the caller''s rows');
set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select throws_ok($$select public.partner_modules('11111111-1111-4111-8111-111111111111')$$, 'P0001', 'UG_NOT_FOUND', 'non-partner cannot read alice''s modules');
set local request.jwt.claims = '{"role":"authenticated"}';
select throws_ok($$select public.publish_module_states('[]'::jsonb)$$, 'P0001', 'UG_AUTH_REQUIRED', 'no subject → UG_AUTH_REQUIRED');
reset role;
select results_eq($$select count(*)::int from public.module_states where user_id = '22222222-2222-4222-8222-222222222222'$$, array[1],
                  'alice''s empty publish left bob''s row alone');

-- ================= 2. UR-4 gap rule (unlock → unlock only) =================
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select lives_ok($$select public.create_weakening_request('gaming', 0::smallint, 'lockdown', 'disable_module')$$, 'weakening first');
select lives_ok($$select public.create_unlock_request('social', 0::smallint, 'commit', 15::smallint)$$, 'unlock right after a weakening → allowed');
select throws_ok($$select public.create_unlock_request('porn', 0::smallint, 'commit', 15::smallint)$$, 'P0001', 'UG_TOO_SOON',
                 'unlock < 10 min after an unlock (other module) → UG_TOO_SOON');
select lives_ok($$select public.create_weakening_request('porn', 0::smallint, 'lockdown', 'lower_level', 'commit')$$, 'weakening right after an unlock → allowed');
select lives_ok($$select public.create_weakening_request('gambling', 0::smallint, 'lockdown', 'disable_module')$$, 'weakening right after a weakening → allowed');
select throws_ok($$select public.create_unlock_request('gambling', 0::smallint, 'commit', 15::smallint)$$, 'P0001', 'UG_TOO_SOON',
                 'unlock still refused after the weakenings (gap counts the earlier unlock)');
reset role;
update public.unlock_requests set created_at = now() - interval '11 minutes', expires_at = now() + interval '19 minutes'
 where request_kind = 'unlock' and requester_id = '11111111-1111-4111-8111-111111111111';
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select lives_ok($$select public.create_unlock_request('custom', 1::smallint, 'commit', 5::smallint)$$, 'unlock 11 min after the last unlock → allowed (5th in 24 h)');
select lives_ok($$select public.create_weakening_request('custom', 2::smallint, 'lockdown', 'disable_module')$$, '6th request in 24 h → allowed');
select throws_ok($$select public.create_weakening_request('custom', 3::smallint, 'lockdown', 'disable_module')$$, 'P0001', 'UG_DAILY_LIMIT',
                 '7th request in 24 h (weakening too) → UG_DAILY_LIMIT (unchanged)');
reset role;
delete from public.notification_outbox;
delete from public.unlock_requests;

-- ================= 3. partner-back (PA-3) =================
-- alice → bob active (alice = protected user, bob = partner). Bob asks alice to be his partner too.
select set_config('t.ab', (select id::text from public.partnerships where requester_id = '11111111-1111-4111-8111-111111111111' and status = 'active'), true);
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select throws_ok($$select public.request_partner_back(current_setting('t.ab')::uuid)$$, 'P0001', 'UG_NOT_FOUND', 'alice (requester) cannot ask partner-back on her own pairing');
set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select throws_ok($$select public.request_partner_back(current_setting('t.ab')::uuid)$$, 'P0001', 'UG_NOT_FOUND', 'cleo (outsider) → UG_NOT_FOUND');
set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select set_config('t.req', (public.request_partner_back(current_setting('t.ab')::uuid))->>'request_id', true);
select results_eq($$select r->>'created' || ':' || (r->>'request_id' = current_setting('t.req'))::text || ':' || ((r->>'expires_at')::timestamptz = now() + interval '7 days')::text
                      from (select public.request_partner_back(current_setting('t.ab')::uuid)) x(r)$$,
                  array['false:true:true'], 'second call is idempotent: same request, created = false, 7-day expiry');
select results_eq($$select direction || ':' || display_name from public.pending_partner_back()$$, array['outgoing:Alice'], 'bob sees his outgoing request');
reset role;
select results_eq($$select count(*)::int from public.partnerships where requester_id = '22222222-2222-4222-8222-222222222222' and status = 'pending'$$,
                  array[1], 'exactly one pending row for the pair');
select results_eq($$select type::text || ':' || recipient_id || ':' || subject_id || ':' || (request_id::text = current_setting('t.req'))::text from public.notification_outbox$$,
                  array['partner_back_requested:11111111-1111-4111-8111-111111111111:22222222-2222-4222-8222-222222222222:true'],
                  'one push partner_back_requested → alice, subject bob, request id for the deep link');
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select direction || ':' || display_name || ':' || (request_id::text = current_setting('t.req'))::text from public.pending_partner_back()$$,
                  array['incoming:Bob:true'], 'alice sees the incoming request with bob''s name');
set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select is_empty($$select * from public.pending_partner_back()$$, 'cleo sees nothing');
select throws_ok($$select public.respond_partner_back(current_setting('t.req')::uuid, true)$$, 'P0001', 'UG_NOT_FOUND', 'cleo cannot answer');
set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select throws_ok($$select public.respond_partner_back(current_setting('t.req')::uuid, true)$$, 'P0001', 'UG_NOT_FOUND', 'bob cannot answer his own request');
set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select throws_ok($$select public.cancel_partner_back(current_setting('t.req')::uuid)$$, 'P0001', 'UG_NOT_FOUND', 'alice cannot cancel bob''s request');
select throws_ok($$select public.respond_partner_back(current_setting('t.req')::uuid, null)$$, 'P0001', 'UG_INVALID_DECISION', 'null decision');
-- happy path: accept
select results_eq($$select public.respond_partner_back(current_setting('t.req')::uuid, true) - 'request_id' - 'caller_id'$$,
                  array['{"ok": true, "mutual": true, "accepted": true}'::jsonb], 'alice accepts');
reset role;
select results_eq($$select requester_id::text || ':' || status || ':' || mutual || ':' || (accepted_at is not null) from public.partnerships
                     where status = 'active' order by requester_id$$,
                  array['11111111-1111-4111-8111-111111111111:active:true:true', '22222222-2222-4222-8222-222222222222:active:true:true'],
                  'both rows active and mutual');
select results_eq($$select type::text || ':' || recipient_id || ':' || subject_id from public.notification_outbox where type = 'partner_paired'$$,
                  array['partner_paired:22222222-2222-4222-8222-222222222222:11111111-1111-4111-8111-111111111111'], 'partner_paired → bob, subject alice');
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select throws_ok($$select public.respond_partner_back(current_setting('t.req')::uuid, true)$$, 'P0001', 'UG_NOT_PENDING', 'answering twice → UG_NOT_PENDING');
select is_empty($$select * from public.pending_partner_back()$$, 'nothing pending after accept');
select results_eq($$select mutual from public.partner_overview()$$, array[true], 'alice''s partner_overview (as bob''s partner) shows mutual');
set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select throws_ok($$select public.request_partner_back(current_setting('t.ab')::uuid)$$, 'P0001', 'UG_ALREADY_MUTUAL', 'already mutual → UG_ALREADY_MUTUAL');
select results_eq($$select mutual from public.partner_overview()$$, array[true], 'bob''s partner_overview shows mutual');

-- unpair of the reciprocal row: alice→bob stays, non-mutual again; then decline path
select lives_ok($$select public.end_partnership(current_setting('t.req')::uuid)$$, 'bob ends his own (reciprocal) pairing');
reset role;
select results_eq($$select mutual from public.partnerships where id = current_setting('t.ab')::uuid$$, array[false], 'alice→bob is non-mutual again');
delete from public.notification_outbox; delete from public.partner_notices;
set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select set_config('t.req2', (public.request_partner_back(current_setting('t.ab')::uuid))->>'request_id', true);
set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select (public.respond_partner_back(current_setting('t.req2')::uuid, false))->>'accepted'$$, array['false'], 'alice declines');
reset role;
select results_eq($$select status::text || ':' || (ended_by = '11111111-1111-4111-8111-111111111111')::text from public.partnerships where id = current_setting('t.req2')::uuid$$,
                  array['ended:true'], 'declined row ended by alice');
select results_eq($$select count(*)::int from public.notification_outbox where type <> 'partner_back_requested'$$, array[0], 'decline sends no push');

-- cancel path: bob withdraws before the push went out
delete from public.notification_outbox;
set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select set_config('t.req3', (public.request_partner_back(current_setting('t.ab')::uuid))->>'request_id', true);
select results_eq($$select public.cancel_partner_back(current_setting('t.req3')::uuid) - 'request_id'$$,
                  array['{"ok": true, "partner_push_withdrawn": true}'::jsonb], 'bob cancels; unsent push dropped');
select throws_ok($$select public.cancel_partner_back(current_setting('t.req3')::uuid)$$, 'P0001', 'UG_NOT_PENDING', 'cancel twice → UG_NOT_PENDING');
reset role;
select results_eq($$select count(*)::int from public.notification_outbox$$, array[0], 'no push left after cancel');

-- expiry: an expired request is not listed, cannot be accepted, and a new request replaces it
set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select set_config('t.req4', (public.request_partner_back(current_setting('t.ab')::uuid))->>'request_id', true);
reset role;
update public.partnerships set invite_expires_at = now() - interval '1 minute' where id = current_setting('t.req4')::uuid;
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select is_empty($$select * from public.pending_partner_back()$$, 'expired request not listed for alice');
select throws_ok($$select public.respond_partner_back(current_setting('t.req4')::uuid, true)$$, 'P0001', 'UG_EXPIRED', 'expired → UG_EXPIRED');
set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select results_eq($$select (r->>'created')::boolean and r->>'request_id' <> current_setting('t.req4') from (select public.request_partner_back(current_setting('t.ab')::uuid)) x(r)$$,
                  array[true], 'new request after expiry → a new row');
reset role;
select results_eq($$select status::text from public.partnerships where id = current_setting('t.req4')::uuid$$, array['ended'], 'the expired row was ended');

-- B's pending code invite is replaced (one open invite or request per user, like create_invite)
-- and B with an own active partner is refused
select set_config('t.req5', (select id::text from public.partnerships where requester_id = '22222222-2222-4222-8222-222222222222' and status = 'pending'), true);
set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select lives_ok($$select public.create_invite()$$, 'bob creates a code invite (ends his partner-back request)');
reset role;
select results_eq($$select status::text from public.partnerships where id = current_setting('t.req5')::uuid$$, array['ended'], 'create_invite ended the open partner-back request');
insert into public.partnerships (requester_id, partner_id, status, accepted_at)
  values ('22222222-2222-4222-8222-222222222222', '33333333-3333-4333-8333-333333333333', 'active', now());
set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select throws_ok($$select public.request_partner_back(current_setting('t.ab')::uuid)$$, 'P0001', 'UG_ALREADY_HAS_PARTNER', 'bob already has cleo → UG_ALREADY_HAS_PARTNER');
reset role;
delete from public.partnerships where requester_id = '22222222-2222-4222-8222-222222222222';

-- cleanup on unpair: alice ends alice→bob while bob's request is open → the request ends, its push is dropped
delete from public.notification_outbox;
set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select set_config('t.req6', (public.request_partner_back(current_setting('t.ab')::uuid))->>'request_id', true);
set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select lives_ok($$select public.end_partnership(current_setting('t.ab')::uuid)$$, 'alice unpairs');
reset role;
select results_eq($$select status::text from public.partnerships where id = current_setting('t.req6')::uuid$$, array['ended'], 'unpair ended the open partner-back request');
select results_eq($$select type::text from public.notification_outbox order by id$$, array['partner_unpaired'], 'its unsent push was dropped; only partner_unpaired queued');

-- cleanup on account deletion: new pairing alice→bob, bob asks, alice deletes her account
insert into public.partnerships (requester_id, partner_id, status, accepted_at)
  values ('11111111-1111-4111-8111-111111111111', '22222222-2222-4222-8222-222222222222', 'active', now());
select set_config('t.ab2', (select id::text from public.partnerships where requester_id = '11111111-1111-4111-8111-111111111111' and status = 'active'), true);
set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select set_config('t.req7', (public.request_partner_back(current_setting('t.ab2')::uuid))->>'request_id', true);
set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select lives_ok($$select public.delete_my_account()$$, 'alice deletes her account');
reset role;
select results_eq($$select count(*)::int from public.partnerships where id = current_setting('t.req7')::uuid$$, array[0], 'the request is gone with the account');
set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select is_empty($$select * from public.pending_partner_back()$$, 'bob has nothing pending');
reset role;

-- shape constraint: pending rows are either a code invite (no partner) or a partner-back request (partner, no code)
select throws_ok($$insert into public.partnerships (requester_id, partner_id, status, invite_code_sha256, invite_expires_at)
                   values ('22222222-2222-4222-8222-222222222222', '33333333-3333-4333-8333-333333333333', 'pending', repeat('a', 64), now() + interval '1 day')$$,
                 '23514', null, 'pending row with partner AND code → check violation');
select throws_ok($$insert into public.partnerships (requester_id, partner_id, status)
                   values ('22222222-2222-4222-8222-222222222222', '33333333-3333-4333-8333-333333333333', 'pending')$$,
                 '23514', null, 'pending partner-back row without expiry → check violation');

select * from finish();
rollback;
