-- Squads: squad_overview() gains two top-level fields (K1-WeekComplete, K6-ConfirmLeaveOwner). No new table or column.
--
-- last_complete_week: the Monday of the last week the squad completed (SQ-7), so the app follows the server's rule and
-- a member who joined this week (exempt) does not delay the card. A day, never a time. Null unless all of these hold:
--   * the squad is Active (Forming shows no squad stats, SQ-4);
--   * it is this week or last week (older = the streak shows 0 anyway);
--   * it is at or after active_since: squad_sync_state moves the stored value to the previous Monday when a frozen
--     streak resumes, and that week was not completed by anyone;
--   * it is at or after the week the caller joined (SQ-5: nothing from before my join week).
--
-- next_owner_id: who becomes the owner when the owner leaves (SQ-10). Only for the owner, null for everyone else and
-- for an owner who is alone. Same order as tg_squad_member_deleted (joined_at, user_id); the join time itself is not
-- returned, only which member is first. Keep the two ORDER BY lists identical.

create or replace function public.squad_overview()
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
  v_next uuid;
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  select * into v_me from public.squad_members where user_id = v_uid;
  if v_me.squad_id is null then raise exception 'UG_NOT_FOUND'; end if;
  select * into v_s from public.squads where id = v_me.squad_id;
  select count(*) into v_n from public.squad_members where squad_id = v_me.squad_id;
  v_active := v_n >= 3;
  v_answered := exists (select 1 from public.squad_week_checkins c
                         where c.user_id = v_uid and c.squad_id = v_me.squad_id and c.week_start = v_cw);
  if v_me.role = 'owner' then
    select m.user_id into v_next from public.squad_members m
     where m.squad_id = v_me.squad_id and m.user_id <> v_uid
     order by m.joined_at, m.user_id limit 1;
  end if;
  return jsonb_build_object(
    'state', case when v_active then 'active' else 'forming' end,
    'role', v_me.role,
    'member_count', v_n,
    'streak_weeks', case when not v_active then null
                         when v_s.last_complete_week >= v_cw - 7 then v_s.streak_weeks else 0 end,
    'best_streak_weeks', case when v_active then v_s.best_streak_weeks end,
    'last_complete_week', case when v_active
                                and v_s.last_complete_week >= v_cw - 7
                                and v_s.last_complete_week >= v_s.active_since
                                and v_s.last_complete_week >= ungoon_private.squad_week_of(v_me.joined_at)
                               then v_s.last_complete_week end,
    'next_owner_id', v_next,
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

comment on function public.squad_overview() is
  'K1 reader. Returns display name, role, checked_in (this week), mood (reveal rule: only after I answered this week, '
  'and only when that member shares it), overall_current (shared, at most 7 days old), needs_encouragement (opt-in + '
  'rough this week, shown only after I answered), squad streaks, last_complete_week (this or last week only, never from '
  'before I joined) and, for the owner only, next_owner_id. Never: module kind, level, lock, protection state, '
  'heartbeat, unlocks, tamper, SOS, a time of day, or anything from before my join week.';

-- create or replace keeps the grants; stated again so this file stands on its own.
revoke execute on function public.squad_overview() from public, anon, authenticated;
grant execute on function public.squad_overview() to authenticated, service_role;
