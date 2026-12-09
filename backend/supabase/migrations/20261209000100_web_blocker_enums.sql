-- Build 5 / Step 7 Safari content blocker (note 09 §7, §8; brief D7): enum values ONLY.
-- Postgres cannot use a value added by ALTER TYPE … ADD VALUE in the same transaction (index predicates, CHECKs,
-- casts), so the values live in this file and everything that uses them is in 20261209000200_web_blocker_state.sql.
-- Privacy (D7): a state of Ungoon's own Safari extension, never a site, list, domain or category.
-- Never edit earlier migrations; this file only layers on top of them.

-- Safari's main "Allow Extension" switch turned off (device-reported via report_tamper_event AND heartbeat-derived).
-- Different from weaken_change 'web_filter_off' (a module's web filter turned off IN the app, a weakening).
alter type public.tamper_kind add value if not exists 'web_blocker_off';
alter type public.notification_type add value if not exists 'web_blocker_off';

-- The heartbeat's web blocker state; the values match UngoonCore SafariBlockerState / WireWebBlockerState (note 09 §7.2):
--   not_set_up = never set up (partner not told) · on · off = switched off in Settings (partner told) ·
--   fault = rules not loading / state call failed (user only, partner not told).
create type public.web_blocker_state as enum ('not_set_up', 'on', 'off', 'fault');
comment on type public.web_blocker_state is
  'Step 7 (note 09 §7/§8): state of Ungoon''s Safari content blocker as the device classifier reports it. A state '
  'only: never a site, domain, list or category (D7).';
