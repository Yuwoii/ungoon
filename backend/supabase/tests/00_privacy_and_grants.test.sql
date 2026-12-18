-- PR-1 / brief D7: schema-level privacy guarantees + default-deny grants. Runs on the seeded local DB.
begin;
create extension if not exists pgtap with schema extensions;
select plan(20);

-- 1. No column anywhere in our schemas has a name that could carry app/site/domain/token identity,
--    browsing data, screenshots or free text. (apns_token is the APNs device token, explicitly allowed.
--    heartbeats.web_blocker_state — note 09 §8, name fixed by the spec — is allowed ONLY as that one column with
--    the enum type public.web_blocker_state (not_set_up / on / off / fault): a state, it cannot hold a web address.
--    A type of the same name in another schema does not qualify.)
create temp view d7_bad_columns as
  select (table_schema || '.' || table_name || '.' || column_name)::text collate "C" as col
    from information_schema.columns
   where table_schema in ('public', 'ungoon_private')
     and column_name !~ '^apns_(token|env)$'
     and not (table_schema = 'public' and table_name = 'heartbeats' and column_name = 'web_blocker_state'
              and data_type = 'USER-DEFINED' and udt_schema = 'public' and udt_name = 'web_blocker_state')
     and column_name ~* '(bundle|app_?name|app_?id|applica|domain|url|uri|host|site|web|brows|history|visit|screenshot|screen_?(capture|record)|categor|activity|selection|family|token|label|reason_text|note|comment|message|text|title|description|payload|metadata|json|data$|usage|minutes_by|per_app)';
select is_empty('select * from pg_temp.d7_bad_columns', 'D7: no identity-carrying column names in public / ungoon_private');

-- 2. No free-form container types (json/jsonb/bytea/hstore/arrays/xml) in tables — nothing can hide a selection.
select is_empty($$
  select table_name || '.' || column_name || ' ' || data_type
    from information_schema.columns
   where table_schema = 'public'
     and (data_type in ('json', 'jsonb', 'bytea', 'xml', 'ARRAY') or udt_name in ('hstore'))
$$, 'D7: no json/jsonb/bytea/xml/hstore/array columns');

-- 3. The only text columns are the allowlisted ones (PR-2: display_name is the only user-typed text).
select set_eq($$
  select table_name || '.' || column_name from information_schema.columns
   where table_schema = 'public' and data_type in ('text', 'character varying', 'character')
$$, array['profiles.display_name', 'device_tokens.apns_token', 'device_tokens.push_address', 'partnerships.invite_code_sha256', 'heartbeats.app_version',
         'partner_notices.counterpart_name', 'partner_notices.kind', 'squad_invites.code_sha256'],
 'PR-2: text columns are exactly the allowlist');

-- 4. Each allowlisted text column is shape-constrained by a CHECK.
select is_empty($$
  select c from unnest(array['profiles.display_name', 'device_tokens.apns_token', 'device_tokens.push_address',
                             'partnerships.invite_code_sha256', 'heartbeats.app_version',
                             'partner_notices.counterpart_name', 'partner_notices.kind',
                             'squad_invites.code_sha256']) c
   where not exists (
     select 1 from information_schema.constraint_column_usage u
       join information_schema.table_constraints t using (constraint_schema, constraint_name)
      where t.constraint_type = 'CHECK' and u.table_schema = 'public'
        and u.table_name || '.' || u.column_name = c)
$$, 'every allowlisted text column has a CHECK constraint');

-- 5. No function argument in our API schema is named like identity data either. The one reviewed exception is
--    pinned HERE, on its own (tests/50_web_blocker.test.sql repeats the pin, but this test does not rely on it):
--    the argument p_web_blocker_state of exactly public.record_heartbeat with the argument list below, and only
--    where that argument's own type is the enum public.web_blocker_state. A second function, another schema, or the
--    name on a text argument still fails. If record_heartbeat is dropped or its argument list changes, the
--    ::regprocedure cast raises and this file fails loudly: update the pin together with the migration.
--    (i = position in proargnames; proallargtypes is null = no OUT arguments, so proargtypes[i - 1] is the type of
--    that same argument; proargtypes is 0-based. coalesce(…, false): an unknown never exempts.)
create temp view d7_bad_args as
  select (p.proname || '(' || n.a || ')')::text collate "C" as arg
    from pg_proc p, unnest(coalesce(p.proargnames, '{}')) with ordinality as n(a, i)
   where p.pronamespace in ('public'::regnamespace, 'ungoon_private'::regnamespace)
     and not coalesce(
           p.oid = 'public.record_heartbeat(uuid,timestamptz,public.auth_status,smallint,smallint,smallint,smallint,smallint,text,public.web_blocker_state,public.device_platform)'::regprocedure::oid
           and n.a = 'p_web_blocker_state'
           and p.proallargtypes is null
           and p.proargtypes[n.i::int - 1] = 'public.web_blocker_state'::regtype::oid, false)
     and n.a ~* '(bundle|app_?name|domain|url|host|site|web|brows|history|screenshot|categor|selection|label|note|text$|payload|json)';
select is_empty('select * from pg_temp.d7_bad_args', 'D7: no identity-carrying function argument names');

-- 6. RLS enabled AND forced on every table in public.
select is_empty($$
  select relname from pg_class
   where relnamespace = 'public'::regnamespace and relkind in ('r', 'p')
     and not (relrowsecurity and relforcerowsecurity)
$$, 'RLS enabled + forced on every public table');

-- 7. anon has no table privilege at all.
select is_empty($$
  select table_name || ':' || privilege_type from information_schema.role_table_grants
   where grantee = 'anon' and table_schema in ('public', 'ungoon_private')
$$, 'anon has no table grants');

-- 8. anon cannot execute any of our functions.
select is_empty($$
  select p.oid::regprocedure::text from pg_proc p
   where p.pronamespace in ('public'::regnamespace, 'ungoon_private'::regnamespace)
     and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')
     and has_function_privilege('anon', p.oid, 'execute')
$$, 'anon cannot execute any Ungoon function');

-- 9. authenticated cannot write the state-machine tables directly (writes go through definer functions).
select is_empty($$
  select t || ':' || priv from unnest(array['partnerships', 'invite_attempts', 'unlock_requests', 'heartbeats',
                                            'tamper_events', 'sos_pings', 'notification_outbox', 'squads',
                                            'squad_members', 'partner_notices', 'device_tokens', 'squad_invites',
                                            'squad_week_checkins', 'squad_stats', 'squad_cheers', 'squad_removals',
                                            'user_blocks']) t,
                               unnest(array['INSERT', 'UPDATE', 'DELETE', 'TRUNCATE']) priv
   where has_table_privilege('authenticated', 'public.' || t, priv)
$$, 'authenticated has no direct DML on state-machine tables (device_tokens: RPCs only since build 6)');

-- 10. authenticated cannot read invite_attempts at all.
select ok(not has_table_privilege('authenticated', 'public.invite_attempts', 'SELECT')
          and not has_table_privilege('authenticated', 'public.notification_outbox', 'SELECT'),
          'invite_attempts and notification_outbox not readable');

-- 11. Service-only functions are not executable by authenticated.
select is_empty($$
  select f from unnest(array['public.watchdog_scan()', 'public.claim_notifications(uuid,integer)',
                             'public.finish_notifications(bigint[],bigint[])',
                             'public.verify_cron_secret(text)', 'ungoon_private.invoke_watchdog()',
                             'ungoon_private.prune_partner_notices()',
                             'ungoon_private.squad_queue_digest()', 'ungoon_private.prune_squads()',
                             'ungoon_private.run_squad_digest()',
                             'public.limit_notification_platform(bigint[],device_platform)',
                             'ungoon_private.watched_check_in(uuid,timestamptz)',
                             'ungoon_private.watch_counts(boolean,uuid,timestamptz,timestamptz)',
                             'ungoon_private.squad_enqueue(notification_type,uuid,uuid,smallint,boolean)',
                             'ungoon_private.squad_eval_week(uuid,date)', 'ungoon_private.squad_sync_state(uuid)',
                             'ungoon_private.create_request(uuid,request_kind,module_kind,smallint,protection_level,smallint,weaken_change,protection_level,unlock_reason_code)',
                             'ungoon_private.enqueue(notification_type,uuid,uuid,uuid,module_kind,weaken_change,protection_level,protection_level,smallint,uuid,uuid)',
                             'ungoon_private.alert_partners(tamper_events,notification_type,smallint)']) f
   where has_function_privilege('authenticated', f::regprocedure, 'execute')
$$, 'service-only functions are closed to authenticated');

-- 13. PR-1: EVERY column (any type) is on the documented allowlist — a new column of any type fails here.
--     The list below must equal ../../privacy-allowlist.json (scripts/check-privacy-allowlist.sh checks that).
select set_eq($$
  select table_name || '.' || column_name || ':' ||
         case when data_type = 'USER-DEFINED' then udt_name else data_type end
    from information_schema.columns where table_schema = 'public'
$$, array[
  -- privacy-allowlist:begin
  'device_tokens.apns_env:apns_environment', 'device_tokens.apns_token:text', 'device_tokens.device_id:uuid',
  'device_tokens.platform:device_platform', 'device_tokens.push_address:text',
  'device_tokens.push_address_kind:push_address_kind', 'heartbeats.auth_lost:boolean', 'heartbeats.watched:boolean',
  'heartbeats.install_role:install_role', 'heartbeats.platform:device_platform',
  'notification_outbox.only_platform:device_platform',
  'device_tokens.updated_at:timestamp with time zone', 'device_tokens.user_id:uuid', 'heartbeats.app_version:text',
  'heartbeats.auth_status:auth_status', 'heartbeats.device_id:uuid', 'heartbeats.enabled_commit_count:smallint',
  'heartbeats.enabled_lockdown_count:smallint', 'heartbeats.enabled_nudge_count:smallint',
  'heartbeats.received_at:timestamp with time zone', 'heartbeats.sent_at:timestamp with time zone',
  'heartbeats.shields_applied_count:smallint', 'heartbeats.shields_expected_count:smallint',
  'heartbeats.user_id:uuid', 'heartbeats.web_blocker_state:web_blocker_state',
  'invite_attempts.attempted_at:timestamp with time zone', 'invite_attempts.id:bigint',
  'invite_attempts.succeeded:boolean', 'invite_attempts.user_id:uuid', 'module_states.enabled:boolean',
  'module_states.level:protection_level', 'module_states.lock_until:timestamp with time zone',
  'module_states.module_kind:module_kind', 'module_states.module_slot:smallint',
  'module_states.updated_at:timestamp with time zone', 'module_states.user_id:uuid',
  'notification_outbox.attempts:smallint', 'notification_outbox.claimed_at:timestamp with time zone',
  'notification_outbox.created_at:timestamp with time zone', 'notification_outbox.event_id:uuid',
  'notification_outbox.hours_from:smallint', 'notification_outbox.hours_to:smallint',
  'notification_outbox.id:bigint', 'notification_outbox.level_from:protection_level',
  'notification_outbox.level_to:protection_level', 'notification_outbox.minutes:smallint',
  'notification_outbox.module_kind:module_kind', 'notification_outbox.module_owner_id:uuid',
  'notification_outbox.recipient_id:uuid', 'notification_outbox.request_id:uuid',
  'notification_outbox.sent_at:timestamp with time zone', 'notification_outbox.subject_id:uuid',
  'notification_outbox.type:notification_type', 'notification_outbox.weaken_change:weaken_change',
  'notification_outbox.week_count:smallint', 'partner_notices.counterpart_name:text',
  'partner_notices.created_at:timestamp with time zone', 'partner_notices.dismissed_at:timestamp with time zone',
  'partner_notices.id:uuid', 'partner_notices.kind:text', 'partner_notices.occurred_at:timestamp with time zone',
  'partner_notices.recipient_id:uuid', 'partnerships.accepted_at:timestamp with time zone',
  'partnerships.created_at:timestamp with time zone', 'partnerships.ended_at:timestamp with time zone',
  'partnerships.ended_by:uuid', 'partnerships.id:uuid', 'partnerships.invite_code_sha256:text',
  'partnerships.invite_expires_at:timestamp with time zone', 'partnerships.mutual:boolean',
  'partnerships.partner_id:uuid', 'partnerships.requester_id:uuid', 'partnerships.status:partnership_status',
  'profiles.created_at:timestamp with time zone', 'profiles.discreet_notifications:boolean',
  'profiles.display_name:text', 'profiles.heartbeat_threshold_hours:smallint', 'profiles.id:uuid',
  'profiles.partner_view:partner_view', 'profiles.threshold_prev_hours:smallint',
  'profiles.threshold_raised_at:timestamp with time zone', 'profiles.updated_at:timestamp with time zone',
  'sos_pings.created_at:timestamp with time zone', 'sos_pings.id:uuid', 'sos_pings.module_kind:module_kind',
  'sos_pings.user_id:uuid', 'squad_cheers.cheered_on:date', 'squad_cheers.from_user:uuid',
  'squad_cheers.pushed:boolean', 'squad_cheers.squad_id:uuid', 'squad_cheers.to_user:uuid',
  'squad_invites.code_sha256:text', 'squad_invites.created_by:uuid',
  'squad_invites.expires_at:timestamp with time zone', 'squad_invites.id:uuid', 'squad_invites.squad_id:uuid',
  'squad_invites.used_at:timestamp with time zone', 'squad_members.joined_at:timestamp with time zone',
  'squad_members.role:squad_role', 'squad_members.share_streak:boolean',
  'squad_members.share_struggling_signal:boolean', 'squad_members.squad_id:uuid', 'squad_members.user_id:uuid',
  'squad_removals.removed_on:date', 'squad_removals.squad_id:uuid', 'squad_removals.user_id:uuid',
  'squad_stats.as_of:date', 'squad_stats.overall_best:integer', 'squad_stats.overall_current:integer',
  'squad_stats.updated_at:timestamp with time zone', 'squad_stats.user_id:uuid',
  'squad_week_checkins.mood:squad_week_mood', 'squad_week_checkins.rough_pushed:boolean',
  'squad_week_checkins.squad_id:uuid', 'squad_week_checkins.user_id:uuid', 'squad_week_checkins.week_start:date',
  'squads.active_since:date', 'squads.best_streak_weeks:smallint', 'squads.created_at:timestamp with time zone',
  'squads.created_by:uuid', 'squads.id:uuid', 'squads.last_complete_week:date', 'squads.streak_weeks:smallint',
  'streak_counts.as_of_date:date', 'streak_counts.best_streak:integer', 'streak_counts.current_streak:integer',
  'streak_counts.module_kind:module_kind', 'streak_counts.module_slot:smallint',
  'streak_counts.updated_at:timestamp with time zone', 'streak_counts.user_id:uuid',
  'tamper_events.detected_at:timestamp with time zone', 'tamper_events.effective_at:timestamp with time zone',
  'tamper_events.hours_from:smallint', 'tamper_events.hours_to:smallint', 'tamper_events.id:uuid',
  'tamper_events.kind:tamper_kind', 'tamper_events.level_from:protection_level',
  'tamper_events.level_to:protection_level', 'tamper_events.mismatch_count:smallint',
  'tamper_events.module_kind:module_kind', 'tamper_events.module_slot:smallint',
  'tamper_events.received_at:timestamp with time zone', 'tamper_events.resolved_at:timestamp with time zone',
  'tamper_events.user_id:uuid', 'tamper_events.weaken_change:weaken_change',
  'unlock_requests.created_at:timestamp with time zone', 'unlock_requests.expires_at:timestamp with time zone',
  'unlock_requests.granted_minutes:smallint', 'unlock_requests.id:uuid', 'unlock_requests.level:protection_level',
  'unlock_requests.level_to:protection_level', 'unlock_requests.module_kind:module_kind',
  'unlock_requests.module_slot:smallint', 'unlock_requests.partner_id:uuid', 'unlock_requests.partnership_id:uuid',
  'unlock_requests.reason_code:unlock_reason_code', 'unlock_requests.request_kind:request_kind',
  'unlock_requests.requested_minutes:smallint', 'unlock_requests.requester_id:uuid',
  'unlock_requests.responded_at:timestamp with time zone', 'unlock_requests.status:unlock_status',
  'unlock_requests.weaken_change:weaken_change', 'user_blocks.blocked_id:uuid', 'user_blocks.blocker_id:uuid',
  'user_blocks.created_at:timestamp with time zone'
  -- privacy-allowlist:end
], 'PR-1: public columns + types are exactly backend/privacy-allowlist.json');

-- 14. The private schema holds functions only, no tables (nothing can hide outside the allowlist).
select is_empty($$ select table_name from information_schema.tables where table_schema = 'ungoon_private' $$,
  'ungoon_private has no tables');

-- 12. D7 is stated on the schema itself.
select matches(obj_description('public'::regnamespace, 'pg_namespace'), 'D7', 'schema comment states brief D7');

-- 15–20. B3: the two web_blocker_state exemptions are pinned to the TYPE, not to the name. Negative tests: the same
--    names on other functions / tables, or with another type, are still flagged by checks 1 and 5 (the views above
--    hold exactly those checks). Everything here is rolled back with the file.
create function public.zz_d7_probe_text(p_web_blocker_state text) returns int language sql as 'select 1';
create function public.zz_d7_probe_enum(p_web_blocker_state public.web_blocker_state) returns int language sql as 'select 1';
create function ungoon_private.zz_d7_probe_private(p_web_blocker_state public.web_blocker_state) returns int language sql as 'select 1';
select set_eq('select * from pg_temp.d7_bad_args',
  array['zz_d7_probe_text(p_web_blocker_state)', 'zz_d7_probe_enum(p_web_blocker_state)', 'zz_d7_probe_private(p_web_blocker_state)'],
  'B3: p_web_blocker_state is exempt on record_heartbeat only (text, other function, other schema all flagged)');
drop function public.zz_d7_probe_text(text);
drop function public.zz_d7_probe_enum(public.web_blocker_state);
drop function ungoon_private.zz_d7_probe_private(public.web_blocker_state);
select is_empty('select * from pg_temp.d7_bad_args', 'B3: the probes are gone again');

create table public.zz_d7_text (web_blocker_state text);
create table public.zz_d7_enum (web_blocker_state public.web_blocker_state);
select set_eq('select * from pg_temp.d7_bad_columns',
  array['public.zz_d7_text.web_blocker_state', 'public.zz_d7_enum.web_blocker_state'],
  'B3: the column web_blocker_state is exempt on heartbeats only (text or another table flagged)');
drop table public.zz_d7_text, public.zz_d7_enum;
-- The real column, but as text: flagged (type-pinned, not name-only). Altered in place and back; rolled back anyway.
alter table public.heartbeats alter column web_blocker_state type text using web_blocker_state::text;
select set_eq('select * from pg_temp.d7_bad_columns', array['public.heartbeats.web_blocker_state'],
  'B3: heartbeats.web_blocker_state as text is flagged');
alter table public.heartbeats alter column web_blocker_state type public.web_blocker_state using web_blocker_state::public.web_blocker_state;
select is_empty('select * from pg_temp.d7_bad_columns', 'B3: the real column (enum) is exempt again');
-- A type of the same name in another schema does not qualify.
create type ungoon_private.web_blocker_state as enum ('x');
alter table public.heartbeats alter column web_blocker_state type ungoon_private.web_blocker_state using null;
select set_eq('select * from pg_temp.d7_bad_columns', array['public.heartbeats.web_blocker_state'],
  'B3: an enum of the same name in another schema is flagged');

select * from finish();
rollback;
