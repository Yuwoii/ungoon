// POST /functions/v1/pairing — PA-1 create invite, PA-2 lookup (P4-Confirm, no side effects but the failure
// budget), PA-2/PA-3/PA-6 accept, PA-5 end, PA-3 partner-back request / respond / cancel (build 8). State machine in SQL (public.create_invite / lookup_invite /
// accept_invite / end_partnership), which also queue the pushes; this wrapper validates
// input and drains the queue at once.
import type { Deps } from "../_shared/deps.ts";
import { fromDbError, HttpError } from "../_shared/errors.ts";
import { errorResponse, json, readJsonObject, requireBearer } from "../_shared/http.ts";
import { drainOutbox } from "../_shared/outbox.ts";
import { parsePairing } from "../_shared/validate.ts";

const ACCEPT_ERRORS: Record<string, number> = {
  invalid_code: 404, // expired, used and unknown codes look the same (no enumeration)
  rate_limited: 429,
  unverified_account: 403, // PA-2: confirmed email / Sign in with Apple required before trying codes
  self_pairing: 409,
  inviter_has_partner: 409,
  partner_limit: 409,
};

export async function handle(req: Request, deps: Deps): Promise<Response> {
  try {
    const auth = requireBearer(req);
    const input = parsePairing(await readJsonObject(req));

    if (input.action === "create_invite") {
      const { data, error } = await deps.userRpc<Array<{ invite_code: string; expires_at: string }>>(
        auth, "create_invite", {});
      if (error || !data?.length) throw fromDbError(error ?? { message: "" });
      deps.log.info("pairing.invite_created");
      // The share sheet message (PA-1) holds only this code, the app's universal link and the display name.
      return json(201, { invite_code: data[0].invite_code, expires_at: data[0].expires_at });
    }

    if (input.action === "lookup") {
      // P4-Confirm (PA-2): the inviter's display name for a code, without accepting. Shares accept's guards and
      // failure budget in SQL (public.lookup_invite); bad codes give the same generic invalid_code.
      // Squads K1/K2 (SQ-3): the same lookup names squad codes too; `kind` tells P4 which confirm to show
      // (P4-Confirm or P4-Squad). A squad code returns status ok | in_squad and never a squad size (D3).
      const { data, error } = await deps.userRpc<{
        ok: boolean; error?: string; retry_at?: string | null; kind?: string; status?: string; display_name?: string;
        expires_at?: string;
      }>(auth, "lookup_invite", { p_code: input.code });
      if (error || !data) throw fromDbError(error ?? { message: "" });
      if (!data.ok) {
        const err = data.error ?? "invalid_code";
        const status = ACCEPT_ERRORS[err] ?? 400;
        deps.log.info("pairing.lookup_refused", { error: err });
        return err === "rate_limited" ? json(status, { error: err, retry_at: data.retry_at ?? null })
          : json(status, { error: err });
      }
      const kind = data.kind === "squad" ? "squad" : "partner";
      deps.log.info("pairing.lookup", { kind, status: data.status });
      return json(200, { kind, status: data.status, display_name: data.display_name, expires_at: data.expires_at });
    }

    if (input.action === "accept") {
      const { data, error } = await deps.userRpc<{
        ok: boolean; error?: string; partnership_id?: string; requester_id?: string; partner_id?: string; mutual?: boolean;
      }>(auth, "accept_invite", { p_code: input.code });
      if (error || !data) throw fromDbError(error ?? { message: "" });
      if (!data.ok) throw new HttpError(ACCEPT_ERRORS[data.error ?? ""] ?? 400, data.error ?? "invalid_code");
      await drainOutbox(deps, data.partner_id!); // partner_paired → inviter, queued by accept_invite
      deps.log.info("pairing.accepted", { mutual: !!data.mutual });
      return json(200, { partnership_id: data.partnership_id, mutual: !!data.mutual });
    }

    if (input.action === "request_back") {
      // PA-3 (build 8): the active partner asks the protected user to be their partner too (no code). The SQL
      // queues partner_back_requested to the other side; drain it now. 200 for an existing open request.
      const { data, error } = await deps.userRpc<{
        ok: boolean; request_id: string; created: boolean; expires_at: string; caller_id: string;
      }>(auth, "request_partner_back", { p_partnership_id: input.partnership_id });
      if (error || !data) throw fromDbError(error ?? { message: "" });
      if (data.created) await drainOutbox(deps, data.caller_id);
      deps.log.info("pairing.back_requested", { created: data.created });
      return json(data.created ? 201 : 200,
        { request_id: data.request_id, created: data.created, expires_at: data.expires_at });
    }

    if (input.action === "respond_back") {
      const { data, error } = await deps.userRpc<{
        ok: boolean; accepted: boolean; request_id: string; mutual: boolean; caller_id: string;
      }>(auth, "respond_partner_back", { p_request_id: input.request_id, p_accept: input.accept });
      if (error || !data) throw fromDbError(error ?? { message: "" });
      if (data.accepted) await drainOutbox(deps, data.caller_id); // partner_paired → the requester
      deps.log.info("pairing.back_answered", { accepted: data.accepted });
      return json(200, { request_id: data.request_id, accepted: data.accepted, mutual: data.mutual });
    }

    if (input.action === "cancel_back") {
      const { data, error } = await deps.userRpc<{ ok: boolean; request_id: string; partner_push_withdrawn: boolean }>(
        auth, "cancel_partner_back", { p_request_id: input.request_id });
      if (error || !data) throw fromDbError(error ?? { message: "" });
      deps.log.info("pairing.back_cancelled");
      return json(200, { request_id: data.request_id, partner_push_withdrawn: data.partner_push_withdrawn });
    }

    const { data, error } = await deps.userRpc<{
      ok: boolean; was_active: boolean; ended_by_role: string; counterpart_id: string | null; caller_id: string;
    }>(auth, "end_partnership", { p_partnership_id: input.partnership_id });
    if (error || !data) throw fromDbError(error ?? { message: "" });
    if (data.was_active) await drainOutbox(deps, data.caller_id); // partner_unpaired, queued by end_partnership
    deps.log.info("pairing.ended", { action: data.ended_by_role });
    return json(200, { ok: true, was_active: data.was_active });
  } catch (e) {
    deps.log.warn("pairing.failed", { code: e instanceof Error ? e.message : "internal" });
    return errorResponse(e);
  }
}
