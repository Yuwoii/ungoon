# ADR-0002: Supabase backend, local-only in Phase 0, privacy-minimal schema

- **Status:** Proposed (owner to confirm; brief D8 is ✅ Decided 2026-12-03). Phase 0 "local only" is over: the owner created the hosted project `ungoon` on 2026-12-04 (see `backend/README.md`).
- **Date:** 2026-12-03
- **Deciders:** owner (phish); drafted by the scaffolding agent
- **Context docs:** `docs/specs/00 Product Brief.md` D6, D7, D8, F6–F10, §4 (heartbeat threshold)

## Context
The partner layer (pairing, unlock requests, tamper alerts, SOS, streak sharing, later squads) needs a server with
auth, row-level access control, realtime updates, push (APNs) and a scheduled watchdog for missed heartbeats. A
lockout app must stay reachable when the homelab is down: if partners cannot approve an unlock, the user is stuck
(brief D8). The privacy position (D7) limits what the server may ever hold.

## Decision
1. **Supabase** (brief D8): Auth (Sign in with Apple + email magic link), Postgres with RLS, Realtime, Edge Functions
   (Deno) for APNs push and a cron watchdog over device heartbeats.
2. **Phase 0 is local only:** the Supabase CLI stack (`supabase start`, Docker) on the NUC; schema as migrations in
   `backend/supabase/migrations/`, pgTAP tests via `supabase test db`, Edge Function tests via `deno test`. No hosted
   project, no `link` / `db push` / `functions deploy` until the owner creates the account (settings deny them).
3. **Privacy-minimal schema (brief D7):** accounts, pairings, squads, unlock requests (module ID, requested minutes,
   state, timestamps), heartbeats (timestamp, authorisation state), levels, states, streak counts. **No** app, site,
   domain or Screen Time token identity, no browsing data, no screenshots, no per-app usage. Push payloads are
   content-free beyond request IDs and states. Enforced by the `privacy-guard` hook, `privacy-reviewer` and
   `scripts/verify.sh`.
4. RLS on every table, deny by default; a partner reads only the paired user's states and counts.
5. Contract in `api/openapi.yaml` (OpenAPI 3.1), shared by iOS and the later Android app.

## Consequences
- + Managed availability independent of the homelab; portable Postgres schema allows a later move to self-hosted
  Supabase.
- + Small, auditable data surface: a breach reveals pairings and counts, not habits.
- − Vendor dependency and a future hosting cost (free tier limits **unverified**); APNs needs the Apple account
  (Phase 1), so push is stubbed until then.
- − The local stack needs the Supabase CLI and Docker on the NUC (CLI not installed on 2026-12-03); `verify.sh` skips
  backend checks until it is.

## Alternatives considered
- **Self-host on NUC 1:** single point of failure for unlocks; rejected for production (fine for local dev).
- **Firebase:** document model makes RLS-style pairing rules and SQL tests harder; Google analytics coupling at odds
  with D7.
- **Custom server (e.g. Vapor):** more to build and operate for a solo owner.
