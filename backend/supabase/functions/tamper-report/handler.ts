// POST /functions/v1/tamper-report — device-detected tamper events: TA-1 authorisation revoked, TA-4 module
// weakened (any weaken_change), LV-11 24 h weakening started / cancelled, TA-5 self-check mismatch (count only,
// never pushed), and (note 09 §8) web_blocker_off: the Safari content blocker was switched off in Settings (time
// only). The database queues the partner push in the same transaction (TA-6); this function drains it at
// once and tamper-watchdog retries anything that failed.
import type { Deps } from "../_shared/deps.ts";
import { fromDbError } from "../_shared/errors.ts";
import { errorResponse, json, readJsonObject, requireBearer } from "../_shared/http.ts";
import { drainOutbox } from "../_shared/outbox.ts";
import { parseTamperReport } from "../_shared/validate.ts";

interface ReportResult {
  ok: boolean;
  user_id: string;
  event_id: string;
  notify: boolean;
}

export async function handle(req: Request, deps: Deps): Promise<Response> {
  try {
    const auth = requireBearer(req);
    const ev = parseTamperReport(await readJsonObject(req));
    const { data, error } = await deps.userRpc<ReportResult>(auth, "report_tamper_event", {
      p_kind: ev.kind,
      p_detected_at: ev.detected_at,
      p_module_kind: ev.module_kind,
      p_module_slot: ev.module_slot,
      p_weaken_change: ev.weaken_change,
      p_level_from: ev.level_from,
      p_level_to: ev.level_to,
      p_effective_at: ev.effective_at,
      p_mismatch_count: ev.mismatch_count,
    });
    if (error || !data) throw fromDbError(error ?? { message: "" });
    const d = data.notify ? await drainOutbox(deps, data.user_id) : null;
    deps.log.info("tamper.reported", { kind: ev.kind, notify: data.notify });
    return json(201, { ok: true, event_id: data.event_id, partner_notified: data.notify, pushed: d?.sent ?? 0 });
  } catch (e) {
    deps.log.warn("tamper.report_failed", { code: e instanceof Error ? e.message : "internal" });
    return errorResponse(e);
  }
}
