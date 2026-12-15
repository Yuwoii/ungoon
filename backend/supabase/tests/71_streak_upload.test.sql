-- R2-2 streak upload (migration 20261213000100): publish_streak_counts (ST-3, ST-4).
--   replace-the-set upsert with one updated_at, D7 key allowlist, ranges, caller only, active partner required,
--   partner reads it through partner_modules, RLS keeps rows private.
-- Seed: alice (11111111) has bob (22222222) as ACTIVE partner (alice = requester) and 2 streak rows (gambling, porn);
-- bob supports alice but has no partner of his own; cleo (33333333) is unpaired.
begin;
create extension if not exists pgtap with schema extensions;
select * from no_plan();

-- ================= grants / definer =================
select ok(not has_function_privilege('anon', 'public.publish_streak_counts(jsonb)', 'execute'), 'anon: no execute');
select ok(has_function_privilege('authenticated', 'public.publish_streak_counts(jsonb)', 'execute'), 'authenticated: execute');
select ok(not has_function_privilege('public', 'public.publish_streak_counts(jsonb)', 'execute'), 'public: no execute');
select results_eq($$select count(*)::int from pg_proc where oid = 'public.publish_streak_counts(jsonb)'::regprocedure
                     and prosecdef and proconfig @> array['search_path=""']$$,
                  array[1], 'security definer, empty search_path');

-- ================= publish: replace the set =================
reset role;
update public.streak_counts set updated_at = now() - interval '1 hour' where user_id = '11111111-1111-4111-8111-111111111111';
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select lives_ok($$select public.publish_streak_counts(jsonb_build_array(
  jsonb_build_object('module_kind','gambling','module_slot',0,'current_streak',13,'best_streak',30,'as_of_date',(current_date - 1)::text),
  jsonb_build_object('module_kind','custom','module_slot',2,'current_streak',0,'best_streak',4,'as_of_date',(current_date - 1)::text,
                     'user_id','11111111-1111-4111-8111-111111111111')))$$,
                'publish: gambling updated, custom:2 added (with own user_id)');
select results_eq($$select module_kind::text || ':' || module_slot || ':' || current_streak || ':' || best_streak || ':'
                           || (as_of_date = current_date - 1) || ':' || (updated_at = now())
                      from public.streak_counts order by module_kind, module_slot$$,
                  array['gambling:0:13:30:true:true', 'custom:2:0:4:true:true'],
                  'porn (not listed) deleted; every row stamped with the same updated_at = now()');

-- validation (D7 key allowlist, shapes, ranges)
select throws_ok($$select public.publish_streak_counts('[{"module_kind":"porn","module_slot":0,"current_streak":1,"best_streak":1,"as_of_date":"2026-12-12","app":"x"}]'::jsonb)$$,
                 'P0001', 'UG_INVALID_INPUT', 'extra key → UG_INVALID_INPUT (D7)');
select throws_ok($$select public.publish_streak_counts('[{"module_kind":"porn","module_slot":0,"current_streak":1,"best_streak":1,"as_of_date":"2026-12-12","opens":3}]'::jsonb)$$,
                 'P0001', 'UG_INVALID_INPUT', 'usage-like key → UG_INVALID_INPUT (D7)');
select throws_ok($$select public.publish_streak_counts('[{"module_kind":"porn","module_slot":0,"current_streak":1,"best_streak":1}]'::jsonb)$$,
                 'P0001', 'UG_INVALID_INPUT', 'missing as_of_date → UG_INVALID_INPUT');
select throws_ok($$select public.publish_streak_counts('{"module_kind":"porn"}'::jsonb)$$, 'P0001', 'UG_INVALID_INPUT', 'not an array');
select throws_ok($$select public.publish_streak_counts(null)$$, 'P0001', 'UG_INVALID_INPUT', 'null');
select throws_ok($$select public.publish_streak_counts((select jsonb_agg(jsonb_build_object('module_kind','porn','module_slot',0,'current_streak',1,'best_streak',1,'as_of_date',current_date::text)) from generate_series(1, 16)))$$,
                 'P0001', 'UG_INVALID_INPUT', '16 elements → UG_INVALID_INPUT');
select throws_ok($$select public.publish_streak_counts('[{"module_kind":"porn","module_slot":0,"current_streak":1,"best_streak":1,"as_of_date":"2026-12-12"},{"module_kind":"porn","module_slot":0,"current_streak":2,"best_streak":2,"as_of_date":"2026-12-12"}]'::jsonb)$$,
                 'P0001', 'UG_INVALID_INPUT', 'duplicate (kind, slot) → UG_INVALID_INPUT');
select throws_ok($$select public.publish_streak_counts('[{"module_kind":"tiktok","module_slot":0,"current_streak":1,"best_streak":1,"as_of_date":"2026-12-12"}]'::jsonb)$$,
                 'P0001', 'UG_INVALID_MODULE', 'unknown kind → UG_INVALID_MODULE');
select throws_ok($$select public.publish_streak_counts('[{"module_kind":"custom","module_slot":0,"current_streak":1,"best_streak":1,"as_of_date":"2026-12-12"}]'::jsonb)$$,
                 'P0001', 'UG_INVALID_MODULE', 'custom slot 0 → UG_INVALID_MODULE');
select throws_ok($$select public.publish_streak_counts('[{"module_kind":"porn","module_slot":1,"current_streak":1,"best_streak":1,"as_of_date":"2026-12-12"}]'::jsonb)$$,
                 'P0001', 'UG_INVALID_MODULE', 'porn slot 1 → UG_INVALID_MODULE');
select throws_ok($$select public.publish_streak_counts('[{"module_kind":"porn","module_slot":0,"current_streak":5,"best_streak":4,"as_of_date":"2026-12-12"}]'::jsonb)$$,
                 'P0001', 'UG_INVALID_INPUT', 'best < current → UG_INVALID_INPUT');
select throws_ok($$select public.publish_streak_counts('[{"module_kind":"porn","module_slot":0,"current_streak":-1,"best_streak":4,"as_of_date":"2026-12-12"}]'::jsonb)$$,
                 'P0001', 'UG_INVALID_INPUT', 'negative → UG_INVALID_INPUT');
select throws_ok($$select public.publish_streak_counts('[{"module_kind":"porn","module_slot":0,"current_streak":1.5,"best_streak":4,"as_of_date":"2026-12-12"}]'::jsonb)$$,
                 'P0001', 'UG_INVALID_INPUT', 'fraction → UG_INVALID_INPUT');
select throws_ok($$select public.publish_streak_counts('[{"module_kind":"porn","module_slot":0,"current_streak":1,"best_streak":36601,"as_of_date":"2026-12-12"}]'::jsonb)$$,
                 'P0001', 'UG_INVALID_INPUT', 'over 36600 → UG_INVALID_INPUT');
select throws_ok($$select public.publish_streak_counts('[{"module_kind":"porn","module_slot":0,"current_streak":"1","best_streak":4,"as_of_date":"2026-12-12"}]'::jsonb)$$,
                 'P0001', 'UG_INVALID_INPUT', 'streak as string → UG_INVALID_INPUT');
select throws_ok($$select public.publish_streak_counts('[{"module_kind":"porn","module_slot":0,"current_streak":1,"best_streak":4,"as_of_date":"2026-02-30"}]'::jsonb)$$,
                 'P0001', 'UG_INVALID_INPUT', 'impossible date → UG_INVALID_INPUT');
select throws_ok($$select public.publish_streak_counts('[{"module_kind":"porn","module_slot":0,"current_streak":1,"best_streak":4,"as_of_date":"2026-12-12T10:00:00Z"}]'::jsonb)$$,
                 'P0001', 'UG_INVALID_INPUT', 'timestamp instead of a day → UG_INVALID_INPUT');
select throws_ok($$select public.publish_streak_counts(jsonb_build_array(jsonb_build_object('module_kind','porn','module_slot',0,'current_streak',1,'best_streak',4,'as_of_date',(current_date + 3)::text)))$$,
                 'P0001', 'UG_INVALID_INPUT', 'day far in the future → UG_INVALID_INPUT');
select throws_ok($$select public.publish_streak_counts('[{"module_kind":"porn","module_slot":0,"current_streak":1,"best_streak":4,"as_of_date":"2026-12-12","user_id":"22222222-2222-4222-8222-222222222222"}]'::jsonb)$$,
                 'P0001', 'UG_INVALID_INPUT', 'someone else''s user_id → UG_INVALID_INPUT');
select throws_ok($$select public.publish_streak_counts('[{"module_kind":"porn","module_slot":0,"current_streak":1,"best_streak":4,"as_of_date":"2026-12-12","user_id":7}]'::jsonb)$$,
                 'P0001', 'UG_INVALID_INPUT', 'user_id not a string → UG_INVALID_INPUT');
select results_eq($$select count(*)::int from public.streak_counts$$, array[2], 'refused calls changed nothing');

-- ================= partner read (ST-4) =================
set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select results_eq($$select coalesce(module_kind::text, '-') || ':' || module_slot || ':' || current_streak || ':' || best_streak
                      from public.partner_modules('11111111-1111-4111-8111-111111111111') where current_streak is not null order by 1$$,
                  array['custom:2:0:4', 'gambling:0:13:30'], 'bob (partner) reads alice''s published streaks');
select results_eq($$select count(*)::int from public.streak_counts where user_id = '11111111-1111-4111-8111-111111111111'$$,
                  array[0], 'RLS: bob has no direct SELECT on alice''s streak rows');

-- ================= refusal: no active partner of one's own =================
-- bob supports alice but has no partner himself
select throws_ok($$select public.publish_streak_counts('[{"module_kind":"porn","module_slot":0,"current_streak":1,"best_streak":1,"as_of_date":"2026-12-12"}]'::jsonb)$$,
                 'P0001', 'UG_NO_PARTNER', 'supporter-only (bob) → UG_NO_PARTNER');
select lives_ok($$select public.publish_streak_counts('[]'::jsonb)$$, 'supporter-only (bob): empty list (clear own rows) needs no partner');
set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select throws_ok($$select public.publish_streak_counts('[{"module_kind":"porn","module_slot":0,"current_streak":1,"best_streak":1,"as_of_date":"2026-12-12"}]'::jsonb)$$,
                 'P0001', 'UG_NO_PARTNER', 'unpaired (cleo) → UG_NO_PARTNER');
select throws_ok($$select public.partner_modules('11111111-1111-4111-8111-111111111111')$$, 'P0001', 'UG_NOT_FOUND', 'non-partner cannot read alice''s streaks');
select results_eq($$select count(*)::int from public.streak_counts$$, array[0], 'cleo sees no rows (RLS)');
set local request.jwt.claims = '{"role":"authenticated"}';
select throws_ok($$select public.publish_streak_counts('[]'::jsonb)$$, 'P0001', 'UG_AUTH_REQUIRED', 'no subject → UG_AUTH_REQUIRED');
reset role;
set local role anon; set local request.jwt.claims = '{"role":"anon"}';
select throws_ok($$select public.publish_streak_counts('[]'::jsonb)$$, '42501', null, 'anon cannot call it');
reset role;
select results_eq($$select count(*)::int from public.streak_counts where user_id <> '11111111-1111-4111-8111-111111111111'$$, array[0],
                  'refused callers wrote nothing');

-- an ended pairing closes the door again
reset role;
update public.partnerships set status = 'ended', ended_at = now()
 where requester_id = '11111111-1111-4111-8111-111111111111' and status = 'active';
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select throws_ok($$select public.publish_streak_counts(jsonb_build_array(jsonb_build_object('module_kind','porn','module_slot',0,'current_streak',1,'best_streak',1,'as_of_date',current_date::text)))$$,
                 'P0001', 'UG_NO_PARTNER', 'after unpairing: non-empty list → UG_NO_PARTNER');
select lives_ok($$select public.publish_streak_counts('[]'::jsonb)$$, 'after unpairing: empty list accepted (clear)');
select results_eq($$select count(*)::int from public.streak_counts$$, array[0], 'after unpairing: empty list deleted all of the caller''s rows');
reset role;
update public.partnerships set status = 'active', ended_at = null
 where requester_id = '11111111-1111-4111-8111-111111111111' and partner_id = '22222222-2222-4222-8222-222222222222';
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select lives_ok($$select public.publish_streak_counts('[]'::jsonb)$$, 'empty list');
select results_eq($$select count(*)::int from public.streak_counts$$, array[0], 'empty list deletes all of the caller''s rows');

-- ================= retention: end_partnership deletes the requester's rows (D7) =================
select lives_ok($$select public.publish_streak_counts(jsonb_build_array(
  jsonb_build_object('module_kind','gambling','module_slot',0,'current_streak',2,'best_streak',5,'as_of_date',(current_date - 1)::text)))$$,
                'republish before unpairing');
select results_eq($$select count(*)::int from public.streak_counts$$, array[1], 'one row published');
-- the PARTNER (bob) ends the pairing: alice's rows go too
set local request.jwt.claims = '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}';
select lives_ok($$select public.end_partnership((select id from public.partnerships
                    where requester_id = '11111111-1111-4111-8111-111111111111' and status = 'active'))$$,
                'bob (partner) ends the pairing');
reset role;
select results_eq($$select count(*)::int from public.streak_counts where user_id = '11111111-1111-4111-8111-111111111111'$$,
                  array[0], 'ended pairing → requester''s streak_counts rows gone');
-- the requester ending it deletes them as well
update public.partnerships set status = 'active', ended_at = null, ended_by = null
 where requester_id = '11111111-1111-4111-8111-111111111111' and partner_id = '22222222-2222-4222-8222-222222222222';
insert into public.streak_counts (user_id, module_kind, module_slot, current_streak, best_streak, as_of_date)
values ('11111111-1111-4111-8111-111111111111', 'porn', 0, 1, 1, current_date);
set local role authenticated; set local request.jwt.claims = '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}';
select lives_ok($$select public.end_partnership((select id from public.partnerships
                    where requester_id = '11111111-1111-4111-8111-111111111111' and status = 'active'))$$,
                'alice (requester) ends the pairing');
reset role;
select results_eq($$select count(*)::int from public.streak_counts where user_id = '11111111-1111-4111-8111-111111111111'$$,
                  array[0], 'requester ending it → own streak_counts rows gone');

-- ================= privacy (D7) =================
select results_eq($$select count(*)::int from information_schema.columns where table_schema = 'public' and table_name = 'streak_counts'$$,
                  array[7], 'streak_counts still has exactly its 7 allowlisted columns');
select is((select string_agg(p.parameter_name::text, ',' order by p.ordinal_position)
             from information_schema.parameters p join information_schema.routines r using (specific_schema, specific_name)
            where r.routine_schema = 'public' and r.routine_name = 'publish_streak_counts' and p.parameter_mode = 'IN'),
          'p_counts', 'one argument, p_counts');

select * from finish();
rollback;
