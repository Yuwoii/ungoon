// POST /functions/v1/heartbeat — TA-2 check-in (one row per device, overwritten). Also ends silence episodes
// (TA-3 "back online"), revocation episodes (TA-7 "protection back on") and detects revocation (TA-1 backstop).
// Step 7: web_blocker_state 'off' opens a web_blocker_off episode (partner told), 'on' ends it (protection_restored);
// 'fault' / 'not_set_up' / absent never alert (note 09 §7.2).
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
  notifications: Array<{ type: "back_online" | "protection_restored" | "auth_revoked" | "web_blocker_off"; event_id: string }>;
}

export async function handle(req: Request, deps: Deps): Promise<Response> {
  try {
    const auth = requireBearer(req);
    const hb = parseHeartbeat(await readJsonObject(req));
    const { data, error } = await deps.userRpc<HeartbeatResult>(auth, "record_heartbeat", {
      p_device_id: hb.device_id,
      p_sent_at: hb.sent_at,
      p_auth_status: hb.auth_status,
      p_shields_expected_count: hb.shields_expected_count,
      p_shields_applied_count: hb.shields_applied_count,
      p_enabled_nudge_count: hb.enabled_nudge_count,
      p_enabled_commit_count: hb.enabled_commit_count,
      p_enabled_lockdown_count: hb.enabled_lockdown_count,
      p_app_version: hb.app_version,
      p_web_blocker_state: hb.web_blocker_state,
    });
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
