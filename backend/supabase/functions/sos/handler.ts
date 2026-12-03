// POST /functions/v1/sos — SO-4 one-tap "I'm having a hard moment" ping to the active partner. Body: nothing, or
// an opt-in module kind. 1 per 10 min (public.send_sos). The database queues the push; this drains it at once
// (SO-4: within 10 s p95).
import type { Deps } from "../_shared/deps.ts";
import { fromDbError } from "../_shared/errors.ts";
import { errorResponse, json, readJsonObject, requireBearer } from "../_shared/http.ts";
import { drainOutbox } from "../_shared/outbox.ts";
import { parseSos } from "../_shared/validate.ts";

export async function handle(req: Request, deps: Deps): Promise<Response> {
  try {
    const auth = requireBearer(req);
    const input = parseSos(await readJsonObject(req));
    const { data, error } = await deps.userRpc<{ ok: boolean; user_id: string; sos_id: string; partners: number }>(
      auth, "send_sos", { p_module_kind: input.module_kind });
    if (error || !data) throw fromDbError(error ?? { message: "" });
    const d = await drainOutbox(deps, data.user_id);
    deps.log.info("sos.sent", { partners: data.partners, sent: d.sent });
    return json(201, { ok: true, sos_id: data.sos_id, push: { targets: d.targets, sent: d.sent } });
  } catch (e) {
    deps.log.warn("sos.failed", { code: e instanceof Error ? e.message : "internal" });
    return errorResponse(e);
  }
}
