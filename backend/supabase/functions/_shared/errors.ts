// Error mapping for Ungoon Edge Functions. Database functions raise `UG_<CODE>` (migration 000300); this maps
// them to HTTP. Unknown database errors become a generic 500 — their text is never echoed (it could contain
// row data) and never logged verbatim.

export class HttpError extends Error {
  constructor(readonly status: number, readonly code: string, readonly field?: string) {
    super(code);
  }
}

const DB_CODES: Record<string, [number, string]> = {
  UG_AUTH_REQUIRED: [401, "auth_required"],
  UG_PROFILE_REQUIRED: [409, "profile_required"],
  UG_ALREADY_HAS_PARTNER: [409, "already_has_partner"], // PA-6
  UG_ALREADY_MUTUAL: [409, "already_mutual"], // PA-3 partner-back (build 8)
  UG_PARTNER_LIMIT: [409, "partner_limit"], // PA-6 partner-back (build 8)
  UG_NOT_FOUND: [404, "not_found"],
  UG_NO_PARTNER: [409, "no_partner"], // UR-1
  UG_TOO_SOON: [429, "too_soon"], // UR-4
  UG_DAILY_LIMIT: [429, "daily_limit"], // UR-4
  UG_RATE_LIMITED: [429, "rate_limited"],
  UG_INVALID_MINUTES: [400, "invalid_minutes"],
  UG_INVALID_MODULE: [400, "invalid_module"],
  UG_INVALID_DECISION: [400, "invalid_decision"],
  UG_INVALID_INPUT: [400, "invalid_input"],
  UG_INVALID_EVENT: [400, "invalid_event"],
  UG_FORBIDDEN_KIND: [400, "forbidden_kind"],
  UG_BAD_TIMESTAMP: [400, "bad_timestamp"], // SC-6
  UG_NOT_PENDING: [409, "not_pending"], // UR-2
  UG_EXPIRED: [410, "expired"], // UR-4
  UG_INVALID_CHANGE: [400, "invalid_change"], // LV-11
  UG_INVALID_LEVEL: [400, "invalid_level"], // LV-11
  // Squads (vault "11 Squads" §7, migration 20261214000300)
  UG_UNVERIFIED_ACCOUNT: [403, "unverified_account"], // SQ-1: verified, non-anonymous accounts only (ON-5)
  UG_ALREADY_IN_SQUAD: [409, "already_in_squad"], // SQ-1: one squad per user
  UG_SQUAD_FULL: [409, "squad_full"], // SQ-2 / K3-Full: members + open codes = 8
  UG_INVITE_LIMIT: [409, "invite_limit"], // SQ-2: 3 open codes per squad
  UG_INVALID_WEEK: [400, "invalid_week"], // SQ-6: not the current ISO week ±1 day, or before my join week
};

export interface DbError {
  message: string;
  code?: string;
}

/** Map a PostgREST/RPC error to an HttpError. Only `UG_*` messages are recognised; everything else is 500. */
export function fromDbError(err: DbError): HttpError {
  const m = /^(UG_[A-Z_]+)$/.exec(err.message?.trim() ?? "");
  if (m && DB_CODES[m[1]]) {
    const [status, code] = DB_CODES[m[1]];
    return new HttpError(status, code);
  }
  // PostgREST: JWT problems / missing privileges.
  if (err.code === "PGRST301" || err.code === "42501") return new HttpError(401, "auth_required");
  return new HttpError(500, "internal");
}
