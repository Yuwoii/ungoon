-- Build 6 WP-A follow-up (ON-7, Tech Architecture §8.3): register_device_token / unregister_device_token.
-- Covers: grants (anon none), input validation, re-registering the same install twice as authenticated (the
-- PostgREST merge-duplicates upsert could fail 42501 on it), account switch on the same phone removes the old
-- account's row (same device_id, and same APNs token under a new device_id), another user cannot delete someone
-- else's row, unregister is idempotent, and the token value never reaches a notice, the outbox or a return value.
-- Also claim_device (called after every sign-in) and the build 6 lockdown: authenticated has no direct write
-- privilege on device_tokens (any column), only SELECT of its own rows.
-- Seed: alice (11111111) has bob (22222222) as ACTIVE partner; cleo (33333333) is unpaired.
begin;
create extension if not exists pgtap with schema extensions;
select * from no_plan();

select set_config('t.tok1', repeat('a1', 32), true);   -- 64 hex chars
select set_config('t.tok2', repeat('b2', 40), true);   -- 80 hex chars
select set_config('t.dev1', 'dddddddd-0000-4000-8000-000000000001', true);
select set_config('t.dev2', 'dddddddd-0000-4000-8000-000000000002', true);

-- ================= grants + shape =================
select ok(not has_function_privilege('anon', 'public.register_device_token(uuid, text, public.apns_environment)', 'execute'), 'anon: no execute on register_device_token');
select ok(not has_function_privilege('anon', 'public.unregister_device_token(uuid)', 'execute'), 'anon: no execute on unregister_device_token');
select ok(has_function_privilege('authenticated', 'public.register_device_token(uuid, text, public.apns_environment)', 'execute'), 'authenticated: may register');
select ok(has_function_privilege('authenticated', 'public.unregister_device_token(uuid)', 'execute'), 'authenticated: may unregister');
select results_eq($$select count(*)::int from pg_proc where oid in ('public.register_device_token(uuid, text, public.apns_environment)'::regprocedure,
                     'public.unregister_device_token(uuid)'::regprocedure) and prosecdef and proconfig @> array['search_path=""']$$,
                  array[2], 'both: security definer, empty search_path');
select ok(not has_function_privilege('anon', 'public.claim_device(uuid)', 'execute'), 'anon: no execute on claim_device');
select ok(has_function_privilege('authenticated', 'public.claim_device(uuid)', 'execute'), 'authenticated: may claim_device');
select results_eq($$select count(*)::int from pg_proc where oid = 'public.claim_device(uuid)'::regprocedure and prosecdef and proconfig @> array['search_path=""']$$,
                  array[1], 'claim_device: security definer, empty search_path');
select ok(not has_any_column_privilege('authenticated', 'public.device_tokens', 'INSERT'), 'lockdown: authenticated has no INSERT on any device_tokens column');
select ok(not has_any_column_privilege('authenticated', 'public.device_tokens', 'UPDATE'), 'lockdown: no UPDATE on any column');
select ok(not has_table_privilege('authenticated', 'public.device_tokens', 'DELETE'), 'lockdown: no DELETE');
-- B3: SELECT is per column now; the five columns of the iPhone contract stay readable (the Android ones are not, see 91).
select ok((select bool_and(has_column_privilege('authenticated', 'public.device_tokens', c, 'SELECT')) from unnest(array['user_id', 'device_id', 'apns_token', 'apns_env', 'updated_at']) c), 'lockdown: SELECT (own rows via RLS) kept');
select ok(has_table_privilege('service_role', 'public.device_tokens', 'DELETE'), 'service_role keeps DELETE (push sender drops dead tokens)');
select results_eq($$select prorettype::regtype::text from pg_proc where oid = 'public.register_device_token(uuid, text, public.apns_environment)'::regprocedure$$,
                  array['void'], 'register returns nothing (the token is never echoed)');

set local role anon; set local request.jwt.claims = '{"role":"anon"}';
select throws_ok($$select public.register_device_token(current_setting('t.dev1')::uuid, current_setting('t.tok1'), 'sandbox')$$, '42501', null, 'anon: register → permission denied');
select throws_ok($$select public.unregister_device_token(current_setting('t.dev1')::uuid)$$, '42501', null, 'anon: unregister → permission denied');
reset role; set local role authenticated; set local request.jwt.claims = '{"role":"authenticated"}';
select throws_ok($$select public.register_device_token(current_setting('t.dev1')::uuid, current_setting('t.tok1'), 'sandbox')$$, 'P0001', 'UG_AUTH_REQUIRED', 'no subject → UG_AUTH_REQUIRED');

-- ================= validation =================
set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select throws_ok($$select public.register_device_token(current_setting('t.dev1')::uuid, upper(current_setting('t.tok1')), 'sandbox')$$, 'P0001', 'UG_INVALID_INPUT', 'upper-case hex rejected (same pattern as the table CHECK)');
select throws_ok($$select public.register_device_token(current_setting('t.dev1')::uuid, repeat('a', 63), 'sandbox')$$, 'P0001', 'UG_INVALID_INPUT', 'too short rejected');
select throws_ok($$select public.register_device_token(current_setting('t.dev1')::uuid, repeat('a', 201), 'sandbox')$$, 'P0001', 'UG_INVALID_INPUT', 'too long rejected');
select throws_ok($$select public.register_device_token(current_setting('t.dev1')::uuid, 'example.com' || repeat('a', 60), 'sandbox')$$, 'P0001', 'UG_INVALID_INPUT', 'non-hex rejected');
select throws_ok($$select public.register_device_token(null, current_setting('t.tok1'), 'sandbox')$$, 'P0001', 'UG_INVALID_INPUT', 'null device id rejected');
select throws_ok($$select public.register_device_token(current_setting('t.dev1')::uuid, current_setting('t.tok1'), null)$$, 'P0001', 'UG_INVALID_INPUT', 'null env rejected');
select throws_ok($$select public.unregister_device_token(null)$$, 'P0001', 'UG_INVALID_INPUT', 'unregister: null device id rejected');

-- ================= re-register the same install twice =================
select lives_ok($$select public.register_device_token(current_setting('t.dev1')::uuid, current_setting('t.tok1'), 'sandbox')$$, 'alice: first registration');
select lives_ok($$select public.register_device_token(current_setting('t.dev1')::uuid, current_setting('t.tok1'), 'sandbox')$$, 'alice: same install, same token again');
select lives_ok($$select public.register_device_token(current_setting('t.dev1')::uuid, current_setting('t.tok2'), 'production')$$, 'alice: same install, new token + env');
select lives_ok($$select public.register_device_token(current_setting('t.dev1')::uuid, current_setting('t.tok2'))$$, 'alice: env defaults to sandbox');
reset role;
select results_eq($$select count(*)::int || ':' || min(apns_token) || ':' || min(apns_env::text) from public.device_tokens$$,
                  array['1:' || current_setting('t.tok2') || ':sandbox'], 'one row, refreshed in place');
select results_eq($$select user_id::text from public.device_tokens$$, array['11111111-1111-4111-8111-111111111111'], 'row belongs to alice');

-- ================= another user cannot delete or take over someone else's row (other device) =================
set local role authenticated; set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select lives_ok($$select public.unregister_device_token(current_setting('t.dev1')::uuid)$$, 'cleo: unregister of alice''s install id is a no-op success');
select results_eq($$select count(*)::int from public.device_tokens$$, array[0], 'cleo: cannot see alice''s row');
reset role;
select results_eq($$select count(*)::int from public.device_tokens where user_id = '11111111-1111-4111-8111-111111111111'$$, array[1], 'alice''s row survives cleo''s unregister');
set local role authenticated; set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select throws_ok($$delete from public.device_tokens where user_id = '11111111-1111-4111-8111-111111111111'$$, '42501', null, 'cleo: direct delete refused (no DELETE grant since build 6)');
reset role;
select results_eq($$select count(*)::int from public.device_tokens where user_id = '11111111-1111-4111-8111-111111111111'$$, array[1], 'alice''s row survives');
set local role authenticated; set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select lives_ok($$select public.register_device_token('dddddddd-0000-4000-8000-0000000000c0'::uuid, repeat('c3', 32), 'sandbox')$$, 'cleo registers her own phone (different install, different token)');
reset role;
select results_eq($$select count(*)::int from public.device_tokens where user_id = '11111111-1111-4111-8111-111111111111'$$, array[1], 'cleo''s own registration leaves alice''s row');

-- ================= account switch on the same phone =================
-- Bob signs in on alice's phone (same install id) without alice having signed out online.
set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select lives_ok($$select public.register_device_token(current_setting('t.dev1')::uuid, current_setting('t.tok2'), 'sandbox')$$, 'bob registers on alice''s phone (same device_id)');
reset role;
select results_eq($$select count(*)::int from public.device_tokens where user_id = '11111111-1111-4111-8111-111111111111'$$, array[0], 'account switch (same device_id): alice''s stale row is gone');
select results_eq($$select user_id::text from public.device_tokens where device_id = current_setting('t.dev1')::uuid$$, array['22222222-2222-4222-8222-222222222222'], 'the install now belongs to bob only');

-- Reinstall: new device_id, same APNs token, now alice again → bob's row with that token goes.
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select lives_ok($$select public.register_device_token(current_setting('t.dev2')::uuid, current_setting('t.tok2'), 'sandbox')$$, 'alice on a reinstall (new device_id, same token)');
reset role;
select results_eq($$select count(*)::int from public.device_tokens where apns_token = current_setting('t.tok2')$$, array[1], 'account switch (same token): only one row holds the token');
select results_eq($$select user_id::text || ':' || device_id::text from public.device_tokens where apns_token = current_setting('t.tok2')$$,
                  array['11111111-1111-4111-8111-111111111111:' || current_setting('t.dev2')], '…and it is alice''s new install');
select results_eq($$select count(*)::int from public.device_tokens where user_id = '33333333-3333-4333-8333-333333333333'$$, array[1], 'cleo''s unrelated row untouched throughout');

-- Same account, reinstall: the old install row with the same token is dropped too.
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select lives_ok($$select public.register_device_token(current_setting('t.dev1')::uuid, current_setting('t.tok2'), 'sandbox')$$, 'alice: back on install 1 with the same token');
reset role;
select results_eq($$select count(*)::int from public.device_tokens where user_id = '11111111-1111-4111-8111-111111111111'$$, array[1], 'same token under one account: one row');

-- ================= no profile yet =================
insert into auth.users (instance_id, id, aud, role, email, created_at, updated_at)
  values ('00000000-0000-0000-0000-000000000000', '44444444-4444-4444-8444-444444444444', 'authenticated', 'authenticated', 'dana@ungoon.test', now(), now());
set local role authenticated; set local request.jwt.claims = '{"sub":"44444444-4444-4444-8444-444444444444","role":"authenticated"}';
select throws_ok($$select public.register_device_token(current_setting('t.dev1')::uuid, current_setting('t.tok2'), 'sandbox')$$, 'P0001', 'UG_PROFILE_REQUIRED', 'no profile → UG_PROFILE_REQUIRED (and alice''s row stays)');
reset role;
select results_eq($$select count(*)::int from public.device_tokens where user_id = '11111111-1111-4111-8111-111111111111'$$, array[1], 'failed register removed nothing');

-- ================= unregister =================
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select lives_ok($$select public.unregister_device_token(current_setting('t.dev1')::uuid)$$, 'alice signs out (unregister)');
select results_eq($$select count(*)::int from public.device_tokens$$, array[0], 'alice: row gone');
select lives_ok($$select public.unregister_device_token(current_setting('t.dev1')::uuid)$$, 'unregister again: no row = success');

-- ================= the token never reaches notices, the outbox or the export =================
select lives_ok($$select public.register_device_token(current_setting('t.dev1')::uuid, current_setting('t.tok1'), 'sandbox')$$, 'alice registers again');
set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select lives_ok($$select public.end_partnership((select id from public.partnerships where status = 'active' limit 1))$$, 'bob unpairs (queues push + notice for alice)');
set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select ok(position(current_setting('t.tok1') in public.export_my_data()::text) = 0, 'export_my_data: token value absent');
reset role;
select results_eq($$select count(*)::int from public.notification_outbox where type = 'partner_unpaired'$$, array[1], 'precondition: a push is queued');
select results_eq($$select count(*)::int from public.notification_outbox o
                     where position(current_setting('t.tok1') in o::text) > 0 or position(current_setting('t.tok2') in o::text) > 0
                        or position(repeat('c3', 32) in o::text) > 0$$, array[0], 'no token value in any outbox row');
select results_eq($$select count(*)::int from public.partner_notices n
                     where position(current_setting('t.tok1') in n::text) > 0 or position(current_setting('t.tok2') in n::text) > 0
                        or position(repeat('c3', 32) in n::text) > 0$$, array[0], 'no token value in any partner notice');
select results_eq($$select count(*)::int from public.partner_notices$$, array[1], 'precondition: a notice exists');

-- ================= claim_device (after every sign-in) =================
reset role;
insert into public.device_tokens (user_id, device_id, apns_token) values
  ('22222222-2222-4222-8222-222222222222', 'dddddddd-0000-4000-8000-0000000000ee', repeat('e5', 32)),
  ('33333333-3333-4333-8333-333333333333', 'dddddddd-0000-4000-8000-0000000000ee', repeat('e6', 32));
-- (two stale rows of other accounts on one install: possible after two offline sign-outs)
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select lives_ok($$select public.claim_device('dddddddd-0000-4000-8000-0000000000ee'::uuid)$$, 'alice signs in on that install: claim_device');
reset role;
select results_eq($$select count(*)::int from public.device_tokens where device_id = 'dddddddd-0000-4000-8000-0000000000ee'$$, array[0], 'claim_device: both stale rows of other accounts are gone');
select results_eq($$select count(*)::int from public.device_tokens where user_id = '33333333-3333-4333-8333-333333333333' and device_id <> 'dddddddd-0000-4000-8000-0000000000ee'$$,
                  array[1], 'claim_device: other installs of those accounts are untouched');
insert into public.device_tokens (user_id, device_id, apns_token) values
  ('11111111-1111-4111-8111-111111111111', 'dddddddd-0000-4000-8000-0000000000ee', repeat('e7', 32));
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select lives_ok($$select public.claim_device('dddddddd-0000-4000-8000-0000000000ee'::uuid)$$, 'claim again (own row present)');
select results_eq($$select count(*)::int from public.device_tokens where device_id = 'dddddddd-0000-4000-8000-0000000000ee'$$, array[1], 'claim_device never removes the caller''s own row');
select lives_ok($$select public.claim_device(gen_random_uuid())$$, 'unknown install id: no-op success');
select throws_ok($$select public.claim_device(null)$$, 'P0001', 'UG_INVALID_INPUT', 'null id → UG_INVALID_INPUT');
set local request.jwt.claims = '{"role":"authenticated"}';
select throws_ok($$select public.claim_device('dddddddd-0000-4000-8000-0000000000ee'::uuid)$$, 'P0001', 'UG_AUTH_REQUIRED', 'no subject → UG_AUTH_REQUIRED');
set local role anon; set local request.jwt.claims = '{"role":"anon"}';
select throws_ok($$select public.claim_device('dddddddd-0000-4000-8000-0000000000ee'::uuid)$$, '42501', null, 'anon: permission denied');
reset role;
select results_eq($$select count(*)::int from public.device_tokens where device_id = 'dddddddd-0000-4000-8000-0000000000ee'$$, array[1], 'refused calls removed nothing');

-- ================= direct writes refused =================
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select throws_ok($$insert into public.device_tokens (user_id, device_id, apns_token) values ('11111111-1111-4111-8111-111111111111', gen_random_uuid(), repeat('f8', 32))$$, '42501', null, 'direct INSERT of an own row refused');
select throws_ok($$update public.device_tokens set apns_env = 'production'$$, '42501', null, 'direct UPDATE refused');
select throws_ok($$delete from public.device_tokens$$, '42501', null, 'direct DELETE of own rows refused');
select results_eq($$select count(*)::int from public.device_tokens where device_id = 'dddddddd-0000-4000-8000-0000000000ee'$$, array[1], 'alice still reads her own row');
reset role;

select * from finish();
rollback;
