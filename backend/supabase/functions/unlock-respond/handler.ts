// POST /functions/v1/unlock-respond — UR-2 / LV-11: the ACTIVE partner approves (unlocks optionally for other
// minutes; weakenings without minutes) or denies.
// Authorisation and the "response fields only" rule live in public.respond_unlock_request.
import type { Deps } from "../_shared/deps.ts";
import { fromDbError } from "../_shared/errors.ts";
import { errorResponse, json, readJsonObject, requireBearer } from "../_shared/http.ts";
import { drainOutbox } from "../_shared/outbox.ts";
import { parseUnlockRespond } from "../_shared/validate.ts";
import { publicRequest, type UnlockRequestRow } from "../unlock-request/handler.ts";

export async function handle(req: Request, deps: Deps): Promise<Response> {
  try {
    const auth = requireBearer(req);
    const input = parseUnlockRespond(await readJsonObject(req));
    const { data, error } = await deps.userRpc<UnlockRequestRow>(auth, "respond_unlock_request", {
      p_request_id: input.request_id,
      p_approve: input.approve,
      p_granted_minutes: input.granted_minutes,
    });
    if (error || !data) throw fromDbError(error ?? { message: "" });
    // The database queued the requester's push (name = this partner, discreet flag = the requester's).
    const delivery = await drainOutbox(deps, data.partner_id);
    deps.log.info("unlock.answered", { result: data.status });
    return json(200, { request: publicRequest(data), push: { targets: delivery.targets, sent: delivery.sent } });
  } catch (e) {
    deps.log.warn("unlock.respond_failed", { code: e instanceof Error ? e.message : "internal" });
    return errorResponse(e);
  }
}
