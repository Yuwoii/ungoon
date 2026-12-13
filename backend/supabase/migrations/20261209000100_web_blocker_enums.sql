-- Build 5 / note "09 Step 7 Safari blocker" §7 + §8 (owner rules 2026-12-07, decided 2026-12-08): the big website
-- list runs in a Safari content blocker. The backend learns ONE thing about it: its state, as an enum.
--
-- Privacy (brief D7 / PRD PR-1): states only. Never a site, a domain, a list, a list name or a category; nothing in
-- this file or the next one can carry one (enum values, no text, no json).
--
-- THIS FILE ONLY ADDS ENUM VALUES AND THE NEW ENUM TYPE. Postgres does not allow a value added with
-- ALTER TYPE … ADD VALUE to be used in the transaction that added it, and the CLI applies one migration file as one
-- unit. Everything that USES the new values (index predicate, CHECK, column, functions) is in
-- 20261209000200_web_blocker_state.sql. Do not merge the two files.
--
-- Name clash avoided on purpose: weaken_change already has 'web_filter_off' (a module's web filter turned off IN
-- THE APP, a weakening). The values below are a different thing (Safari's own "Allow Extension" switch), hence
-- web_blocker_*.

-- TA-1-style tamper kind: the Safari content blocker was switched off in Settings while Ungoon expected it on.
-- Device-reported (report_tamper_event) AND heartbeat-derived (record_heartbeat); an episode like auth_revoked.
alter type public.tamper_kind add value if not exists 'web_blocker_off';

-- Partner push for that episode. The restore reuses 'protection_restored' (no new value).
alter type public.notification_type add value if not exists 'web_blocker_off';

-- What the heartbeat carries (heartbeats.web_blocker_state, next migration):
--   not_set_up — the user never set the Safari list up (nothing to alert)
--   on         — set up and Safari reports the extension enabled
--   off        — set up, Ungoon did not switch it off, Safari reports the extension disabled → partner alert
--   fault      — rules not loading or the state call failed → the user is told, the partner is NOT (owner rule)
create type public.web_blocker_state as enum ('not_set_up', 'on', 'off', 'fault');

comment on type public.web_blocker_state is
  'Note 09 §7/§8: state of the Safari content blocker as the device reports it in the heartbeat. A state only, never '
  'a site, list or category (D7). off = switched off in Settings (partner alert); fault = not working (user only).';
