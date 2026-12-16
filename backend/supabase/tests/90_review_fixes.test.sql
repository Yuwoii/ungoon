-- App Review check 2026-12-16 (migration 20261216000100): module states end with the pairing, ended pairings are
-- pruned after 90 days, display names are filtered.
-- Seed: alice (11111111) has bob (22222222) as ACTIVE partner; cleo (33333333) is unpaired.
begin;
create extension if not exists pgtap with schema extensions;
select * from no_plan();

-- ================= names =================
select ok(ungoon_private.is_name_allowed(n), 'allowed: ' || n)
  from unnest(array['Alex', 'Jo', 'Nazir', 'Fagan', 'Huremovic', 'Dickens', 'Cassandra', 'Müller', 'Zoë', '李雷', 'J. R.',
                    'Alex 2', 'Dr. Meier', '🙂', 'Nigel', 'Anna-Lena', 'St. Gallen', '1337']) n;
select ok(not ungoon_private.is_name_allowed(n), 'refused: ' || n)
  from unnest(array['Hitler', 'h1tler', 'H i t l e r', 'Hurensohn 3', 'nazi', 'Big Nazi!', 'FUCK you', 'www.x.ch', 'x.com',
                    'https://a', 'spam.app now', 'W1chser']) n;
select ok(not ungoon_private.is_name_allowed('Al' || chr(8238) || 'ex'), 'refused: bidi override');
select ok(not ungoon_private.is_name_allowed('Al' || chr(8203) || 'ex'), 'refused: zero-width space');
select ok(not ungoon_private.is_name_allowed(null), 'refused: null');

set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select throws_ok($$update public.profiles set display_name = 'Hitler' where id = '11111111-1111-4111-8111-111111111111'$$,
  'P0001', 'UG_NAME_NOT_ALLOWED', 'a client cannot set a refused name');
select lives_ok($$update public.profiles set display_name = 'Alexandra' where id = '11111111-1111-4111-8111-111111111111'$$,
  'a normal rename works');
select lives_ok($$update public.profiles set discreet_notifications = true where id = '11111111-1111-4111-8111-111111111111'$$,
  'other fields are not checked');
reset role;

-- ================= the supporting side ends the pairing; module states go =================
insert into public.module_states (user_id, module_kind, enabled, level) values
  ('11111111-1111-4111-8111-111111111111', 'gambling', true, 'commit') on conflict do nothing;
select ok((select count(*) from public.module_states where user_id = '11111111-1111-4111-8111-111111111111') > 0, 'alice has module states');
set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select is((select public.end_partnership(partnership_id) ->> 'ended_by_role' from public.partner_overview() limit 1), 'partner',
  'bob, who only supports alice, can end it');
reset role;
select is((select count(*)::int from public.module_states where user_id = '11111111-1111-4111-8111-111111111111'), 0,
  'alice''s module states are gone');
select is((select count(*)::int from public.partner_notices where recipient_id = '11111111-1111-4111-8111-111111111111'), 1,
  'alice is told');

-- ================= retention =================
select is(ungoon_private.prune_partnerships(), 0, 'a fresh ended pairing stays');
update public.partnerships set ended_at = now() - interval '91 days' where requester_id = '11111111-1111-4111-8111-111111111111' and status = 'ended';
select ok(ungoon_private.prune_partnerships() >= 1, 'deleted after 90 days');
select ok(not has_function_privilege('authenticated', 'ungoon_private.prune_partnerships()', 'execute'), 'authenticated: no prune');
select is((select count(*)::int from cron.job where jobname = 'ungoon-partnerships-retention'), 1, 'the retention job exists');
select * from finish();
rollback;
