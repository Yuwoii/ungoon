-- B3 (migration 20261217000100): Android push address, iPhone + Android on one account, each device judged on its own.
-- Seed: alice (11111111) has bob (22222222) as ACTIVE partner; cleo (33333333) is unpaired.
-- now() is fixed inside the transaction, so time passes by moving received_at back as superuser.
begin;
create extension if not exists pgtap with schema extensions;
select * from no_plan();

select set_config('t.iphone',  'a1a1a1a1-0000-4000-8000-000000000001', true);
select set_config('t.android', 'a2a2a2a2-0000-4000-8000-000000000002', true);
select set_config('t.iphone2',  'a1a1a1a1-0000-4000-8000-000000000011', true);  -- the same iPhone after delete + reinstall
select set_config('t.iphone3',  'a1a1a1a1-0000-4000-8000-000000000012', true);
select set_config('t.android2', 'a2a2a2a2-0000-4000-8000-000000000022', true);
select set_config('t.fid',  'cXyZ_0123-abcdefGHIJKL', true);
select set_config('t.fid2', 'dXyZ_0123-abcdefGHIJKL', true);

create function pg_temp.as_user(p text) returns void language sql as $$
  select set_config('role', 'authenticated', true),
         set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true); $$;
create function pg_temp.alice() returns void language sql as $$ select pg_temp.as_user('11111111-1111-4111-8111-111111111111') $$;
create function pg_temp.bob()   returns void language sql as $$ select pg_temp.as_user('22222222-2222-4222-8222-222222222222') $$;
create function pg_temp.cleo()  returns void language sql as $$ select pg_temp.as_user('33333333-3333-4333-8333-333333333333') $$;
-- A check-in the way each app sends it: the iPhone leaves p_platform out (and p_web when null), Android names itself.
create function pg_temp.hb(p_device text, p_status text, p_modules int, p_web text default null) returns text[]
language plpgsql as $$
declare r jsonb;
begin
  if p_device like 't.android%' then
    r := public.record_heartbeat(current_setting(p_device)::uuid, now(), p_status::public.auth_status,
                                 0::smallint, 0::smallint, p_modules::smallint, 0::smallint, 0::smallint, '1.0 (1)',
                                 p_platform => 'android');
  elsif p_web is null then
    r := public.record_heartbeat(current_setting(p_device)::uuid, now(), p_status::public.auth_status,
                                 0::smallint, 0::smallint, p_modules::smallint, 0::smallint, 0::smallint, '1.0 (1)');
  else
    r := public.record_heartbeat(current_setting(p_device)::uuid, now(), p_status::public.auth_status,
                                 0::smallint, 0::smallint, p_modules::smallint, 0::smallint, 0::smallint, '1.0 (1)',
                                 p_web::public.web_blocker_state);
  end if;
  return array(select n->>'type' from jsonb_array_elements(r->'notifications') n);
end $$;
create function pg_temp.age(p_device text, p_by interval) returns void language sql as $$
  update public.heartbeats set received_at = received_at - p_by where device_id = current_setting(p_device)::uuid; $$;
-- Time passes: everything alice's server state remembers moves back.
create function pg_temp.pass(p_by interval) returns void language sql as $$
  update public.heartbeats set received_at = received_at - p_by where user_id = '11111111-1111-4111-8111-111111111111';
  update public.tamper_events set detected_at = detected_at - p_by, received_at = received_at - p_by, resolved_at = resolved_at - p_by
   where user_id = '11111111-1111-4111-8111-111111111111'; $$;
create function pg_temp.open_kinds() returns text[] language sql as $$
  select array(select kind::text from public.tamper_events
                where user_id = '11111111-1111-4111-8111-111111111111' and resolved_at is null order by kind::text); $$;
create function pg_temp.reset_alice() returns void language sql as $$
  delete from public.notification_outbox;
  delete from public.tamper_events where user_id = '11111111-1111-4111-8111-111111111111';
  delete from public.heartbeats where user_id = '11111111-1111-4111-8111-111111111111';
  update public.partnerships set accepted_at = now() - interval '40 days' where status = 'active'; $$;
grant execute on all functions in schema pg_temp to authenticated;

-- ================= 1. the installed iPhone app: same functions, same signatures =================
select results_eq($$select (p.proname::text || '(' || pg_get_function_arguments(p.oid) || ') ' || pg_get_function_result(p.oid)) collate "default"
                      from pg_proc p where p.pronamespace = 'public'::regnamespace
                       and p.proname in ('register_device_token', 'unregister_device_token', 'claim_device') order by p.proname$$,
  array['claim_device(p_device_id uuid) void',
        'register_device_token(p_device_id uuid, p_apns_token text, p_apns_env apns_environment DEFAULT ''sandbox''::apns_environment) void',
        'unregister_device_token(p_device_id uuid) void'], 'iPhone push calls: signature and result unchanged');
select results_eq($$select count(*)::int from pg_proc where pronamespace = 'public'::regnamespace and proname = 'record_heartbeat'$$,
  array[1], 'record_heartbeat: still one function, no overload');
select pg_temp.alice();
select lives_ok($$select public.register_device_token(current_setting('t.iphone')::uuid, repeat('a1', 32), 'production')$$, 'iPhone registers as before');
select results_eq($$select user_id::text, device_id::text, apns_token, apns_env::text from public.device_tokens$$,
  $$values ('11111111-1111-4111-8111-111111111111', current_setting('t.iphone'), repeat('a1', 32), 'production')$$,
  'the old columns read as before');
reset role;
select results_eq($$select platform::text, push_address is null, push_address_kind is null from public.device_tokens$$,
  $$values ('ios', true, true)$$, 'an iPhone row is platform ios with no Android fields');

-- ================= 2. register_android_push: grants, validation =================
select ok(not has_function_privilege('anon', 'public.register_android_push(uuid,text,public.push_address_kind)', 'execute'), 'anon: no execute');
select ok(has_function_privilege('authenticated', 'public.register_android_push(uuid,text,public.push_address_kind)', 'execute'), 'authenticated: may register');
select results_eq($$select prosecdef and proconfig @> array['search_path=""'] and prorettype = 'void'::regtype from pg_proc
                     where oid = 'public.register_android_push(uuid,text,public.push_address_kind)'::regprocedure$$,
  array[true], 'security definer, empty search_path, returns nothing');
set local role anon; set local request.jwt.claims = '{"role":"anon"}';
select throws_ok($$select public.register_android_push(gen_random_uuid(), current_setting('t.fid'))$$, '42501', null, 'anon: permission denied');
set local role authenticated; set local request.jwt.claims = '{"role":"authenticated"}';
select throws_ok($$select public.register_android_push(gen_random_uuid(), current_setting('t.fid'))$$, 'P0001', 'UG_AUTH_REQUIRED', 'no subject → UG_AUTH_REQUIRED');
select pg_temp.alice();
select throws_ok(format('select public.register_android_push(%L::uuid, %L)', current_setting('t.android'), bad), 'P0001', 'UG_INVALID_INPUT', why)
  from (values (null, 'null address refused'), ('', 'empty refused'), (repeat('a', 15), 'too short refused'),
               (repeat('a', 513), 'too long refused'), ('com.example.some.game', 'D7: a package name (dots) does not fit'),
               ('https://example/abcdefghijk', 'D7: a web address does not fit'), ('abcdefghij klmnopqrst', 'space refused'),
               ('abcdefghijklmnopqrst' || chr(10), 'line break refused'), ('abcdefghijklmnöpqrst', 'non-ASCII refused')) v(bad, why);
select throws_ok($$select public.register_android_push(null, current_setting('t.fid'))$$, 'P0001', 'UG_INVALID_INPUT', 'null device refused');
select throws_ok($$select public.register_android_push(gen_random_uuid(), current_setting('t.fid'), null)$$, 'P0001', 'UG_INVALID_INPUT', 'null kind refused');
select throws_ok($$select public.register_android_push(gen_random_uuid(), current_setting('t.fid'), 'apns')$$, '22P02', null, 'unknown kind refused');

-- ================= 3. one row per device, beside the iPhone =================
select lives_ok($$select public.register_android_push(current_setting('t.android')::uuid, current_setting('t.fid'))$$, 'alice adds her Android phone');
select lives_ok($$select public.register_android_push(current_setting('t.android')::uuid, current_setting('t.fid'))$$, 'same again (every app start)');
select lives_ok($$select public.register_android_push(current_setting('t.android')::uuid, repeat('x', 22) || ':APA91b' || repeat('Z', 134), 'fcm_token')$$, 'legacy registration id with its kind');
select lives_ok($$select public.register_android_push(current_setting('t.android')::uuid, current_setting('t.fid2'))$$, 'a new address replaces the old one');
reset role;
select results_eq($$select platform::text, push_address, push_address_kind::text, apns_token, apns_env::text from public.device_tokens
                     where user_id = '11111111-1111-4111-8111-111111111111' order by platform desc$$,
  $$values ('ios', null, null, repeat('a1', 32), 'production'), ('android', current_setting('t.fid2'), 'fid', null, null)$$,
  'one row per device, each with exactly the fields of its platform; the iPhone row is untouched');

-- the table itself refuses a mix
select throws_ok($$insert into public.device_tokens (user_id, device_id, platform, apns_token) values ('33333333-3333-4333-8333-333333333333', gen_random_uuid(), 'android', repeat('a', 64))$$, '23514', null, 'android row with an APNs token refused');
select throws_ok($$insert into public.device_tokens (user_id, device_id, platform, apns_env) values ('33333333-3333-4333-8333-333333333333', gen_random_uuid(), 'android', null)$$, '23514', null, 'android row without an address refused');
select throws_ok($$insert into public.device_tokens (user_id, device_id, apns_token, push_address, push_address_kind) values ('33333333-3333-4333-8333-333333333333', gen_random_uuid(), repeat('a', 64), repeat('b', 22), 'fid')$$, '23514', null, 'ios row with an Android address refused');
select throws_ok($$insert into public.device_tokens (user_id, device_id) values ('33333333-3333-4333-8333-333333333333', gen_random_uuid())$$, '23514', null, 'ios row without a token refused');
select throws_ok($$insert into public.device_tokens (user_id, device_id, platform, apns_env, push_address, push_address_kind) values ('33333333-3333-4333-8333-333333333333', gen_random_uuid(), 'android', null, current_setting('t.fid2'), 'fid')$$, '23505', null, 'one address, one row');

-- ================= 4. no direct access =================
select ok(not has_any_column_privilege('authenticated', 'public.device_tokens', 'INSERT') and not has_any_column_privilege('authenticated', 'public.device_tokens', 'UPDATE')
          and not has_table_privilege('authenticated', 'public.device_tokens', 'DELETE'), 'clients cannot write the table');
select ok(not has_column_privilege('authenticated', 'public.device_tokens', c, 'SELECT'), 'clients cannot read device_tokens.' || c)
  from unnest(array['platform', 'push_address', 'push_address_kind']) c;
select pg_temp.alice();
select throws_ok($$select push_address from public.device_tokens$$, '42501', null, 'not even the own address');
select throws_ok($$update public.device_tokens set push_address = repeat('a', 22)$$, '42501', null, 'direct update refused');
select pg_temp.bob();
select results_eq($$select count(*)::int from public.device_tokens$$, array[0], 'the partner sees no row');
select lives_ok($$select public.unregister_device_token(current_setting('t.android')::uuid)$$, 'bob unregisters alice''s install id: nothing happens');
select throws_ok($$select public.limit_notification_platform('{1}', 'android')$$, '42501', null, 'clients cannot redirect the outbox');
select throws_ok($$select * from ungoon_private.watched_check_in('11111111-1111-4111-8111-111111111111')$$, '42501', null, 'clients cannot ask for another person''s check-in');
reset role;
select results_eq($$select count(*)::int from public.device_tokens where user_id = '11111111-1111-4111-8111-111111111111'$$, array[2], 'alice still has both rows');

-- ================= 5. same phone, new account =================
select pg_temp.cleo();
select lives_ok($$select public.register_android_push(current_setting('t.android')::uuid, current_setting('t.fid2'))$$, 'cleo signs in on alice''s Android phone');
reset role;
select results_eq($$select user_id::text from public.device_tokens where push_address = current_setting('t.fid2')$$, array['33333333-3333-4333-8333-333333333333'], 'the address now belongs to cleo only');
select results_eq($$select platform::text from public.device_tokens where user_id = '11111111-1111-4111-8111-111111111111'$$, array['ios'], 'alice keeps her iPhone row, nothing else');
select pg_temp.alice();
select lives_ok($$select public.register_android_push('a3a3a3a3-0000-4000-8000-000000000003', current_setting('t.fid2'))$$, 'back to alice after clearing the app data (new install id, same address)');
select lives_ok($$select public.register_android_push('a4a4a4a4-0000-4000-8000-000000000004', current_setting('t.fid2'))$$, 'and again under the same account');
reset role;
select results_eq($$select user_id::text, device_id::text from public.device_tokens where platform = 'android'$$,
  $$values ('11111111-1111-4111-8111-111111111111', 'a4a4a4a4-0000-4000-8000-000000000004')$$, 'one row per address, the newest install');
select pg_temp.cleo();
select lives_ok($$select public.claim_device('a4a4a4a4-0000-4000-8000-000000000004')$$, 'claim_device works for an Android install');
reset role;
select results_eq($$select count(*)::int from public.device_tokens where platform = 'android'$$, array[0], '…and removed the other account''s row');
select pg_temp.alice();
select lives_ok($$select public.register_android_push(current_setting('t.android')::uuid, current_setting('t.fid'))$$, 'alice registers again');
select lives_ok($$select public.unregister_device_token(current_setting('t.android')::uuid)$$, 'sign-out uses the shared unregister_device_token');
reset role;
select results_eq($$select array_agg(platform::text) from public.device_tokens where user_id = '11111111-1111-4111-8111-111111111111'$$, $$values (array['ios'])$$, 'only the iPhone is left');
insert into auth.users (instance_id, id, aud, role, email, created_at, updated_at)
  values ('00000000-0000-0000-0000-000000000000', '44444444-4444-4444-8444-444444444444', 'authenticated', 'authenticated', 'dana@ungoon.test', now(), now());
select pg_temp.as_user('44444444-4444-4444-8444-444444444444');
select throws_ok($$select public.register_android_push(current_setting('t.iphone')::uuid, current_setting('t.fid'))$$, 'P0001', 'UG_PROFILE_REQUIRED', 'no profile → refused');
reset role;
select results_eq($$select count(*)::int from public.device_tokens where device_id = current_setting('t.iphone')::uuid$$, array[1], 'a refused call removed nothing');

-- ================= 6. permission lost: per device =================
reset role;
select pg_temp.reset_alice();
select pg_temp.alice();
select is(pg_temp.hb('t.iphone', 'approved', 2), '{}'::text[], 'iPhone protects');
select is(pg_temp.hb('t.android', 'not_determined', 0), '{}'::text[], 'a new Android phone without access is not a loss');
select is(pg_temp.hb('t.android', 'denied', 0), '{}'::text[], 'nor when the person says no');
reset role;
select is(pg_temp.open_kinds(), '{}'::text[], 'no episode, no alert');
select results_eq($$select count(*)::int from public.notification_outbox$$, array[0], 'the partner is told nothing');
select pg_temp.alice();
select is(pg_temp.hb('t.android', 'approved', 1), '{}'::text[], 'Android set up');
select is(pg_temp.hb('t.android', 'denied', 1), array['auth_revoked'], 'Android switched off → alert');
select is(pg_temp.hb('t.android', 'denied', 1), '{}'::text[], 'still off → no second alert');
select is(pg_temp.hb('t.iphone', 'approved', 2), '{}'::text[], 'the iPhone being fine does not end it');
reset role;
select is(pg_temp.open_kinds(), array['auth_revoked'], 'the episode is still open');
select pg_temp.alice();
select is(pg_temp.hb('t.android', 'approved', 1), array['protection_restored'], 'the Android phone itself ends it');
reset role;
select is(pg_temp.open_kinds(), '{}'::text[], 'closed');

-- both off, one comes back
reset role;
select pg_temp.reset_alice();
select pg_temp.alice();
select pg_temp.hb('t.iphone', 'approved', 2), pg_temp.hb('t.android', 'approved', 1);
select is(pg_temp.hb('t.iphone', 'denied', 2), array['auth_revoked'], 'iPhone off → alert');
select is(pg_temp.hb('t.android', 'denied', 1), array['auth_revoked'], 'Android off too → told as well, it is a second phone');
select is(pg_temp.hb('t.android', 'denied', 1), '{}'::text[], '…once');
select is(pg_temp.hb('t.iphone', 'approved', 2), '{}'::text[], 'iPhone back, Android still off → nothing yet');
select is(pg_temp.hb('t.android', 'approved', 1), array['protection_restored'], 'both back → told once');

-- a phone that was switched off and then disappeared does not hold the episode for ever
select pg_temp.hb('t.android', 'denied', 1);
reset role;
select pg_temp.age('t.android', interval '37 hours');
update public.tamper_events set detected_at = detected_at - interval '37 hours', received_at = received_at - interval '37 hours' where resolved_at is null;
select pg_temp.alice();
select is(pg_temp.hb('t.iphone', 'approved', 2), '{}'::text[], 'after 36 h without that phone: no false "protection is back on"');
reset role;
select is(pg_temp.open_kinds(), '{}'::text[], '…but the episode is closed');
select pg_temp.age('t.android', interval '1 hour');
select pg_temp.alice();
select is(public.report_tamper_event('auth_revoked', now())->>'notify', 'true', 'a later loss on the iPhone');
select is(pg_temp.hb('t.iphone', 'approved', 2), array['protection_restored'], '…and its end are told, the vanished phone does not matter');
reset role;

-- the iPhone reports the loss itself (report_tamper_event has no device)
reset role;
select pg_temp.reset_alice();
select pg_temp.alice();
select pg_temp.hb('t.iphone', 'approved', 2), pg_temp.hb('t.android', 'approved', 1);
reset role;
select pg_temp.age('t.iphone', interval '1 hour'), pg_temp.age('t.android', interval '1 hour');
select pg_temp.alice();
select is(public.report_tamper_event('auth_revoked', now())->>'notify', 'true', 'iPhone reports the loss');
select is(pg_temp.hb('t.android', 'approved', 1), '{}'::text[], 'Android fine, iPhone not heard since → stays open');
select is(pg_temp.hb('t.iphone', 'denied', 2), '{}'::text[], 'iPhone check-in joins the episode');
select is(pg_temp.hb('t.android', 'approved', 1), '{}'::text[], 'Android fine again → still open');
select is(pg_temp.hb('t.iphone', 'approved', 2), array['protection_restored'], 'iPhone back → told');

-- one iPhone alone: exactly as before
reset role;
select pg_temp.reset_alice();
select pg_temp.alice();
select is(pg_temp.hb('t.iphone', 'approved', 2), '{}'::text[], 'alone: approved');
select is(pg_temp.hb('t.iphone', 'denied', 2, 'off'), array['auth_revoked', 'web_blocker_off'], 'alone: denied + Safari list off → both');
select is(pg_temp.hb('t.iphone', 'approved', 2, 'on'), array['protection_restored', 'protection_restored'], 'alone: both back');
select is(public.report_tamper_event('auth_revoked', now())->>'notify', 'true', 'alone: own report');
select is(pg_temp.hb('t.iphone', 'approved', 2), array['protection_restored'], 'alone: approved ends an own report');
-- PA-8 survives: without consent the end of a Safari-list episode is not told
reset role;
update public.profiles set partner_view = 'overall' where id = '11111111-1111-4111-8111-111111111111';
select pg_temp.alice();
select is(pg_temp.hb('t.iphone', 'approved', 2, 'off'), array['web_blocker_off'], 'PA-8: off still opens the episode');
select is(pg_temp.hb('t.iphone', 'approved', 2, 'on'), '{}'::text[], 'PA-8: without consent the restore is not told');
reset role;
update public.profiles set partner_view = 'per_module' where id = '11111111-1111-4111-8111-111111111111';

-- ================= 6b. delete + reinstall: a new device_id on the same platform =================
-- One phone: the answers of 20261215000200, the version the installed iPhone app was tested with.
create function pg_temp.fresh() returns void language sql as $$ select pg_temp.reset_alice(), pg_temp.alice() $$;
reset role;
select pg_temp.fresh();
select pg_temp.hb('t.iphone', 'approved', 2);
select is(pg_temp.hb('t.iphone', 'denied', 2), array['auth_revoked'], 'reinstall: access off → alert');
reset role; select pg_temp.pass(interval '1 hour'), pg_temp.alice();
select is(pg_temp.hb('t.iphone2', 'approved', 2), array['protection_restored'], 'reinstalled with access → the partner is told at once');
reset role;
select is(pg_temp.open_kinds(), '{}'::text[], '…the dead install holds nothing open');
select pg_temp.bob();
select results_eq($$select silent, auth_status::text from public.partner_overview()$$, $$values (false, 'approved')$$, 'the partner sees the new install');
reset role; select pg_temp.pass(interval '5 hours'), pg_temp.alice();
select is(pg_temp.hb('t.iphone2', 'denied', 2), array['auth_revoked'], 'access off again 5 h later → alert again');
reset role; select pg_temp.pass(interval '1 hour'), pg_temp.alice();
select is(pg_temp.hb('t.iphone2', 'approved', 2), array['protection_restored'], '…and back on again');

-- loss reported by report_tamper_event, then a reinstall with access
reset role; select pg_temp.fresh();
select pg_temp.hb('t.iphone', 'approved', 2);
reset role; select pg_temp.pass(interval '1 hour'), pg_temp.alice();
select is(public.report_tamper_event('auth_revoked', now())->>'notify', 'true', 'the old install reports the loss itself');
select is(pg_temp.hb('t.iphone2', 'approved', 2), array['protection_restored'], 'reinstalled with access → told');
-- reinstall first, then a report, then access
reset role; select pg_temp.fresh();
select pg_temp.hb('t.iphone', 'approved', 2);
reset role; select pg_temp.pass(interval '1 hour'), pg_temp.alice();
select is(pg_temp.hb('t.iphone2', 'approved', 2), '{}'::text[], 'a healthy reinstall says nothing');
reset role; select pg_temp.pass(interval '1 hour'), pg_temp.alice();
select is(public.report_tamper_event('auth_revoked', now())->>'notify', 'true', 'the new install reports a loss');
select is(pg_temp.hb('t.iphone2', 'approved', 2), array['protection_restored'], '…and its end is told, the healthy old row does not block it');

-- reinstall without access (phone test of build 7: "partner warned protection off")
reset role; select pg_temp.fresh();
select pg_temp.hb('t.iphone', 'approved', 2);
reset role; select pg_temp.pass(interval '1 hour'), pg_temp.alice();
select is(pg_temp.hb('t.iphone2', 'not_determined', 0), array['auth_revoked'], 'reinstalled without access → the partner is warned at once');
select is(pg_temp.hb('t.iphone2', 'denied', 0), '{}'::text[], '…once');
reset role;
select is(pg_temp.open_kinds(), array['auth_revoked'], 'the episode is open');
select pg_temp.bob();
select results_eq($$select silent, auth_status::text from public.partner_overview()$$, $$values (false, 'denied')$$, 'the partner sees the new install, not "approved" from the dead one');
select pg_temp.alice();
select is(pg_temp.hb('t.iphone3', 'not_determined', 0), '{}'::text[], 'reinstalled once more, still no access → no second alert');
select is(pg_temp.hb('t.iphone3', 'approved', 2), array['protection_restored'], 'access given → told');

-- the same with an iPhone beside it, for Android
reset role; select pg_temp.fresh();
select pg_temp.hb('t.iphone', 'approved', 2), pg_temp.hb('t.android', 'approved', 1);
reset role; select pg_temp.pass(interval '1 hour'), pg_temp.alice();
select is(pg_temp.hb('t.android2', 'not_determined', 0), array['auth_revoked'], 'Android reinstalled without access → alert');
select is(pg_temp.hb('t.iphone', 'approved', 2), '{}'::text[], 'the healthy iPhone does not end it');
select is(pg_temp.hb('t.android2', 'approved', 1), array['protection_restored'], 'access on the new install ends it');
reset role;
select results_eq($$select platform::text, install_role::text from public.heartbeats where user_id = '11111111-1111-4111-8111-111111111111' order by 1, 2$$,
  $$values ('android', 'current'), ('android', 'replaced'), ('ios', 'current')$$, 'only the old Android install counts as replaced');

-- two iPhones really in use (iPhone + iPad): the second one looks like a reinstall until the first checks in again
reset role; select pg_temp.fresh();
select pg_temp.hb('t.iphone', 'approved', 2);
reset role; select pg_temp.pass(interval '1 hour'), pg_temp.alice();
select is(pg_temp.hb('t.iphone2', 'not_determined', 0), array['auth_revoked'], 'second iPhone without access: alert, as before B3 (accepted)');
reset role; select pg_temp.pass(interval '1 hour'), pg_temp.alice();
select is(pg_temp.hb('t.iphone', 'approved', 2), array['protection_restored'], 'the first one checks in → it was no reinstall, told');
select is(pg_temp.hb('t.iphone2', 'not_determined', 0), '{}'::text[], 'no more alerts from the second one (before B3: every time)');

-- a fresh loss is told even while another phone holds an episode open
reset role; select pg_temp.fresh();
select pg_temp.hb('t.iphone', 'approved', 2), pg_temp.hb('t.android', 'approved', 1);
select is(pg_temp.hb('t.android', 'denied', 1), array['auth_revoked'], 'Android off → alert');
reset role; select pg_temp.pass(interval '1 hour'), pg_temp.alice();
select is(pg_temp.hb('t.iphone', 'approved', 2), '{}'::text[], 'iPhone fine, the episode stays');
reset role; select pg_temp.pass(interval '4 hours'), pg_temp.alice();
select is(pg_temp.hb('t.iphone', 'denied', 2), array['auth_revoked'], 'now the iPhone is switched off too → told');
select is(pg_temp.hb('t.iphone', 'denied', 2), '{}'::text[], '…once');
reset role; select pg_temp.pass(interval '1 hour'), pg_temp.alice();
select is(pg_temp.hb('t.iphone', 'approved', 2), '{}'::text[], 'iPhone back, Android still off → not "back on"');
reset role; select pg_temp.pass(interval '1 hour'), pg_temp.alice();
select is(pg_temp.hb('t.iphone', 'denied', 2), array['auth_revoked'], 'iPhone off again, Android not heard in between → told');
-- its own report a moment earlier is not a second alert, even with a vanished phone in the table
reset role; select pg_temp.fresh();
select pg_temp.hb('t.android', 'approved', 1), pg_temp.hb('t.android', 'denied', 1);
reset role; select pg_temp.pass(interval '40 hours'), pg_temp.alice();
select is(pg_temp.hb('t.iphone', 'approved', 2), '{}'::text[], 'the vanished phone no longer holds the episode');
reset role; select pg_temp.pass(interval '1 hour'), pg_temp.alice();
select is(public.report_tamper_event('auth_revoked', now())->>'notify', 'true', 'iPhone reports its loss');
select is(pg_temp.hb('t.iphone', 'denied', 2), '{}'::text[], '…and its check-in adds no second alert');

-- a phone that vanished switched off and comes back still off: told again only when nothing else protects (review 2 #2)
reset role; select pg_temp.fresh();
select pg_temp.hb('t.iphone', 'approved', 2), pg_temp.hb('t.android', 'approved', 1);
select is(pg_temp.hb('t.android', 'denied', 1), array['auth_revoked'], 'Android off → alert');
reset role; select pg_temp.pass(interval '37 hours'), pg_temp.alice();
select is(pg_temp.hb('t.iphone', 'approved', 2), '{}'::text[], '37 h without it: the episode ends silently');
select is(pg_temp.hb('t.android', 'denied', 1), '{}'::text[], 'it comes back, still off, the iPhone protects → the partner already knows');
reset role; select pg_temp.pass(interval '1 hour'), pg_temp.alice();
select is(pg_temp.hb('t.iphone', 'approved', 0), '{}'::text[], 'modules switched off on the iPhone');
select is(pg_temp.hb('t.android', 'denied', 1), array['auth_revoked'], 'now nothing else protects → the partner is told');
select is(pg_temp.hb('t.android', 'denied', 1), '{}'::text[], '…once');

-- ================= 7. silence: the watch follows the device that protects =================
create function pg_temp.scan() returns int language sql as $$ select (public.watchdog_scan()->>'new_silence_events')::int $$;

-- 7a. a second phone without modules neither hides nor ends the silence of the protecting one
reset role;
select pg_temp.reset_alice();
select pg_temp.alice();
select pg_temp.hb('t.iphone', 'approved', 2);
reset role;
select pg_temp.age('t.iphone', interval '37 hours');
select pg_temp.alice();
select pg_temp.hb('t.android', 'not_determined', 0);
reset role;
select is(pg_temp.scan(), 1, 'iPhone with modules silent 37 h, empty Android phone active → one alert');
select is(pg_temp.scan(), 0, 'second run → no second alert');
update public.notification_outbox set claimed_at = now(), sent_at = now();
select pg_temp.alice();
select is(pg_temp.hb('t.android', 'not_determined', 0), '{}'::text[], 'the empty phone checks in: no false "back online"');
reset role;
select is(pg_temp.open_kinds(), array['heartbeat_missing'], 'the episode stays open (no on/off flapping)');
select is(pg_temp.scan(), 0, '…and is not opened again');
select pg_temp.bob();
select results_eq($$select silent, auth_status::text, last_check_in_at = now() - interval '37 hours' from public.partner_overview()$$,
  $$values (true, 'approved', true)$$, 'the partner sees the protecting phone: silent, its own state, its own time');
select pg_temp.alice();
select is(pg_temp.hb('t.android', 'approved', 1), array['back_online'], 'modules on the new phone → back online');
reset role;
select is(pg_temp.open_kinds(), '{}'::text[], 'closed');

-- 7b. the old phone, put away, sold or signed out, raises nothing once the new one protects
select pg_temp.age('t.iphone', interval '30 days');
select is(pg_temp.scan(), 0, 'old phone long gone, new phone protecting → no alert');
select pg_temp.bob();
select results_eq($$select silent, last_check_in_at = now() from public.partner_overview()$$, $$values (false, true)$$, 'the partner sees the new phone');
select pg_temp.alice();
select pg_temp.hb('t.android', 'approved', 0);
reset role;
select is(pg_temp.scan(), 0, 'modules switched off on the new phone: the old one is not dug up again');
select pg_temp.age('t.android', interval '37 hours');
select is(pg_temp.scan(), 0, 'decision 3a: nothing on, then silent → no alert');
select pg_temp.alice();
select pg_temp.hb('t.android', 'approved', 1);
reset role;
select pg_temp.age('t.android', interval '37 hours');
select is(pg_temp.scan(), 1, 'the phone that protects now goes silent → alert');

-- 7c. the accepted gap, written down as a test
reset role;
select pg_temp.reset_alice();
select pg_temp.alice();
select pg_temp.hb('t.android', 'approved', 1), pg_temp.hb('t.iphone', 'approved', 2);
reset role;
select pg_temp.age('t.android', interval '37 hours');
select is(pg_temp.scan(), 0, 'both protecting, one silent, the other active → no alert (trade-off)');
select results_eq($$select count(*)::int from public.heartbeats where watched and user_id = '11111111-1111-4111-8111-111111111111'$$, array[1], 'one watched device per person');
select pg_temp.age('t.iphone', interval '37 hours');
select is(pg_temp.scan(), 1, 'both silent → alert');

-- 7d. rows from before the migration (no flag) follow the old rule
reset role;
select pg_temp.reset_alice();
insert into public.heartbeats (user_id, device_id, sent_at, received_at, auth_status, shields_expected_count, shields_applied_count, enabled_nudge_count, app_version) values
  ('11111111-1111-4111-8111-111111111111', current_setting('t.iphone')::uuid, now(), now() - interval '50 hours', 'approved', 0, 0, 2, '1.0 (1)'),
  ('11111111-1111-4111-8111-111111111111', gen_random_uuid(), now(), now() - interval '1 hour', 'approved', 0, 0, 0, '1.0 (1)');
select is(pg_temp.scan(), 0, 'an old row with modules does not raise an alert on the day of the deploy');

-- 7e. a phone without access protects nothing: it neither takes the watch nor ends a silence
reset role; select pg_temp.fresh();
select pg_temp.hb('t.iphone', 'approved', 2);
select is(pg_temp.hb('t.android', 'not_determined', 2), '{}'::text[], 'Android with modules on but without access');
reset role;
select results_eq($$select platform::text from public.heartbeats where watched and user_id = '11111111-1111-4111-8111-111111111111'$$, array['ios'], 'the iPhone stays the watched one');
select pg_temp.pass(interval '37 hours'), pg_temp.alice();
select is(pg_temp.hb('t.android', 'denied', 2), '{}'::text[], 'Android checks in, still without access');
reset role;
select is(pg_temp.scan(), 1, 'the silent iPhone is reported');
update public.notification_outbox set claimed_at = now(), sent_at = now();
select pg_temp.alice();
select is(pg_temp.hb('t.android', 'denied', 2), '{}'::text[], '…and that phone does not end the silence');
-- one phone with modules on that loses access is still watched
reset role; select pg_temp.fresh();
select pg_temp.hb('t.iphone', 'approved', 2), pg_temp.hb('t.iphone', 'denied', 2);
reset role; select pg_temp.pass(interval '37 hours');
select is(pg_temp.scan(), 1, 'access lost, then silent → silence alert as before');
-- reinstall without access but with modules on: the alert comes at once, and its silence is noticed too
reset role; select pg_temp.fresh();
select pg_temp.hb('t.iphone', 'approved', 2);
select is(pg_temp.hb('t.iphone2', 'denied', 2), array['auth_revoked'], 'reinstalled, modules on, no access → alert');
reset role; select pg_temp.pass(interval '37 hours');
select is(pg_temp.scan(), 1, '…then silent → alert');

-- 7f. modules switched off on the watched phone: the other protecting phone is watched, if it was heard from lately
reset role; select pg_temp.fresh();
select pg_temp.hb('t.android', 'approved', 3);
reset role; select pg_temp.pass(interval '10 hours'), pg_temp.alice();
select pg_temp.hb('t.iphone', 'approved', 1), pg_temp.hb('t.iphone', 'approved', 0);
reset role;
select is(pg_temp.scan(), 0, 'Android heard 10 h ago → no alert yet');
select pg_temp.pass(interval '27 hours'), pg_temp.alice();
select pg_temp.hb('t.iphone', 'approved', 0);
reset role;
select is(pg_temp.scan(), 1, 'Android silent for 37 h, the iPhone protects nothing → alert');
-- the accepted gap: silent for longer than 36 h already at that moment = maybe in a drawer
select pg_temp.fresh();
select pg_temp.hb('t.android', 'approved', 3);
reset role; select pg_temp.pass(interval '37 hours'), pg_temp.alice();
select pg_temp.hb('t.iphone', 'approved', 1), pg_temp.hb('t.iphone', 'approved', 0);
reset role;
select is(pg_temp.scan(), 0, 'Android already silent for 37 h when the iPhone switches its modules off → no alert (trade-off)');

-- ================= 8. outbox: retry one platform =================
insert into public.notification_outbox (type, recipient_id, subject_id, module_owner_id)
  values ('partner_paired', '22222222-2222-4222-8222-222222222222', '11111111-1111-4111-8111-111111111111', '11111111-1111-4111-8111-111111111111');
set local role service_role; set local request.jwt.claims = '{"role":"service_role"}';
select is(public.limit_notification_platform((select array_agg(id) from public.notification_outbox), 'android'), 0, 'only a claimed row can be limited');
select results_eq($$select only_platform::text from public.claim_notifications()$$, array[null::text], 'a fresh row goes to every device');
select is(public.limit_notification_platform((select array_agg(id) from public.notification_outbox), 'android'), 1, 'partly failed → limited');
select is(public.finish_notifications('{}', (select array_agg(id) from public.notification_outbox)), 1, 'released');
select results_eq($$select only_platform::text from public.claim_notifications()$$, array['android'], 'the retry carries the platform');
reset role;

-- ================= 9b. second review (b3-second-review.json) =================
-- #1 the watch does not outlive the pairing: a watched phone silent since BEFORE this pairing does not count when
--    another phone checked in since (the newest check-in counts, as before B3)
reset role; select pg_temp.fresh();
select pg_temp.hb('t.iphone', 'approved', 1), pg_temp.hb('t.android', 'approved', 0);
reset role; select pg_temp.pass(interval '73 hours'), pg_temp.alice();
select pg_temp.hb('t.android', 'approved', 0);
reset role;
update public.partnerships set accepted_at = now() - interval '1 minute' where status = 'active';  -- paired again just now
select pg_temp.bob();
select results_eq($$select silent, last_check_in_at = now() from public.partner_overview()$$, $$values (false, true)$$,
  '#1: new pairing, the phone that checks in counts, not the old watched one');
reset role;
update public.partnerships set accepted_at = now() - interval '48 hours' where status = 'active';  -- two days later…
select pg_temp.age('t.iphone', interval '48 hours');
select is(pg_temp.scan(), 0, '#1: …the Android phone checks in daily, nothing on → no silence alert (decision 3a)');
select pg_temp.alice();
select pg_temp.hb('t.iphone', 'approved', 1);
reset role;
select pg_temp.age('t.iphone', interval '37 hours');
select is(pg_temp.scan(), 1, '#1: the old phone checks in during this pairing → watched again, its silence counts');
-- one iPhone alone: unchanged (silent since before the pairing = silent in the partner view, alert 36 h after pairing)
reset role; select pg_temp.fresh();
select pg_temp.hb('t.iphone', 'approved', 1);
reset role; select pg_temp.pass(interval '73 hours');
update public.partnerships set accepted_at = now() - interval '1 minute' where status = 'active';
select pg_temp.bob();
select results_eq($$select silent from public.partner_overview()$$, array[true], '#1: one iPhone, re-paired: silent as before');
reset role;
select is(pg_temp.scan(), 0, '#1: one iPhone: no alert before 36 h after pairing, as before');
update public.partnerships set accepted_at = now() - interval '37 hours' where status = 'active';
select is(pg_temp.scan(), 1, '#1: one iPhone: alert 36 h after pairing, as before');

-- #2 a phone in a drawer that wakes up still switched off is not told again and again while another phone protects
reset role; select pg_temp.fresh();
select pg_temp.hb('t.android', 'approved', 1), pg_temp.hb('t.iphone', 'approved', 2);
select is(pg_temp.hb('t.iphone', 'denied', 2), array['auth_revoked'], '#2: iPhone switched off → told once');
reset role; select pg_temp.pass(interval '37 hours'), pg_temp.alice();
select is(pg_temp.hb('t.android', 'approved', 1), '{}'::text[], '#2: iPhone away 37 h → episode ends silently');
select is(pg_temp.hb('t.iphone', 'denied', 2), '{}'::text[], '#2: it wakes, still off, Android protects → not told again');
reset role; select pg_temp.pass(interval '30 hours'), pg_temp.alice();
select pg_temp.hb('t.android', 'approved', 1);
reset role; select pg_temp.pass(interval '37 hours'), pg_temp.alice();
select pg_temp.hb('t.android', 'approved', 1);
select is(pg_temp.hb('t.iphone', 'denied', 2), '{}'::text[], '#2: …nor on the next wake-up');
reset role;
select results_eq($$select count(*)::int from public.notification_outbox where type = 'auth_revoked'$$, array[1], '#2: one alert in all');
select pg_temp.pass(interval '37 hours'), pg_temp.alice();
select is(pg_temp.hb('t.iphone', 'denied', 2), array['auth_revoked'], '#2: nothing else protects any more → told');

-- #6 a report while the reporting phone was silent for 36 h: the other phone's check-in does not say "back on"
reset role; select pg_temp.fresh();
select pg_temp.hb('t.iphone', 'approved', 2), pg_temp.hb('t.android', 'approved', 1);
reset role; select pg_temp.age('t.android', interval '40 hours'), pg_temp.alice();
select is(public.report_tamper_event('auth_revoked', now())->>'notify', 'true', '#6: a report (no device), Android silent 40 h');
reset role; select pg_temp.pass(interval '1 hour'), pg_temp.alice();
select is(pg_temp.hb('t.iphone', 'approved', 2), '{}'::text[], '#6: iPhone fine 1 h later → no false "protection is back on"');
reset role;
select is(pg_temp.open_kinds(), array['auth_revoked'], '#6: the episode stays open');
select pg_temp.pass(interval '36 hours'), pg_temp.alice();
select is(pg_temp.hb('t.iphone', 'approved', 2), '{}'::text[], '#6: 36 h after the report it ends by time, silently');
reset role;
select is(pg_temp.open_kinds(), '{}'::text[], '#6: closed');

-- #7 one iPhone: a report stored while an approved check-in ran (the race) is not closed and told again
reset role; select pg_temp.fresh();
select pg_temp.hb('t.iphone', 'approved', 2);
reset role;
insert into public.tamper_events (user_id, kind, detected_at, received_at)
  values ('11111111-1111-4111-8111-111111111111', 'auth_revoked', now() - interval '1 minute', now() - interval '1 minute');
select pg_temp.alice();
select is(pg_temp.hb('t.iphone', 'denied', 2), '{}'::text[], '#7: one iPhone: the open episode is joined, no second alert (as before B3)');
reset role;
select results_eq($$select count(*)::int from public.tamper_events where user_id = '11111111-1111-4111-8111-111111111111' and kind = 'auth_revoked'$$,
  array[1], '#7: still one episode');

-- #4 at most 10 Android addresses per account, the iPhone row untouched
reset role;
delete from public.device_tokens where user_id = '11111111-1111-4111-8111-111111111111' and platform = 'android';
alter table public.device_tokens disable trigger device_tokens_touch;
create function pg_temp.reg(i int) returns void language plpgsql as $$
begin
  perform pg_temp.alice();
  perform public.register_android_push(('a5a5a5a5-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid, 'fidReview2_' || lpad(i::text, 12, '0'));
  perform set_config('role', 'postgres', true);
  update public.device_tokens set updated_at = updated_at - interval '1 minute' where platform = 'android';
end $$;
select pg_temp.reg(i) from generate_series(1, 12) i;
reset role;
alter table public.device_tokens enable trigger device_tokens_touch;
select results_eq($$select count(*)::int from public.device_tokens where user_id = '11111111-1111-4111-8111-111111111111' and platform = 'android'$$,
  array[10], '#4: 12 Android installs registered → the newest 10 kept');
select results_eq($$select count(*)::int from public.device_tokens where user_id = '11111111-1111-4111-8111-111111111111' and platform = 'android'
                     and push_address in ('fidReview2_000000000001', 'fidReview2_000000000002')$$, array[0], '#4: the two oldest removed');
select results_eq($$select count(*)::int from public.device_tokens where user_id = '11111111-1111-4111-8111-111111111111' and platform = 'ios'$$,
  array[1], '#4: the iPhone row is untouched');

-- #8 register_device_token on an install id that holds an Android row: becomes a clean iPhone row, no constraint error
select pg_temp.alice();
select lives_ok($$select public.register_device_token('a5a5a5a5-0000-4000-8000-000000000012', repeat('c1', 32), 'production')$$,
  '#8: register_device_token over an Android row works');
reset role;
select results_eq($$select platform::text, push_address is null, push_address_kind is null, apns_token = repeat('c1', 32) from public.device_tokens
                     where device_id = 'a5a5a5a5-0000-4000-8000-000000000012'$$, $$values ('ios', true, true, true)$$, '#8: a clean iPhone row');

-- ================= 9. export and deletion: Google only, Apple + Google =================
-- cleo: Google only. bob: Apple + Google on one account.
delete from auth.identities where user_id in ('22222222-2222-4222-8222-222222222222', '33333333-3333-4333-8333-333333333333');
insert into auth.identities (id, user_id, provider_id, identity_data, provider, created_at, updated_at) values
  (gen_random_uuid(), '33333333-3333-4333-8333-333333333333', 'g-cleo', '{"sub":"g-cleo","email":"cleo@ungoon.test","full_name":"Cleo G","picture":"p"}', 'google', now(), now()),
  (gen_random_uuid(), '22222222-2222-4222-8222-222222222222', 'a-bob', '{"sub":"a-bob","email":"bob@ungoon.test"}', 'apple', now() - interval '1 day', now()),
  (gen_random_uuid(), '22222222-2222-4222-8222-222222222222', 'g-bob', '{"sub":"g-bob","email":"bob@ungoon.test"}', 'google', now(), now());
select pg_temp.cleo();
select public.register_android_push(current_setting('t.android')::uuid, current_setting('t.fid'));
select public.record_heartbeat(current_setting('t.android')::uuid, now(), 'approved', 0::smallint, 0::smallint, 1::smallint, 0::smallint, 0::smallint, '1.0 (1)');
select results_eq($$select d->>'platform', d->>'push_address_kind', d->'apns_env' from jsonb_array_elements(public.export_my_data()->'devices') d$$,
  $$values ('android', 'fid', 'null'::jsonb)$$, 'export: the Android device');
select ok(position(current_setting('t.fid') in public.export_my_data()::text) = 0, 'export: the push address is left out, like the APNs token');
select results_eq($$select m->>'provider', m->>'email', m->>'name', m->>'picture' from jsonb_array_elements(public.export_my_data()->'account'->'sign_in_methods') m$$,
  $$values ('google', 'cleo@ungoon.test', 'Cleo G', 'p')$$, 'export: Google sign-in with what Google sent');
select results_eq($$select h->>'watched', h->>'auth_lost', h->>'platform', h->>'install_role' from jsonb_array_elements(public.export_my_data()->'heartbeats') h$$, $$values ('true', 'false', 'ios', 'current')$$, 'export: the new heartbeat columns');
select lives_ok($$select public.delete_my_account()$$, 'Google only: account deleted');
select pg_temp.bob();
select results_eq($$select m->>'provider' from jsonb_array_elements(public.export_my_data()->'account'->'sign_in_methods') m$$, array['apple', 'google'], 'export: both sign-in methods');
select lives_ok($$select public.register_android_push(current_setting('t.android')::uuid, current_setting('t.fid'))$$, 'bob registers an Android phone');
select lives_ok($$select public.register_device_token('b1b1b1b1-0000-4000-8000-000000000001', repeat('b1', 32), 'production')$$, '…and an iPhone');
select lives_ok($$select public.delete_my_account()$$, 'Apple + Google: account deleted');
reset role;
select is((select count(*)::int from auth.users where id in ('22222222-2222-4222-8222-222222222222', '33333333-3333-4333-8333-333333333333'))
        + (select count(*)::int from auth.identities where user_id in ('22222222-2222-4222-8222-222222222222', '33333333-3333-4333-8333-333333333333'))
        + (select count(*)::int from public.profiles where id in ('22222222-2222-4222-8222-222222222222', '33333333-3333-4333-8333-333333333333'))
        + (select count(*)::int from public.device_tokens where user_id in ('22222222-2222-4222-8222-222222222222', '33333333-3333-4333-8333-333333333333'))
        + (select count(*)::int from public.heartbeats where user_id in ('22222222-2222-4222-8222-222222222222', '33333333-3333-4333-8333-333333333333')),
  0, 'nothing of either account is left: user, identities, profile, push rows, heartbeats');

select * from finish();
rollback;
