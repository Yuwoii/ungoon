-- Build 6 WP-A (Round 1 Step 2D, PRD PR-4, PA-1..PA-5):
--   * a user with NO modules (no module_states / streak_counts rows) can pair and read partner_overview;
--   * export_my_data returns the caller's own rows and never the APNs token or the invite-code hash;
--   * delete_my_account removes every row of the caller, ends the pairing via the PA-5 path (one partner notice
--     for the counterpart, also for a mutual pairing), leaves other users untouched, and is caller-only;
--   * anon cannot execute either RPC.
-- Seed: alice (11111111) has bob (22222222) as ACTIVE partner and two streaks; cleo (33333333) is unpaired and
-- has no modules.
begin;
create extension if not exists pgtap with schema extensions;
select * from no_plan();

-- ================= grants =================
select ok(not has_function_privilege('anon', 'public.delete_my_account()', 'execute'), 'anon: no execute on delete_my_account');
select ok(not has_function_privilege('anon', 'public.export_my_data()', 'execute'), 'anon: no execute on export_my_data');
select ok(not has_function_privilege('public', 'public.delete_my_account()', 'execute'), 'public: no execute on delete_my_account');
select ok(has_function_privilege('authenticated', 'public.delete_my_account()', 'execute'), 'authenticated: may delete own account');
select ok(has_function_privilege('authenticated', 'public.export_my_data()', 'execute'), 'authenticated: may export own data');
select results_eq($$select count(*)::int from pg_proc where oid in ('public.delete_my_account()'::regprocedure, 'public.export_my_data()'::regprocedure)
                     and prosecdef and proconfig @> array['search_path=""']$$, array[2], 'both RPCs: security definer with pinned empty search_path');
select results_eq($$select pronargs::int from pg_proc where oid = 'public.delete_my_account()'::regprocedure$$, array[0], 'delete_my_account takes no argument (cannot name another user)');

-- anon (no JWT subject) is refused even if it could reach the body
set local role anon; set local request.jwt.claims = '{"role":"anon"}';
select throws_ok($$select public.delete_my_account()$$, '42501', null, 'anon: delete_my_account → permission denied');
select throws_ok($$select public.export_my_data()$$, '42501', null, 'anon: export_my_data → permission denied');
reset role; set local role authenticated; set local request.jwt.claims = '{"role":"authenticated"}';
select throws_ok($$select public.delete_my_account()$$, 'P0001', 'UG_AUTH_REQUIRED', 'no subject: delete → UG_AUTH_REQUIRED');
select throws_ok($$select public.export_my_data()$$, 'P0001', 'UG_AUTH_REQUIRED', 'no subject: export → UG_AUTH_REQUIRED');

-- ================= Step 2D: a user with no modules can pair and read partner_overview =================
reset role;
select results_eq($$select (select count(*) from public.module_states where user_id = '33333333-3333-4333-8333-333333333333')
                         + (select count(*) from public.streak_counts where user_id = '33333333-3333-4333-8333-333333333333')$$,
                  array[0::bigint], 'precondition: cleo has no modules and no streaks');

-- cleo (no modules) invites, bob accepts → bob is cleo's partner
set local role authenticated; set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select set_config('t.code', (select invite_code from public.create_invite()), true);
set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select results_eq($$select (public.accept_invite(current_setting('t.code')))->>'ok'$$, array['true'], 'bob accepts the invite of cleo (no modules)');
select results_eq($$select display_name || ':' || mutual::text from public.partner_overview() where user_id = '33333333-3333-4333-8333-333333333333'$$,
                  array['Cleo:false'], 'bob (partner) reads partner_overview of cleo, who has no modules');
select results_eq($$select count(*)::int from public.partner_overview()$$, array[2], 'bob: overview has alice and cleo');
select results_eq($$select (count(*)::int, bool_or(enabled), max(modules_on), bool_and(module_kind is null)) from public.partner_modules('33333333-3333-4333-8333-333333333333')$$,
  $$values ((1, false, 0, true))$$, 'bob: partner_modules of cleo (no answer yet, PA-8) is one empty aggregate, not an error');
select lives_ok($$select * from public.unlock_request_counts('33333333-3333-4333-8333-333333333333')$$, 'bob: unlock_request_counts of cleo works');

-- cleo (no modules) is a partner too: bob invites, cleo accepts → mutual pairing bob <-> cleo
select set_config('t.code', (select invite_code from public.create_invite()), true);
set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select results_eq($$select (public.accept_invite(current_setting('t.code')))->>'mutual'$$, array['true'], 'cleo (no modules) accepts bob''s invite → mutual');
select results_eq($$select display_name || ':' || mutual::text from public.partner_overview()$$, array['Bob:true'], 'cleo (no modules, partner role) reads partner_overview');

-- ================= export_my_data =================
reset role;
insert into public.device_tokens (user_id, device_id, apns_token, apns_env)
  values ('11111111-1111-4111-8111-111111111111', 'aaaaaaaa-0000-4000-8000-000000000001', repeat('ab', 32), 'sandbox');
insert into public.module_states (user_id, module_kind, enabled, level)
  values ('11111111-1111-4111-8111-111111111111', 'gambling', true, 'lockdown');
insert into public.heartbeats (user_id, device_id, sent_at, auth_status, shields_expected_count, shields_applied_count, app_version)
  values ('11111111-1111-4111-8111-111111111111', 'aaaaaaaa-0000-4000-8000-000000000001', now(), 'approved', 2, 2, '1.0 (6)');
insert into public.sos_pings (user_id) values ('11111111-1111-4111-8111-111111111111');
insert into public.unlock_requests (requester_id, partner_id, partnership_id, module_kind, level, requested_minutes, expires_at)
  select requester_id, partner_id, id, 'gambling', 'lockdown', 15, now() + interval '30 minutes'
    from public.partnerships where requester_id = '11111111-1111-4111-8111-111111111111' and status = 'active';
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select set_config('t.export', public.export_my_data()::text, true);
select is((current_setting('t.export')::jsonb)->>'format', 'ungoon-export-1', 'export: format tag');
select is((current_setting('t.export')::jsonb)->'account'->>'id', '11111111-1111-4111-8111-111111111111', 'export: the caller''s account');
select is((current_setting('t.export')::jsonb)->'profile'->>'display_name', 'Alice', 'export: profile');
select is(jsonb_array_length((current_setting('t.export')::jsonb)->'devices'), 1, 'export: one device');
select is((current_setting('t.export')::jsonb)->'devices'->0->>'device_id', 'aaaaaaaa-0000-4000-8000-000000000001', 'export: device id kept');
select ok(position('apns_token' in current_setting('t.export')) = 0, 'export: no apns_token key anywhere');
select ok(position(repeat('ab', 32) in current_setting('t.export')) = 0, 'export: the APNs token value appears nowhere');
select ok(position('invite_code' in current_setting('t.export')) = 0, 'export: no invite-code hash');
select ok(position('encrypted_password' in current_setting('t.export')) = 0, 'export: no auth secrets');
select is(jsonb_array_length((current_setting('t.export')::jsonb)->'streak_counts'), 2, 'export: both streaks');
select is(jsonb_array_length((current_setting('t.export')::jsonb)->'module_states'), 1, 'export: module state');
select is(jsonb_array_length((current_setting('t.export')::jsonb)->'heartbeats'), 1, 'export: heartbeat');
select is(jsonb_array_length((current_setting('t.export')::jsonb)->'sos_pings'), 1, 'export: SOS ping');
select is(jsonb_array_length((current_setting('t.export')::jsonb)->'unlock_requests'), 1, 'export: own unlock request');
select is((current_setting('t.export')::jsonb)->'partnerships'->0->>'role', 'requester', 'export: partnership with role');
select is((current_setting('t.export')::jsonb)->'partnerships'->0->>'counterpart_id', '22222222-2222-4222-8222-222222222222', 'export: counterpart id');
select ok(not exists (select 1 from jsonb_each(current_setting('t.export')::jsonb) e where e.value = 'null'::jsonb and e.key <> 'account'),
          'export: every section present');

-- bob's export: his answered request carries only his own part (no module kind / level of alice)
set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select set_config('t.export', public.export_my_data()::text, true);
select is(jsonb_array_length((current_setting('t.export')::jsonb)->'answered_requests'), 1, 'export (partner): request he can answer');
select ok(not ((current_setting('t.export')::jsonb)->'answered_requests'->0 ? 'module_kind'), 'export (partner): no module kind of the other user');
select is(jsonb_array_length((current_setting('t.export')::jsonb)->'unlock_requests'), 0, 'export (partner): no own requests');
select is(jsonb_array_length((current_setting('t.export')::jsonb)->'devices'), 0, 'export (bob): alice''s device not included');
select is(jsonb_array_length((current_setting('t.export')::jsonb)->'partnerships'), 3, 'export (bob): his 3 pairings (alice, cleo both ways)');

-- ================= delete_my_account: others cannot delete someone else =================
-- No argument exists; cleo calling it deletes cleo only. Run it in a savepoint and roll back to keep cleo.
reset role;
savepoint s_cleo;
set local role authenticated; set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select lives_ok($$select public.delete_my_account()$$, 'cleo deletes her own account');
reset role;
select results_eq($$select count(*)::int from auth.users where id in ('11111111-1111-4111-8111-111111111111', '22222222-2222-4222-8222-222222222222')$$,
                  array[2], 'cleo''s deletion leaves alice and bob');
select results_eq($$select count(*)::int from auth.users where id = '33333333-3333-4333-8333-333333333333'$$, array[0], 'cleo is gone');
-- mutual pairing bob <-> cleo: two rows ended, bob keeps exactly one notice
select results_eq($$select count(*)::int || ':' || min(counterpart_name) from public.partner_notices where recipient_id = '22222222-2222-4222-8222-222222222222'$$,
                  array['1:Cleo'], 'mutual pairing: bob gets exactly one notice');
select results_eq($$select status::text from public.partnerships where requester_id = '11111111-1111-4111-8111-111111111111' and partner_id = '22222222-2222-4222-8222-222222222222'$$,
                  array['active'], 'alice <-> bob pairing untouched by cleo''s deletion');
rollback to savepoint s_cleo;
select results_eq($$select count(*)::int from auth.users where id = '33333333-3333-4333-8333-333333333333'$$, array[1], 'savepoint: cleo restored');

-- ================= delete_my_account: alice deletes, bob gets the PA-5 notice =================
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select lives_ok($$select public.delete_my_account()$$, 'alice deletes her account');

reset role;
select results_eq($$select count(*)::int from auth.users where id = '11111111-1111-4111-8111-111111111111'$$, array[0], 'alice: auth.users row gone');
select results_eq($$select count(*)::int from auth.identities where user_id = '11111111-1111-4111-8111-111111111111'$$, array[0], 'alice: identities gone');
select results_eq($$
  select (select count(*) from public.profiles where id = '11111111-1111-4111-8111-111111111111')
       + (select count(*) from public.device_tokens where user_id = '11111111-1111-4111-8111-111111111111')
       + (select count(*) from public.partnerships where requester_id = '11111111-1111-4111-8111-111111111111' or partner_id = '11111111-1111-4111-8111-111111111111')
       + (select count(*) from public.invite_attempts where user_id = '11111111-1111-4111-8111-111111111111')
       + (select count(*) from public.squads where created_by = '11111111-1111-4111-8111-111111111111')
       + (select count(*) from public.squad_members where user_id = '11111111-1111-4111-8111-111111111111')
       + (select count(*) from public.unlock_requests where requester_id = '11111111-1111-4111-8111-111111111111' or partner_id = '11111111-1111-4111-8111-111111111111')
       + (select count(*) from public.heartbeats where user_id = '11111111-1111-4111-8111-111111111111')
       + (select count(*) from public.module_states where user_id = '11111111-1111-4111-8111-111111111111')
       + (select count(*) from public.streak_counts where user_id = '11111111-1111-4111-8111-111111111111')
       + (select count(*) from public.tamper_events where user_id = '11111111-1111-4111-8111-111111111111')
       + (select count(*) from public.sos_pings where user_id = '11111111-1111-4111-8111-111111111111')
       + (select count(*) from public.partner_notices where recipient_id = '11111111-1111-4111-8111-111111111111')
       + (select count(*) from public.notification_outbox where recipient_id = '11111111-1111-4111-8111-111111111111'
                                                              or subject_id = '11111111-1111-4111-8111-111111111111'
                                                              or module_owner_id = '11111111-1111-4111-8111-111111111111')
$$, array[0::bigint], 'alice: no row of hers is left in any table');

select results_eq($$select count(*)::int from public.partner_notices where recipient_id = '22222222-2222-4222-8222-222222222222'$$, array[1], 'PA-5: bob gets exactly one notice');
set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select results_eq($$select kind || ':' || counterpart_name from public.list_partner_notices()$$, array['partner_unpaired:Alice'], 'PA-5: bob''s notice names alice (snapshot)');
select results_eq($$select count(*)::int from public.partner_overview() where user_id = '11111111-1111-4111-8111-111111111111'$$, array[0], 'bob no longer sees alice');
select results_eq($$select count(*)::int from public.partner_overview()$$, array[1], 'bob still supports cleo');
reset role;
select results_eq($$select count(*)::int from auth.users where id in ('22222222-2222-4222-8222-222222222222', '33333333-3333-4333-8333-333333333333')$$,
                  array[2], 'bob and cleo still exist');
select results_eq($$select count(*)::int from public.partnerships where status = 'active'$$, array[2], 'bob <-> cleo mutual pairing (2 rows) untouched');

-- idempotent: a stale JWT of the deleted user
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select lives_ok($$select public.delete_my_account()$$, 'second call with a stale JWT is a no-op');
select results_eq($$select (public.export_my_data())->'account'$$, array['null'::jsonb], 'export after deletion: no account');

-- pending invite only (no partner): deletion works and writes no notice
reset role;
set local role authenticated; set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select lives_ok($$select public.end_partnership(id) from public.partnerships where status = 'active' and partner_id = '33333333-3333-4333-8333-333333333333'$$, 'cleo unpairs from bob first (the client path that also sends the push)');
reset role;
select results_eq($$select count(*)::int from public.notification_outbox where type = 'partner_unpaired' and subject_id = '33333333-3333-4333-8333-333333333333'$$,
                  array[1], 'unpair-first: push queued while cleo still exists');
set local role authenticated; set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select lives_ok($$select public.end_partnership(id) from public.partnerships where status = 'active' and requester_id = '33333333-3333-4333-8333-333333333333'$$, 'cleo ends her own row too');
select ok((select invite_code from public.create_invite()) is not null, 'cleo creates a pending invite');
select lives_ok($$select public.delete_my_account()$$, 'cleo (pending invite only) deletes her account');
reset role;
select results_eq($$select count(*)::int from public.partner_notices where recipient_id = '22222222-2222-4222-8222-222222222222' and counterpart_name = 'Cleo'$$,
                  array[2], 'bob: one notice per unpair call (2 rows ended by cleo), none extra from the deletion');
select results_eq($$select count(*)::int from public.partnerships$$, array[0], 'no pairing rows of the deleted users remain');

select * from finish();
rollback;
