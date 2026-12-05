-- AGENT-ONLY TEST HOOK — TA-3 fixed 36 h check (07 Improvement Round 1, Step 2, on-device check 9;
-- 03 Tech Architecture §7.3 "Agent-only test hook"). NEVER shipped in the app, never run by a client, never run
-- against the hosted project (the guard below refuses anyone who is not an @ungoon.test user, and test users never
-- exist in the hosted DB).
--
-- What it does, as the database owner (service-role equivalent), in one transaction:
--   1. moves the given test user's NEWEST heartbeat (any device) to 37 h ago;
--   2. moves their active pairing(s) back to at least 37 h ago, because the watchdog's baseline is
--      greatest(accepted_at, newest heartbeat) — a pairing made a minute ago would otherwise hide the silence;
--   3. calls public.watchdog_scan() and prints its result.
-- Expected: new_silence_events = 1 and a heartbeat_missing alert queued for the partner — UNLESS the newest
-- heartbeat reports 0 enabled modules (decision 3a), then 0. The queued push goes out on the next tamper-watchdog
-- drain (cron every 15 min, or invoke the function). A user without any heartbeat is still alerted (step 2 alone).
--
-- Run (local stack only; default user = seed alice):
--   docker exec -i supabase_db_ungoon psql -U postgres -v ON_ERROR_STOP=1 \
--     -v user_id=11111111-1111-4111-8111-111111111111 < backend/supabase/snippets/move_heartbeat_37h.sql
-- Undo: the user's next heartbeat resolves the episode ("back online"); or `supabase db reset`.
\if :{?user_id}
\else
  \set user_id 11111111-1111-4111-8111-111111111111
\endif
select set_config('ungoon.test_user', :'user_id', false);

begin;
do $$
declare
  v_user uuid := current_setting('ungoon.test_user')::uuid;
  v_n int;
begin
  if not exists (select 1 from auth.users where id = v_user and email like '%@ungoon.test') then
    raise exception 'move_heartbeat_37h: % is not a local @ungoon.test user; refusing', v_user;
  end if;
  update public.heartbeats h set received_at = now() - interval '37 hours', sent_at = now() - interval '37 hours'
   where (h.user_id, h.device_id) = (select x.user_id, x.device_id from public.heartbeats x
                                      where x.user_id = v_user order by x.received_at desc limit 1);
  get diagnostics v_n = row_count;
  raise notice 'heartbeats moved: % (0 = user never sent one; the pairing baseline is used)', v_n;
  update public.partnerships set accepted_at = least(accepted_at, now() - interval '37 hours')
   where requester_id = v_user and status = 'active';
  get diagnostics v_n = row_count;
  raise notice 'active pairings as protected user: %', v_n;
end $$;
select public.watchdog_scan() as watchdog_result;
select kind, detected_at, resolved_at from public.tamper_events
 where user_id = current_setting('ungoon.test_user')::uuid and kind = 'heartbeat_missing' order by detected_at desc limit 1;
commit;
