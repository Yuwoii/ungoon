-- Squads K1, part 1 of 2: enum values only (vault "11 Squads" §5, names frozen in the K0 spec pass 2026-12-13).
--
-- Enum-only on purpose, like 20261209000100_web_blocker_enums.sql: a value added by ALTER TYPE … ADD VALUE cannot be
-- used in the transaction that added it, and the next migration uses these values in CHECK constraints and SQL
-- functions. Each migration file runs in its own transaction.
--
-- PERMANENT: enum values can never be dropped. The five notification types are frozen in 11 Squads D8.
-- Privacy (brief D7): types and moods only; nothing here can name an app, site, domain or category.

alter type public.notification_type add value if not exists 'squad_member_joined';  -- immediate, to existing members
alter type public.notification_type add value if not exists 'squad_rough_week';     -- daily digest slot (SQ-8)
alter type public.notification_type add value if not exists 'squad_cheer';          -- daily digest slot (SQ-9)
alter type public.notification_type add value if not exists 'squad_removed';        -- immediate, to the removed person
alter type public.notification_type add value if not exists 'squad_week_complete';  -- daily digest slot (SQ-7)

-- 11 Squads D11: the Weekly check-in answer. NULL in squad_week_checkins.mood = "Just checking in", or not shared
-- (the member's "Let my squad see my weekly answer" opt-in is off, D5).
create type public.squad_week_mood as enum ('good', 'mixed', 'rough');
