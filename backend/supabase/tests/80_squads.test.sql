-- Squads K1 (vault "11 Squads" §5–§9): schema, RLS/grants, D7, limits, reveal rule, streak engine, digest queue,
-- outbox shape, retention, export and delete. Generated user switches: `reset role` = postgres (fixtures);
-- authenticated users switch with SET LOCAL ROLE + request.jwt.claims, as in 10_rls.test.sql.
-- Users (fixtures, verified email): u1 Ann, u2 Ben, u3 Cat, u4 Dan, u5 Eve, u6 Fay, u7 Gus, u8 Hal, u9 Ivy,
-- u10 Jon, u11 Kim, u12 Lou, u13 Max, u14 Ned, u15 Oli (UNVERIFIED). Seed: alice / bob / cleo.
-- Squads: S1 = Ann (owner), Ben, Cat — check-ins, reveal, streak, digest, cheers, stats, export, delete.
--         S2 = Dan (owner) + direct fills — invites, cap, cheer squad limit, leave-completes-week, Forming freeze.
--         S3 = Eve (owner), Max, Ned — remove, rejoin bar, block both ways, owner promotion, empty squad deleted.
begin;
create extension if not exists pgtap with schema extensions;
select * from no_plan();

-- ---------- fixtures ----------
insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
                        raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
                        confirmation_token, recovery_token, email_change_token_new, email_change)
select '00000000-0000-0000-0000-000000000000', ('a0000000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid,
       'authenticated', 'authenticated', 'sq' || n || '@ungoon.test', '', case when n = 15 then null else now() end,
       '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now(), '', '', '', ''
  from generate_series(1, 15) n;
insert into public.profiles (id, display_name)
select ('a0000000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid,
       (array['Ann','Ben','Cat','Dan','Eve','Fay','Gus','Hal','Ivy','Jon','Kim','Lou','Max','Ned','Oli'])[n]
  from generate_series(1, 15) n;
select set_config('t.cw', ungoon_private.squad_monday(ungoon_private.squad_today())::text, true);
select set_config('t.today', ungoon_private.squad_today()::text, true);
create function pg_temp.h(p_code text) returns text language sql immutable as
  $$ select encode(sha256(convert_to(upper(p_code), 'UTF8')), 'hex') $$;
grant execute on function pg_temp.h(text) to authenticated;

-- ================= structure, grants, D7 =================
select is_empty($$
  select t || ':' || p from unnest(array['squads', 'squad_members', 'squad_invites', 'squad_week_checkins', 'squad_stats',
                                         'squad_cheers', 'squad_removals', 'user_blocks']) t,
                           unnest(array['SELECT', 'INSERT', 'UPDATE', 'DELETE']) p
   where has_table_privilege('authenticated', 'public.' || t, p) or has_table_privilege('anon', 'public.' || t, p)
$$, 'no direct client privilege on any squad table (rls.sql:82 select grant revoked)');
select is_empty($$
  select relname from pg_class where relnamespace = 'public'::regnamespace and relkind = 'r'
     and relname in ('squads', 'squad_members', 'squad_invites', 'squad_week_checkins', 'squad_stats', 'squad_cheers',
                     'squad_removals', 'user_blocks') and not (relrowsecurity and relforcerowsecurity)
$$, 'RLS enabled + forced on every squad table');
select is_empty($$
  select table_name || '.' || column_name from information_schema.columns
   where table_schema = 'public' and (table_name like 'squad%' or table_name = 'user_blocks')
     and (column_name ~* '(kind|slot|level|lock_until|module|minutes|reason|name|text|label)' or data_type in ('json', 'jsonb', 'ARRAY'))
$$, 'D7: no squad table has a module kind, level, name, free text or container column');
select is_empty($$
  select p.oid::regprocedure::text from pg_proc p
   where p.oid in ('public.squad_create()'::regprocedure, 'public.squad_invite_create()'::regprocedure,
                   'public.squad_join(text)'::regprocedure, 'public.squad_leave()'::regprocedure,
                   'public.squad_remove_member(uuid)'::regprocedure,
                   'public.squad_checkin(date,public.squad_week_mood)'::regprocedure,
                   'public.squad_set_sharing(boolean,boolean)'::regprocedure, 'public.squad_cheer(uuid)'::regprocedure,
                   'public.user_block(uuid)'::regprocedure, 'public.user_unblock(uuid)'::regprocedure,
                   'public.publish_squad_stats(integer,integer,date)'::regprocedure,
                   'public.squad_overview()'::regprocedure, 'public.lookup_invite(text)'::regprocedure)
     and not (p.prosecdef and p.proconfig @> array['search_path=""']
              and has_function_privilege('authenticated', p.oid, 'execute')
              and not has_function_privilege('anon', p.oid, 'execute'))
$$, 'squad RPCs: security definer, empty search_path, authenticated yes, anon no');
select ok(not has_function_privilege('authenticated', 'ungoon_private.squad_queue_digest()', 'execute')
          and not has_function_privilege('authenticated', 'ungoon_private.prune_squads()', 'execute')
          and has_function_privilege('service_role', 'ungoon_private.squad_queue_digest()', 'execute'),
          'digest and prune: service only');
select ok(not (select prosrc from pg_proc where oid = 'public.squad_overview()'::regprocedure)
              ~ '(streak_counts|module_states|heartbeats|sos_pings|unlock_requests|tamper_events|partnerships)',
          'D7 proof 2: the reader never touches module, heartbeat, SOS, unlock, tamper or pairing data');
select results_eq($$select count(*)::int from cron.job where jobname in ('ungoon-squad-digest', 'ungoon-squads-retention')$$,
                  array[2], 'digest and retention cron jobs are scheduled');
select is((select schedule from cron.job where jobname = 'ungoon-squad-digest'), '0 16,17 * * *',
          'digest job runs at 16:00 and 17:00 UTC (one of them is 18:00 Europe/Zurich)');

-- ================= S1: create (SQ-1) =================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000015","role":"authenticated"}';
select throws_ok($$select public.squad_create()$$, 'P0001', 'UG_UNVERIFIED_ACCOUNT', 'unverified account cannot create a squad');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000002","role":"authenticated"}';
select throws_ok($$select public.squad_overview()$$, 'P0001', 'UG_NOT_FOUND', 'K1-None: no squad → UG_NOT_FOUND');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000001","role":"authenticated"}';
select set_config('t.s1', (public.squad_create())->>'squad_id', true);
select throws_ok($$select public.squad_create()$$, 'P0001', 'UG_ALREADY_IN_SQUAD', 'one squad per user: second create refused');
select results_eq($$select jsonb_object_keys(public.squad_overview()) order by 1$$,
                  array['best_streak_weeks', 'last_complete_week', 'member_count', 'members', 'next_owner_id', 'role', 'state', 'streak_weeks'],
                  'reader: top-level keys pinned');
select results_eq($$select jsonb_object_keys((public.squad_overview())->'members'->0) order by 1$$,
                  array['checked_in', 'display_name', 'is_me', 'mood', 'needs_encouragement', 'overall_current', 'role', 'user_id'],
                  'reader: member keys pinned');
select is(public.squad_overview() - 'members',
          '{"state": "forming", "role": "owner", "member_count": 1, "streak_weeks": null, "best_streak_weeks": null,
            "last_complete_week": null, "next_owner_id": null}'::jsonb,
          'K1-Forming: owner alone, no squad stats, no next owner');

-- invites (SQ-2)
select set_config('t.c1', (select invite_code from public.squad_invite_create()), true);
select set_config('t.c2', (select invite_code from public.squad_invite_create()), true);
select set_config('t.c3', (select invite_code from public.squad_invite_create()), true);
select throws_ok($$select public.squad_invite_create()$$, 'P0001', 'UG_INVITE_LIMIT', 'max 3 open codes per squad');
select ok(current_setting('t.c1') ~ '^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{8}$', 'code: 8 characters, PA-1 alphabet');
reset role;
select results_eq($$select count(*)::int from public.squad_invites where code_sha256 = pg_temp.h(current_setting('t.c1'))
                    and expires_at between now() + interval '23 hours' and now() + interval '25 hours'$$,
                  array[1], 'only the SHA-256 is stored; valid 24 h');
select ok(ungoon_private.squad_code_taken(pg_temp.h(current_setting('t.c2'))), 'code uniqueness helper sees squad codes');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000014","role":"authenticated"}';
select set_config('t.pc', (select invite_code from public.create_invite()), true);
reset role;
select ok(ungoon_private.squad_code_taken(pg_temp.h(current_setting('t.pc'))), 'code uniqueness helper sees partner codes too');
delete from public.partnerships where requester_id = 'a0000000-0000-4000-8000-000000000014';

-- lookup + join (SQ-3)
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000002","role":"authenticated"}';
select results_eq($$select r->>'kind' || ':' || (r->>'status') || ':' || (r->>'display_name')
                      from (select public.lookup_invite(lower(current_setting('t.c1')))) x(r)$$,
                  array['squad:ok:Ann'], 'lookup of a squad code: kind squad, names the inviter only');
select results_eq($$select jsonb_object_keys(public.lookup_invite(current_setting('t.c1'))) order by 1$$,
                  array['display_name', 'expires_at', 'kind', 'ok', 'status'], 'lookup: no member count (D3)');
select is((public.squad_join(pg_temp.h(current_setting('t.c1'))))->>'ok', 'true', 'Ben joins with the hash');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000003","role":"authenticated"}';
select is(public.squad_join(pg_temp.h(current_setting('t.c1'))), '{"ok": false, "error": "invalid_code"}'::jsonb,
          'single use: a used code is invalid_code');
select is(public.squad_join('not-a-hash'), '{"ok": false, "error": "invalid_code"}'::jsonb, 'malformed hash → invalid_code');
reset role;
select results_eq($$select count(*)::int from public.invite_attempts where user_id = 'a0000000-0000-4000-8000-000000000003' and not succeeded$$,
                  array[2], 'failed joins count against the shared PA-2 brake');
delete from public.invite_attempts where user_id = 'a0000000-0000-4000-8000-000000000003';
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000003","role":"authenticated"}';
select is((public.squad_join(pg_temp.h(current_setting('t.c2'))))->>'ok', 'true', 'Cat joins');
select is(public.squad_overview() - 'members',
          '{"state": "active", "role": "member", "member_count": 3, "streak_weeks": 0, "best_streak_weeks": 0,
            "last_complete_week": null, "next_owner_id": null}'::jsonb,
          'SQ-4: at 3 the squad is Active');
reset role;
select is((select active_since from public.squads where id = current_setting('t.s1')::uuid), current_setting('t.cw')::date,
          'active_since = this Monday');
select results_eq($$select recipient_id::text || '>' || subject_id::text from public.notification_outbox
                     where type = 'squad_member_joined' order by recipient_id, subject_id$$,
                  array['a0000000-0000-4000-8000-000000000001>a0000000-0000-4000-8000-000000000002', 'a0000000-0000-4000-8000-000000000001>a0000000-0000-4000-8000-000000000003', 'a0000000-0000-4000-8000-000000000002>a0000000-0000-4000-8000-000000000003'], 'squad_member_joined to every existing member');
select is_empty($$select id from public.notification_outbox where type::text like 'squad%'
                   and created_at <> date_trunc('day', created_at at time zone 'UTC') at time zone 'UTC'$$,
                'squad_* outbox rows are day-truncated');
select is((select count(*)::int from public.notification_outbox where type = 'squad_member_joined' and claimed_at is null), 3,
          'joined pushes are immediate (not held)');
delete from public.notification_outbox where type = 'squad_member_joined';
select throws_ok($$insert into public.squad_members (squad_id, user_id) values (current_setting('t.s1')::uuid, 'a0000000-0000-4000-8000-000000000002')$$,
                 '23505', null, 'unique index: one squad per user');
select throws_ok($$update public.squad_members set role = 'owner' where user_id = 'a0000000-0000-4000-8000-000000000002'$$, '23505', null,
                 'partial unique index: one owner per squad');

-- profiles RLS: squad membership grants no profile read (§5)
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000002","role":"authenticated"}';
select results_eq($$select count(*)::int from public.profiles where id in ('a0000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000003')$$, array[0],
                  'a squad member cannot select another member''s profiles row');
select throws_ok($$select * from public.squad_week_checkins$$, '42501', null, 'no direct read of check-ins');
select throws_ok($$select * from public.squad_stats$$, '42501', null, 'no direct read of squad_stats');
select throws_ok($$select * from public.user_blocks$$, '42501', null, 'no direct read of user_blocks');
select throws_ok($$select ungoon_private.squad_queue_digest()$$, '42501', null, 'authenticated cannot run the digest');
reset role; set local role anon; set local request.jwt.claims = '{"role":"anon"}';
select throws_ok($$select public.squad_overview()$$, '42501', null, 'anon: reader denied');
select throws_ok($$select public.squad_join('x')$$, '42501', null, 'anon: join denied');

-- ================= S1: Weekly check-in, reveal, streak (SQ-5..SQ-8) =================
reset role;
-- Ann and Ben joined two weeks ago; Cat this week (exempt this week, SQ-7). Last complete week = last week, streak 4.
update public.squad_members set joined_at = now() - interval '14 days' where user_id in ('a0000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000002');
update public.squads set streak_weeks = 4, best_streak_weeks = 6, last_complete_week = current_setting('t.cw')::date - 7
 where id = current_setting('t.s1')::uuid;
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000003","role":"authenticated"}';
select throws_ok($$select public.squad_checkin(current_setting('t.cw')::date - 7, 'good')$$, 'P0001', 'UG_INVALID_WEEK',
                 'join-week cut-off: no check-in for a week before my join week');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000001","role":"authenticated"}';
select throws_ok($$select public.squad_checkin(current_setting('t.cw')::date + 14, 'good')$$, 'P0001', 'UG_INVALID_WEEK',
                 'window: two weeks ahead refused');
select throws_ok($$select public.squad_checkin(current_setting('t.cw')::date + 1, 'good')$$, 'P0001', 'UG_INVALID_WEEK',
                 'week_start must be a Monday');
select is((public.squad_checkin(current_setting('t.cw')::date, 'rough'))->>'mood_shared', 'false',
          'opt-in off: the check-in is stored WITHOUT the mood');
reset role;
select is((select mood from public.squad_week_checkins where user_id = 'a0000000-0000-4000-8000-000000000001'), null::public.squad_week_mood,
          'mood column is null with the opt-in off (D5)');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000001","role":"authenticated"}';
select is((public.squad_set_sharing(null, true))->>'share_struggling_signal', 'true', 'Ann turns the signal on');
select is((public.squad_checkin(current_setting('t.cw')::date, 'rough'))->>'mood_shared', 'true', 'changeable within the week; mood stored now');
select is((select m->>'mood' from jsonb_array_elements((public.squad_overview())->'members') m where (m->>'is_me')::boolean),
          'rough', 'I see my own answer');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000002","role":"authenticated"}';
select is((select m->>'mood' || ':' || (m->>'needs_encouragement') || ':' || (m->>'checked_in')
             from jsonb_array_elements((public.squad_overview())->'members') m where m->>'user_id' = 'a0000000-0000-4000-8000-000000000001'),
          null, 'reveal rule: before I answer, Ann''s mood is hidden');
select is((select (m->>'needs_encouragement') || ':' || (m->>'checked_in')
             from jsonb_array_elements((public.squad_overview())->'members') m where m->>'user_id' = 'a0000000-0000-4000-8000-000000000001'),
          'false:true', 'before I answer: only "checked in", no encouragement flag');
select is((public.squad_overview())->>'streak_weeks', '4', 'streak shown while the last complete week is last week');
select is((public.squad_checkin(current_setting('t.cw')::date, null))->>'ok', 'true', 'Ben checks in ("Just checking in")');
select is((select m->>'mood' || ':' || (m->>'needs_encouragement')
             from jsonb_array_elements((public.squad_overview())->'members') m where m->>'user_id' = 'a0000000-0000-4000-8000-000000000001'),
          'rough:true', 'reveal rule: after answering, Ben sees Ann''s Rough and the encouragement flag');
select is((public.squad_overview()) - 'members' - 'role',
          '{"state": "active", "member_count": 3, "streak_weeks": 5, "best_streak_weeks": 6, "next_owner_id": null}'::jsonb
            || jsonb_build_object('last_complete_week', current_setting('t.cw')),
          'SQ-7: the last REQUIRED member answered → streak 4 → 5 (Cat exempt, joined this week)');
select is((select m->>'checked_in' from jsonb_array_elements((public.squad_overview())->'members') m where m->>'display_name' = 'Cat'),
          'false', 'K1-WeekComplete: last_complete_week is set although the exempt joiner has not answered');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000003","role":"authenticated"}';
select is((public.squad_overview())->>'last_complete_week', current_setting('t.cw'),
          'the exempt joiner sees the week she joined in as complete');
reset role;
update public.squads set last_complete_week = current_setting('t.cw')::date - 7, active_since = current_setting('t.cw')::date - 35
 where id = current_setting('t.s1')::uuid;
set local role authenticated;
select is((public.squad_overview())->>'last_complete_week', null, 'SQ-5: a joiner never sees a week from before her join week');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000001","role":"authenticated"}';
select is((public.squad_overview())->>'last_complete_week', (current_setting('t.cw')::date - 7)::text,
          'an older member sees last week as complete');
select is((public.squad_overview())->>'next_owner_id', 'a0000000-0000-4000-8000-000000000002',
          'K6: the owner sees who joined first after her (Ben)');
select is((public.squad_overview())::text ~ 'joined', false, 'the join time itself is never returned');
reset role;
update public.squads set active_since = current_setting('t.cw')::date where id = current_setting('t.s1')::uuid;
set local role authenticated;
select is((public.squad_overview())->>'last_complete_week', null,
          'a frozen streak resumed this week: the moved marker is not shown as a completed week');
reset role;
update public.squads set last_complete_week = current_setting('t.cw')::date - 14, active_since = current_setting('t.cw')::date - 35
 where id = current_setting('t.s1')::uuid;
set local role authenticated;
select is((public.squad_overview())->>'last_complete_week', null, 'older than last week: null');
reset role;
update public.squads set last_complete_week = current_setting('t.cw')::date, active_since = current_setting('t.cw')::date
 where id = current_setting('t.s1')::uuid;
set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000002","role":"authenticated"}';
select results_eq($$select (m->>'display_name') from jsonb_array_elements((public.squad_overview())->'members') m$$,
                  array['Ann', 'Ben', 'Cat'], 'members sorted by name');
reset role;
select results_eq($$select recipient_id::text || ':' || week_count || ':' || (claimed_at = 'infinity')::text
                     from public.notification_outbox where type = 'squad_week_complete' order by recipient_id$$,
                  array['a0000000-0000-4000-8000-000000000001:5:true', 'a0000000-0000-4000-8000-000000000002:5:true', 'a0000000-0000-4000-8000-000000000003:5:true'],
                  'one held squad_week_complete per member, with the count');
select is_empty($$select id from public.claim_notifications(null, 500) where type::text like 'squad%'$$,
                'held week-complete rows are not claimable before the digest');
update public.notification_outbox set claimed_at = 'infinity' where type = 'squad_week_complete';
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000003","role":"authenticated"}';
select lives_ok($$select public.squad_checkin(current_setting('t.cw')::date, 'good')$$, 'Cat answers too');
reset role;
select is((select streak_weeks::int from public.squads where id = current_setting('t.s1')::uuid), 5, 'increment once per week');
select is((select count(*)::int from public.notification_outbox where type = 'squad_week_complete'), 3, 'no second week-complete push');
-- reader rules on time: 0 after a missed week
update public.squads set last_complete_week = current_setting('t.cw')::date - 14 where id = current_setting('t.s1')::uuid;
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000002","role":"authenticated"}';
select is((public.squad_overview())->>'streak_weeks', '0', 'D6: reader shows 0 when the last complete week is older than last week');
reset role;
update public.squads set last_complete_week = current_setting('t.cw')::date where id = current_setting('t.s1')::uuid;
select is(ungoon_private.squad_eval_week(current_setting('t.s1')::uuid, current_setting('t.cw')::date), false,
          're-evaluating a counted week does nothing');

-- squad_stats (SQ-16) and share_streak (SQ-13)
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000001","role":"authenticated"}';
select throws_ok($$select public.publish_squad_stats(9, 5, current_date)$$, 'P0001', 'UG_INVALID_INPUT', 'stats: best < current refused');
select throws_ok($$select public.publish_squad_stats(1, 1, current_date - 10)$$, 'P0001', 'UG_INVALID_INPUT', 'stats: stale as_of refused');
select throws_ok($$select public.publish_squad_stats(36601, 36601, current_date)$$, 'P0001', 'UG_INVALID_INPUT', 'stats: range');
select lives_ok($$select public.publish_squad_stats(12, 30, current_setting('t.today')::date)$$, 'Ann publishes her overall streak');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
select throws_ok($$select public.publish_squad_stats(1, 1, current_date)$$, 'P0001', 'UG_NOT_FOUND', 'stats: refused outside a squad');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000002","role":"authenticated"}';
select is((select m->>'overall_current' from jsonb_array_elements((public.squad_overview())->'members') m where m->>'user_id' = 'a0000000-0000-4000-8000-000000000001'),
          '12', 'Ben sees Ann''s overall streak');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000001","role":"authenticated"}';
select lives_ok($$select public.squad_set_sharing(false, null)$$, 'Ann turns "Share my streak" off');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000002","role":"authenticated"}';
select is((select m->>'overall_current' from jsonb_array_elements((public.squad_overview())->'members') m where m->>'user_id' = 'a0000000-0000-4000-8000-000000000001'),
          null, 'share_streak off hides the number at once');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000001","role":"authenticated"}';
select lives_ok($$select public.squad_set_sharing(true, null)$$, 'back on');
reset role;
update public.squad_stats set as_of = current_setting('t.today')::date - 8 where user_id = 'a0000000-0000-4000-8000-000000000001';
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000002","role":"authenticated"}';
select is((select m->>'overall_current' from jsonb_array_elements((public.squad_overview())->'members') m where m->>'user_id' = 'a0000000-0000-4000-8000-000000000001'),
          null, 'SQ-5: "—" when as_of is older than 7 days');
reset role;
update public.squad_stats set as_of = current_setting('t.today')::date where user_id = 'a0000000-0000-4000-8000-000000000001';

-- cheers (SQ-9)
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000002","role":"authenticated"}';
select lives_ok($$select public.squad_cheer('a0000000-0000-4000-8000-000000000001')$$, 'Ben cheers Ann');
select throws_ok($$select public.squad_cheer('a0000000-0000-4000-8000-000000000001')$$, 'P0001', 'UG_DAILY_LIMIT', '1 cheer per sender → recipient per day');
select throws_ok($$select public.squad_cheer('a0000000-0000-4000-8000-000000000002')$$, 'P0001', 'UG_NOT_FOUND', 'no self cheer');
select throws_ok($$select public.squad_cheer('a0000000-0000-4000-8000-000000000004')$$, 'P0001', 'UG_NOT_FOUND', 'no cheer outside my squad');
reset role;
select is((select count(*)::int from public.notification_outbox where type in ('squad_cheer', 'squad_rough_week')), 0,
          'cheer and Rough pushes wait for the digest (nothing queued yet)');

-- ================= digest (§7) =================
select is(ungoon_private.squad_queue_digest() - 'weeks_completed',
          '{"cheer_pushes": 1, "rough_pushes": 2, "week_complete_pushes": 3}'::jsonb,
          'digest: 1 cheer, Ann''s Rough to the 2 others, 3 week-complete released');
select results_eq($$select type::text || ':' || recipient_id::text || ':' || subject_id::text || ':' || module_owner_id::text
                     from public.notification_outbox where type in ('squad_cheer', 'squad_rough_week') order by type, recipient_id$$,
                  array['squad_rough_week:a0000000-0000-4000-8000-000000000002:a0000000-0000-4000-8000-000000000001:a0000000-0000-4000-8000-000000000001', 'squad_rough_week:a0000000-0000-4000-8000-000000000003:a0000000-0000-4000-8000-000000000001:a0000000-0000-4000-8000-000000000001', 'squad_cheer:a0000000-0000-4000-8000-000000000001:a0000000-0000-4000-8000-000000000002:a0000000-0000-4000-8000-000000000002'],
                  'rough → the others, subject = Ann (her discreet setting picks .discreet); cheer → Ann from Ben');
select is_empty($$select id from public.notification_outbox where type::text like 'squad%'
                   and (module_kind is not null or weaken_change is not null or level_from is not null or level_to is not null
                        or minutes is not null or request_id is not null or event_id is not null or claimed_at is not null)$$,
                'D7: squad rows carry no kind/level/change/minutes/ids; all released');
select ok((select rough_pushed from public.squad_week_checkins where user_id = 'a0000000-0000-4000-8000-000000000001')
          and (select bool_and(pushed) from public.squad_cheers), 'digest marks cheers and the Rough answer as pushed');
select is(ungoon_private.squad_queue_digest() - 'weeks_completed',
          '{"cheer_pushes": 0, "rough_pushes": 0, "week_complete_pushes": 0}'::jsonb, 'digest is idempotent (Rough once per week)');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000001","role":"authenticated"}';
select lives_ok($$select public.squad_checkin(current_setting('t.cw')::date, 'good')$$, 'Ann changes to Good');
select lives_ok($$select public.squad_checkin(current_setting('t.cw')::date, 'rough')$$, '… and back to Rough');
reset role;
select is((ungoon_private.squad_queue_digest())->>'rough_pushes', '0', 'still only one Rough push this week');
-- reveal gate after the digest: rough_pushed does NOT open the flag for a viewer who has not answered
select set_config('t.cat_ci', (select row_to_json(c)::text from public.squad_week_checkins c
                                where c.user_id = 'a0000000-0000-4000-8000-000000000003' and c.week_start = current_setting('t.cw')::date), true);
delete from public.squad_week_checkins where user_id = 'a0000000-0000-4000-8000-000000000003' and week_start = current_setting('t.cw')::date;
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000003","role":"authenticated"}';
select is((select (m->>'needs_encouragement') || ':' || coalesce(m->>'mood', '-')
             from jsonb_array_elements((public.squad_overview())->'members') m where m->>'user_id' = 'a0000000-0000-4000-8000-000000000001'),
          'false:-', 'reveal rule: after the digest pushed Ann''s Rough, Cat (not answered) still sees no flag and no mood');
reset role;
insert into public.squad_week_checkins select * from json_populate_record(null::public.squad_week_checkins, current_setting('t.cat_ci')::json);

-- outbox settling: delivered squad rows are deleted, others kept
select set_config('t.sq_ids', (select array_agg(id)::text from public.claim_notifications(null, 500) where type::text like 'squad%'), true);
select is(cardinality(current_setting('t.sq_ids')::bigint[]), 6, 'the 6 released squad rows are claimable');
select lives_ok($$select public.finish_notifications(current_setting('t.sq_ids')::bigint[], '{}')$$, 'drainer settles them');
select is((select count(*)::int from public.notification_outbox where type::text like 'squad%'), 0,
          'sent squad_* rows are deleted on delivery');
insert into public.notification_outbox (type, recipient_id, subject_id, module_owner_id) values ('partner_paired', 'a0000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000002', 'a0000000-0000-4000-8000-000000000002');
select set_config('t.pp', (select array_agg(id)::text from public.claim_notifications(null, 500)), true);
select lives_ok($$select public.finish_notifications(current_setting('t.pp')::bigint[], '{}')$$, 'non-squad row settled');
select is((select count(*)::int from public.notification_outbox where type = 'partner_paired' and sent_at is not null), 1,
          'non-squad rows are still kept after delivery');
delete from public.notification_outbox where type = 'partner_paired';

-- outbox CHECKs
select throws_ok($$insert into public.notification_outbox (type, recipient_id, subject_id, module_owner_id, module_kind)
                   values ('squad_cheer', 'a0000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000002', 'a0000000-0000-4000-8000-000000000002', 'gambling')$$, '23514', null, 'squad row with a module kind refused');
select throws_ok($$insert into public.notification_outbox (type, recipient_id, subject_id, module_owner_id)
                   values ('squad_week_complete', 'a0000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000001')$$, '23514', null, 'week_complete needs week_count');
select throws_ok($$insert into public.notification_outbox (type, recipient_id, subject_id, module_owner_id, week_count)
                   values ('squad_week_complete', 'a0000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000001', 0)$$, '23514', null, 'week_count bounded 1..5300');
select throws_ok($$insert into public.notification_outbox (type, recipient_id, subject_id, module_owner_id, week_count)
                   values ('sos', 'a0000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000002', 'a0000000-0000-4000-8000-000000000002', 3)$$, '23514', null, 'week_count only on squad_week_complete');
select throws_ok($$insert into public.notification_outbox (type, recipient_id, subject_id, module_owner_id)
                   values ('squad_removed', 'a0000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000002', 'a0000000-0000-4000-8000-000000000002')$$, '23514', null, 'squad_removed: subject = owner = recipient');
select throws_ok($$insert into public.notification_outbox (type, recipient_id, subject_id, module_owner_id, minutes)
                   values ('squad_rough_week', 'a0000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000002', 'a0000000-0000-4000-8000-000000000002', 5)$$, '23514', null, 'squad row cannot reuse minutes');

-- opt-out nulls the stored moods (SQ-8)
reset role;
insert into public.squad_week_checkins (user_id, squad_id, week_start, mood)
values ('a0000000-0000-4000-8000-000000000001', current_setting('t.s1')::uuid, current_setting('t.cw')::date - 7, 'mixed');
insert into public.notification_outbox (type, recipient_id, subject_id, module_owner_id)
values ('squad_rough_week', 'a0000000-0000-4000-8000-000000000002', 'a0000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000001'),
       ('squad_cheer', 'a0000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000002', 'a0000000-0000-4000-8000-000000000002');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000001","role":"authenticated"}';
select lives_ok($$select public.squad_set_sharing(null, false)$$, 'Ann turns the signal off');
reset role;
select is((select string_agg(type::text, ',') from public.notification_outbox where type::text like 'squad%'), 'squad_cheer',
          'signal off withdraws my queued Rough pushes (other squad rows stay)');
delete from public.notification_outbox where type::text like 'squad%';
select is((select count(*)::int from public.squad_week_checkins where user_id = 'a0000000-0000-4000-8000-000000000001' and mood is not null), 0,
          'opt-out nulls my mood for the current AND previous week at once');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000002","role":"authenticated"}';
select is((select (m->>'mood') || ':' || (m->>'needs_encouragement') from jsonb_array_elements((public.squad_overview())->'members') m
            where m->>'user_id' = 'a0000000-0000-4000-8000-000000000001'), null, 'opt-out hides the mood at once');
select is((select m->>'needs_encouragement' from jsonb_array_elements((public.squad_overview())->'members') m
            where m->>'user_id' = 'a0000000-0000-4000-8000-000000000001'), 'false', '… and the encouragement flag');

-- ================= S2: invites, cap, cheer squad limit =================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000004","role":"authenticated"}';
select set_config('t.s2', (public.squad_create())->>'squad_id', true);
select set_config('t.d1', (select invite_code from public.squad_invite_create()), true);
select set_config('t.d2', (select invite_code from public.squad_invite_create()), true);
-- one squad per user also through a code
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000002","role":"authenticated"}';
select is((public.lookup_invite(current_setting('t.d1')))->>'status', 'in_squad', 'P4-InSquad: lookup says in_squad');
select is(public.squad_join(pg_temp.h(current_setting('t.d1'))), '{"ok": false, "error": "in_squad"}'::jsonb,
          'join refused while in another squad');
reset role;
insert into public.squad_members (squad_id, user_id, joined_at)
select current_setting('t.s2')::uuid, u::uuid, now() - interval '14 days'
  from unnest(array['a0000000-0000-4000-8000-000000000006', 'a0000000-0000-4000-8000-000000000007', 'a0000000-0000-4000-8000-000000000008', 'a0000000-0000-4000-8000-000000000009', 'a0000000-0000-4000-8000-000000000010']) u;
update public.squad_members set joined_at = now() - interval '14 days' where user_id = 'a0000000-0000-4000-8000-000000000004';
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000006","role":"authenticated"}';
select throws_ok($$select public.squad_invite_create()$$, 'P0001', 'UG_SQUAD_FULL', 'members + open codes ≥ 8 → K3-Full (any member asks)');
reset role;
insert into public.squad_members (squad_id, user_id, joined_at) values (current_setting('t.s2')::uuid, 'a0000000-0000-4000-8000-000000000011', now() - interval '14 days');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000012","role":"authenticated"}';
select is((public.squad_join(pg_temp.h(current_setting('t.d1'))))->>'ok', 'true', 'Lou joins as the 8th member');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000013","role":"authenticated"}';
select is(public.lookup_invite(current_setting('t.d2')), '{"ok": false, "error": "invalid_code"}'::jsonb,
          'D13: a full squad''s code looks unknown on lookup');
select is(public.squad_join(pg_temp.h(current_setting('t.d2'))), '{"ok": false, "error": "invalid_code"}'::jsonb,
          'cap: a 9th member is refused (generic invalid_code)');
reset role;
select is((select count(*)::int from public.squad_members where squad_id = current_setting('t.s2')::uuid), 8, 'still 8 members');
update public.squad_invites set expires_at = now() - interval '1 minute' where code_sha256 = pg_temp.h(current_setting('t.d2'));
delete from public.squad_members where user_id = 'a0000000-0000-4000-8000-000000000012';
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000013","role":"authenticated"}';
select is(public.squad_join(pg_temp.h(current_setting('t.d2'))), '{"ok": false, "error": "invalid_code"}'::jsonb,
          'expired code → invalid_code');
-- 20 cheers per squad per day
reset role;
insert into public.squad_cheers (squad_id, from_user, to_user, cheered_on)
select current_setting('t.s2')::uuid, f.u::uuid, t.u::uuid, current_setting('t.today')::date
  from unnest(array['a0000000-0000-4000-8000-000000000006', 'a0000000-0000-4000-8000-000000000007', 'a0000000-0000-4000-8000-000000000008', 'a0000000-0000-4000-8000-000000000009', 'a0000000-0000-4000-8000-000000000010']) f(u), unnest(array['a0000000-0000-4000-8000-000000000004', 'a0000000-0000-4000-8000-000000000006', 'a0000000-0000-4000-8000-000000000007', 'a0000000-0000-4000-8000-000000000008', 'a0000000-0000-4000-8000-000000000009', 'a0000000-0000-4000-8000-000000000010', 'a0000000-0000-4000-8000-000000000011']) t(u)
 where f.u <> t.u limit 20;
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000011","role":"authenticated"}';
select throws_ok($$select public.squad_cheer('a0000000-0000-4000-8000-000000000004')$$, 'P0001', 'UG_DAILY_LIMIT', '20 cheers per squad per day');
reset role;
delete from public.squad_cheers where squad_id = current_setting('t.s2')::uuid;

-- a leave can complete the week (D6): everyone old, all but Kim answered, Kim leaves
reset role;
select ungoon_private.squad_sync_state(current_setting('t.s2')::uuid);
insert into public.squad_week_checkins (user_id, squad_id, week_start)
select m.user_id, m.squad_id, current_setting('t.cw')::date from public.squad_members m
 where m.squad_id = current_setting('t.s2')::uuid and m.user_id <> 'a0000000-0000-4000-8000-000000000011';
select is((select streak_weeks::int from public.squads where id = current_setting('t.s2')::uuid), 0, 'not complete while Kim is missing');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000011","role":"authenticated"}';
select lives_ok($$select public.squad_leave()$$, 'Kim leaves');
reset role;
select is((select streak_weeks::int || ':' || last_complete_week::text from public.squads where id = current_setting('t.s2')::uuid),
          '1:' || current_setting('t.cw'), 'the leave completed the week: streak 1');
select is((select count(*)::int from public.notification_outbox where type = 'squad_week_complete' and recipient_id <> 'a0000000-0000-4000-8000-000000000011'), 6,
          'one week-complete row per remaining member');
select is((select count(*)::int from public.notification_outbox where recipient_id = 'a0000000-0000-4000-8000-000000000011'), 0, 'none for the leaver');

-- Forming freezes the streak (D6)
update public.squads set streak_weeks = 3, best_streak_weeks = 3, last_complete_week = current_setting('t.cw')::date - 7
 where id = current_setting('t.s2')::uuid;
delete from public.squad_week_checkins where squad_id = current_setting('t.s2')::uuid;
delete from public.squad_members where squad_id = current_setting('t.s2')::uuid and user_id in ('a0000000-0000-4000-8000-000000000007', 'a0000000-0000-4000-8000-000000000008', 'a0000000-0000-4000-8000-000000000009', 'a0000000-0000-4000-8000-000000000010');
select is((select active_since is null and streak_weeks = 3 from public.squads where id = current_setting('t.s2')::uuid), true,
          'below 3: Forming, intact streak frozen');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000004","role":"authenticated"}';
select is(public.squad_overview() - 'members' - 'role' - 'next_owner_id',
          '{"state": "forming", "member_count": 2, "streak_weeks": null, "best_streak_weeks": null,
            "last_complete_week": null}'::jsonb,
          'Forming: no squad stats shown');
select is((select count(*)::int from jsonb_array_elements((public.squad_overview())->'members') m
            where m->>'checked_in' is not null or m->>'mood' is not null or m->>'overall_current' is not null), 0,
          'Forming: names only, no member stats');
reset role;
update public.squads set last_complete_week = current_setting('t.cw')::date - 21 where id = current_setting('t.s2')::uuid;
insert into public.squad_members (squad_id, user_id) values (current_setting('t.s2')::uuid, 'a0000000-0000-4000-8000-000000000007');
select ungoon_private.squad_sync_state(current_setting('t.s2')::uuid);
select is((select active_since::text || ':' || last_complete_week::text || ':' || streak_weeks from public.squads
            where id = current_setting('t.s2')::uuid),
          current_setting('t.cw') || ':' || (current_setting('t.cw')::date - 7)::text || ':3',
          'Forming → Active: last_complete_week = previous Monday, so the Forming weeks did not break it');
delete from public.squad_members where squad_id = current_setting('t.s2')::uuid and user_id = 'a0000000-0000-4000-8000-000000000007';
update public.squads set last_complete_week = current_setting('t.cw')::date - 21 where id = current_setting('t.s2')::uuid;
insert into public.squad_members (squad_id, user_id) values (current_setting('t.s2')::uuid, 'a0000000-0000-4000-8000-000000000007');
select ungoon_private.squad_sync_state(current_setting('t.s2')::uuid);
delete from public.squad_members where squad_id = current_setting('t.s2')::uuid and user_id = 'a0000000-0000-4000-8000-000000000007';
select is((select streak_weeks::int from public.squads where id = current_setting('t.s2')::uuid), 3,
          'freeze keeps the value while it was intact when Forming began');
update public.squads set last_complete_week = current_setting('t.cw')::date - 14 where id = current_setting('t.s2')::uuid;
insert into public.squad_members (squad_id, user_id) values (current_setting('t.s2')::uuid, 'a0000000-0000-4000-8000-000000000007');
select ungoon_private.squad_sync_state(current_setting('t.s2')::uuid);
update public.squads set last_complete_week = current_setting('t.cw')::date - 14 where id = current_setting('t.s2')::uuid;
delete from public.squad_members where squad_id = current_setting('t.s2')::uuid and user_id = 'a0000000-0000-4000-8000-000000000007';
select is((select streak_weeks::int from public.squads where id = current_setting('t.s2')::uuid), 0,
          'a streak already broken when Forming begins is zeroed (not revived later)');

-- ================= S3: remove, rejoin bar, block, promotion (SQ-10..SQ-12) =================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000005","role":"authenticated"}';
select set_config('t.s3', (public.squad_create())->>'squad_id', true);
select set_config('t.e1', (select invite_code from public.squad_invite_create()), true);
select set_config('t.e2', (select invite_code from public.squad_invite_create()), true);
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000013","role":"authenticated"}';
select is((public.squad_join(pg_temp.h(current_setting('t.e1'))))->>'ok', 'true', 'Max joins S3');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000014","role":"authenticated"}';
select is((public.squad_join(pg_temp.h(current_setting('t.e2'))))->>'ok', 'true', 'Ned joins S3');
reset role;
update public.squad_members set joined_at = now() - interval '3 days' where user_id = 'a0000000-0000-4000-8000-000000000013';
update public.squad_members set joined_at = now() - interval '2 days' where user_id = 'a0000000-0000-4000-8000-000000000014';
delete from public.notification_outbox;
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000013","role":"authenticated"}';
select throws_ok($$select public.squad_remove_member('a0000000-0000-4000-8000-000000000014')$$, 'P0001', 'UG_NOT_FOUND', 'only the owner removes');
select lives_ok($$select public.publish_squad_stats(3, 3, current_setting('t.today')::date)$$, 'Max publishes stats');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000005","role":"authenticated"}';
select is((public.squad_overview())->>'next_owner_id', 'a0000000-0000-4000-8000-000000000013', 'K6: next owner = Max (joined first)');
reset role;
update public.squad_members set joined_at = now() - interval '4 days' where user_id = 'a0000000-0000-4000-8000-000000000014';
set local role authenticated;
select is((public.squad_overview())->>'next_owner_id', 'a0000000-0000-4000-8000-000000000014', '… by join time, not by name or id (Ned)');
reset role;
update public.squad_members set joined_at = now() - interval '2 days' where user_id = 'a0000000-0000-4000-8000-000000000014';
set local role authenticated;
select throws_ok($$select public.squad_remove_member('a0000000-0000-4000-8000-000000000005')$$, 'P0001', 'UG_NOT_FOUND', 'the owner cannot remove herself');
select throws_ok($$select public.squad_remove_member('a0000000-0000-4000-8000-000000000001')$$, 'P0001', 'UG_NOT_FOUND', 'cannot remove someone outside the squad');
select set_config('t.e3', (select invite_code from public.squad_invite_create()), true);
select lives_ok($$select public.squad_remove_member('a0000000-0000-4000-8000-000000000014')$$, 'Eve removes Ned');
reset role;
select results_eq($$select type::text || ':' || recipient_id::text || ':' || subject_id::text || ':' || (claimed_at is null)::text
                     from public.notification_outbox$$,
                  array['squad_removed:a0000000-0000-4000-8000-000000000014:a0000000-0000-4000-8000-000000000014:true'], 'neutral squad_removed to Ned, at once');
select is((select removed_on from public.squad_removals where user_id = 'a0000000-0000-4000-8000-000000000014'), current_setting('t.today')::date,
          'removal recorded at day grain');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000014","role":"authenticated"}';
select throws_ok($$select public.squad_overview()$$, 'P0001', 'UG_NOT_FOUND', 'removed: immediate loss of access');
select is(public.lookup_invite(current_setting('t.e3')), '{"ok": false, "error": "invalid_code"}'::jsonb,
          '30-day rejoin bar: lookup says invalid_code');
select is(public.squad_join(pg_temp.h(current_setting('t.e3'))), '{"ok": false, "error": "invalid_code"}'::jsonb,
          '30-day rejoin bar: join refused');
reset role;
update public.squad_removals set removed_on = current_setting('t.today')::date - 30 where user_id = 'a0000000-0000-4000-8000-000000000014';
delete from public.invite_attempts;
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000014","role":"authenticated"}';
select is((public.squad_join(pg_temp.h(current_setting('t.e3'))))->>'ok', 'true', 'after 30 days Ned may rejoin');
-- block: Max blocks Ned, Ned leaves → Ned cannot come back
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000013","role":"authenticated"}';
select throws_ok($$select public.user_block('a0000000-0000-4000-8000-000000000001')$$, 'P0001', 'UG_NOT_FOUND', 'block only members of my squad');
select lives_ok($$select public.user_block('a0000000-0000-4000-8000-000000000014')$$, 'Max blocks Ned');
select lives_ok($$select public.user_block('a0000000-0000-4000-8000-000000000014')$$, 'block is idempotent');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000005","role":"authenticated"}';
select set_config('t.e4', (select invite_code from public.squad_invite_create()), true);
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000014","role":"authenticated"}';
select lives_ok($$select public.squad_cheer('a0000000-0000-4000-8000-000000000013')$$, 'a cheer to someone who blocked me is a silent no-op');
reset role;
select is((select count(*)::int from public.squad_cheers where from_user = 'a0000000-0000-4000-8000-000000000014'), 0, '… nothing stored');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000014","role":"authenticated"}';
select lives_ok($$select public.squad_leave()$$, 'Ned leaves');
select is(public.squad_join(pg_temp.h(current_setting('t.e4'))), '{"ok": false, "error": "invalid_code"}'::jsonb,
          'blocked by a member: generic invalid_code');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000013","role":"authenticated"}';
select is(jsonb_array_length((public.export_my_data())->'user_blocks'), 1, 'export: the blocker sees their block');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000014","role":"authenticated"}';
select is(jsonb_array_length((public.export_my_data())->'user_blocks'), 0, 'export: blocks against me are never exported');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000013","role":"authenticated"}';
select lives_ok($$select public.user_unblock('a0000000-0000-4000-8000-000000000014')$$, 'Max unblocks');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000014","role":"authenticated"}';
select is((public.squad_join(pg_temp.h(current_setting('t.e4'))))->>'ok', 'true', 'after unblock Ned can join');
select lives_ok($$select public.user_block('a0000000-0000-4000-8000-000000000013')$$, 'Ned blocks Max (the other direction)');
select lives_ok($$select public.squad_leave()$$, 'Ned leaves again');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000005","role":"authenticated"}';
select set_config('t.e5', (select invite_code from public.squad_invite_create()), true);
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000014","role":"authenticated"}';
select is(public.squad_join(pg_temp.h(current_setting('t.e5'))), '{"ok": false, "error": "invalid_code"}'::jsonb,
          'block either way: the blocker cannot join the blocked person''s squad');
-- owner leaves → earliest joined member promoted; stats deleted on leave; last one out deletes the squad
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000005","role":"authenticated"}';
select is((public.squad_overview())->>'next_owner_id', 'a0000000-0000-4000-8000-000000000013', 'before Eve leaves the reader names Max …');
select lives_ok($$select public.squad_leave()$$, 'owner Eve leaves');
reset role;
select is((select role::text from public.squad_members where user_id = 'a0000000-0000-4000-8000-000000000013'), 'owner', '… and Max (earliest joined) is promoted');
select is((select created_by from public.squads where id = current_setting('t.s3')::uuid), null::uuid,
          'creator left: squads.created_by cleared (no stale link to a former member)');
select is((select count(*)::int from public.squad_invites where created_by = 'a0000000-0000-4000-8000-000000000005' and used_at is null), 0, 'leaver''s open codes deleted');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000013","role":"authenticated"}';
select lives_ok($$select public.squad_leave()$$, 'Max leaves (last member)');
reset role;
select is((select count(*)::int from public.squads where id = current_setting('t.s3')::uuid), 0, 'empty squad deleted');
select is((select count(*)::int from public.squad_stats where user_id = 'a0000000-0000-4000-8000-000000000013'), 0, 'squad_stats deleted on leave');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000013","role":"authenticated"}';
select throws_ok($$select public.squad_leave()$$, 'P0001', 'UG_NOT_FOUND', 'leave outside a squad');

-- ================= retention (prune_squads) =================
reset role;
insert into public.squad_week_checkins (user_id, squad_id, week_start)
values ('a0000000-0000-4000-8000-000000000002', current_setting('t.s1')::uuid, current_setting('t.cw')::date - 21),
       ('a0000000-0000-4000-8000-000000000003', current_setting('t.s1')::uuid, current_setting('t.cw')::date - 14);
insert into public.squad_cheers (squad_id, from_user, to_user, cheered_on, pushed)
values (current_setting('t.s1')::uuid, 'a0000000-0000-4000-8000-000000000003', 'a0000000-0000-4000-8000-000000000002', current_setting('t.today')::date - 15, true),
       (current_setting('t.s1')::uuid, 'a0000000-0000-4000-8000-000000000003', 'a0000000-0000-4000-8000-000000000001', current_setting('t.today')::date - 14, true);
insert into public.squad_invites (squad_id, created_by, code_sha256, expires_at)
values (current_setting('t.s1')::uuid, 'a0000000-0000-4000-8000-000000000001', repeat('e', 64), now() - interval '25 hours'),
       (current_setting('t.s1')::uuid, 'a0000000-0000-4000-8000-000000000001', repeat('f', 64), now() - interval '23 hours');
insert into public.squad_removals (squad_id, user_id, removed_on)
values (current_setting('t.s1')::uuid, 'a0000000-0000-4000-8000-000000000009', current_setting('t.today')::date - 30),
       (current_setting('t.s1')::uuid, 'a0000000-0000-4000-8000-000000000010', current_setting('t.today')::date - 29);
insert into public.notification_outbox (type, recipient_id, subject_id, module_owner_id, sent_at)
values ('squad_cheer', 'a0000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000002', 'a0000000-0000-4000-8000-000000000002', now());
select ok(ungoon_private.prune_squads() >= 5, 'prune_squads runs');
select results_eq($$select week_start - current_setting('t.cw')::date from public.squad_week_checkins where user_id in ('a0000000-0000-4000-8000-000000000002', 'a0000000-0000-4000-8000-000000000003')
                     and week_start < current_setting('t.cw')::date order by 1$$, array[-14], 'check-ins: older than Monday − 14 days pruned (D10)');
select results_eq($$select current_setting('t.today')::date - cheered_on from public.squad_cheers where from_user = 'a0000000-0000-4000-8000-000000000003'$$, array[14], 'cheers: 14 days');
select results_eq($$select code_sha256 from public.squad_invites where code_sha256 in (repeat('e', 64), repeat('f', 64))$$,
                  array[repeat('f', 64)], 'invites: expiry + 1 day');
select results_eq($$select user_id::text from public.squad_removals where squad_id = current_setting('t.s1')::uuid$$,
                  array['a0000000-0000-4000-8000-000000000010'], 'removals: 30 days');
select is((select count(*)::int from public.notification_outbox where type::text like 'squad%' and sent_at is not null), 0,
          'sent squad rows pruned');

-- ================= export (PR-4 / SQ-15) =================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000002","role":"authenticated"}';
select lives_ok($$select public.squad_cheer('a0000000-0000-4000-8000-000000000003')$$, 'Ben cheers Cat');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000001","role":"authenticated"}';
select set_config('t.x', public.export_my_data()::text, true);
select ok((current_setting('t.x')::jsonb) ?& array['squads', 'squad_week_checkins', 'squad_stats', 'squad_invites',
                                                   'squad_removals', 'user_blocks', 'squad_cheer_counts'],
          'export: every squad section present');
select is((current_setting('t.x')::jsonb)->'squads'->0->>'share_streak', 'true', 'export: membership with opt-in flags');
select ok((current_setting('t.x')::jsonb)->'squad_week_checkins'->0 ? 'rough_pushed', 'export: my check-ins incl. rough_pushed');
select is((current_setting('t.x')::jsonb)->'squad_stats'->0->>'overall_current', '12', 'export: my squad_stats');
select ok(jsonb_array_length((current_setting('t.x')::jsonb)->'squad_invites') >= 3
          and current_setting('t.x') !~ '[0-9a-f]{64}', 'export: invites I created, never a code hash');
select ok(not exists (select 1 from jsonb_each(current_setting('t.x')::jsonb) e where e.value = 'null'::jsonb and e.key <> 'account'),
          'export: still no null section');

-- ================= delete (PR-4 / SQ-10 / SQ-15) =================
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000001","role":"authenticated"}';
select lives_ok($$select public.delete_my_account()$$, 'Ann (S1 owner and creator) deletes her account');
reset role;
select is((select created_by from public.squads where id = current_setting('t.s1')::uuid), null::uuid,
          'created_by regression: the squad survives with created_by null');
select is((select role::text from public.squad_members where user_id = 'a0000000-0000-4000-8000-000000000002'), 'owner', 'Ben (earliest joined) is owner now');
select is((select count(*)::int from public.squad_members where squad_id = current_setting('t.s1')::uuid), 2, 'S1 keeps Ben and Cat');
select is_empty($$
  select 'members' from public.squad_members where user_id = 'a0000000-0000-4000-8000-000000000001'
  union all select 'invites' from public.squad_invites where created_by = 'a0000000-0000-4000-8000-000000000001'
  union all select 'checkins' from public.squad_week_checkins where user_id = 'a0000000-0000-4000-8000-000000000001'
  union all select 'stats' from public.squad_stats where user_id = 'a0000000-0000-4000-8000-000000000001'
  union all select 'cheers' from public.squad_cheers where from_user = 'a0000000-0000-4000-8000-000000000001' or to_user = 'a0000000-0000-4000-8000-000000000001'
  union all select 'removals' from public.squad_removals where user_id = 'a0000000-0000-4000-8000-000000000001'
  union all select 'blocks' from public.user_blocks where blocker_id = 'a0000000-0000-4000-8000-000000000001' or blocked_id = 'a0000000-0000-4000-8000-000000000001'
  union all select 'outbox' from public.notification_outbox where recipient_id = 'a0000000-0000-4000-8000-000000000001' or subject_id = 'a0000000-0000-4000-8000-000000000001' or module_owner_id = 'a0000000-0000-4000-8000-000000000001'
$$, 'after delete_my_account no squad table and no outbox row references the user');
reset role; set local role authenticated; set local request.jwt.claims = '{"sub":"a0000000-0000-4000-8000-000000000002","role":"authenticated"}';
select is((public.squad_overview())->>'state', 'forming', 'S1 drops to Forming (2 members)');

select * from finish();
rollback;
