-- Owner decision 2026-12-04 (PRD PA-5): unpairing is always allowed and immediate for either side at every level,
-- with a plain confirm. It is no longer a weakening (no LV-11 gate), so the weaken_change value
-- 'unpair_with_lockdown' is retired. Postgres cannot drop an enum value cheaply, so the value stays in the type and
-- every column that carries a weaken_change rejects it from here on. Earlier migrations are deployed and are
-- not edited; the stale comments they left are corrected below with `comment on`.

-- tamper_events: weakening kinds now always carry a module (the former "no module" branch existed only for
-- unpair_with_lockdown).
alter table public.tamper_events drop constraint tamper_events_weakening_shape;
alter table public.tamper_events add constraint tamper_events_weakening_shape check (
  case when kind in ('module_weakened', 'weakening_started', 'weakening_cancelled')
    then weaken_change is not null
         and module_kind is not null and module_slot is not null
         and (module_kind = 'custom' and module_slot between 1 and 3 or module_kind <> 'custom' and module_slot = 0)
         and (case when weaken_change = 'lower_level' then level_from is not null and level_to is not null and level_to < level_from
                   else level_from is null and level_to is null end)
    else module_kind is null and module_slot is null and weaken_change is null and level_from is null and level_to is null
  end);

-- unlock_requests: the kind shape no longer special-cases the retired value (the constraint below covers it).
alter table public.unlock_requests drop constraint unlock_requests_kind_shape;
alter table public.unlock_requests add constraint unlock_requests_kind_shape check (
  case request_kind
    when 'unlock' then requested_minutes is not null and weaken_change is null and level_to is null
    else requested_minutes is null and granted_minutes is null and weaken_change is not null
         and ((weaken_change = 'lower_level') = (level_to is not null))
         and (level_to is null or level_to < level)
  end);

-- The retired value is rejected wherever a weaken_change is stored.
alter table public.tamper_events add constraint tamper_events_weaken_change_not_retired
  check (weaken_change is distinct from 'unpair_with_lockdown');
alter table public.unlock_requests add constraint unlock_requests_weaken_change_not_retired
  check (weaken_change is distinct from 'unpair_with_lockdown');
alter table public.notification_outbox add constraint notification_outbox_weaken_change_not_retired
  check (weaken_change is distinct from 'unpair_with_lockdown');

comment on type public.weaken_change is
  'LV-10 / LV-11 / TA-4: the KIND of a weakening (UngoonCore WeakeningReason in snake_case), never its target (D7). '
  'unpair_with_lockdown is retired (2026-12-04, PA-5: unpairing is not a weakening); the value stays in the type '
  'only because Postgres cannot drop an enum value, and CHECK constraints reject it in every column.';

comment on function public.end_partnership(uuid) is
  'PA-5: either side ends an active pairing (or the requester withdraws a pending invite), always and at once, at '
  'every level (owner decision 2026-12-04: no LV-11 gate, not a weakening). Pending unlock and weakening requests '
  'of that pairing are cancelled, the former partner loses access at once (RLS + partner read functions), and the '
  'other side gets a tamper-style partner_unpaired push (name and time only) queued in the same transaction.';

comment on function public.create_weakening_request(public.module_kind, smallint, public.protection_level, public.weaken_change, public.protection_level, public.unlock_reason_code) is
  'LV-11 "Ask partner": the KIND of weakening (never its target); level_to only for lower_level. '
  'unpair_with_lockdown is retired (PA-5) and rejected with UG_INVALID_CHANGE.';

comment on function public.report_tamper_event(public.tamper_kind, timestamptz, public.module_kind, smallint, public.weaken_change, public.protection_level, public.protection_level, timestamptz, smallint) is
  'TA-1 / TA-4 / TA-5: device-reported tamper event. Weakening kinds always carry the module and a weaken_change; '
  'unpairing is never reported here (PA-5).';
