-- Owner decision 2026-12-04 (PRD PA-5, closes the TODO in docs/log/2026-12-04-nuc.md): when one person unpairs, the
-- OTHER person (whoever did not unpair, requester or partner role) gets a one-time in-app card on Home
-- (M1-UnpairedCard: "{name} unpaired from you on {date, time}. You no longer see their modules or alerts." + "Got it"),
-- in addition to the tamper-style partner_unpaired push.
--
-- Privacy (brief D7): the server keeps only WHO (a display-name snapshot), WHAT (the kind) and WHEN. No module, level,
-- app or site data. Readable only by the recipient (RLS + list_partner_notices), deleted 30 days after creation by
-- pg_cron job `ungoon-partner-notices-retention`. Rows are written only by public.end_partnership (migration
-- 20261204000300); clients have SELECT on their own rows and nothing else (dismiss goes through
-- public.dismiss_partner_notice).

create table public.partner_notices (
  id uuid primary key default gen_random_uuid(),
  recipient_id uuid not null references auth.users on delete cascade,
  kind text not null
    constraint partner_notices_kind_check check (kind in ('partner_unpaired')),
  -- Snapshot of the unpairing person's profiles.display_name at the time (the recipient can no longer read that
  -- profile after unpairing). Same shape rules as profiles.display_name (PR-2).
  counterpart_name text not null
    constraint partner_notices_counterpart_name_len check (char_length(btrim(counterpart_name)) between 1 and 30)
    constraint partner_notices_counterpart_name_single_line check (counterpart_name !~ '[[:cntrl:]]'),
  occurred_at timestamptz not null,
  dismissed_at timestamptz null,
  created_at timestamptz not null default now(),
  constraint partner_notices_dismissed_after check (dismissed_at is null or dismissed_at >= occurred_at)
);
create index partner_notices_recipient_open_idx on public.partner_notices (recipient_id, occurred_at desc)
  where dismissed_at is null;
create index partner_notices_created_at_idx on public.partner_notices (created_at);

comment on table public.partner_notices is
  'PA-5 (owner decision 2026-12-04): one-time Home card (M1-UnpairedCard) for the person who did NOT unpair. '
  'Who (display-name snapshot), what (kind), when only; no module, level, app or site data (D7). Recipient-only, '
  'deleted 30 days after created_at by pg_cron job ungoon-partner-notices-retention.';
comment on column public.partner_notices.counterpart_name is
  'Display-name snapshot of the person who unpaired (PR-2 rules: 1-30 chars, single line).';

-- ---------- RLS: enabled AND forced, recipient-only SELECT, no client DML ----------
alter table public.partner_notices enable row level security;
alter table public.partner_notices force row level security;
revoke all on public.partner_notices from public, anon, authenticated;
grant select on public.partner_notices to authenticated;
grant all on public.partner_notices to service_role;
create policy partner_notices_select_recipient on public.partner_notices for select to authenticated
  using (recipient_id = (select auth.uid()));

-- ---------- RPCs ----------
-- The caller's undismissed notices, newest first (Home shows the first one as M1-UnpairedCard).
create function public.list_partner_notices()
returns table (id uuid, kind text, counterpart_name text, occurred_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  return query
    select n.id, n.kind, n.counterpart_name, n.occurred_at
      from public.partner_notices n
     where n.recipient_id = v_uid and n.dismissed_at is null
     order by n.occurred_at desc, n.id;
end $$;

-- "Got it": dismiss one of the caller's own notices. Idempotent for the caller's own rows (an already dismissed
-- notice keeps its first dismissed_at); someone else's id or an unknown id raises UG_NOT_FOUND (no existence leak).
create function public.dismiss_partner_notice(p_id uuid)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_n public.partner_notices;
begin
  if v_uid is null then raise exception 'UG_AUTH_REQUIRED'; end if;
  update public.partner_notices set dismissed_at = coalesce(dismissed_at, now())
   where id = p_id and recipient_id = v_uid
  returning * into v_n;
  if v_n.id is null then raise exception 'UG_NOT_FOUND'; end if;
  return jsonb_build_object('ok', true, 'id', v_n.id, 'dismissed_at', v_n.dismissed_at);
end $$;

-- Retention: delete notices older than 30 days (dismissed or not). Called daily by pg_cron.
create function ungoon_private.prune_partner_notices() returns integer
language plpgsql security definer set search_path = '' as $$
declare
  v_n integer;
begin
  delete from public.partner_notices where created_at < now() - interval '30 days';
  get diagnostics v_n = row_count;
  return v_n;
end $$;

revoke all on function public.list_partner_notices(), public.dismiss_partner_notice(uuid),
  ungoon_private.prune_partner_notices() from public, anon, authenticated;
grant execute on function public.list_partner_notices(), public.dismiss_partner_notice(uuid)
  to authenticated, service_role;
grant execute on function ungoon_private.prune_partner_notices() to service_role;

comment on function public.list_partner_notices() is
  'PA-5 / M1-UnpairedCard: the caller''s undismissed partner notices (id, kind, counterpart_name, occurred_at), '
  'newest first.';
comment on function public.dismiss_partner_notice(uuid) is
  'PA-5 / M1-UnpairedCard "Got it": sets dismissed_at on the caller''s own notice (idempotent); any other id raises '
  'UG_NOT_FOUND.';
comment on function ungoon_private.prune_partner_notices() is
  'PA-5 retention: deletes partner_notices rows with created_at older than 30 days; run daily by pg_cron.';

-- Daily at 03:17 UTC (pg_cron is created by migration 20261203000400).
select cron.schedule('ungoon-partner-notices-retention', '17 3 * * *',
                     $$select ungoon_private.prune_partner_notices()$$);
