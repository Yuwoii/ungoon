// POST /functions/v1/heartbeat — TA-2 check-in (one row per device, overwritten). Also ends silence episodes
// (TA-3 "back online"), revocation episodes (TA-7 "protection back on") and detects revocation (TA-1 backstop).
// Note 09 §8 (build 5): the optional `web_blocker_state` (Safari content blocker: not_set_up / on / off / fault) lets
// the database open a web_blocker_off episode on `off`, resolve it on `on` and close it silently on `not_set_up`
// (unless another device of the user is still `off`). A state only, never a list or site.
// The database queues the partner pushes (notification_outbox) in the same transaction; this function only drains
// them at once — a direct /rest/v1/rpc/record_heartbeat call is delivered by tamper-watchdog instead.
import type { Deps } from "../_shared/deps.ts";
import { fromDbError } from "../_shared/errors.ts";
import { errorResponse, json, readJsonObject, requireBearer } from "../_shared/http.ts";
import { drainOutbox } from "../_shared/outbox.ts";
import { parseHeartbeat } from "../_shared/validate.ts";

interface HeartbeatResult {
  ok: boolean;
  user_id: string;
  notifications: Array<{
    type: "back_online" | "protection_restored" | "auth_revoked" | "web_blocker_off";
    event_id: string;
  }>;
}

export async function handle(req: Request, deps: Deps): Promise<Response> {
  try {
    const auth = requireBearer(req);
    const hb = parseHeartbeat(await readJsonObject(req));
    const args: Record<string, unknown> = {
      p_device_id: hb.device_id,
      p_sent_at: hb.sent_at,
      p_auth_status: hb.auth_status,
      p_shields_expected_count: hb.shields_expected_count,
      p_shields_applied_count: hb.shields_applied_count,
      p_enabled_nudge_count: hb.enabled_nudge_count,
      p_enabled_commit_count: hb.enabled_commit_count,
      p_enabled_lockdown_count: hb.enabled_lockdown_count,
      p_app_version: hb.app_version,
    };
    // Sent only when the app sent it (the SQL argument defaults to null), so a check-in from an app version before
    // build 5 makes exactly the call it made before migration 20261209000200.
    if (hb.web_blocker_state !== null) args.p_web_blocker_state = hb.web_blocker_state;
    // B3: sent by Android only; the SQL argument left out means iPhone.
    if (hb.platform !== null) args.p_platform = hb.platform;
    const { data, error } = await deps.userRpc<HeartbeatResult>(auth, "record_heartbeat", args);
    if (error || !data) throw fromDbError(error ?? { message: "" });
    const notes = data.notifications ?? [];
    if (notes.length) await drainOutbox(deps, data.user_id);
    deps.log.info("heartbeat.recorded", { notifications: notes.length });
    return json(200, { ok: true, notifications: notes.map((n) => n.type) });
  } catch (e) {
    deps.log.warn("heartbeat.failed", { code: e instanceof Error ? e.message : "internal" });
    return errorResponse(e);
  }
}
