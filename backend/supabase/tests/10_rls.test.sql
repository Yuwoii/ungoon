-- RLS matrix (backend/README.md): every rule positively AND negatively — owner, active partner, other user,
-- anon, and the ex-partner after unpairing (PA-5). Roles are switched with SET LOCAL ROLE + request.jwt.claims.
-- Seed: alice (11111111) has bob (22222222) as ACTIVE partner; cleo (33333333) is unpaired.
begin;
create extension if not exists pgtap with schema extensions;
select * from no_plan();

-- fixtures (as postgres); the seeded pairing is dated 1 h back so fixture events fall inside it
update public.partnerships set accepted_at = now() - interval '1 hour' where status = 'active';
insert into public.device_tokens (user_id, device_id, apns_token) values
  ('11111111-1111-4111-8111-111111111111', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', repeat('a', 64)),
  ('22222222-2222-4222-8222-222222222222', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', repeat('b', 64));
insert into public.heartbeats (user_id, device_id, sent_at, auth_status, shields_expected_count, shields_applied_count, app_version)
  values ('11111111-1111-4111-8111-111111111111', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', now(), 'approved', 3, 3, '0.1.0');
insert into public.tamper_events (user_id, kind, detected_at) values ('11111111-1111-4111-8111-111111111111', 'auth_revoked', now() - interval '1 minute');
insert into public.module_states (user_id, module_kind, enabled, level) values ('11111111-1111-4111-8111-111111111111', 'gambling', true, 'lockdown');
insert into public.unlock_requests (requester_id, partner_id, partnership_id, module_kind, level, requested_minutes, expires_at)
  select '11111111-1111-4111-8111-111111111111', '22222222-2222-4222-8222-222222222222', id, 'gaming', 'lockdown', 15, now() + interval '30 min' from public.partnerships where requester_id = '11111111-1111-4111-8111-111111111111';
insert into public.unlock_requests (requester_id, partner_id, partnership_id, module_kind, level, requested_minutes, expires_at, status, granted_minutes, responded_at)
  select '11111111-1111-4111-8111-111111111111', '22222222-2222-4222-8222-222222222222', id, 'porn', 'lockdown', 15, now() + interval '30 min', 'approved', 15, now() from public.partnerships where requester_id = '11111111-1111-4111-8111-111111111111';
insert into public.squads (id, created_by) values ('cccccccc-cccc-4ccc-8ccc-cccccccccccc', '33333333-3333-4333-8333-333333333333');
insert into public.squad_members (squad_id, user_id, role) values ('cccccccc-cccc-4ccc-8ccc-cccccccccccc', '33333333-3333-4333-8333-333333333333', 'owner');

-- ================= alice (owner) =================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select count(*)::int from public.profiles$$, array[2], 'alice: sees own + active partner profile');
select results_eq($$select count(*)::int from public.profiles where id = '33333333-3333-4333-8333-333333333333'$$, array[0], 'alice: cannot see cleo');
select lives_ok($$update public.profiles set display_name = 'Alice A' where id = '11111111-1111-4111-8111-111111111111'$$, 'alice: updates own display name');
select results_eq($$with u as (update public.profiles set display_name = 'hacked' where id = '22222222-2222-4222-8222-222222222222' returning 1) select count(*)::int from u$$, array[0], 'alice: cannot update bob');
select throws_ok($$update public.profiles set created_at = now() where id = '11111111-1111-4111-8111-111111111111'$$, '42501', null, 'alice: cannot update non-editable profile columns');
select throws_ok($$insert into public.profiles (id, display_name) values ('33333333-3333-4333-8333-333333333333', 'fake')$$, '42501', null, 'alice: cannot create a profile for someone else');
select results_eq($$select count(*)::int from public.device_tokens$$, array[1], 'alice: sees only own device token');
select throws_ok($$insert into public.device_tokens (user_id, device_id, apns_token) values ('22222222-2222-4222-8222-222222222222', gen_random_uuid(), repeat('c', 64))$$, '42501', null, 'alice: cannot add a token for bob');
select results_eq($$select count(*)::int from public.partnerships$$, array[1], 'alice: sees her partnership');
select throws_ok($$insert into public.partnerships (requester_id, partner_id, status, accepted_at) values ('11111111-1111-4111-8111-111111111111', '33333333-3333-4333-8333-333333333333', 'active', now())$$, '42501', null, 'alice: no direct partnership insert');
select throws_ok($$update public.partnerships set status = 'ended'$$, '42501', null, 'alice: no direct partnership update');
select results_eq($$select count(*)::int from public.unlock_requests$$, array[2], 'alice: sees all own unlock requests');
select throws_ok($$update public.unlock_requests set status = 'approved', granted_minutes = 60, responded_at = now()$$, '42501', null, 'alice: cannot self-approve (no UPDATE grant)');
select throws_ok($$insert into public.unlock_requests (requester_id, partner_id, partnership_id, module_kind, level, requested_minutes, expires_at)
  select requester_id, partner_id, id, 'social', 'nudge', 5, now() + interval '1 h' from public.partnerships$$, '42501', null, 'alice: no direct unlock insert (must use the rate-limited function)');
select results_eq($$select count(*)::int from public.heartbeats$$, array[1], 'alice: sees own heartbeat');
select throws_ok($$insert into public.heartbeats (user_id, device_id, sent_at, auth_status, shields_expected_count, shields_applied_count, app_version) values ('11111111-1111-4111-8111-111111111111', gen_random_uuid(), now(), 'approved', 0, 0, '1.0')$$, '42501', null, 'alice: no direct heartbeat insert');
select results_eq($$select count(*)::int from public.streak_counts$$, array[2], 'alice: sees own streaks');
select lives_ok($$insert into public.streak_counts (user_id, module_kind, current_streak, best_streak, as_of_date) values ('11111111-1111-4111-8111-111111111111', 'social', 1, 1, current_date)
  on conflict (user_id, module_kind, module_slot) do update set current_streak = excluded.current_streak, best_streak = excluded.best_streak, as_of_date = excluded.as_of_date$$, 'alice: upserts own streak (ST-3)');
select throws_ok($$insert into public.streak_counts (user_id, module_kind, current_streak, best_streak, as_of_date) values ('22222222-2222-4222-8222-222222222222', 'social', 1, 1, current_date)$$, '42501', null, 'alice: cannot write bob''s streaks');
select results_eq($$select count(*)::int from public.tamper_events$$, array[1], 'alice: sees own tamper events');
select throws_ok($$insert into public.tamper_events (user_id, kind, detected_at) values ('11111111-1111-4111-8111-111111111111', 'auth_revoked', now())$$, '42501', null, 'alice: no direct tamper insert');
select throws_ok($$delete from public.tamper_events$$, '42501', null, 'alice: cannot delete tamper evidence');
select throws_ok($$select * from public.invite_attempts$$, '42501', null, 'alice: invite_attempts closed');
select throws_ok($$select * from public.squads$$, '42501', null, 'alice: squads have no direct grant (Squads K1)');
select results_eq($$select count(*)::int from public.partner_overview()$$, array[0], 'alice: is nobody''s partner');

-- ================= bob (ACTIVE partner of alice) =================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select results_eq($$select count(*)::int from public.profiles where id = '11111111-1111-4111-8111-111111111111'$$, array[1], 'bob: sees alice''s profile');
select results_eq($$select count(*)::int from public.device_tokens where user_id = '11111111-1111-4111-8111-111111111111'$$, array[0], 'bob: never sees alice''s device tokens');
select results_eq($$select count(*)::int from public.partnerships$$, array[1], 'bob: sees the active partnership');
select results_eq($$select count(*)::int from public.streak_counts where user_id = '11111111-1111-4111-8111-111111111111'$$, array[0], 'bob: no direct SELECT on alice''s streaks');
select results_eq($$select count(*)::int from public.module_states$$, array[0], 'bob: no direct SELECT on alice''s module states');
select results_eq($$select count(*)::int from public.partner_modules('11111111-1111-4111-8111-111111111111')$$, array[3], 'bob: reads alice''s modules + streaks via partner_modules (PA-4, ST-4)');
select results_eq($$select (level::text, current_streak) from public.partner_modules('11111111-1111-4111-8111-111111111111') where module_kind = 'gambling'$$,
  $$values (('lockdown'::text, 12))$$, 'bob: per-module level + streak (per_module view)');
select throws_ok($$select * from public.partner_modules('33333333-3333-4333-8333-333333333333')$$, 'P0001', 'UG_NOT_FOUND', 'bob: not cleo''s partner → partner_modules denied');
select results_eq($$with u as (update public.streak_counts set current_streak = 0 where user_id = '11111111-1111-4111-8111-111111111111' returning 1) select count(*)::int from u$$, array[0], 'bob: cannot change alice''s streaks');
select results_eq($$select count(*)::int from public.tamper_events where user_id = '11111111-1111-4111-8111-111111111111'$$, array[0], 'bob: no direct SELECT on alice''s tamper events');
select results_eq($$select count(*)::int from public.partner_tamper_events('11111111-1111-4111-8111-111111111111')$$, array[1], 'bob: reads alice''s tamper events via partner_tamper_events (TA-6)');
select throws_ok($$select * from public.notification_outbox$$, '42501', null, 'bob: outbox closed');
select results_eq($$select status::text from public.unlock_requests$$, array['pending'], 'bob: sees only PENDING requests addressed to him');
select throws_ok($$update public.unlock_requests set status = 'approved', granted_minutes = 60, responded_at = now()$$, '42501', null, 'bob: no broad UPDATE on unlock_requests');
select results_eq($$select count(*)::int from public.heartbeats$$, array[0], 'bob: cannot read alice''s raw heartbeats');
select results_eq($$select display_name from public.partner_overview()$$, array['Alice A'], 'bob: partner_overview lists alice (PA-4)');
select results_eq($$select (last_check_in_at is not null) from public.partner_overview()$$, array[true], 'bob: sees alice''s last check-in time');
select results_eq($$select count(*)::int from public.unlock_request_counts('11111111-1111-4111-8111-111111111111')$$, array[4], 'bob: sees alice''s unlock counts (UR-6)');
select lives_ok($$select public.respond_unlock_request((select id from public.unlock_requests limit 1), true, 30::smallint)$$, 'bob: answers via the definer function');

-- ================= partner_view = 'overall' (PA-4 / brief Q3) =================
reset role;
insert into public.tamper_events (user_id, kind, detected_at, module_kind, module_slot, weaken_change, level_from, level_to)
  values ('11111111-1111-4111-8111-111111111111', 'module_weakened', now() - interval '1 minute', 'gambling', 0, 'lower_level', 'lockdown', 'nudge');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select lives_ok($$update public.profiles set partner_view = 'overall' where id = '11111111-1111-4111-8111-111111111111'$$, 'alice: chooses "overall state only"');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select results_eq($$select (module_kind is null, level is null, enabled, modules_on, best_streak) from public.partner_modules('11111111-1111-4111-8111-111111111111')$$,
  $$values ((true, true, true, 1, 30))$$, 'overall: one aggregate row, no module kind or level');
select results_eq($$select count(*)::int from public.partner_tamper_events('11111111-1111-4111-8111-111111111111') where module_kind is not null or level_from is not null or weaken_change is not null$$,
  array[0], 'overall: tamper events carry no module kind, level or change');
select results_eq($$select count(*)::int from public.partner_tamper_events('11111111-1111-4111-8111-111111111111') where kind = 'module_weakened'$$,
  array[1], 'overall: the weakening itself is still visible');
select results_eq($$select count(*)::int from public.unlock_request_counts('11111111-1111-4111-8111-111111111111') where module_kind is not null$$,
  array[0], 'overall: unlock counts aggregated, no module kind');
select results_eq($$select partner_view::text from public.partner_overview()$$, array['overall'], 'overall: shown in partner_overview');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select lives_ok($$update public.profiles set partner_view = 'per_module' where id = '11111111-1111-4111-8111-111111111111'$$, 'alice: back to per-module');

-- ================= cleo (unrelated user) =================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select results_eq($$select count(*)::int from public.profiles$$, array[1], 'cleo: sees only herself');
select results_eq($$select count(*)::int from public.device_tokens$$, array[0], 'cleo: no tokens visible');
select results_eq($$select count(*)::int from public.partnerships$$, array[0], 'cleo: no partnerships visible');
select results_eq($$select count(*)::int from public.unlock_requests$$, array[0], 'cleo: no unlock requests visible');
select results_eq($$select count(*)::int from public.heartbeats$$, array[0], 'cleo: no heartbeats visible');
select results_eq($$select count(*)::int from public.streak_counts$$, array[0], 'cleo: no streaks visible');
select results_eq($$select count(*)::int from public.tamper_events$$, array[0], 'cleo: no tamper events visible');
select throws_ok($$select * from public.squads$$, '42501', null, 'cleo: no direct read of her own squad either (squad_overview only)');
select throws_ok($$select * from public.squad_members$$, '42501', null, 'cleo: no direct read of squad_members');
select throws_ok($$select * from public.unlock_request_counts('11111111-1111-4111-8111-111111111111')$$, 'P0001', 'UG_NOT_FOUND', 'cleo: cannot read alice''s counts');
select results_eq($$select count(*)::int from public.partner_overview()$$, array[0], 'cleo: partner_overview empty');
select throws_ok($$select public.end_partnership((select id from public.partnerships limit 1))$$, 'P0001', 'UG_NOT_FOUND', 'cleo: cannot end someone else''s pairing');

-- ================= anon =================
reset role; set local role anon; set local request.jwt.claims = '{"role":"anon"}';
select throws_ok($$select * from public.profiles$$, '42501', null, 'anon: profiles denied');
select throws_ok($$select * from public.device_tokens$$, '42501', null, 'anon: device_tokens denied');
select throws_ok($$select * from public.partnerships$$, '42501', null, 'anon: partnerships denied');
select throws_ok($$select * from public.unlock_requests$$, '42501', null, 'anon: unlock_requests denied');
select throws_ok($$select * from public.heartbeats$$, '42501', null, 'anon: heartbeats denied');
select throws_ok($$select * from public.streak_counts$$, '42501', null, 'anon: streak_counts denied');
select throws_ok($$select * from public.tamper_events$$, '42501', null, 'anon: tamper_events denied');
select throws_ok($$select * from public.squads$$, '42501', null, 'anon: squads denied');
select throws_ok($$select public.create_invite()$$, '42501', null, 'anon: cannot call create_invite');
select throws_ok($$select public.accept_invite('ABCDEFGH')$$, '42501', null, 'anon: cannot call accept_invite');

-- ================= ex-partner after unpairing (PA-5) =================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
-- recreate a pending request for the remaining kind so cancellation can be observed
reset role;
insert into public.unlock_requests (requester_id, partner_id, partnership_id, module_kind, level, requested_minutes, expires_at)
  select '11111111-1111-4111-8111-111111111111', '22222222-2222-4222-8222-222222222222', id, 'social', 'nudge', 5, now() + interval '30 min' from public.partnerships where requester_id = '11111111-1111-4111-8111-111111111111';
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select lives_ok($$select public.end_partnership((select id from public.partnerships where status = 'active' limit 1))$$, 'bob: unpairs');
select results_eq($$select count(*)::int from public.profiles where id = '11111111-1111-4111-8111-111111111111'$$, array[0], 'ex-partner: alice''s profile gone');
select results_eq($$select count(*)::int from public.partnerships$$, array[0], 'ex-partner: ended pairing not visible');
select results_eq($$select count(*)::int from public.streak_counts$$, array[0], 'ex-partner: streaks gone');
select results_eq($$select count(*)::int from public.tamper_events$$, array[0], 'ex-partner: tamper events gone');
select results_eq($$select count(*)::int from public.unlock_requests$$, array[0], 'ex-partner: unlock requests gone');
select results_eq($$select count(*)::int from public.partner_overview()$$, array[0], 'ex-partner: overview empty');
select throws_ok($$select * from public.unlock_request_counts('11111111-1111-4111-8111-111111111111')$$, 'P0001', 'UG_NOT_FOUND', 'ex-partner: counts denied');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select count(*)::int from public.unlock_requests where status = 'pending'$$, array[0], 'PA-5: alice''s pending requests were cancelled');
select results_eq($$select status::text from public.partnerships$$, array['ended'], 'alice: still sees her ended pairing');
select results_eq($$select count(*)::int from public.profiles$$, array[1], 'alice: no longer sees bob');

-- ================= NEW partner never sees the earlier pairing's history (PA-5 / D7) =================
select set_config('t.code', (select invite_code from public.create_invite()), true);
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select results_eq($$select public.accept_invite(current_setting('t.code'))->>'ok'$$, array['true'], 'cleo: becomes alice''s partner');
select results_eq($$select count(*)::int from public.partner_tamper_events('11111111-1111-4111-8111-111111111111')$$, array[0], 'new partner: no tamper events from before the pairing');
select results_eq($$select count(*)::int from public.unlock_request_counts('11111111-1111-4111-8111-111111111111')$$, array[0], 'new partner: no unlock counts from the earlier pairing');
select results_eq($$select count(*)::int from public.unlock_requests$$, array[0], 'new partner: no earlier requests');
select results_eq($$select count(*)::int from public.partner_modules('11111111-1111-4111-8111-111111111111')$$, array[1], 'new partner: current module state is visible');
select results_eq($$select count(*)::int from public.partner_modules('11111111-1111-4111-8111-111111111111') where current_streak is not null$$,
  array[0], 'new partner: no streak counts from the earlier pairing (end_partnership deleted them, R2-2 / D7)');
reset role;
select results_eq($$select count(*)::int from public.notification_outbox where recipient_id = '33333333-3333-4333-8333-333333333333' and type <> 'partner_paired'$$,
  array[0], 'new partner: no earlier alert was queued to cleo');

select * from finish();
rollback;
