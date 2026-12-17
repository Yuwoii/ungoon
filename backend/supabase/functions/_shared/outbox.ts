// Drain the durable notification outbox (public.notification_outbox, migration 000300).
//
// The database queues every push in the same transaction as the state change, so a direct /rest/v1/rpc call that
// skips the Edge Function still notifies. Edge Functions drain their own caller's rows right away (low latency);
// tamper-watchdog drains everything left every 15 min. claim_notifications takes a 5-minute lease with
// FOR UPDATE SKIP LOCKED, so concurrent drainers never send the same row twice; finish_notifications marks rows
// delivered (or, after a transient APNs / FCM failure, releases them for the next drain).
import type { Deps } from "./deps.ts";
import { notify, type OutboxRow, outboxMessage, type Platform, settled } from "./push.ts";

export interface DrainSummary {
  rows: number;
  targets: number;
  sent: number;
  retry: number;
}

/**
 * Send claimed outbox rows. `subject` = only rows whose subject is this user (the Edge Function's caller); null =
 * every claimable row (watchdog). Never throws: the rows stay queued and the watchdog retries.
 */
export async function drainOutbox(deps: Deps, subject: string | null, limit = 200): Promise<DrainSummary> {
  const out: DrainSummary = { rows: 0, targets: 0, sent: 0, retry: 0 };
  try {
    const claim = await deps.serviceRpc<OutboxRow[]>("claim_notifications", { p_subject: subject, p_limit: limit });
    if (claim.error || !Array.isArray(claim.data)) {
      deps.log.warn("outbox.claim_failed");
      return out;
    }
    const done: number[] = [];
    const retry: number[] = [];
    const only: Record<Platform, number[]> = { ios: [], android: [] };
    for (const row of claim.data) {
      out.rows++;
      const msg = outboxMessage(row);
      if (!msg) {
        done.push(row.id); // malformed → settle, never loop on it
        continue;
      }
      const s = await notify(deps, [row.recipient_id], msg, row.subject_id, row.module_owner_id, row.only_platform ?? null);
      out.targets += s.targets;
      out.sent += s.sent;
      if (settled(s)) done.push(row.id);
      else {
        retry.push(row.id);
        if (s.retryOnly) only[s.retryOnly].push(row.id);
      }
    }
    out.retry = retry.length;
    // Before the rows are released: the phone that already got the message must not ring again on the retry.
    for (const platform of ["ios", "android"] as const) {
      if (!only[platform].length) continue;
      const lim = await deps.serviceRpc("limit_notification_platform", { p_ids: only[platform], p_platform: platform });
      if (lim.error) deps.log.warn("outbox.limit_failed");
    }
    if (done.length || retry.length) {
      const fin = await deps.serviceRpc("finish_notifications", { p_sent: done, p_retry: retry });
      if (fin.error) deps.log.warn("outbox.finish_failed");
    }
  } catch {
    deps.log.warn("outbox.drain_failed");
  }
  return out;
}
