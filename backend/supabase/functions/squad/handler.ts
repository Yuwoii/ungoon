// POST /functions/v1/squad — Squads (vault "11 Squads" §7, K2): create, invite, join, leave, remove, checkin,
// set_sharing, cheer, block, unblock. Each action validates its body (unknown fields rejected, PR-1), calls ONE
// definer RPC as the caller (migration 20261214000300; the state machine, caps, locks and push queueing live in
// SQL), and maps the result to HTTP.
//
// PUSH TIMING (D7 proof item 4): only `join` (squad_member_joined → existing members) and `remove` (squad_removed →
// the removed person) queue immediate pushes, so only those two drain the outbox at once. Cheers, Rough answers and
// completed weeks wait for the daily 18:00 Europe/Zurich digest (ungoon_private.run_squad_digest → tamper-watchdog
// drains). Draining after checkin or cheer would send a retried digest row at the moment the caller acts, which
// leaks a time of day, so those actions never drain.
//
// LOGS: event name + action / error enum words only. Never an invite code, its hash, an account id or a mood.
import type { Deps } from "../_shared/deps.ts";
import { fromDbError, HttpError } from "../_shared/errors.ts";
import { errorResponse, json, readJsonObject, requireBearer } from "../_shared/http.ts";
import { drainOutbox } from "../_shared/outbox.ts";
import { parseSquad, squadCodeHash } from "../_shared/validate.ts";

/** squad_join returns {ok:false, error} instead of raising, so failed attempts are recorded (SQ-3, D13). */
const JOIN_ERRORS: Record<string, number> = {
  invalid_code: 404, // D13: expired, used, unknown, full, removed < 30 days and blocked all look the same
  rate_limited: 429, // PA-2 brake shared with accept / lookup
  unverified_account: 403,
  in_squad: 409, // P4-InSquad
};

type Ok = { ok: boolean };

export async function handle(req: Request, deps: Deps): Promise<Response> {
  let action = "unknown";
  try {
    const auth = requireBearer(req);
    const input = parseSquad(await readJsonObject(req));
    action = input.action;

    switch (input.action) {
      case "create": {
        const { data, error } = await deps.userRpc<Ok & { squad_id: string }>(auth, "squad_create", {});
        if (error || !data?.ok) throw fromDbError(error ?? { message: "" });
        deps.log.info("squad.created");
        return json(201, { squad_id: data.squad_id });
      }
      case "invite": {
        // The plain code is returned once and never stored (only its SHA-256) and never logged.
        const { data, error } = await deps.userRpc<Array<{ invite_code: string; expires_at: string }>>(
          auth, "squad_invite_create", {});
        if (error || !data?.length) throw fromDbError(error ?? { message: "" });
        deps.log.info("squad.invite_created");
        return json(201, { invite_code: data[0].invite_code, expires_at: data[0].expires_at });
      }
      case "join": {
        const { data, error } = await deps.userRpc<Ok & { error?: string; squad_id?: string; caller_id?: string }>(
          auth, "squad_join", { p_hash: await squadCodeHash(input.code) });
        if (error || !data) throw fromDbError(error ?? { message: "" });
        if (!data.ok) {
          const err = data.error ?? "invalid_code";
          deps.log.info("squad.join_refused", { error: err });
          throw new HttpError(JOIN_ERRORS[err] ?? 400, JOIN_ERRORS[err] ? err : "invalid_code");
        }
        await drainOutbox(deps, data.caller_id!); // squad_member_joined → every existing member, at once
        deps.log.info("squad.joined");
        return json(200, { squad_id: data.squad_id });
      }
      case "leave": {
        const { data, error } = await deps.userRpc<Ok>(auth, "squad_leave", {});
        if (error || !data?.ok) throw fromDbError(error ?? { message: "" });
        deps.log.info("squad.left"); // silent: no push (SQ-10)
        return json(200, { ok: true });
      }
      case "remove": {
        const { data, error } = await deps.userRpc<Ok & { removed_user_id: string }>(
          auth, "squad_remove_member", { p_user: input.user_id });
        if (error || !data?.ok) throw fromDbError(error ?? { message: "" });
        // squad_removed is queued with the removed person as recipient AND subject (SQ-11), so drain theirs.
        await drainOutbox(deps, data.removed_user_id);
        deps.log.info("squad.removed");
        return json(200, { ok: true });
      }
      case "checkin": {
        const { data, error } = await deps.userRpc<Ok & { week_start: string; mood_shared: boolean }>(
          auth, "squad_checkin", { p_week_start: input.week_start, p_mood: input.mood });
        if (error || !data?.ok) throw fromDbError(error ?? { message: "" });
        deps.log.info("squad.checked_in"); // never the mood (it may be Rough)
        return json(200, { week_start: data.week_start, mood_shared: !!data.mood_shared });
      }
      case "set_sharing": {
        const { data, error } = await deps.userRpc<Ok & { share_streak: boolean; share_struggling_signal: boolean }>(
          auth, "squad_set_sharing", { p_share_streak: input.share_streak, p_signal: input.share_struggling_signal });
        if (error || !data?.ok) throw fromDbError(error ?? { message: "" });
        deps.log.info("squad.sharing_set");
        return json(200, { share_streak: data.share_streak, share_struggling_signal: data.share_struggling_signal });
      }
      case "cheer":
      case "block":
      case "unblock": {
        const fn = input.action === "cheer" ? "squad_cheer" : input.action === "block" ? "user_block" : "user_unblock";
        const { data, error } = await deps.userRpc<Ok>(auth, fn, { p_user: input.user_id });
        if (error || !data?.ok) throw fromDbError(error ?? { message: "" });
        deps.log.info("squad.member_action", { action: input.action });
        return json(200, { ok: true });
      }
    }
  } catch (e) {
    deps.log.warn("squad.failed", { action, code: e instanceof Error ? e.message : "internal" });
    return errorResponse(e);
  }
}
