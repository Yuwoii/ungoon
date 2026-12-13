-- Build 6 contract gaps (migration 20261210000200):
--   lookup_invite (PA-2, P4-Confirm): names the inviter, shares accept_invite's failure budget, no enumeration;
--   withdraw_request (UR-2/UR-4 S9-Waiting, LV-11 M2-RequestSent): requester only, pending only, unsent push dropped;
--   partner_overview.sos_count_30d (P5 "hard moments"): this pairing only, last 30 days, a count.
-- Seed: alice (11111111) has bob (22222222) as ACTIVE partner; cleo (33333333) is unpaired.
begin;
create extension if not exists pgtap with schema extensions;
select * from no_plan();

-- ================= grants =================
select ok(not has_function_privilege('anon', 'public.lookup_invite(text)', 'execute'), 'anon: no execute on lookup_invite');
select ok(not has_function_privilege('anon', 'public.withdraw_request(uuid)', 'execute'), 'anon: no execute on withdraw_request');
select ok(not has_function_privilege('anon', 'public.partner_overview()', 'execute'), 'anon: still no execute on partner_overview (recreated)');
select ok(has_function_privilege('authenticated', 'public.partner_overview()', 'execute'), 'authenticated: partner_overview grant kept');
select results_eq($$select count(*)::int from pg_proc where oid in ('public.lookup_invite(text)'::regprocedure, 'public.withdraw_request(uuid)'::regprocedure,
                     'public.partner_overview()'::regprocedure) and prosecdef and proconfig @> array['search_path=""']$$,
                  array[3], 'all three: security definer, empty search_path');

-- ================= lookup_invite =================
set local role authenticated; set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select set_config('t.code', (select invite_code from public.create_invite()), true);
select results_eq($$select (public.lookup_invite(current_setting('t.code')))->>'status'$$, array['self_pairing'], 'cleo looks up her own code → self_pairing');

set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select results_eq($$select r->>'status' || ':' || (r->>'display_name') || ':' || (r ? 'expires_at')::text
                      from (select public.lookup_invite(lower(substr(current_setting('t.code'), 1, 4)) || '-' || substr(current_setting('t.code'), 5))) x(r)$$,
                  array['ok:Cleo:true'], 'bob looks up cleo''s code (lower case, dash) → ok + "Cleo" + expiry');
select results_eq($$select jsonb_object_keys(public.lookup_invite(current_setting('t.code'))) order by 1$$,
                  array['display_name', 'expires_at', 'kind', 'ok', 'status'], 'lookup returns only ok, kind, status, display_name, expires_at (kind since Squads K1)');
reset role;
select results_eq($$select status::text || ':' || (partner_id is null)::text from public.partnerships where requester_id = '33333333-3333-4333-8333-333333333333'$$,
                  array['pending:true'], 'lookup changes nothing: the invite is still pending');
select results_eq($$select count(*)::int from public.invite_attempts$$, array[0], 'a found code records no attempt');
select results_eq($$select count(*)::int from public.notification_outbox$$, array[0], 'lookup queues no push');

-- unknown code → generic invalid_code + a failed attempt (shared budget with accept)
set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select results_eq($$select public.lookup_invite('ZZZZZZZZ')$$, array['{"ok": false, "error": "invalid_code"}'::jsonb], 'unknown code → invalid_code, no name');
select results_eq($$select public.lookup_invite('nonsense')$$, array['{"ok": false, "error": "invalid_code"}'::jsonb], 'malformed code → the same invalid_code');
reset role;
select results_eq($$select count(*)::int from public.invite_attempts where user_id = '22222222-2222-4222-8222-222222222222' and not succeeded$$, array[2], 'each bad lookup is a failed attempt');

-- inviter_has_partner (P4-AlreadyPaired): cleo gains an active partner after creating the code
insert into public.partnerships (requester_id, partner_id, status, accepted_at)
  values ('33333333-3333-4333-8333-333333333333', '11111111-1111-4111-8111-111111111111', 'active', now());
set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select results_eq($$select r->>'status' || ':' || (r->>'display_name') from (select public.lookup_invite(current_setting('t.code'))) x(r)$$,
                  array['inviter_has_partner:Cleo'], 'inviter already has a partner → inviter_has_partner + name');
reset role;
delete from public.partnerships where requester_id = '33333333-3333-4333-8333-333333333333' and status = 'active';

-- used code → invalid_code
set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select results_eq($$select (public.accept_invite(current_setting('t.code')))->>'ok'$$, array['true'], 'bob accepts');
select results_eq($$select public.lookup_invite(current_setting('t.code'))->>'error'$$, array['invalid_code'], 'used code → invalid_code');

-- rate limit: 10 failures in 1 h (lookups and accepts together) → rate_limited with retry_at
select lives_ok($$select public.lookup_invite('ZZZZZZZZ') from generate_series(1, 6)$$, 'six more bad lookups (9 failures)');
select results_eq($$select (public.accept_invite('ZZZZZZZY'))->>'error'$$, array['invalid_code'], 'a bad accept counts too (10 failures)');
select results_eq($$select r->>'error' || ':' || (r->>'retry_at' is not null)::text from (select public.lookup_invite('ZZZZZZZX')) x(r)$$,
                  array['rate_limited:true'], '11th try → rate_limited with retry_at');
select results_eq($$select (public.accept_invite('ZZZZZZZX'))->>'error'$$, array['rate_limited'], 'accept is rate-limited by lookups too');
reset role;
select results_eq($$select count(*)::int from public.invite_attempts where user_id = '22222222-2222-4222-8222-222222222222' and not succeeded$$,
                  array[10], 'rate-limited calls record nothing more');
set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select ok((public.lookup_invite('ZZZZZZZX')->>'retry_at')::timestamptz between now() + interval '59 minutes' and now() + interval '61 minutes',
          'retry_at = when the 10th newest failure leaves the 1 h window (all failures now → +1 h)');
reset role;

-- unverified account → unverified_account, no name
update auth.users set email_confirmed_at = null where id = '33333333-3333-4333-8333-333333333333';
set local role authenticated; set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select results_eq($$select public.lookup_invite('ABCDEFGH')$$, array['{"ok": false, "error": "unverified_account"}'::jsonb], 'unverified → unverified_account');
reset role;
update auth.users set email_confirmed_at = now() where id = '33333333-3333-4333-8333-333333333333';
set local role authenticated; set local request.jwt.claims = '{"role":"authenticated"}';
select throws_ok($$select public.lookup_invite('ABCDEFGH')$$, 'P0001', 'UG_AUTH_REQUIRED', 'no subject → UG_AUTH_REQUIRED');

-- ================= withdraw_request =================
reset role;
-- bob also became cleo's partner above; that does not matter for alice's requests (alice → bob).
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select set_config('t.req', (select id::text from public.create_unlock_request('gaming', 0::smallint, 'lockdown', 15::smallint, 'work')), true);
reset role;
select results_eq($$select count(*)::int from public.notification_outbox where request_id = current_setting('t.req')::uuid and sent_at is null$$, array[1], 'precondition: the partner push is queued');

set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select throws_ok($$select public.withdraw_request(current_setting('t.req')::uuid)$$, 'P0001', 'UG_NOT_FOUND', 'bob (the partner) cannot withdraw alice''s request');
set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select throws_ok($$select public.withdraw_request(current_setting('t.req')::uuid)$$, 'P0001', 'UG_NOT_FOUND', 'cleo cannot withdraw it');
select throws_ok($$select public.withdraw_request(gen_random_uuid())$$, 'P0001', 'UG_NOT_FOUND', 'unknown id → UG_NOT_FOUND');

set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select r->>'status' || ':' || (r->>'request_kind') || ':' || (r->>'partner_push_withdrawn')
                      from (select public.withdraw_request(current_setting('t.req')::uuid)) x(r)$$,
                  array['cancelled:unlock:true'], 'alice withdraws her pending unlock request; unsent push dropped');
select throws_ok($$select public.withdraw_request(current_setting('t.req')::uuid)$$, 'P0001', 'UG_NOT_PENDING', 'second withdraw → UG_NOT_PENDING');
reset role;
select results_eq($$select status::text || ':' || (responded_at is null)::text || ':' || (granted_minutes is null)::text
                      from public.unlock_requests where id = current_setting('t.req')::uuid$$,
                  array['cancelled:true:true'], 'row: cancelled, never answered');
select results_eq($$select count(*)::int from public.notification_outbox where request_id = current_setting('t.req')::uuid$$, array[0], 'the unsent partner push is gone');
set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select throws_ok($$select public.respond_unlock_request(current_setting('t.req')::uuid, true)$$, 'P0001', 'UG_NOT_PENDING', 'bob can no longer answer it (P6-Expired)');
select results_eq($$select count(*)::int from public.unlock_requests where id = current_setting('t.req')::uuid$$, array[0], 'bob no longer sees it (partner RLS shows pending only → P6-Expired)');

-- weakening request ("Ask partner"), push already claimed by a drainer → kept, withdraw still works
reset role;
update public.unlock_requests set created_at = now() - interval '11 minutes', expires_at = now() + interval '19 minutes'
 where id = current_setting('t.req')::uuid;  -- step past the 10-minute gap (UR-4)
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select set_config('t.weak', (select id::text from public.create_weakening_request('gambling', 0::smallint, 'lockdown', 'lower_level', 'commit')), true);
reset role;
update public.notification_outbox set claimed_at = now() where request_id = current_setting('t.weak')::uuid;
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select r->>'request_kind' || ':' || (r->>'partner_push_withdrawn') from (select public.withdraw_request(current_setting('t.weak')::uuid)) x(r)$$,
                  array['weakening:false'], 'alice withdraws her weakening request; a push being sent is not touched');
reset role;
select results_eq($$select count(*)::int from public.notification_outbox where request_id = current_setting('t.weak')::uuid$$, array[1], 'claimed push row kept');

-- an answered request cannot be withdrawn
update public.unlock_requests set created_at = now() - interval '11 minutes', expires_at = now() + interval '19 minutes'
 where id = current_setting('t.weak')::uuid;
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select set_config('t.req2', (select id::text from public.create_unlock_request('porn', 0::smallint, 'commit', 5::smallint)), true);
set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select lives_ok($$select public.respond_unlock_request(current_setting('t.req2')::uuid, false)$$, 'bob denies the next request');
set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select throws_ok($$select public.withdraw_request(current_setting('t.req2')::uuid)$$, 'P0001', 'UG_NOT_PENDING', 'denied request → UG_NOT_PENDING');

-- an expired-but-not-yet-swept request cannot be withdrawn
reset role;
update public.unlock_requests set status = 'pending', responded_at = null, created_at = now() - interval '40 minutes', expires_at = now() - interval '10 minutes'
 where id = current_setting('t.req2')::uuid;
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select throws_ok($$select public.withdraw_request(current_setting('t.req2')::uuid)$$, 'P0001', 'UG_NOT_PENDING', 'past expires_at → UG_NOT_PENDING');

-- ================= partner_overview.sos_count_30d =================
reset role;
update public.partnerships set accepted_at = now() - interval '40 days'
 where requester_id in ('11111111-1111-4111-8111-111111111111', '33333333-3333-4333-8333-333333333333') and status = 'active';
insert into public.sos_pings (user_id, created_at) values
  ('11111111-1111-4111-8111-111111111111', now() - interval '1 hour'),
  ('11111111-1111-4111-8111-111111111111', now() - interval '29 days'),
  ('11111111-1111-4111-8111-111111111111', now() - interval '31 days'),   -- older than 30 days
  ('33333333-3333-4333-8333-333333333333', now() - interval '1 hour');    -- someone else
set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select results_eq($$select sos_count_30d from public.partner_overview() where user_id = '11111111-1111-4111-8111-111111111111'$$,
                  array[2], 'bob sees alice''s 2 hard moments of the last 30 days');
select results_eq($$select sos_count_30d from public.partner_overview() where user_id = '33333333-3333-4333-8333-333333333333'$$,
                  array[1], 'and cleo''s 1, separately');
reset role;
update public.partnerships set accepted_at = now() - interval '2 hours'
 where requester_id = '11111111-1111-4111-8111-111111111111' and status = 'active';
set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select results_eq($$select sos_count_30d from public.partner_overview() where user_id = '11111111-1111-4111-8111-111111111111'$$,
                  array[1], 'only this pairing: messages before accepted_at are not counted');
set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select results_eq($$select count(*)::int from public.partner_overview()$$, array[0], 'cleo supports no one: no rows, no counts');
set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select count(*)::int from public.partner_overview()$$, array[0], 'alice supports no one: her own count is not visible to her via partner_overview');

select * from finish();
rollback;
