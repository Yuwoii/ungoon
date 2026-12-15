// POST /functions/v1/unlock-request — UR-1, UR-4 (limits enforced in SQL), UR-2 push; also LV-11 "Ask partner"
// weakening requests (request_kind "weakening"). The database queues the partner push; this drains it at once.
import type { Deps } from "../_shared/deps.ts";
import { fromDbError } from "../_shared/errors.ts";
import { errorResponse, json, readJsonObject, requireBearer } from "../_shared/http.ts";
import { drainOutbox } from "../_shared/outbox.ts";
import { parseUnlockRequest } from "../_shared/validate.ts";

export interface UnlockRequestRow {
  id: string;
  requester_id: string;
  partner_id: string;
  partnership_id: string;
  // PA-8: respond_unlock_request returns null for the module fields while the requester does not share kinds.
  module_kind: "social" | "gaming" | "gambling" | "porn" | "custom" | null;
  module_slot: number | null;
  request_kind: "unlock" | "weakening";
  level: "nudge" | "commit" | "lockdown" | null;
  requested_minutes: number | null;
  weaken_change: string | null;
  level_to: "nudge" | "commit" | "lockdown" | null;
  reason_code: "work" | "talking" | "other" | null;
  status: "pending" | "approved" | "denied" | "expired" | "cancelled";
  granted_minutes: number | null;
  created_at: string;
  expires_at: string;
  responded_at: string | null;
}

/** The public shape of an unlock request (api/openapi.yaml UnlockRequest). */
export function publicRequest(r: UnlockRequestRow) {
  return {
    id: r.id, requester_id: r.requester_id, partner_id: r.partner_id, request_kind: r.request_kind,
    module_kind: r.module_kind, module_slot: r.module_slot, level: r.level, requested_minutes: r.requested_minutes,
    weaken_change: r.weaken_change, level_to: r.level_to, reason_code: r.reason_code,
    status: r.status, granted_minutes: r.granted_minutes, created_at: r.created_at, expires_at: r.expires_at,
    responded_at: r.responded_at,
  };
}

export async function handle(req: Request, deps: Deps): Promise<Response> {
  try {
    const auth = requireBearer(req);
    const input = parseUnlockRequest(await readJsonObject(req));
    const { data, error } = input.request_kind === "unlock"
      ? await deps.userRpc<UnlockRequestRow>(auth, "create_unlock_request", {
        p_module_kind: input.module_kind,
        p_module_slot: input.module_slot,
        p_level: input.level,
        p_requested_minutes: input.requested_minutes,
        p_reason_code: input.reason_code,
      })
      : await deps.userRpc<UnlockRequestRow>(auth, "create_weakening_request", {
        p_module_kind: input.module_kind,
        p_module_slot: input.module_slot,
        p_level: input.level,
        p_weaken_change: input.weaken_change,
        p_level_to: input.level_to,
        p_reason_code: input.reason_code,
      });
    if (error || !data) throw fromDbError(error ?? { message: "" });
    const delivery = await drainOutbox(deps, data.requester_id);
    // No module kind in logs (03 §6.4): it is a sensitive vice category.
    deps.log.info("unlock.requested", { type: data.request_kind });
    return json(201, { request: publicRequest(data), push: { targets: delivery.targets, sent: delivery.sent } });
  } catch (e) {
    deps.log.warn("unlock.request_failed", { code: e instanceof Error ? e.message : "internal" });
    return errorResponse(e);
  }
}
