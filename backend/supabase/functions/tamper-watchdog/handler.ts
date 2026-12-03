// POST /functions/v1/tamper-watchdog — TA-3 silence watchdog + UR-4 request expiry + retention, then drains the
// notification outbox (every queued push not yet delivered: silence alerts, "no answer", and anything a user
// queued by calling a database function directly or whose immediate send failed). Invoked every 15 min by
// pg_cron/pg_net (migration 20261203000400). verify_jwt is off for this function; the caller must present the
// vault-held cron secret in `x-ungoon-cron-secret`, which is checked by the database (public.verify_cron_secret).
// Idempotent: watchdog_scan opens at most one silence episode per user, and outbox rows are leased
// (claim_notifications) and settled (finish_notifications), so overlapping runs never send a row twice.
import type { Deps } from "../_shared/deps.ts";
import { HttpError } from "../_shared/errors.ts";
import { errorResponse, json } from "../_shared/http.ts";
import { drainOutbox } from "../_shared/outbox.ts";

interface ScanResult {
  expired_unlocks: number;
  new_silence_events: number;
  pruned: number;
}

const BATCH = 200;
const MAX_BATCHES = 5;

export async function handle(req: Request, deps: Deps): Promise<Response> {
  try {
    if (req.method !== "POST") throw new HttpError(405, "method_not_allowed");
    const secret = req.headers.get("x-ungoon-cron-secret") ?? "";
    if (!/^[0-9a-f]{64}$/.test(secret)) throw new HttpError(401, "unauthorized");
    const ok = await deps.serviceRpc<boolean>("verify_cron_secret", { p_secret: secret });
    if (ok.error || ok.data !== true) throw new HttpError(401, "unauthorized");

    const scan = await deps.serviceRpc<ScanResult>("watchdog_scan", {});
    if (scan.error || !scan.data) throw new HttpError(500, "scan_failed");

    let notified = 0;
    let retry = 0;
    for (let i = 0; i < MAX_BATCHES; i++) {
      const d = await drainOutbox(deps, null, BATCH);
      notified += d.rows - d.retry;
      retry += d.retry;
      if (d.rows < BATCH) break;
    }
    const summary = {
      expired_unlocks: scan.data.expired_unlocks,
      new_silence_events: scan.data.new_silence_events,
      pruned: scan.data.pruned,
      notified,
      retry_later: retry,
    };
    deps.log.info("watchdog.run", summary);
    return json(200, summary);
  } catch (e) {
    deps.log.warn("watchdog.failed", { code: e instanceof Error ? e.message : "internal" });
    return errorResponse(e);
  }
}
