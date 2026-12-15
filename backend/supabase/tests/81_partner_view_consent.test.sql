-- PA-8 partner consent (migration 20261215000200): without a yes no module kind, slot, level or change reaches the
-- partner; alerts and requests still do. Covers: default, yes, no, withdrawal, unpair, a later partner, raw RPC.
-- Seed: alice (11111111, said yes) has bob (22222222) as ACTIVE partner; cleo (33333333) is unpaired.
begin;
create extension if not exists pgtap with schema extensions;
select * from no_plan();

-- ================= default and grants =================
select col_default_is('public', 'profiles', 'partner_view', 'overall', 'PA-8: everyone starts at overall');
select results_eq($$select partner_view::text from public.profiles where id = '33333333-3333-4333-8333-333333333333'$$,
  array['overall'], 'a profile created without an answer is overall');
select ok(not has_function_privilege('anon', 'public.partner_requests()', 'execute'), 'anon: no partner_requests');
select ok(not has_function_privilege('public', 'public.partner_requests()', 'execute'), 'public: no partner_requests');
select ok(has_function_privilege('authenticated', 'public.partner_requests()', 'execute'), 'authenticated: partner_requests');
select results_eq($$select count(*)::int from pg_proc where prosecdef and proconfig @> array['search_path=""']
                     and oid in ('public.partner_requests()'::regprocedure, 'ungoon_private.shows_kinds(uuid)'::regprocedure)$$,
  array[2], 'both new functions: security definer, empty search_path');
select ok(not ungoon_private.shows_kinds('99999999-9999-4999-8999-999999999999'), 'fails closed: unknown user → no kinds');
select ok(not ungoon_private.shows_kinds(null), 'fails closed: null → no kinds');

-- ================= fixtures =================
update public.partnerships set accepted_at = now() - interval '1 hour' where status = 'active';
insert into public.module_states (user_id, module_kind, enabled, level, lock_until) values
  ('11111111-1111-4111-8111-111111111111', 'gambling', true, 'lockdown', now() + interval '30 days');
insert into public.unlock_requests (id, requester_id, partner_id, partnership_id, module_kind, level, requested_minutes, reason_code, expires_at)
  select '0000008a-0000-4000-8000-00000000000a', requester_id, partner_id, id, 'gambling', 'lockdown', 15, 'work', now() + interval '30 min'
    from public.partnerships where requester_id = '11111111-1111-4111-8111-111111111111';
insert into public.unlock_requests (id, requester_id, partner_id, partnership_id, request_kind, module_kind, level, weaken_change, level_to, expires_at)
  select '0000008b-0000-4000-8000-00000000000b', requester_id, partner_id, id, 'weakening', 'porn', 'lockdown', 'lower_level', 'commit', now() + interval '1 day'
    from public.partnerships where requester_id = '11111111-1111-4111-8111-111111111111';
insert into public.tamper_events (user_id, kind, detected_at, resolved_at) values
  ('11111111-1111-4111-8111-111111111111', 'web_blocker_off', now() - interval '20 minutes', now() - interval '10 minutes');
insert into public.tamper_events (user_id, kind, detected_at) values
  ('11111111-1111-4111-8111-111111111111', 'auth_revoked', now() - interval '5 minutes');
insert into public.tamper_events (user_id, kind, detected_at, module_kind, module_slot, weaken_change, level_from, level_to) values
  ('11111111-1111-4111-8111-111111111111', 'module_weakened', now() - interval '1 minute', 'gambling', 0, 'lower_level', 'lockdown', 'nudge');

-- ================= yes (per_module): everything as before =================
set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select results_eq($$select count(*)::int from public.unlock_requests$$, array[2], 'yes: the partner''s direct read still works (builds 8 and 9)');
select set_eq($$select module_kind::text || ':' || module_slot || ':' || level from public.partner_requests()$$,
  array['gambling:0:lockdown', 'porn:0:lockdown'], 'yes: partner_requests names the modules');
select set_eq($$select kind::text from public.partner_tamper_events('11111111-1111-4111-8111-111111111111')$$,
  array['web_blocker_off', 'auth_revoked', 'module_weakened'], 'yes: alerts keep their kind');
select results_eq($$select count(*)::int from public.partner_tamper_events('11111111-1111-4111-8111-111111111111')
                     where kind = 'web_blocker_off' and resolved_at is not null$$, array[1], 'yes: the end of the switch-off is shown');

-- ================= withdrawn (overall) =================
set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select lives_ok($$update public.profiles set partner_view = 'overall' where id = '11111111-1111-4111-8111-111111111111'$$, 'alice withdraws with a plain profile update');
select results_eq($$select count(*)::int from public.unlock_requests where module_kind is not null$$, array[2], 'alice still sees her own requests in full');

set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select results_eq($$select count(*)::int from public.unlock_requests$$, array[0], 'overall: no direct read of a row that names a module');
select results_eq($$select count(*)::int from public.partner_requests()$$, array[2], 'overall: both requests still arrive');
select is_empty($$select 1 from public.partner_requests() where module_kind is not null or module_slot is not null
                    or level is not null or weaken_change is not null or level_to is not null$$, 'overall: requests carry no module field');
select results_eq($$select (requested_minutes, reason_code::text) from public.partner_requests() where request_kind = 'unlock'$$,
  $$values ((15::smallint, 'work'::text))$$, 'overall: minutes and the preset reason stay');
select results_eq($$select (count(*)::int, count(*) filter (where kind = 'module_weakened')::int, count(*) filter (where kind = 'web_blocker_off')::int)
                      from public.partner_tamper_events('11111111-1111-4111-8111-111111111111')$$,
  $$values ((3, 2, 0))$$, 'overall: every alert arrives; web_blocker_off reads as module_weakened');
select results_eq($$select count(*)::int from public.partner_tamper_events('11111111-1111-4111-8111-111111111111')
                     where resolved_at is not null$$, array[0], 'overall: no resolved_at gives the Safari list away (a real module_weakened has none)');
select is_empty($$select 1 from public.partner_tamper_events('11111111-1111-4111-8111-111111111111')
                   where module_kind is not null or module_slot is not null or weaken_change is not null or level_from is not null or level_to is not null$$,
  'overall: alerts carry no module field');
select results_eq($$select (count(*)::int, bool_and(module_kind is null and module_slot is null and level is null and lock_until is null))
                      from public.partner_modules('11111111-1111-4111-8111-111111111111')$$,
  $$values ((1, true))$$, 'overall: one aggregate module row, no kind, slot, level or lock end');
select is_empty($$select 1 from public.unlock_request_counts('11111111-1111-4111-8111-111111111111') where module_kind is not null$$,
  'overall: counts name no module');

-- The answer (also by a raw RPC call) names no module, the requester's own row and push do.
select results_eq($$select (r.status::text, r.granted_minutes, r.module_kind is null and r.module_slot is null and r.level is null
                             and r.weaken_change is null and r.level_to is null)
                      from public.respond_unlock_request('0000008a-0000-4000-8000-00000000000a', true) r$$,
  $$values (('approved'::text, 15::smallint, true))$$, 'overall: respond_unlock_request answers without the module');
select results_eq($$select (r.status::text, r.module_kind is null and r.weaken_change is null and r.level_to is null)
                      from public.respond_unlock_request('0000008b-0000-4000-8000-00000000000b', false) r$$,
  $$values (('denied'::text, true))$$, 'overall: the same for a weakening request');
reset role;
select results_eq($$select (module_kind::text, level::text, status::text) from public.unlock_requests where id = '0000008a-0000-4000-8000-00000000000a'$$,
  $$values (('gambling'::text, 'lockdown'::text, 'approved'::text))$$, 'the stored row is unchanged');

-- ================= other users =================
set local role authenticated; set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select is_empty('select 1 from public.partner_requests()', 'cleo: no requests');
set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select is_empty('select 1 from public.partner_requests()', 'alice: her own requests are not "addressed to me"');

-- ================= what the server would show (my_partner_sharing) =================
select ok(not has_function_privilege('anon', 'public.my_partner_sharing()', 'execute'), 'anon: no my_partner_sharing');
select ok(has_function_privilege('authenticated', 'public.my_partner_sharing()', 'execute'), 'authenticated: my_partner_sharing');
reset role;
-- An earlier pairing's request and a request of a kind whose module is long gone.
insert into public.partnerships (id, requester_id, partner_id, status, accepted_at, ended_at, created_at)
  values ('0000008c-0000-4000-8000-00000000000c', '11111111-1111-4111-8111-111111111111', '33333333-3333-4333-8333-333333333333',
          'ended', now() - interval '20 days', now() - interval '10 days', now() - interval '21 days');
insert into public.unlock_requests (requester_id, partner_id, partnership_id, module_kind, module_slot, level, requested_minutes, reason_code, status, created_at, expires_at)
  values ('11111111-1111-4111-8111-111111111111', '33333333-3333-4333-8333-333333333333', '0000008c-0000-4000-8000-00000000000c',
          'custom', 1, 'commit', 15, 'work', 'cancelled', now() - interval '15 days', now() - interval '15 days' + interval '30 min');
delete from public.module_states where user_id = '11111111-1111-4111-8111-111111111111' and module_kind <> 'gaming';
delete from public.streak_counts where user_id = '11111111-1111-4111-8111-111111111111' and module_kind <> 'gaming';
insert into public.module_states (user_id, module_kind, enabled, level) values ('11111111-1111-4111-8111-111111111111', 'gaming', true, 'commit')
  on conflict do nothing;
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select partner_view::text, published_kinds::text[], (earlier_kinds && array['gambling','porn']::public.module_kind[]),
                           'custom' = any (earlier_kinds::text[]) from public.my_partner_sharing()$$,
  $$values ('overall'::text, array['gaming'], true, false)$$, 'alice: her published kinds and the kinds of this pairing''s requests and alerts, not an earlier pairing''s');
select ok((select earlier_kinds @> array['gambling','porn']::public.module_kind[] from public.my_partner_sharing()), 'alice: both earlier kinds are named');
set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select results_eq($$select partner_view::text, cardinality(published_kinds), cardinality(earlier_kinds) from public.my_partner_sharing()$$,
  $$values ('overall'::text, 0, 0)$$, 'cleo: nothing without an active partner, and nothing of alice');

-- ================= the end of a switched-off Safari list is not pushed without a yes =================
set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
create function pg_temp.beat(p_state public.web_blocker_state) returns text[] language sql as $$
  select coalesce(array_agg(n ->> 'type'), '{}') from jsonb_array_elements(public.record_heartbeat('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, now(),
    'approved', 1::smallint, 1::smallint, 0::smallint, 1::smallint, 0::smallint, '1.0.10 (10)', p_state) -> 'notifications') n $$;
select results_eq($$select pg_temp.beat('off')$$, $$values (array['web_blocker_off'])$$,
  'overall: the switch-off is queued (worded as a weakening at send time)');
select results_eq($$select pg_temp.beat('on')$$, $$values ('{}'::text[])$$, 'overall: switched on again → no push that would name the event');
select is_empty($$select 1 from public.tamper_events where kind = 'web_blocker_off' and resolved_at is null$$, 'the episode is closed all the same');
select lives_ok($$update public.profiles set partner_view = 'per_module' where id = '11111111-1111-4111-8111-111111111111'$$, 'alice says yes');
select results_eq($$select pg_temp.beat('off')$$, $$values (array['web_blocker_off'])$$, 'yes: switch-off queued');
select results_eq($$select pg_temp.beat('on')$$, $$values (array['protection_restored'])$$, 'yes: the restore is pushed as before');

-- ================= module rows of an earlier pairing =================
reset role;
update public.partnerships set accepted_at = now() + interval '1 second' where status = 'active';
set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select is_empty($$select 1 from public.partner_modules('11111111-1111-4111-8111-111111111111')$$,
  'yes: rows published before this pairing began are not shown (kinds the new yes never named)');
set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select results_eq($$select cardinality(published_kinds) from public.my_partner_sharing()$$, array[0], 'and they do not count as published');
reset role;
update public.partnerships set accepted_at = now() - interval '1 hour' where status = 'active';
set local role authenticated;

-- ================= the answer ends with the pairing =================
select lives_ok($$update public.profiles set partner_view = 'per_module' where id = '11111111-1111-4111-8111-111111111111'$$, 'alice says yes again');
reset role;
update public.profiles set partner_view = 'per_module' where id = '22222222-2222-4222-8222-222222222222';
set local role authenticated; set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select lives_ok($$select public.end_partnership((select id from public.partnerships where status = 'active'))$$, 'bob (the partner) unpairs');
reset role;
select results_eq($$select partner_view::text from public.profiles where id = '11111111-1111-4111-8111-111111111111'$$,
  array['overall'], 'unpair: alice is back at overall, so a later partner starts without kinds');
select results_eq($$select partner_view::text from public.profiles where id = '22222222-2222-4222-8222-222222222222'$$,
  array['per_module'], 'unpair: bob''s own answer (about his partner) is untouched');

select * from finish();
rollback;
