-- Server-side state machines: pairing (PA-*), unlock requests (UR-*), heartbeats + tamper (TA-*), watchdog.
begin;
create extension if not exists pgtap with schema extensions;
select * from no_plan();

-- extra users (as postgres): d6 = unpaired inviter; e0 = partner of e1..e5 (PA-6 limit); e6 = 6th inviter
insert into auth.users (id, email, aud, role, email_confirmed_at) select id, email, aud, role, now() from (values
  ('d6d6d6d6-0000-4000-8000-000000000006'::uuid, 'u0@ungoon.test', 'authenticated', 'authenticated'),
  ('e0e0e0e0-0000-4000-8000-000000000000', 'u1@ungoon.test', 'authenticated', 'authenticated'),
  ('e1e1e1e1-0000-4000-8000-000000000001', 'u2@ungoon.test', 'authenticated', 'authenticated'),
  ('e2e2e2e2-0000-4000-8000-000000000002', 'u3@ungoon.test', 'authenticated', 'authenticated'),
  ('e3e3e3e3-0000-4000-8000-000000000003', 'u4@ungoon.test', 'authenticated', 'authenticated'),
  ('e4e4e4e4-0000-4000-8000-000000000004', 'u5@ungoon.test', 'authenticated', 'authenticated'),
  ('e5e5e5e5-0000-4000-8000-000000000005', 'u6@ungoon.test', 'authenticated', 'authenticated'),
  ('e6e6e6e6-0000-4000-8000-000000000006'::uuid, 'u7@ungoon.test', 'authenticated', 'authenticated'),
  ('f0f0f0f0-0000-4000-8000-00000000000f'::uuid, 'u8@ungoon.test', 'authenticated', 'authenticated')) v(id, email, aud, role);
update auth.users set email_confirmed_at = null where id = 'f0f0f0f0-0000-4000-8000-00000000000f';  -- unverified
insert into public.profiles (id, display_name) values
  ('d6d6d6d6-0000-4000-8000-000000000006', 'U0'),
  ('e0e0e0e0-0000-4000-8000-000000000000', 'U1'),
  ('e1e1e1e1-0000-4000-8000-000000000001', 'U2'),
  ('e2e2e2e2-0000-4000-8000-000000000002', 'U3'),
  ('e3e3e3e3-0000-4000-8000-000000000003', 'U4'),
  ('e4e4e4e4-0000-4000-8000-000000000004', 'U5'),
  ('e5e5e5e5-0000-4000-8000-000000000005', 'U6'),
  ('e6e6e6e6-0000-4000-8000-000000000006', 'U7'),
  ('f0f0f0f0-0000-4000-8000-00000000000f', 'U8');
insert into public.partnerships (requester_id, partner_id, status, accepted_at) values
  ('e1e1e1e1-0000-4000-8000-000000000001', 'e0e0e0e0-0000-4000-8000-000000000000', 'active', now()),
  ('e2e2e2e2-0000-4000-8000-000000000002', 'e0e0e0e0-0000-4000-8000-000000000000', 'active', now()),
  ('e3e3e3e3-0000-4000-8000-000000000003', 'e0e0e0e0-0000-4000-8000-000000000000', 'active', now()),
  ('e4e4e4e4-0000-4000-8000-000000000004', 'e0e0e0e0-0000-4000-8000-000000000000', 'active', now()),
  ('e5e5e5e5-0000-4000-8000-000000000005', 'e0e0e0e0-0000-4000-8000-000000000000', 'active', now());

-- ======================= PA-1 create invite =======================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select matches((select invite_code from public.create_invite()), '^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{8}$', 'PA-1: 8 unambiguous characters');
select set_config('t.code', (select invite_code from public.create_invite()), true);
select results_eq($$select count(*)::int from public.partnerships where status = 'pending'$$, array[1], 'PA-1: a new invite revokes the older one');
select results_eq($$select count(*)::int from public.partnerships where status = 'ended'$$, array[1], 'PA-1: older invite is ended');
reset role;
select results_eq($$select count(*)::int from public.partnerships where invite_code_sha256 = current_setting('t.code')$$, array[0], 'PA-1: plain code is never stored');
select results_eq($$select count(*)::int from public.partnerships where invite_code_sha256 = encode(sha256(convert_to(current_setting('t.code'), 'UTF8')), 'hex')$$, array[1], 'PA-1: only the SHA-256 is stored');
select results_eq($$select (invite_expires_at = now() + interval '24 hours') from public.partnerships where status = 'pending' and requester_id = '33333333-3333-4333-8333-333333333333'$$, array[true], 'PA-1: valid 24 h');

-- ======================= PA-2 accept =======================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select results_eq($$select public.accept_invite(current_setting('t.code'))->>'error'$$, array['self_pairing'], 'PA-2: cannot pair with yourself');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select results_eq($$select public.accept_invite('ZZZZZZZZ')->>'error'$$, array['invalid_code'], 'PA-2: unknown code → invalid_code');
select results_eq($$select (public.accept_invite(lower(substr(current_setting('t.code'), 1, 4)) || '-' || lower(substr(current_setting('t.code'), 5))))->>'ok'$$, array['true'], 'PA-2: accepts case/dash-insensitive code');
select results_eq($$select count(*)::int from public.partner_overview() where user_id = '33333333-3333-4333-8333-333333333333'$$, array[1], 'PA-2: bob is now cleo''s partner');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select public.accept_invite(current_setting('t.code'))->>'error'$$, array['invalid_code'], 'PA-2: used code → same invalid_code');

-- ======================= PA-3 mutual =======================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select set_config('t.code2', (select invite_code from public.create_invite()), true);
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select results_eq($$select (public.accept_invite(current_setting('t.code2')))->>'mutual'$$, array['true'], 'PA-3: reverse pairing is mutual');
reset role;
select results_eq($$select count(*)::int from public.partnerships where mutual and requester_id in ('22222222-2222-4222-8222-222222222222', '33333333-3333-4333-8333-333333333333') and partner_id in ('22222222-2222-4222-8222-222222222222', '33333333-3333-4333-8333-333333333333')$$, array[2], 'PA-3: both directions flagged mutual');

-- ======================= PA-6 one partner / partner limit =======================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select throws_ok($$select public.create_invite()$$, 'P0001', 'UG_ALREADY_HAS_PARTNER', 'PA-6: one partner per user');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"e6e6e6e6-0000-4000-8000-000000000006","role":"authenticated"}';
select set_config('t.code3', (select invite_code from public.create_invite()), true);
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"e0e0e0e0-0000-4000-8000-000000000000","role":"authenticated"}';
select results_eq($$select public.accept_invite(current_setting('t.code3'))->>'error'$$, array['partner_limit'], 'PA-6: partner for at most 5 users');
select results_eq($$select public.accept_invite(current_setting('t.code3'))->>'error'$$, array['partner_limit'], 'PA-6: refusal leaves the invite usable');

-- ======================= PA-2 expiry + rate limit =======================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"d6d6d6d6-0000-4000-8000-000000000006","role":"authenticated"}';
select set_config('t.code4', (select invite_code from public.create_invite()), true);
reset role;
update public.partnerships set invite_expires_at = now() - interval '1 second', created_at = now() - interval '25 hours' where requester_id = 'd6d6d6d6-0000-4000-8000-000000000006' and status = 'pending';
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"e0e0e0e0-0000-4000-8000-000000000000","role":"authenticated"}';
select results_eq($$select public.accept_invite(current_setting('t.code4'))->>'error'$$, array['invalid_code'], 'PA-2: expired code → same invalid_code');
do $$ begin for i in 1..9 loop perform public.accept_invite('WRONG' || i::text || 'XX'); end loop; end $$;
select results_eq($$select public.accept_invite(current_setting('t.code3'))->>'error'$$, array['rate_limited'], 'PA-2: 10 failures in 1 h → rate limited');
select results_eq($$select public.accept_invite('WRONG11X')->>'error'$$, array['rate_limited'], 'PA-2: 11th attempt still rate limited');
reset role;
select results_eq($$select count(*)::int from public.invite_attempts where user_id = 'e0e0e0e0-0000-4000-8000-000000000000' and not succeeded$$, array[10], 'PA-2: limited attempts are not even tried (no extra rows)');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"f0f0f0f0-0000-4000-8000-00000000000f","role":"authenticated"}';
select results_eq($$select public.accept_invite('ABCDEFGH')->>'error'$$, array['unverified_account'], 'PA-2: unverified accounts cannot try codes');
reset role;
insert into public.invite_attempts (user_id, succeeded) select 'd6d6d6d6-0000-4000-8000-000000000006', false from generate_series(1, 300);
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"e6e6e6e6-0000-4000-8000-000000000006","role":"authenticated"}';
select results_eq($$select public.accept_invite('ABCDEFGH')->>'error'$$, array['rate_limited'], 'PA-2: global brake (300 failures/h across accounts)');
reset role;
delete from public.invite_attempts where user_id = 'd6d6d6d6-0000-4000-8000-000000000006';

-- ======================= UR-1 / UR-4 =======================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select (public.create_unlock_request('gaming', 0::smallint, 'lockdown', 15::smallint, 'work')).status::text$$, array['pending'], 'UR-1: request created');
select results_eq($$select (expires_at = created_at + interval '30 minutes') from public.unlock_requests where module_kind = 'gaming'$$, array[true], 'UR-4: expires after 30 min');
select throws_ok($$select public.create_unlock_request('porn', 0::smallint, 'lockdown', 15::smallint)$$, 'P0001', 'UG_TOO_SOON', 'UR-4: at least 10 min between requests');
reset role;
update public.unlock_requests set created_at = now() - interval '11 minutes', expires_at = now() + interval '19 minutes' where requester_id = '11111111-1111-4111-8111-111111111111';
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select lives_ok($$select public.create_unlock_request('gaming', 0::smallint, 'lockdown', 30::smallint)$$, 'UR-4: new request for the same module');
select results_eq($$select status::text from public.unlock_requests where module_kind = 'gaming' order by created_at$$, array['cancelled', 'pending'], 'UR-4: it replaces the pending one');
select throws_ok($$select public.create_unlock_request('social', 0::smallint, 'nudge', 20::smallint)$$, 'P0001', 'UG_INVALID_MINUTES', 'UR-1: minutes 5/15/30/60 only');
select throws_ok($$select public.create_unlock_request('social', 3::smallint, 'nudge', 15::smallint)$$, 'P0001', 'UG_INVALID_MODULE', 'slots only for custom');
reset role;
update public.unlock_requests set status = 'expired', created_at = now() - interval '2 hours', expires_at = now() - interval '90 minutes' where requester_id = '11111111-1111-4111-8111-111111111111' and status = 'pending';
insert into public.unlock_requests (requester_id, partner_id, partnership_id, module_kind, level, requested_minutes, status, created_at, expires_at)
  select '11111111-1111-4111-8111-111111111111', '22222222-2222-4222-8222-222222222222', id, 'social', 'nudge', 5, 'expired', now() - make_interval(hours => h), now() - make_interval(hours => h) + interval '30 minutes'
    from public.partnerships, generate_series(3, 6) h where requester_id = '11111111-1111-4111-8111-111111111111' and status = 'active';
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select throws_ok($$select public.create_unlock_request('social', 0::smallint, 'nudge', 5::smallint)$$, 'P0001', 'UG_DAILY_LIMIT', 'UR-4: max 6 per 24 h');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"e0e0e0e0-0000-4000-8000-000000000000","role":"authenticated"}';
select throws_ok($$select public.create_unlock_request('social', 0::smallint, 'nudge', 5::smallint)$$, 'P0001', 'UG_NO_PARTNER', 'UR-1: needs an active partner');

-- ======================= UR-2 respond =======================
reset role;
insert into public.unlock_requests (id, requester_id, partner_id, partnership_id, module_kind, level, requested_minutes, expires_at) select
  '0000000a-0000-4000-8000-00000000000a'::uuid, '11111111-1111-4111-8111-111111111111', '22222222-2222-4222-8222-222222222222', id, 'porn', 'lockdown', 15, now() + interval '30 min' from public.partnerships where requester_id = '11111111-1111-4111-8111-111111111111' and status = 'active';
insert into public.unlock_requests (id, requester_id, partner_id, partnership_id, module_kind, module_slot, level, requested_minutes, expires_at) select
  '0000000b-0000-4000-8000-00000000000b'::uuid, '11111111-1111-4111-8111-111111111111', '22222222-2222-4222-8222-222222222222', id, 'custom', 2, 'commit', 60, now() + interval '30 min' from public.partnerships where requester_id = '11111111-1111-4111-8111-111111111111' and status = 'active';
insert into public.unlock_requests (id, requester_id, partner_id, partnership_id, module_kind, level, requested_minutes, created_at, expires_at) select
  '0000000c-0000-4000-8000-00000000000c'::uuid, '11111111-1111-4111-8111-111111111111', '22222222-2222-4222-8222-222222222222', id, 'gambling', 'lockdown', 5, now() - interval '40 min', now() - interval '10 min' from public.partnerships where requester_id = '11111111-1111-4111-8111-111111111111' and status = 'active';
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select throws_ok($$select public.respond_unlock_request('0000000a-0000-4000-8000-00000000000a', true)$$, 'P0001', 'UG_NOT_FOUND', 'UR-2: requester cannot answer own request');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select throws_ok($$select public.respond_unlock_request('0000000a-0000-4000-8000-00000000000a', true)$$, 'P0001', 'UG_NOT_FOUND', 'UR-2: a stranger cannot answer');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select throws_ok($$select public.respond_unlock_request('0000000a-0000-4000-8000-00000000000a', true, 20::smallint)$$, 'P0001', 'UG_INVALID_MINUTES', 'UR-2: approve-for minutes validated');
select results_eq($$select (r.status::text, r.granted_minutes) from public.respond_unlock_request('0000000a-0000-4000-8000-00000000000a', true) r$$,
  $$values (('approved'::text, 15::smallint))$$, 'UR-2: approve defaults to requested minutes');
select throws_ok($$select public.respond_unlock_request('0000000a-0000-4000-8000-00000000000a', false)$$, 'P0001', 'UG_NOT_PENDING', 'UR-2: answered once only');
select results_eq($$select (r.status::text, r.granted_minutes) from public.respond_unlock_request('0000000b-0000-4000-8000-00000000000b', false) r$$,
  $$values (('denied'::text, null::smallint))$$, 'UR-2: deny');
select throws_ok($$select public.respond_unlock_request('0000000c-0000-4000-8000-00000000000c', true)$$, 'P0001', 'UG_EXPIRED', 'UR-4: expired requests cannot be approved');
reset role;
select results_eq($$select (requested_minutes, module_kind::text, level::text, reason_code::text) from public.unlock_requests where id = '0000000a-0000-4000-8000-00000000000a'$$,
  $$values ((15::smallint, 'porn'::text, 'lockdown'::text, null::text))$$, 'UR-2: response did not touch request fields');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select sum(requested)::int from public.unlock_request_counts('11111111-1111-4111-8111-111111111111') where window_days = 7$$, array[9], 'UR-6: counts over 7 days');
select results_eq($$select sum(approved)::int, sum(denied)::int from public.unlock_request_counts('11111111-1111-4111-8111-111111111111') where window_days = 30$$, $$values (1, 1)$$, 'UR-6: approvals and denials counted');

-- ======================= UR-2 / LV-11 outbox rows =======================
reset role;
select results_eq($$select count(*)::int from public.notification_outbox where type = 'unlock_requested' and recipient_id = '22222222-2222-4222-8222-222222222222'$$, array[2], 'UR-2: each created request queued a push to the partner (same transaction)');
select results_eq($$select count(*)::int from public.notification_outbox where type in ('unlock_approved', 'unlock_denied') and recipient_id = '11111111-1111-4111-8111-111111111111' and subject_id = '22222222-2222-4222-8222-222222222222'$$, array[2], 'UR-2: answers queued to the requester with the partner as subject');

-- ======================= LV-11 weakening requests =======================
reset role;
delete from public.unlock_requests where requester_id = '11111111-1111-4111-8111-111111111111' and created_at > now() - interval '24 hours'
  and id <> '0000000c-0000-4000-8000-00000000000c';
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select throws_ok($$select public.create_weakening_request('gaming', 0::smallint, 'lockdown', 'lower_level')$$, 'P0001', 'UG_INVALID_LEVEL', 'LV-11: lower_level needs a weaker level_to');
select throws_ok($$select public.create_weakening_request('gaming', 0::smallint, 'lockdown', 'unpair_with_lockdown')$$, 'P0001', 'UG_INVALID_CHANGE', 'PA-5: the retired unpair_with_lockdown is never a request');
select results_eq($$select (r.request_kind::text, r.weaken_change::text, r.level_to::text, r.requested_minutes) from public.create_weakening_request('gaming', 0::smallint, 'lockdown', 'lower_level', 'commit') r$$,
  $$values (('weakening'::text, 'lower_level'::text, 'commit'::text, null::smallint))$$, 'LV-11: "Ask partner" weakening request created');
reset role;
select results_eq($$select (module_kind::text, weaken_change::text, level_from::text, level_to::text) from public.notification_outbox where type = 'weakening_requested'$$,
  $$values (('gaming'::text, 'lower_level'::text, 'lockdown'::text, 'commit'::text))$$, 'LV-11: partner push queued with change kind and levels');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select throws_ok($$select public.respond_unlock_request((select id from public.unlock_requests where request_kind = 'weakening'), true, 15::smallint)$$, 'P0001', 'UG_INVALID_MINUTES', 'LV-11: a weakening is approved without minutes');
select results_eq($$select (r.status::text, r.granted_minutes) from public.respond_unlock_request((select id from public.unlock_requests where request_kind = 'weakening'), true) r$$,
  $$values (('approved'::text, null::smallint))$$, 'LV-11: partner approves the weakening');
reset role;
select results_eq($$select count(*)::int from public.notification_outbox where type = 'weakening_approved'$$, array[1], 'LV-11: requester told');

-- ======================= TA-2 heartbeat =======================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)')->'notifications'$$, array['[]'::jsonb], 'TA-2: first heartbeat, nothing to notify');
select lives_ok($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)')$$, 'TA-2: second heartbeat');
select results_eq($$select count(*)::int from public.heartbeats$$, array[1], 'TA-2: one row per device (no timeline kept)');
select throws_ok($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now() + interval '1 hour', 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)')$$, 'P0001', 'UG_BAD_TIMESTAMP', 'SC-6: future client time rejected');
select throws_ok($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 0::smallint, 0::smallint, 0::smallint, 'Instagram')$$, '23514', null, 'TA-2: app_version cannot carry a name');
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'denied', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)')->'notifications'->0->>'type'$$, array['auth_revoked'], 'TA-1: approved → denied opens auth_revoked');
select results_eq($$select jsonb_array_length(public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'denied', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)')->'notifications')$$, array[0], 'TA-1: still denied → no duplicate');
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)')->'notifications'->0->>'type'$$, array['protection_restored'], 'TA-7: restore is announced even before the revocation push went out');
reset role;
select results_eq($$select array_agg(type::text order by id) from public.notification_outbox where event_id = (select id from public.tamper_events where kind = 'auth_revoked' and user_id = '11111111-1111-4111-8111-111111111111')$$,
  $$values (array['auth_revoked', 'protection_restored'])$$, 'TA-1/TA-7: a direct revoke+restore still queues BOTH partner alerts (no silent bypass)');
select results_eq($$select count(*)::int from public.tamper_events where kind = 'auth_revoked' and resolved_at is not null$$, array[1], 'TA-7: revocation episode resolved');

-- ======================= TA-1/4/5 report_tamper_event =======================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select throws_ok($$select public.report_tamper_event('heartbeat_missing', now())$$, 'P0001', 'UG_FORBIDDEN_KIND', 'TA-3: silence is server-only');
select throws_ok($$select public.report_tamper_event('threshold_raised', now())$$, 'P0001', 'UG_FORBIDDEN_KIND', 'TA-3: threshold_raised is server-only');
select results_eq($$select (public.report_tamper_event('module_weakened', now(), 'gambling', 0::smallint, 'lower_level', 'lockdown', 'commit'))->>'notify'$$, array['true'], 'TA-4: lower_level weakening notifies');
select results_eq($$select (public.report_tamper_event('module_weakened', now(), 'porn', 0::smallint, 'web_filter_off'))->>'notify'$$, array['true'], 'TA-4: web filter off notifies');
select results_eq($$select (public.report_tamper_event('module_weakened', now(), 'custom', 2::smallint, 'disable_module'))->>'notify'$$, array['true'], 'TA-4: switching a module off notifies');
select results_eq($$select (public.report_tamper_event('weakening_started', now(), 'social', 0::smallint, 'remove_targets', p_effective_at => now() + interval '24 hours'))->>'notify'$$, array['true'], 'TA-4/LV-11: 24 h weakening start notifies');
select throws_ok($$select public.report_tamper_event('module_weakened', now(), 'gambling', 0::smallint, 'lower_level', 'nudge', 'lockdown')$$, 'P0001', 'UG_INVALID_EVENT', 'TA-4: strengthening is not a tamper event');
select results_eq($$select (public.report_tamper_event('selfcheck_mismatch', now(), p_mismatch_count => 2::smallint))->>'notify'$$, array['false'], 'TA-5: self-check mismatch is stored as a count, not pushed');
select set_config('t.ev', public.report_tamper_event('auth_revoked', now() - interval '1 hour')->>'event_id', true);
select results_eq($$select (public.report_tamper_event('auth_revoked', now()))->>'event_id'$$, array[current_setting('t.ev')], 'TA-1: duplicate revocation returns the open episode');
select throws_ok($$select public.report_tamper_event('auth_revoked', now() - interval '40 days')$$, 'P0001', 'UG_BAD_TIMESTAMP', 'TA-1: queued events up to 30 days only');
reset role;
select results_eq($$select count(*)::int from public.notification_outbox where type in ('module_weakened', 'weakening_started') and recipient_id = '22222222-2222-4222-8222-222222222222'$$, array[4], 'TA-4: every weakening queued for the partner');
select results_eq($$select count(*)::int from public.notification_outbox where event_id in (select id from public.tamper_events where kind = 'selfcheck_mismatch')$$, array[0], 'TA-5: nothing queued for a self-check');
-- an event that happened BEFORE the current pairing (queued offline) is never pushed to the current partner
update public.partnerships set accepted_at = now() - interval '2 days' where requester_id = '11111111-1111-4111-8111-111111111111' and status = 'active';
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select (public.report_tamper_event('module_weakened', now() - interval '3 days', 'gaming', 0::smallint, 'raise_allowance'))->>'notify'$$, array['false'], 'D7: a pre-pairing event is not sent to the new partner');

-- ======================= SO-4 SOS ping =======================
select results_eq($$select (public.send_sos())->>'partners'$$, array['1'], 'SO-4: ping queued for the partner');
select throws_ok($$select public.send_sos('gambling')$$, 'P0001', 'UG_TOO_SOON', 'SO-4: at most 1 per 10 min');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"e0e0e0e0-0000-4000-8000-000000000000","role":"authenticated"}';
select throws_ok($$select public.send_sos()$$, 'P0001', 'UG_NO_PARTNER', 'SO-4: needs a partner');
reset role;
select results_eq($$select module_kind is null from public.notification_outbox where type = 'sos'$$, array[true], 'SO-4: module kind only when opted in (default none)');

-- ======================= TA-3 threshold raise is a weakening =======================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select throws_ok($$update public.profiles set threshold_prev_hours = 72 where id = '11111111-1111-4111-8111-111111111111'$$, '42501', null, 'guard columns are not client-writable');
select lives_ok($$update public.profiles set heartbeat_threshold_hours = 72 where id = '11111111-1111-4111-8111-111111111111'$$, 'TA-3: user raises the threshold 36 → 72 directly via PostgREST');
reset role;
select results_eq($$select (hours_from, hours_to) from public.tamper_events where kind = 'threshold_raised' and user_id = '11111111-1111-4111-8111-111111111111'$$, $$values ((36::smallint, 72::smallint))$$, 'TA-3: recorded as threshold_raised');
select results_eq($$select count(*)::int from public.notification_outbox where type = 'threshold_raised' and recipient_id = '22222222-2222-4222-8222-222222222222'$$, array[1], 'TA-3: partner alert queued');

-- ======================= TA-3 watchdog =======================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select throws_ok($$select public.watchdog_scan()$$, '42501', null, 'watchdog_scan is service-only');
select throws_ok($$select * from public.claim_notifications()$$, '42501', null, 'claim_notifications is service-only');
reset role;
update public.heartbeats set received_at = now() - interval '37 hours' where user_id = '11111111-1111-4111-8111-111111111111';
update public.partnerships set accepted_at = now() - interval '40 days' where requester_id = '11111111-1111-4111-8111-111111111111' and status = 'active';
insert into public.heartbeats (user_id, device_id, sent_at, received_at, auth_status, shields_expected_count, shields_applied_count, app_version)
  values ('e0e0e0e0-0000-4000-8000-000000000000', gen_random_uuid(), now() - interval '100 hours', now() - interval '100 hours', 'approved', 0, 0, '1.0');
reset role; set local role service_role; set local request.jwt.claims = '{"role":"service_role"}';
select results_eq($$select (public.watchdog_scan()->>'new_silence_events')::int$$, array[1], 'TA-3: raised to 72 h a moment ago, but 36 h still applies → silent 37 h = one episode');
select results_eq($$select (public.watchdog_scan()->>'new_silence_events')::int$$, array[0], 'TA-3: idempotent — no second episode');
select results_eq($$select count(*)::int from public.tamper_events where kind = 'heartbeat_missing'$$, array[1], 'TA-3: only paired users are watched (e0 is unpaired)');
select results_eq($$select status::text from public.unlock_requests where id = '0000000c-0000-4000-8000-00000000000c'$$, array['expired'], 'UR-4: watchdog expires stale requests');
select results_eq($$select minutes from public.notification_outbox where type = 'heartbeat_missing'$$, array[36::smallint], 'TA-3: alert queued with the effective threshold');
-- outbox draining: lease + settle
select results_eq($$select count(*)::int from public.claim_notifications(null, 500)$$, array[(select count(*)::int from public.notification_outbox where sent_at is null)], 'outbox: claim takes every unsent row');
select results_eq($$select count(*)::int from public.claim_notifications()$$, array[0], 'outbox: a second (concurrent) drainer gets nothing while the lease holds');
select lives_ok($$select public.finish_notifications(array(select id from public.notification_outbox where type <> 'sos'), array(select id from public.notification_outbox where type = 'sos'))$$, 'outbox: settle sent + release failed');
select results_eq($$select type::text from public.claim_notifications()$$, array['sos'], 'outbox: only the failed row is retried');
select ok(not public.verify_cron_secret('nope'), 'cron secret: wrong value refused');
select ok(public.verify_cron_secret((select decrypted_secret from vault.decrypted_secrets where name = 'ungoon_cron_secret')), 'cron secret: vault value accepted');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)')->'notifications'->0->>'type'$$, array['back_online'], 'TA-3: heartbeat ends the episode → back online');
reset role;
update public.profiles set threshold_raised_at = now() - interval '73 hours' where id = '11111111-1111-4111-8111-111111111111';
update public.heartbeats set received_at = now() - interval '37 hours' where user_id = '11111111-1111-4111-8111-111111111111';
reset role; set local role service_role; set local request.jwt.claims = '{"role":"service_role"}';
select results_eq($$select (public.watchdog_scan()->>'new_silence_events')::int$$, array[0], 'TA-3: after one window the raised threshold (72 h) applies');

-- silence resolved before its alert went out → the queued alert is withdrawn, no "back online"
reset role;
update public.heartbeats set received_at = now() - interval '80 hours' where user_id = '11111111-1111-4111-8111-111111111111';
reset role; set local role service_role; set local request.jwt.claims = '{"role":"service_role"}';
select results_eq($$select (public.watchdog_scan()->>'new_silence_events')::int$$, array[1], 'TA-3: new silence episode');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select jsonb_array_length(public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(), 'approved', 3::smallint, 3::smallint, 1::smallint, 0::smallint, 2::smallint, '0.1.0 (1)')->'notifications')$$, array[0], 'TA-3: back before the alert was sent → nothing');
reset role;
select results_eq($$select count(*)::int from public.notification_outbox where type = 'heartbeat_missing' and sent_at is null$$, array[0], 'TA-3: the unsent silence alert was withdrawn');

-- ======================= PA-5 direct RPC unpair still notifies; retention =======================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select lives_ok($$select public.end_partnership((select id from public.partnerships where requester_id = '11111111-1111-4111-8111-111111111111' and status = 'active'))$$, 'PA-5: alice unpairs via /rest/v1/rpc (no Edge Function)');
reset role;
select results_eq($$select count(*)::int from public.notification_outbox where type = 'partner_unpaired' and recipient_id = '22222222-2222-4222-8222-222222222222' and sent_at is null$$, array[1], 'PA-5: partner_unpaired queued anyway (watchdog delivers it)');
select results_eq($$select count(*)::int from public.notification_outbox where type = 'partner_unpaired' and recipient_id = '22222222-2222-4222-8222-222222222222' and (module_kind is not null or weaken_change is not null or level_from is not null or level_to is not null)$$, array[0], 'PA-5: the unpaired alert carries who and when only (no module, no change kind)');
select results_eq($$select count(*)::int from public.unlock_requests where requester_id = '11111111-1111-4111-8111-111111111111' and status = 'pending'$$, array[0], 'PA-5: unpairing cancels every pending unlock and weakening request at once');
update public.tamper_events set received_at = now() - interval '91 days', detected_at = now() - interval '91 days' where kind = 'module_weakened' and user_id = '11111111-1111-4111-8111-111111111111';
update public.invite_attempts set attempted_at = now() - interval '2 hours';
reset role; set local role service_role; set local request.jwt.claims = '{"role":"service_role"}';
select ok((public.watchdog_scan()->>'pruned')::int > 0, 'retention: watchdog prunes');
reset role;
select results_eq($$select count(*)::int from public.tamper_events where kind = 'module_weakened' and user_id = '11111111-1111-4111-8111-111111111111'$$, array[0], 'retention: tamper events > 90 days deleted');
select results_eq($$select count(*)::int from public.invite_attempts$$, array[0], 'retention: invite attempts > 1 h deleted');

select * from finish();
rollback;
