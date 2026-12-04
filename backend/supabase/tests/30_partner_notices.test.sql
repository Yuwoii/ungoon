-- PA-5 (owner decision 2026-12-04): the person who did NOT unpair gets one partner_notices row (M1-UnpairedCard).
-- Covers: RLS (recipient only; other users, the unpairing person and anon see nothing; the ex-partner can still read
-- it after unpairing), end_partnership writes exactly one notice for the counterpart and none for the caller (both
-- roles), list_partner_notices / dismiss_partner_notice, no notice for a withdrawn invite, retention (30 days) and
-- the pg_cron job. Seed: alice (11111111) has bob (22222222) as ACTIVE partner; cleo (33333333) is unpaired.
begin;
create extension if not exists pgtap with schema extensions;
select * from no_plan();

-- ================= bob (PARTNER role) unpairs from alice =================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select results_eq($$select count(*)::int from public.list_partner_notices()$$, array[0], 'bob: no notices before unpairing');
select lives_ok($$select public.end_partnership((select id from public.partnerships where status = 'active' limit 1))$$, 'bob (partner role): unpairs');
select results_eq($$select count(*)::int from public.partner_notices$$, array[0], 'bob (caller): no notice for himself (table)');
select results_eq($$select count(*)::int from public.list_partner_notices()$$, array[0], 'bob (caller): no notice for himself (RPC)');

reset role;
select results_eq($$select count(*)::int from public.partner_notices$$, array[1], 'PA-5: exactly one notice per unpairing');
select results_eq($$select recipient_id::text from public.partner_notices$$, array['11111111-1111-4111-8111-111111111111'], 'PA-5: the notice goes to the counterpart (alice, requester role)');
select results_eq($$select count(*)::int from public.partner_notices n join public.partnerships p on p.requester_id = n.recipient_id
                     where p.status = 'ended' and n.occurred_at = p.ended_at$$, array[1], 'PA-5: occurred_at = the pairing''s ended_at');

-- ================= alice (recipient, now ex-partner) =================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select count(*)::int from public.partner_notices$$, array[1], 'alice (ex-partner): reads her notice after unpairing');
select results_eq($$select kind || ':' || counterpart_name from public.list_partner_notices()$$, array['partner_unpaired:Bob'], 'alice: list returns kind + display-name snapshot');
select throws_ok($$insert into public.partner_notices (recipient_id, kind, counterpart_name, occurred_at) values ('11111111-1111-4111-8111-111111111111', 'partner_unpaired', 'Fake', now())$$, '42501', null, 'alice: no direct insert');
select throws_ok($$update public.partner_notices set dismissed_at = now()$$, '42501', null, 'alice: no direct update (dismiss only via RPC)');
select throws_ok($$delete from public.partner_notices$$, '42501', null, 'alice: no direct delete');

-- ================= other users + anon =================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select results_eq($$select count(*)::int from public.partner_notices$$, array[0], 'cleo: sees no one else''s notices (table)');
select results_eq($$select count(*)::int from public.list_partner_notices()$$, array[0], 'cleo: list is empty');
select throws_ok($$select public.dismiss_partner_notice((select id from public.partner_notices limit 1))$$, 'P0001', 'UG_NOT_FOUND', 'cleo: dismissing an id she cannot see → UG_NOT_FOUND');
reset role;  -- bob cannot read the id himself; take it as postgres to test the RPC's own check
select set_config('t.notice', (select id::text from public.partner_notices where recipient_id = '11111111-1111-4111-8111-111111111111'), true);
set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select throws_ok($$select public.dismiss_partner_notice(current_setting('t.notice')::uuid)$$, 'P0001', 'UG_NOT_FOUND', 'bob: cannot dismiss alice''s notice (even knowing its id)');
reset role;
select results_eq($$select count(*)::int from public.partner_notices where dismissed_at is null$$, array[1], 'bob''s attempt changed nothing');
set local role anon; set local request.jwt.claims = '{"role":"anon"}';
select throws_ok($$select * from public.partner_notices$$, '42501', null, 'anon: partner_notices denied');
select throws_ok($$select * from public.list_partner_notices()$$, '42501', null, 'anon: cannot call list_partner_notices');
select throws_ok($$select public.dismiss_partner_notice(gen_random_uuid())$$, '42501', null, 'anon: cannot call dismiss_partner_notice');

-- ================= alice dismisses ("Got it") =================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select throws_ok($$select public.dismiss_partner_notice(gen_random_uuid())$$, 'P0001', 'UG_NOT_FOUND', 'alice: unknown id → UG_NOT_FOUND');
select results_eq($$select public.dismiss_partner_notice(current_setting('t.notice')::uuid)->>'ok'$$, array['true'], 'alice: dismisses her own notice');
select results_eq($$select count(*)::int from public.list_partner_notices()$$, array[0], 'alice: list hides dismissed notices');
select results_eq($$select count(*)::int from public.partner_notices where dismissed_at is not null$$, array[1], 'alice: dismissed row still readable until retention');
select set_config('t.dismissed', (select dismissed_at::text from public.partner_notices), true);
select results_eq($$select public.dismiss_partner_notice(current_setting('t.notice')::uuid)->>'ok'$$, array['true'], 'alice: dismissing again is a no-op');
select results_eq($$select (dismissed_at = current_setting('t.dismissed')::timestamptz) from public.partner_notices$$, array[true], 'second dismiss keeps the first dismissed_at');

-- ================= withdrawn pending invite → no notice =================
select lives_ok($$select * from public.create_invite()$$, 'alice: creates an invite');
select lives_ok($$select public.end_partnership((select id from public.partnerships where status = 'pending'))$$, 'alice: withdraws the pending invite');
reset role;
select results_eq($$select count(*)::int from public.partner_notices$$, array[1], 'withdrawn invite: no new notice');

-- ================= alice (REQUESTER role) unpairs from cleo =================
insert into public.partnerships (requester_id, partner_id, status, accepted_at)
  values ('11111111-1111-4111-8111-111111111111', '33333333-3333-4333-8333-333333333333', 'active', now() - interval '1 hour');
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select lives_ok($$select public.end_partnership((select id from public.partnerships where status = 'active'))$$, 'alice (requester role): unpairs from cleo');
select results_eq($$select count(*)::int from public.list_partner_notices()$$, array[0], 'alice (caller): no new notice for herself');
reset role;
-- display name changed after the unpairing: the notice keeps the snapshot
update public.profiles set display_name = 'Alice Renamed' where id = '11111111-1111-4111-8111-111111111111';
select results_eq($$select count(*)::int from public.partner_notices where recipient_id = '33333333-3333-4333-8333-333333333333'$$, array[1], 'PA-5: exactly one notice for cleo (partner role)');
select results_eq($$select count(*)::int from public.partner_notices where recipient_id = '11111111-1111-4111-8111-111111111111'$$, array[1], 'PA-5: caller alice got no second notice');
set local role authenticated; set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select results_eq($$select counterpart_name from public.list_partner_notices()$$, array['Alice'], 'cleo (ex-partner): reads her notice; name is the snapshot at unpairing');
select results_eq($$select count(*)::int from public.partner_notices$$, array[1], 'cleo: sees only her own notice');

-- ================= list order =================
reset role;
insert into public.partner_notices (recipient_id, kind, counterpart_name, occurred_at)
  values ('33333333-3333-4333-8333-333333333333', 'partner_unpaired', 'Older', now() - interval '3 days');
set local role authenticated; set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select results_eq($$select counterpart_name from public.list_partner_notices()$$, array['Alice', 'Older'], 'list: newest first');

-- ================= shape constraints =================
reset role;
select throws_ok($$insert into public.partner_notices (recipient_id, kind, counterpart_name, occurred_at) values ('33333333-3333-4333-8333-333333333333', 'module_weakened', 'X', now())$$, '23514', null, 'kind: only partner_unpaired');
select throws_ok($$insert into public.partner_notices (recipient_id, kind, counterpart_name, occurred_at) values ('33333333-3333-4333-8333-333333333333', 'partner_unpaired', repeat('x', 31), now())$$, '23514', null, 'counterpart_name: max 30 chars');
select throws_ok($$insert into public.partner_notices (recipient_id, kind, counterpart_name, occurred_at) values ('33333333-3333-4333-8333-333333333333', 'partner_unpaired', E'a\nb', now())$$, '23514', null, 'counterpart_name: single line');

-- ================= retention (30 days) + cron job =================
update public.partner_notices set created_at = now() - interval '31 days', occurred_at = now() - interval '31 days'
 where counterpart_name = 'Older';
update public.partner_notices set created_at = now() - interval '29 days'
 where recipient_id = '11111111-1111-4111-8111-111111111111';
set local role service_role; set local request.jwt.claims = '{"role":"service_role"}';
select results_eq($$select ungoon_private.prune_partner_notices()$$, array[1], 'retention: one row older than 30 days deleted');
reset role;
select results_eq($$select count(*)::int from public.partner_notices where counterpart_name = 'Older'$$, array[0], 'retention: the 31-day-old notice is gone');
select results_eq($$select count(*)::int from public.partner_notices$$, array[2], 'retention: newer notices (incl. 29 days, dismissed) stay');
select results_eq($$select schedule || ' ' || command from cron.job where jobname = 'ungoon-partner-notices-retention'$$,
  array['17 3 * * * select ungoon_private.prune_partner_notices()'], 'retention: daily pg_cron job declared');
select ok(not has_function_privilege('authenticated', 'ungoon_private.prune_partner_notices()', 'execute'), 'retention function closed to clients');

-- ================= cascade =================
delete from auth.users where id = '33333333-3333-4333-8333-333333333333';
select results_eq($$select count(*)::int from public.partner_notices where recipient_id = '33333333-3333-4333-8333-333333333333'$$, array[0], 'account deletion removes the recipient''s notices');

select * from finish();
rollback;
