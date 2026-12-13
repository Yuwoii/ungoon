-- Squads K1, part 2b: state machine, reader, digest queue, retention, account export (vault "11 Squads" §5–§7).
-- All functions are SECURITY DEFINER with search_path = '' and act only on auth.uid() (or on squad members the
-- caller shares a squad with). Errors are `UG_<CODE>` (SQLSTATE P0001), mapped to HTTP by functions/_shared/errors.ts
-- in K2. New codes: UG_ALREADY_IN_SQUAD, UG_SQUAD_FULL, UG_INVITE_LIMIT, UG_INVALID_WEEK, UG_UNVERIFIED_ACCOUNT.
-- Reused: UG_AUTH_REQUIRED, UG_PROFILE_REQUIRED, UG_NOT_FOUND (non-members, unknown or foreign ids), UG_DAILY_LIMIT,
-- UG_INVALID_INPUT.
--
-- WEEK AND DAY: the squad week is the ISO week in Europe/Zurich (Monday = week_start); "today" is the Zurich date.
-- The client stores its LOCAL Monday; the server accepts the current week ±1 day, so other time zones fit.
--
-- PUSH TIMING (D7 proof item 4): only squad_member_joined and squad_removed are queued at once. Cheers, Rough
-- answers and completed weeks wait for the daily 18:00 Europe/Zurich digest (ungoon_private.squad_queue_digest):
--   * cheers:        squad_cheers.pushed = false            → squad_cheer rows at digest time;
--   * Rough answers: squad_week_checkins.rough_pushed = false → squad_rough_week rows at digest time;
--   * completed weeks: a squad_week_complete row is written when the week completes but HELD
--     (claimed_at = 'infinity', so claim_notifications never picks it up); the digest releases it.
-- Every squad_* outbox row is day-truncated (trigger in 20261214000200) and DELETED when delivered
-- (finish_notifications below), not kept for 30 days.

-- ============================================================================================================
-- Private helpers
-- ============================================================================================================
create function ungoon_private.squad_today() returns date
language sql stable set search_path = '' as $$
  select (now() at time zone 'Europe/Zurich')::date;
$$;

create function ungoon_private.squad_monday(p_day date) returns date
language sql immutable set search_path = '' as $$
  select p_day - (extract(isodow from p_day)::int - 1);
$$;

-- The Zurich ISO week (its Monday) of a timestamp, e.g. of squad_members.joined_at.
create function ungoon_private.squad_week_of(p_at timestamptz) returns date
language sql stable set search_path = '' as $$
  select ungoon_private.squad_monday((p_at at time zone 'Europe/Zurich')::date);
$$;

create function ungoon_private.squad_blocked(p_a uuid, p_b uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.user_blocks b
                  where (b.blocker_id = p_a and b.blocked_id = p_b) or (b.blocker_id = p_b and b.blocked_id = p_a));
$$;

-- Unique across partner invites and squad invites (SQ-2).
create function ungoon_private.squad_code_taken(p_hash text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.partnerships p where p.invite_code_sha256 = p_hash)
      or exists (select 1 from public.squad_invites i where i.code_sha256 = p_hash);
$$;

-- PA-1 alphabet (no 0/O/1/I/L), 8 characters, unbiased rejection sampling (same as public.create_invite).
create function ungoon_private.squad_new_code() returns text
language plpgsql volatile set search_path = '' as $$
declare
  v_alphabet constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  v_code text := '';
  v_bytes bytea;
  v_byte int;
  i int;
begin
  while char_length(v_code) < 8 loop
    v_bytes := extensions.gen_random_bytes(16);
    for i in 0 .. 15 loop
      v_byte := get_byte(v_bytes, i);
      if v_byte < 248 and char_length(v_code) < 8 then
        v_code := v_code || substr(v_alphabet, (v_byte % 31) + 1, 1);
      end if;
    end loop;
  end loop;
  return v_code;
end $$;

-- One squad push to one recipient. subject = whose name is shown (and whose discreet setting picks the
-- .discreet key, PR-5). p_hold = wait for the digest (squad_week_complete only).
create function ungoon_private.squad_enqueue(p_type public.notification_type, p_recipient uuid, p_subject uuid,
                                             p_week_count smallint default null, p_hold boolean default false)
returns integer
language plpgsql security definer set search_path = '' as $$
begin
  if p_recipient is null then return 0; end if;
  insert into public.notification_outbox (type, recipient_id, subject_id, module_owner_id, week_count, claimed_at)
  values (p_type, p_recipient, p_subject, p_subject, p_week_count,
          case when p_hold then 'infinity'::timestamptz end);
  return 1;
end $$;

-- SQ-4 / D6: Forming (< 3 members) ↔ Active. Becoming Active sets active_since = this Monday and, when a streak is
-- frozen, last_complete_week = the previous Monday (so the Forming weeks do not break it). Becoming Forming clears
-- active_since and zeroes a streak that was already broken (so it is not revived later).
create function ungoon_private.squad_sync_state(p_squad uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_s public.squads;
  v_n int;
  v_cw date := ungoon_private.squad_monday(ungoon_private.squad_today());
begin
  select * into v_s from public.squads where id = p_squad for update;
  if v_s.id is null then return; end if;
  select count(*) into v_n from public.squad_members where squad_id = p_squad;
  if v_n >= 3 and v_s.active_since is null then
    update public.squads
       set active_since = v_cw,
           last_complete_week = case when streak_weeks > 0
                                     then greatest(coalesce(last_complete_week, v_cw - 7), v_cw - 7)
                                     else last_complete_week end
     where id = p_squad;
  elsif v_n < 3 and v_s.active_since is not null then
    update public.squads
       set active_since = null,
           streak_weeks = case when last_complete_week >= v_cw - 7 then streak_weeks else 0 end
     where id = p_squad;
  end if;
end $$;

-- SQ-7: is week p_week complete now? Required = every member who joined BEFORE p_week (members who joined during
-- p_week are exempt). If nobody joined before p_week (a brand-new squad), every member who joined by then is
-- required. Increments at most once per (squad, week): only when last_complete_week < p_week. A relapse never
-- breaks it (no module data is read). On completion each member (joined by p_week) gets one HELD
-- squad_week_complete row with the count. Returns true when this call completed the week.
create function ungoon_private.squad_eval_week(p_squad uuid, p_week date) returns boolean
language plpgsql security definer set search_path = '' as $$
declare
  v_s public.squads;
  v_cw date := ungoon_private.squad_monday(ungoon_private.squad_today());
  v_has_old boolean;
  v_streak int;
begin
  if p_week is null or p_week > v_cw then return false; end if;
  select * into v_s from public.squads where id = p_squad for update;
  if v_s.id is null or v_s.active_since is null or p_week < v_s.active_since then return false; end if;  -- Forming
  if v_s.last_complete_week is not null and v_s.last_complete_week >= p_week then return false; end if;    -- once
  if (select count(*) from public.squad_members where squad_id = p_squad) < 3 then return false; end if;
  v_has_old := exists (select 1 from public.squad_members m
                        where m.squad_id = p_squad and ungoon_private.squad_week_of(m.joined_at) < p_week);
  if exists (select 1 from public.squad_members m
              where m.squad_id = p_squad
                and (case when v_has_old then ungoon_private.squad_week_of(m.joined_at) < p_week
                          else ungoon_private.squad_week_of(m.joined_at) <= p_week end)
                and not exists (select 1 from public.squad_week_checkins c
                                 where c.user_id = m.user_id and c.squad_id = p_squad and c.week_start = p_week)) then
    return false;
  end if;
  v_streak := least(case when v_s.last_complete_week = p_week - 7 then v_s.streak_weeks + 1 else 1 end, 5300);
  update public.squads
     set streak_weeks = v_streak, best_streak_weeks = greatest(best_streak_weeks, v_streak), last_complete_week = p_week
   where id = p_squad;
  perform ungoon_private.squad_enqueue('squad_week_complete', m.user_id, m.user_id, v_streak::smallint, true)
     from public.squad_members m
    where m.squad_id = p_squad and ungoon_private.squad_week_of(m.joined_at) <= p_week;
  return true;
end $$;

-- The weeks that can still complete: the current week, and the previous week on Monday (the ±1 day grace).
create function ungoon_private.squad_eval_open_weeks(p_squad uuid) returns integer
language plpgsql security definer set search_path = '' as $$
declare
  v_today date := ungoon_private.squad_today();
  v_cw date := ungoon_private.squad_monday(ungoon_private.squad_today());
  v_n int := 0;
begin
  if v_today = v_cw and ungoon_private.squad_eval_week(p_squad, v_cw - 7) then v_n := v_n + 1; end if;
  if ungoon_private.squad_eval_week(p_squad, v_cw) then v_n := v_n + 1; end if;
  return v_n;
end $$;

-- SQ-10: AFTER DELETE on squad_members — leave, remove, account delete (cascade) and squad delete (cascade).
-- The member's own squad data goes with them; the earliest-joined member becomes owner when the owner leaves; an
-- empty squad is deleted; then Forming/Active is synced and the open weeks are re-checked (a leave can complete a
-- week, D6).
create function ungoon_private.tg_squad_member_deleted() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_next uuid;
begin
  delete from public.squad_week_checkins where user_id = old.user_id;
  delete from public.squad_cheers where from_user = old.user_id or to_user = old.user_id;
  delete from public.squad_stats where user_id = old.user_id;
  delete from public.squad_invites where created_by = old.user_id and used_at is null;
  delete from public.notification_outbox
   where (recipient_id = old.user_id or subject_id = old.user_id)
     and type in ('squad_member_joined', 'squad_rough_week', 'squad_cheer', 'squad_removed', 'squad_week_complete');

  if not exists (select 1 from public.squads where id = old.squad_id) then return null; end if;   -- squad deleted
  update public.squads set created_by = null where id = old.squad_id and created_by = old.user_id;  -- no stale link
  if not exists (select 1 from public.squad_members where squad_id = old.squad_id) then
    delete from public.squads where id = old.squad_id;
    return null;
  end if;
  if old.role = 'owner'
     and not exists (select 1 from public.squad_members where squad_id = old.squad_id and role = 'owner') then
    select m.user_id into v_next from public.squad_members m
     where m.squad_id = old.squad_id order by m.joined_at, m.user_id limit 1;
    update public.squad_members set role = 'owner' where squad_id = old.squad_id and user_id = v_next;
  end if;
  perform ungoon_private.squad_sync_state(old.squad_id);
  perform ungoon_private.squad_eval_open_weeks(old.squad_id);
  return null;
end $$;
create trigger squad_members_after_delete after delete on public.squad_members
  for each row execute function ungoon_private.tg_squad_member_deleted();

-- ============================================================================================================
-- Client RPCs (authenticated). The K2 Edge Function `squad` wraps them and drains the outbox.
-- ============================================================================================================

-- SQ-1: create a Forming squad with the caller as owner. Verified, non-anonymous accounts only (ON-5).
-- Returns {ok, squad_id}. Errors: UG_AUTH_REQUIRED, UG_PROFILE_REQUIRED, UG_UNVERIFIED_ACCOUNT, UG_ALREADY_IN_SQUAD.
create function public.squad_create()
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_id uuid;
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  if not exists (select 1 from public.profiles where id = v_uid) then raise exception 'UG_PROFILE_REQUIRED'; end if;
  if not exists (select 1 from auth.users u
                  where u.id = v_uid and not coalesce(u.is_anonymous, false)
                    and (u.email_confirmed_at is not null or u.phone_confirmed_at is not null)) then
    raise exception 'UG_UNVERIFIED_ACCOUNT';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('ungoon:accept:' || v_uid::text, 0));
  if exists (select 1 from public.squad_members where user_id = v_uid) then raise exception 'UG_ALREADY_IN_SQUAD'; end if;
  insert into public.squads (created_by) values (v_uid) returning id into v_id;
  insert into public.squad_members (squad_id, user_id, role) values (v_id, v_uid, 'owner');
  return jsonb_build_object('ok', true, 'squad_id', v_id);
end $$;

-- SQ-2: any member gets a single-use 8-character code, valid 24 h. Max 3 open codes; members + open codes <= 8.
-- Errors: UG_AUTH_REQUIRED, UG_NOT_FOUND (in no squad), UG_SQUAD_FULL (K3-Full), UG_INVITE_LIMIT (3 open).
create function public.squad_invite_create()
returns table (invite_code text, expires_at timestamptz)
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_squad uuid;
  v_open int;
  v_members int;
  v_code text;
  v_hash text;
  v_expires timestamptz := now() + interval '24 hours';
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  select m.squad_id into v_squad from public.squad_members m where m.user_id = v_uid;
  if v_squad is null then raise exception 'UG_NOT_FOUND'; end if;
  perform pg_advisory_xact_lock(hashtext(v_squad::text));
  if not exists (select 1 from public.squad_members where squad_id = v_squad and user_id = v_uid) then
    raise exception 'UG_NOT_FOUND';                                                -- left meanwhile (TOCTOU)
  end if;
  select count(*) into v_open from public.squad_invites i
   where i.squad_id = v_squad and i.used_at is null and i.expires_at > now();
  select count(*) into v_members from public.squad_members m where m.squad_id = v_squad;
  if v_members + v_open >= 8 then raise exception 'UG_SQUAD_FULL'; end if;
  if v_open >= 3 then raise exception 'UG_INVITE_LIMIT'; end if;
  loop
    v_code := ungoon_private.squad_new_code();
    v_hash := encode(sha256(convert_to(v_code, 'UTF8')), 'hex');
    exit when not ungoon_private.squad_code_taken(v_hash);
  end loop;
  insert into public.squad_invites (squad_id, created_by, code_sha256, expires_at)
  values (v_squad, v_uid, v_hash, v_expires);
  return query select v_code, v_expires;
end $$;

-- SQ-3: join with the SHA-256 (hex) of the normalised code (the Edge Function normalises and hashes, exactly like
-- PA-1). Same guards, lock and failure budget as accept_invite (verified accounts; 10 failures / account / h,
-- 300 / h globally). D13: expired, used, unknown, full, removed < 30 days and blocked either way all give the one
-- generic `invalid_code` and count as a failed attempt.
-- Returns {ok:true, squad_id, caller_id} or {ok:false, error} with error invalid_code | rate_limited |
-- unverified_account | in_squad (P4-InSquad). Existing members get squad_member_joined at once.
create function public.squad_join(p_hash text)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_inv public.squad_invites;
  v_ok boolean := false;
  v_today date := ungoon_private.squad_today();
  c_user_failures constant int := 10;     -- PA-2 Proposed (shared with accept_invite / lookup_invite)
  c_global_failures constant int := 300;
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  if not exists (select 1 from public.profiles where id = v_uid) then raise exception 'UG_PROFILE_REQUIRED'; end if;
  if not exists (select 1 from auth.users u
                  where u.id = v_uid and not coalesce(u.is_anonymous, false)
                    and (u.email_confirmed_at is not null or u.phone_confirmed_at is not null)) then
    return jsonb_build_object('ok', false, 'error', 'unverified_account');
  end if;

  perform pg_advisory_xact_lock(hashtextextended('ungoon:accept:' || v_uid::text, 0));
  if (select count(*) from public.invite_attempts
       where user_id = v_uid and not succeeded and attempted_at > now() - interval '1 hour') >= c_user_failures
     or (select count(*) from public.invite_attempts
          where not succeeded and attempted_at > now() - interval '1 hour') >= c_global_failures then
    return jsonb_build_object('ok', false, 'error', 'rate_limited');
  end if;
  if exists (select 1 from public.squad_members where user_id = v_uid) then
    return jsonb_build_object('ok', false, 'error', 'in_squad');
  end if;

  if p_hash ~ '^[0-9a-f]{64}$' then
    select * into v_inv from public.squad_invites
     where code_sha256 = p_hash and used_at is null and expires_at > now();
  end if;
  if v_inv.id is not null then
    perform pg_advisory_xact_lock(hashtext(v_inv.squad_id::text));       -- the 8 cap under concurrent joins
    select * into v_inv from public.squad_invites where id = v_inv.id and used_at is null for update;
    v_ok := v_inv.id is not null
      and (select count(*) from public.squad_members m where m.squad_id = v_inv.squad_id) < 8
      and not exists (select 1 from public.squad_removals r
                       where r.squad_id = v_inv.squad_id and r.user_id = v_uid and r.removed_on > v_today - 30)
      and not exists (select 1 from public.squad_members m
                       where m.squad_id = v_inv.squad_id and ungoon_private.squad_blocked(m.user_id, v_uid));
  end if;
  if not v_ok then
    insert into public.invite_attempts (user_id, succeeded) values (v_uid, false);
    return jsonb_build_object('ok', false, 'error', 'invalid_code');
  end if;

  insert into public.squad_members (squad_id, user_id, role) values (v_inv.squad_id, v_uid, 'member');
  update public.squad_invites set used_at = now() where id = v_inv.id;
  insert into public.invite_attempts (user_id, succeeded) values (v_uid, true);
  perform ungoon_private.squad_enqueue('squad_member_joined', m.user_id, v_uid)
     from public.squad_members m where m.squad_id = v_inv.squad_id and m.user_id <> v_uid;
  perform ungoon_private.squad_sync_state(v_inv.squad_id);
  return jsonb_build_object('ok', true, 'squad_id', v_inv.squad_id, 'caller_id', v_uid);
end $$;

-- SQ-10: leave, silently and at once (no push). The trigger does the rest. Errors: UG_AUTH_REQUIRED, UG_NOT_FOUND.
create function public.squad_leave()
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_squad uuid;
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  select squad_id into v_squad from public.squad_members where user_id = v_uid;
  if v_squad is null then raise exception 'UG_NOT_FOUND'; end if;
  perform pg_advisory_xact_lock(hashtext(v_squad::text));
  delete from public.squad_members where squad_id = v_squad and user_id = v_uid;
  return jsonb_build_object('ok', true);
end $$;

-- SQ-11: the owner removes a member: immediate loss of access, a neutral squad_removed push (at once) and a 30-day
-- rejoin bar for this squad. Errors: UG_AUTH_REQUIRED, UG_NOT_FOUND (caller not owner, or p_user not another
-- member of the caller's squad).
create function public.squad_remove_member(p_user uuid)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_squad uuid;
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  select squad_id into v_squad from public.squad_members where user_id = v_uid and role = 'owner';
  if v_squad is null or p_user is null or p_user = v_uid
     or not exists (select 1 from public.squad_members where squad_id = v_squad and user_id = p_user) then
    raise exception 'UG_NOT_FOUND';
  end if;
  perform pg_advisory_xact_lock(hashtext(v_squad::text));
  if not exists (select 1 from public.squad_members where squad_id = v_squad and user_id = v_uid and role = 'owner')
     or not exists (select 1 from public.squad_members where squad_id = v_squad and user_id = p_user) then
    raise exception 'UG_NOT_FOUND';                                                -- changed meanwhile (TOCTOU)
  end if;
  delete from public.squad_members where squad_id = v_squad and user_id = p_user;
  insert into public.squad_removals (squad_id, user_id, removed_on)
  values (v_squad, p_user, ungoon_private.squad_today())
  on conflict (squad_id, user_id) do update set removed_on = excluded.removed_on;
  perform ungoon_private.squad_enqueue('squad_removed', p_user, p_user);
  return jsonb_build_object('ok', true, 'removed_user_id', p_user);
end $$;

-- SQ-6: the Weekly check-in for p_week_start (a Monday; the current ISO week ±1 day against now() in Zurich; never
-- a week before the caller joined). The mood is stored only when the caller's opt-in is on (D5); null = "Just
-- checking in". Changeable within the week (upsert). Completes the week when the caller was the last one (SQ-7).
-- Returns {ok, week_start, mood_shared}. Errors: UG_AUTH_REQUIRED, UG_NOT_FOUND, UG_INVALID_WEEK.
create function public.squad_checkin(p_week_start date, p_mood public.squad_week_mood default null)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_m public.squad_members;
  v_today date := ungoon_private.squad_today();
  v_mood public.squad_week_mood;
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  select * into v_m from public.squad_members where user_id = v_uid;
  if v_m.squad_id is null then raise exception 'UG_NOT_FOUND'; end if;
  if p_week_start is null or extract(isodow from p_week_start) <> 1
     or v_today < p_week_start - 1 or v_today > p_week_start + 7
     or p_week_start < ungoon_private.squad_week_of(v_m.joined_at) then
    raise exception 'UG_INVALID_WEEK';
  end if;
  perform pg_advisory_xact_lock(hashtext(v_m.squad_id::text));
  select * into v_m from public.squad_members where user_id = v_uid and squad_id = v_m.squad_id;   -- TOCTOU re-read
  if v_m.squad_id is null then raise exception 'UG_NOT_FOUND'; end if;
  v_mood := case when v_m.share_struggling_signal then p_mood end;
  insert into public.squad_week_checkins (user_id, squad_id, week_start, mood)
  values (v_uid, v_m.squad_id, p_week_start, v_mood)
  on conflict (user_id, week_start) do update set squad_id = excluded.squad_id, mood = excluded.mood;
  perform ungoon_private.squad_eval_week(v_m.squad_id, p_week_start);
  return jsonb_build_object('ok', true, 'week_start', p_week_start, 'mood_shared', v_mood is not null);
end $$;

-- SQ-8 / SQ-13: "Share my streak" and "Let my squad see my weekly answer". null = unchanged. Turning the signal OFF
-- nulls every stored mood of the caller at once (current and previous week included), hides the flag and withdraws
-- the caller's queued, undelivered squad_rough_week pushes.
-- Returns {ok, share_streak, share_struggling_signal}. Errors: UG_AUTH_REQUIRED, UG_NOT_FOUND.
create function public.squad_set_sharing(p_share_streak boolean default null, p_signal boolean default null)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_m public.squad_members;
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  update public.squad_members
     set share_streak = coalesce(p_share_streak, share_streak),
         share_struggling_signal = coalesce(p_signal, share_struggling_signal)
   where user_id = v_uid
  returning * into v_m;
  if v_m.user_id is null then raise exception 'UG_NOT_FOUND'; end if;
  if not v_m.share_struggling_signal then
    update public.squad_week_checkins set mood = null where user_id = v_uid and mood is not null;
    -- Withdraw my Rough pushes that are still queued (not sent, not under a live drain lease).
    delete from public.notification_outbox
     where type = 'squad_rough_week' and subject_id = v_uid and sent_at is null
       and (claimed_at is null or claimed_at < now() - interval '5 minutes');
  end if;
  return jsonb_build_object('ok', true, 'share_streak', v_m.share_streak,
                            'share_struggling_signal', v_m.share_struggling_signal);
end $$;

-- SQ-9: one preset cheer; pushed in the next digest. Limits: 1 per sender → recipient per day, 20 per squad per day
-- (UG_DAILY_LIMIT). A block in either direction makes the cheer a silent no-op (the blocked person is never told).
-- Errors: UG_AUTH_REQUIRED, UG_NOT_FOUND (p_user not another member of the caller's squad), UG_DAILY_LIMIT.
create function public.squad_cheer(p_user uuid)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_squad uuid;
  v_today date := ungoon_private.squad_today();
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  select squad_id into v_squad from public.squad_members where user_id = v_uid;
  if v_squad is null or p_user is null or p_user = v_uid
     or not exists (select 1 from public.squad_members where squad_id = v_squad and user_id = p_user) then
    raise exception 'UG_NOT_FOUND';
  end if;
  perform pg_advisory_xact_lock(hashtext(v_squad::text));
  if not exists (select 1 from public.squad_members where squad_id = v_squad and user_id = v_uid)
     or not exists (select 1 from public.squad_members where squad_id = v_squad and user_id = p_user) then
    raise exception 'UG_NOT_FOUND';                                                -- changed meanwhile (TOCTOU)
  end if;
  if exists (select 1 from public.squad_cheers where from_user = v_uid and to_user = p_user and cheered_on = v_today)
     or (select count(*) from public.squad_cheers where squad_id = v_squad and cheered_on = v_today) >= 20 then
    raise exception 'UG_DAILY_LIMIT';
  end if;
  if not ungoon_private.squad_blocked(v_uid, p_user) then
    insert into public.squad_cheers (squad_id, from_user, to_user, cheered_on) values (v_squad, v_uid, p_user, v_today);
  end if;
  return jsonb_build_object('ok', true);
end $$;

-- SQ-12: block a member of the caller's squad (idempotent). Errors: UG_AUTH_REQUIRED, UG_NOT_FOUND.
create function public.user_block(p_user uuid)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_squad uuid;
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  select squad_id into v_squad from public.squad_members where user_id = v_uid;
  if v_squad is null or p_user is null or p_user = v_uid
     or not exists (select 1 from public.squad_members where squad_id = v_squad and user_id = p_user) then
    raise exception 'UG_NOT_FOUND';
  end if;
  insert into public.user_blocks (blocker_id, blocked_id) values (v_uid, p_user) on conflict do nothing;
  return jsonb_build_object('ok', true);
end $$;

-- SQ-12: remove the caller's own block (works after leaving too). Idempotent; never reveals anything.
create function public.user_unblock(p_user uuid)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  delete from public.user_blocks where blocker_id = v_uid and blocked_id = p_user;
  return jsonb_build_object('ok', true);
end $$;

-- SQ-16: the caller's overall streak (max current over all modules, kind-free), from the day-close hook.
-- Refuses callers in no squad. Errors: UG_AUTH_REQUIRED, UG_NOT_FOUND, UG_INVALID_INPUT (range, best < current,
-- as_of not within today -2 .. +1 days).
create function public.publish_squad_stats(p_current integer, p_best integer, p_as_of date)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_today date := ungoon_private.squad_today();
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  if not exists (select 1 from public.squad_members where user_id = v_uid) then raise exception 'UG_NOT_FOUND'; end if;
  if p_current is null or p_best is null or p_as_of is null
     or p_current not between 0 and 36600 or p_best not between p_current and 36600
     or p_as_of not between v_today - 2 and v_today + 1 then
    raise exception 'UG_INVALID_INPUT';
  end if;
  insert into public.squad_stats (user_id, overall_current, overall_best, as_of, updated_at)
  values (v_uid, p_current, p_best, p_as_of, now())
  on conflict (user_id) do update
     set overall_current = excluded.overall_current, overall_best = excluded.overall_best,
         as_of = excluded.as_of, updated_at = now();
end $$;

-- 11 Squads §7 reader (SQ-5). One JSON object, keys pinned in pgTAP:
--   state ('forming' | 'active'), role (the caller's), member_count, streak_weeks (0 when the last complete week is
--   older than the previous Monday; null while Forming), best_streak_weeks (null while Forming), members[]:
--   user_id, display_name, role, is_me, checked_in, mood, overall_current, needs_encouragement — sorted by name.
-- Current week only (never anything before the caller's join week, never a time of day). Reveal rule (D5): another
-- member's mood only after the caller answered this week. needs_encouragement = opt-in on + Rough this week, shown
-- only once the caller answered this week (same gate as the mood, SquadRules.showsNeedsEncouragement; the digest
-- push does NOT open it: late joiners and blocked members never got that push, and a discreet push names nobody).
-- overall_current: only with share_streak on and
-- as_of within 7 days (deliberately not ST-4's 36 h). While Forming: checked_in, mood, overall_current null.
-- Never: module kind, slot, level, lock end, modules-on, protection, heartbeat, unlocks, tamper, SOS, times.
-- Non-members: UG_NOT_FOUND (K1-None).
create function public.squad_overview()
returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_me public.squad_members;
  v_s public.squads;
  v_n int;
  v_active boolean;
  v_today date := ungoon_private.squad_today();
  v_cw date := ungoon_private.squad_monday(ungoon_private.squad_today());
  v_answered boolean;
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  select * into v_me from public.squad_members where user_id = v_uid;
  if v_me.squad_id is null then raise exception 'UG_NOT_FOUND'; end if;
  select * into v_s from public.squads where id = v_me.squad_id;
  select count(*) into v_n from public.squad_members where squad_id = v_me.squad_id;
  v_active := v_n >= 3;
  v_answered := exists (select 1 from public.squad_week_checkins c
                         where c.user_id = v_uid and c.squad_id = v_me.squad_id and c.week_start = v_cw);
  return jsonb_build_object(
    'state', case when v_active then 'active' else 'forming' end,
    'role', v_me.role,
    'member_count', v_n,
    'streak_weeks', case when not v_active then null
                         when v_s.last_complete_week >= v_cw - 7 then v_s.streak_weeks else 0 end,
    'best_streak_weeks', case when v_active then v_s.best_streak_weeks end,
    'members', (
      select jsonb_agg(jsonb_build_object(
               'user_id', m.user_id,
               'display_name', p.display_name,
               'role', m.role,
               'is_me', m.user_id = v_uid,
               'checked_in', case when v_active then c.user_id is not null end,
               'mood', case when v_active and m.share_struggling_signal and (m.user_id = v_uid or v_answered)
                            then c.mood end,
               'overall_current', case when v_active and m.share_streak and st.as_of >= v_today - 7
                                       then st.overall_current end,
               'needs_encouragement', coalesce(v_active and m.user_id <> v_uid and m.share_struggling_signal
                                               and c.mood = 'rough' and v_answered, false))
             order by p.display_name, m.user_id)
        from public.squad_members m
        join public.profiles p on p.id = m.user_id
        left join public.squad_week_checkins c
          on c.user_id = m.user_id and c.squad_id = m.squad_id and c.week_start = v_cw
        left join public.squad_stats st on st.user_id = m.user_id
       where m.squad_id = v_me.squad_id));
end $$;

-- ============================================================================================================
-- lookup_invite + kind (SQ-3): partner codes as before (plus kind 'partner'); squad codes name the inviter only.
-- ============================================================================================================
-- Squad result: {ok:true, kind:'squad', status:'ok'|'in_squad', display_name (the inviter), expires_at}. No member
-- count (D3). D13 cases (full, removed < 30 days, blocked either way) look exactly like an unknown code.
create or replace function public.lookup_invite(p_code text)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_norm text;
  v_hash text;
  v_p public.partnerships;
  v_inv public.squad_invites;
  v_name text;
  v_status text := 'ok';
  v_user_fails int;
  v_today date := ungoon_private.squad_today();
  c_user_failures constant int := 10;     -- PA-2 Proposed (same as accept_invite)
  c_global_failures constant int := 300;  -- PA-2 hardening, Proposed (same as accept_invite)
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  if not exists (select 1 from public.profiles where id = v_uid) then raise exception 'UG_PROFILE_REQUIRED'; end if;
  if not exists (select 1 from auth.users u
                  where u.id = v_uid and not coalesce(u.is_anonymous, false)
                    and (u.email_confirmed_at is not null or u.phone_confirmed_at is not null)) then
    return jsonb_build_object('ok', false, 'error', 'unverified_account');
  end if;

  perform pg_advisory_xact_lock(hashtextextended('ungoon:accept:' || v_uid::text, 0));
  select count(*) into v_user_fails from public.invite_attempts
   where user_id = v_uid and not succeeded and attempted_at > now() - interval '1 hour';
  if v_user_fails >= c_user_failures then
    return jsonb_build_object('ok', false, 'error', 'rate_limited', 'retry_at',
      (select a.attempted_at + interval '1 hour' from public.invite_attempts a
        where a.user_id = v_uid and not a.succeeded and a.attempted_at > now() - interval '1 hour'
        order by a.attempted_at desc offset c_user_failures - 1 limit 1));
  end if;
  if (select count(*) from public.invite_attempts
       where not succeeded and attempted_at > now() - interval '1 hour') >= c_global_failures then
    return jsonb_build_object('ok', false, 'error', 'rate_limited', 'retry_at', null);
  end if;

  v_norm := upper(regexp_replace(coalesce(p_code, ''), '[[:space:]-]', '', 'g'));
  if v_norm ~ '^[A-Z0-9]{8}$' then
    v_hash := encode(sha256(convert_to(v_norm, 'UTF8')), 'hex');
    select * into v_p from public.partnerships
     where invite_code_sha256 = v_hash and status = 'pending' and invite_expires_at > now();
    if v_p.id is null then
      select * into v_inv from public.squad_invites i
       where i.code_sha256 = v_hash and i.used_at is null and i.expires_at > now()
         and (select count(*) from public.squad_members m where m.squad_id = i.squad_id) < 8
         and not exists (select 1 from public.squad_removals r
                          where r.squad_id = i.squad_id and r.user_id = v_uid and r.removed_on > v_today - 30)
         and not exists (select 1 from public.squad_members m
                          where m.squad_id = i.squad_id and ungoon_private.squad_blocked(m.user_id, v_uid));
    end if;
  end if;
  if v_p.id is null and v_inv.id is null then
    insert into public.invite_attempts (user_id, succeeded) values (v_uid, false);
    return jsonb_build_object('ok', false, 'error', 'invalid_code');
  end if;

  if v_inv.id is not null then
    select pr.display_name into v_name from public.profiles pr where pr.id = v_inv.created_by;
    if exists (select 1 from public.squad_members where user_id = v_uid) then v_status := 'in_squad'; end if;
    return jsonb_build_object('ok', true, 'kind', 'squad', 'status', v_status, 'display_name', v_name,
                              'expires_at', v_inv.expires_at);
  end if;

  select pr.display_name into v_name from public.profiles pr where pr.id = v_p.requester_id;
  if v_p.requester_id = v_uid then
    v_status := 'self_pairing';                                                                   -- PA-2
  elsif exists (select 1 from public.partnerships where requester_id = v_p.requester_id and status = 'active') then
    v_status := 'inviter_has_partner';                                                            -- PA-6
  elsif (select count(*) from public.partnerships where partner_id = v_uid and status = 'active') >= 5 then
    v_status := 'partner_limit';                                                                  -- PA-6 Proposed: 5
  end if;
  return jsonb_build_object('ok', true, 'kind', 'partner', 'status', v_status, 'display_name', v_name,
                            'expires_at', v_p.invite_expires_at);
end $$;

comment on function public.lookup_invite(text) is
  'PA-2 / P4-Confirm and SQ-3 / P4-Squad: names the inviter of a valid partner or squad code (kind, status, display '
  'name, expiry) without accepting it. Shares accept_invite''s guards and failure budget (bad codes count as failed '
  'attempts, one generic invalid_code; for squad codes also full, removed < 30 days and blocked).';

-- ============================================================================================================
-- Service only: digest, retention, outbox settling
-- ============================================================================================================

-- 11 Squads §7 digest (daily 18:00 Europe/Zurich): re-checks the open weeks of every Active squad (safety net),
-- turns pending cheers and first Rough answers into outbox rows, and releases the held squad_week_complete rows.
-- Recipients and subjects must still be in the same squad, and no block may exist between them. Rough answers count
-- only while the squad is Active and the member's opt-in is on; a recipient never hears about a week before their
-- join week. Idempotent. Returns counts only.
create function ungoon_private.squad_queue_digest()
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_cw date := ungoon_private.squad_monday(ungoon_private.squad_today());
  v_sq uuid;
  r record;
  v_weeks int := 0;
  v_cheers int := 0;
  v_rough int := 0;
  v_n int;
  v_released int;
begin
  perform pg_advisory_xact_lock(hashtextextended('ungoon:squad-digest', 0));

  for v_sq in select s.id from public.squads s where s.active_since is not null order by s.id loop
    v_weeks := v_weeks + ungoon_private.squad_eval_open_weeks(v_sq);
  end loop;

  for r in
    update public.squad_cheers c set pushed = true where not c.pushed
    returning c.squad_id, c.from_user, c.to_user
  loop
    if exists (select 1 from public.squad_members m where m.squad_id = r.squad_id and m.user_id = r.from_user)
       and exists (select 1 from public.squad_members m where m.squad_id = r.squad_id and m.user_id = r.to_user)
       and not ungoon_private.squad_blocked(r.from_user, r.to_user) then
      v_cheers := v_cheers + ungoon_private.squad_enqueue('squad_cheer', r.to_user, r.from_user);
    end if;
  end loop;

  for r in
    update public.squad_week_checkins c set rough_pushed = true
      from public.squad_members m, public.squads s
     where c.mood = 'rough' and not c.rough_pushed and c.week_start >= v_cw - 7
       and m.user_id = c.user_id and m.squad_id = c.squad_id and m.share_struggling_signal
       and s.id = c.squad_id and s.active_since is not null
    returning c.user_id, c.squad_id, c.week_start
  loop
    select coalesce(sum(ungoon_private.squad_enqueue('squad_rough_week', o.user_id, r.user_id)), 0) into v_n
      from public.squad_members o
     where o.squad_id = r.squad_id and o.user_id <> r.user_id
       and ungoon_private.squad_week_of(o.joined_at) <= r.week_start
       and not ungoon_private.squad_blocked(o.user_id, r.user_id);
    v_rough := v_rough + v_n;
  end loop;

  update public.notification_outbox set claimed_at = null
   where type = 'squad_week_complete' and claimed_at = 'infinity'::timestamptz and sent_at is null;
  get diagnostics v_released = row_count;

  return jsonb_build_object('weeks_completed', v_weeks, 'cheer_pushes', v_cheers, 'rough_pushes', v_rough,
                            'week_complete_pushes', v_released);
end $$;

-- pg_cron wrapper: the job runs at 16:00 and 17:00 UTC; exactly one of them is 18:00 in Europe/Zurich (CET/CEST).
-- Queues the digest, then asks tamper-watchdog to drain the outbox at once (it drains every 15 min anyway).
create function ungoon_private.run_squad_digest()
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v jsonb;
begin
  if extract(hour from now() at time zone 'Europe/Zurich') <> 18 then return null; end if;
  v := ungoon_private.squad_queue_digest();
  perform ungoon_private.invoke_watchdog();
  return v;
end $$;

-- 11 Squads §5 retention (daily): check-ins older than the current Monday − 14 days (D10), cheers after 14 days,
-- invites 1 day after expiry, removals after 30 days, sent squad_* outbox rows at once (belt and braces).
-- Blocks stay until unblock or account delete; squad_stats go when the member leaves (trigger).
create function ungoon_private.prune_squads()
returns integer
language plpgsql security definer set search_path = '' as $$
declare
  v_today date := ungoon_private.squad_today();
  v_cw date := ungoon_private.squad_monday(ungoon_private.squad_today());
  v_total int := 0;
  v_n int;
begin
  delete from public.squad_week_checkins where week_start < v_cw - 14;
  get diagnostics v_n = row_count; v_total := v_total + v_n;
  delete from public.squad_cheers where cheered_on < v_today - 14;
  get diagnostics v_n = row_count; v_total := v_total + v_n;
  delete from public.squad_invites where expires_at < now() - interval '1 day';
  get diagnostics v_n = row_count; v_total := v_total + v_n;
  delete from public.squad_removals where removed_on <= v_today - 30;
  get diagnostics v_n = row_count; v_total := v_total + v_n;
  delete from public.notification_outbox
   where sent_at is not null
     and type in ('squad_member_joined', 'squad_rough_week', 'squad_cheer', 'squad_removed', 'squad_week_complete');
  get diagnostics v_n = row_count; v_total := v_total + v_n;
  return v_total;
end $$;

-- Settle claimed rows (unchanged contract): p_sent → delivered; p_retry → lease released. NEW: delivered squad_*
-- rows are deleted at once instead of being kept 30 days (D7 proof item 4).
create or replace function public.finish_notifications(p_sent bigint[], p_retry bigint[] default '{}')
returns integer
language plpgsql security definer set search_path = '' as $$
declare
  v_a int;
  v_b int;
  v_c int;
begin
  delete from public.notification_outbox
   where id = any (coalesce(p_sent, '{}')) and sent_at is null and claimed_at is not null
     and type in ('squad_member_joined', 'squad_rough_week', 'squad_cheer', 'squad_removed', 'squad_week_complete');
  get diagnostics v_c = row_count;
  update public.notification_outbox set sent_at = now()
   where id = any (coalesce(p_sent, '{}')) and sent_at is null and claimed_at is not null;
  get diagnostics v_a = row_count;
  update public.notification_outbox set claimed_at = null
   where id = any (coalesce(p_retry, '{}')) and sent_at is null;
  get diagnostics v_b = row_count;
  return v_a + v_b + v_c;
end $$;

-- ============================================================================================================
-- export_my_data (PR-4 / SQ-15): same as 20261210000100 plus the squad sections. Never exported: invite-code
-- hashes, blocks AGAINST the caller (that would reveal them), other members' check-ins, moods or stats.
-- delete_my_account needs no change: every squad table cascades on the user, the squad_members trigger above runs
-- SQ-10 (owner promotion, empty squad deleted, week re-check), and squads.created_by is now ON DELETE SET NULL.
-- ============================================================================================================
create or replace function public.export_my_data()
returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;

  return jsonb_build_object(
    'format', 'ungoon-export-1',
    'exported_at', now(),
    'account', (select jsonb_build_object('id', u.id, 'email', u.email, 'created_at', u.created_at,
                                          'last_sign_in_at', u.last_sign_in_at)
                  from auth.users u where u.id = v_uid),
    'profile', (select jsonb_build_object(
                         'display_name', pr.display_name,
                         'heartbeat_threshold_hours', pr.heartbeat_threshold_hours,
                         'discreet_notifications', pr.discreet_notifications,
                         'partner_view', pr.partner_view,
                         'created_at', pr.created_at, 'updated_at', pr.updated_at)
                  from public.profiles pr where pr.id = v_uid),
    -- APNs token deliberately left out (a push credential, not user data).
    'devices', coalesce((select jsonb_agg(jsonb_build_object(
                         'device_id', d.device_id, 'apns_env', d.apns_env, 'updated_at', d.updated_at)
                         order by d.updated_at, d.device_id)
                  from public.device_tokens d where d.user_id = v_uid), '[]'::jsonb),
    -- Invite-code hash deliberately left out.
    'partnerships', coalesce((select jsonb_agg(jsonb_build_object(
                         'id', p.id,
                         'role', case when p.requester_id = v_uid then 'requester' else 'partner' end,
                         'counterpart_id', case when p.requester_id = v_uid then p.partner_id else p.requester_id end,
                         'status', p.status, 'mutual', p.mutual, 'created_at', p.created_at,
                         'invite_expires_at', p.invite_expires_at, 'accepted_at', p.accepted_at,
                         'ended_at', p.ended_at, 'ended_by_me', p.ended_by is not distinct from v_uid)
                         order by p.created_at, p.id)
                  from public.partnerships p where p.requester_id = v_uid or p.partner_id = v_uid), '[]'::jsonb),
    'invite_attempts', coalesce((select jsonb_agg(jsonb_build_object(
                         'attempted_at', a.attempted_at, 'succeeded', a.succeeded) order by a.attempted_at, a.id)
                  from public.invite_attempts a where a.user_id = v_uid), '[]'::jsonb),
    'unlock_requests', coalesce((select jsonb_agg(jsonb_build_object(
                         'id', r.id, 'partnership_id', r.partnership_id, 'request_kind', r.request_kind,
                         'module_kind', r.module_kind, 'module_slot', r.module_slot, 'level', r.level,
                         'requested_minutes', r.requested_minutes, 'weaken_change', r.weaken_change,
                         'level_to', r.level_to, 'reason_code', r.reason_code, 'status', r.status,
                         'granted_minutes', r.granted_minutes, 'created_at', r.created_at,
                         'expires_at', r.expires_at, 'responded_at', r.responded_at)
                         order by r.created_at, r.id)
                  from public.unlock_requests r where r.requester_id = v_uid), '[]'::jsonb),
    'answered_requests', coalesce((select jsonb_agg(jsonb_build_object(
                         'id', r.id, 'partnership_id', r.partnership_id, 'request_kind', r.request_kind,
                         'status', r.status, 'granted_minutes', r.granted_minutes,
                         'created_at', r.created_at, 'responded_at', r.responded_at)
                         order by r.created_at, r.id)
                  from public.unlock_requests r where r.partner_id = v_uid), '[]'::jsonb),
    'heartbeats', coalesce((select jsonb_agg(jsonb_build_object(
                         'device_id', h.device_id, 'sent_at', h.sent_at, 'received_at', h.received_at,
                         'auth_status', h.auth_status, 'shields_expected_count', h.shields_expected_count,
                         'shields_applied_count', h.shields_applied_count,
                         'enabled_nudge_count', h.enabled_nudge_count, 'enabled_commit_count', h.enabled_commit_count,
                         'enabled_lockdown_count', h.enabled_lockdown_count, 'app_version', h.app_version,
                         'web_blocker_state', h.web_blocker_state)
                         order by h.received_at, h.device_id)
                  from public.heartbeats h where h.user_id = v_uid), '[]'::jsonb),
    'module_states', coalesce((select jsonb_agg(jsonb_build_object(
                         'module_kind', m.module_kind, 'module_slot', m.module_slot, 'enabled', m.enabled,
                         'level', m.level, 'lock_until', m.lock_until, 'updated_at', m.updated_at)
                         order by m.module_kind, m.module_slot)
                  from public.module_states m where m.user_id = v_uid), '[]'::jsonb),
    'streak_counts', coalesce((select jsonb_agg(jsonb_build_object(
                         'module_kind', s.module_kind, 'module_slot', s.module_slot,
                         'current_streak', s.current_streak, 'best_streak', s.best_streak,
                         'as_of_date', s.as_of_date, 'updated_at', s.updated_at)
                         order by s.module_kind, s.module_slot)
                  from public.streak_counts s where s.user_id = v_uid), '[]'::jsonb),
    'tamper_events', coalesce((select jsonb_agg(jsonb_build_object(
                         'id', t.id, 'kind', t.kind, 'module_kind', t.module_kind, 'module_slot', t.module_slot,
                         'weaken_change', t.weaken_change, 'level_from', t.level_from, 'level_to', t.level_to,
                         'effective_at', t.effective_at, 'hours_from', t.hours_from, 'hours_to', t.hours_to,
                         'mismatch_count', t.mismatch_count, 'detected_at', t.detected_at,
                         'received_at', t.received_at, 'resolved_at', t.resolved_at)
                         order by t.detected_at, t.id)
                  from public.tamper_events t where t.user_id = v_uid), '[]'::jsonb),
    'sos_pings', coalesce((select jsonb_agg(jsonb_build_object(
                         'id', s.id, 'module_kind', s.module_kind, 'created_at', s.created_at)
                         order by s.created_at, s.id)
                  from public.sos_pings s where s.user_id = v_uid), '[]'::jsonb),
    'partner_notices', coalesce((select jsonb_agg(jsonb_build_object(
                         'id', n.id, 'kind', n.kind, 'counterpart_name', n.counterpart_name,
                         'occurred_at', n.occurred_at, 'dismissed_at', n.dismissed_at, 'created_at', n.created_at)
                         order by n.occurred_at, n.id)
                  from public.partner_notices n where n.recipient_id = v_uid), '[]'::jsonb),
    -- SQ-15: membership and opt-in flags.
    'squads', coalesce((select jsonb_agg(jsonb_build_object(
                         'squad_id', sm.squad_id, 'role', sm.role, 'share_streak', sm.share_streak,
                         'share_struggling_signal', sm.share_struggling_signal, 'joined_at', sm.joined_at)
                         order by sm.joined_at, sm.squad_id)
                  from public.squad_members sm where sm.user_id = v_uid), '[]'::jsonb),
    'squad_week_checkins', coalesce((select jsonb_agg(jsonb_build_object(
                         'squad_id', c.squad_id, 'week_start', c.week_start, 'mood', c.mood,
                         'rough_pushed', c.rough_pushed)
                         order by c.week_start)
                  from public.squad_week_checkins c where c.user_id = v_uid), '[]'::jsonb),
    -- An array of 0 or 1 rows, so no section is ever null (like every other section).
    'squad_stats', coalesce((select jsonb_agg(jsonb_build_object(
                         'overall_current', st.overall_current, 'overall_best', st.overall_best,
                         'as_of', st.as_of, 'updated_at', st.updated_at))
                  from public.squad_stats st where st.user_id = v_uid), '[]'::jsonb),
    -- Invites I created, without the code hash (like partner invites).
    'squad_invites', coalesce((select jsonb_agg(jsonb_build_object(
                         'id', i.id, 'squad_id', i.squad_id, 'expires_at', i.expires_at, 'used_at', i.used_at)
                         order by i.expires_at, i.id)
                  from public.squad_invites i where i.created_by = v_uid), '[]'::jsonb),
    'squad_removals', coalesce((select jsonb_agg(jsonb_build_object(
                         'squad_id', r.squad_id, 'removed_on', r.removed_on) order by r.removed_on, r.squad_id)
                  from public.squad_removals r where r.user_id = v_uid), '[]'::jsonb),
    -- Only blocks I made. Blocks against me are never exported.
    'user_blocks', coalesce((select jsonb_agg(jsonb_build_object(
                         'blocked_id', b.blocked_id, 'created_at', b.created_at) order by b.created_at, b.blocked_id)
                  from public.user_blocks b where b.blocker_id = v_uid), '[]'::jsonb),
    'squad_cheer_counts', jsonb_build_object(
                         'sent', (select count(*) from public.squad_cheers c where c.from_user = v_uid),
                         'received', (select count(*) from public.squad_cheers c where c.to_user = v_uid)),
    -- Push queue rows that are about the caller or addressed to the caller (kept at most 7 days; squad rows are
    -- deleted when delivered): type, direction and timing only.
    'notifications', coalesce((select jsonb_agg(jsonb_build_object(
                         'type', o.type,
                         'direction', case when o.recipient_id = v_uid then 'received' else 'about_me' end,
                         'created_at', o.created_at, 'sent_at', o.sent_at)
                         order by o.id)
                  from public.notification_outbox o
                 where o.recipient_id = v_uid or o.subject_id = v_uid or o.module_owner_id = v_uid), '[]'::jsonb)
  );
end $$;

comment on function public.export_my_data() is
  'PR-4 / T2 "Export my data": one JSON object with every row the server holds about auth.uid(). Excludes the APNs '
  'token, invite-code hashes (partner and squad), blocks against the caller and all auth secrets; answered requests '
  'carry only the caller''s own answer. Caller only.';

-- ============================================================================================================
-- Comments, grants, schedules
-- ============================================================================================================
comment on function public.squad_overview() is
  '11 Squads §7 reader (SQ-5): state, role, member_count, streak_weeks, best_streak_weeks, members[] (user_id, '
  'display_name, role, is_me, checked_in, mood, overall_current, needs_encouragement). Non-members: UG_NOT_FOUND.';
comment on function public.squad_join(text) is
  'SQ-3: join by the SHA-256 (hex) of the normalised invite code. accept_invite''s guards and failure budget; one '
  'generic invalid_code for unknown, expired, used, full, removed (< 30 days) and blocked.';
comment on function ungoon_private.squad_queue_digest() is
  '11 Squads §7 daily digest queue: cheers, first Rough answers, completed weeks → outbox. Service only.';
comment on function ungoon_private.prune_squads() is '11 Squads §5 retention (daily, pg_cron ungoon-squads-retention).';

revoke all on function
  public.squad_create(), public.squad_invite_create(), public.squad_join(text), public.squad_leave(),
  public.squad_remove_member(uuid), public.squad_checkin(date, public.squad_week_mood),
  public.squad_set_sharing(boolean, boolean), public.squad_cheer(uuid), public.user_block(uuid),
  public.user_unblock(uuid), public.publish_squad_stats(integer, integer, date), public.squad_overview(),
  public.lookup_invite(text), public.finish_notifications(bigint[], bigint[]), public.export_my_data()
  from public, anon, authenticated;
grant execute on function
  public.squad_create(), public.squad_invite_create(), public.squad_join(text), public.squad_leave(),
  public.squad_remove_member(uuid), public.squad_checkin(date, public.squad_week_mood),
  public.squad_set_sharing(boolean, boolean), public.squad_cheer(uuid), public.user_block(uuid),
  public.user_unblock(uuid), public.publish_squad_stats(integer, integer, date), public.squad_overview(),
  public.lookup_invite(text), public.export_my_data()
  to authenticated, service_role;
grant execute on function public.finish_notifications(bigint[], bigint[]) to service_role;

revoke all on function
  ungoon_private.squad_today(), ungoon_private.squad_monday(date), ungoon_private.squad_week_of(timestamptz),
  ungoon_private.squad_blocked(uuid, uuid), ungoon_private.squad_code_taken(text), ungoon_private.squad_new_code(),
  ungoon_private.squad_enqueue(public.notification_type, uuid, uuid, smallint, boolean),
  ungoon_private.squad_sync_state(uuid), ungoon_private.squad_eval_week(uuid, date),
  ungoon_private.squad_eval_open_weeks(uuid), ungoon_private.tg_squad_member_deleted(),
  ungoon_private.squad_queue_digest(), ungoon_private.run_squad_digest(), ungoon_private.prune_squads()
  from public, anon, authenticated;
grant execute on function ungoon_private.squad_queue_digest(), ungoon_private.prune_squads() to service_role;

-- Daily digest (18:00 Europe/Zurich, see run_squad_digest) and retention (03:17 UTC, like partner notices).
select cron.schedule('ungoon-squad-digest', '0 16,17 * * *', $$select ungoon_private.run_squad_digest()$$);
select cron.schedule('ungoon-squads-retention', '17 3 * * *', $$select ungoon_private.prune_squads()$$);
