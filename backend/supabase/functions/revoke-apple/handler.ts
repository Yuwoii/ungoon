// POST /functions/v1/revoke-apple — App Store guideline 5.1.1(v), PR-4: T2 "Delete account" revokes the caller's
// Sign in with Apple authorization. The app shows a fresh Sign in with Apple sheet and sends its one-time
// authorization code here, BEFORE `pairing` `end` and `rpc/delete_my_account`. This function swaps the code for
// a refresh token at Apple, checks the token belongs to the caller's own Apple ID and this app, and revokes it.
// Nothing is stored. Never logged or returned: the code, client secret, tokens, the Apple `sub`, the user id and
// Apple's `error_description`. The app deletes the account whatever this answers.
import { APPLE_ISSUER, type AppleFailure } from "../_shared/apple.ts";
import type { RevokeDeps } from "../_shared/deps.ts";
import { HttpError } from "../_shared/errors.ts";
import { errorResponse, json, readJsonObject, requireBearer } from "../_shared/http.ts";
import { parseRevokeApple } from "../_shared/validate.ts";

export type { RevokeDeps };

const FAILED = "revoke_apple.failed";

function appleFailure(deps: RevokeDeps, step: "exchange" | "revoke", f: AppleFailure): Response {
  if (f.kind === "unconfigured") {
    deps.log.warn(FAILED, { code: "key_invalid" });
    return json(503, { error: "not_configured" });
  }
  if (f.kind === "rejected") {
    deps.log.warn(FAILED, { code: `${step}_rejected`, error: f.error, http: f.http });
    return json(502, { error: "apple_rejected" });
  }
  deps.log.warn(FAILED, { code: `${step}_unavailable`, http: f.http });
  return json(502, { error: "apple_unavailable" });
}

export async function handle(req: Request, deps: RevokeDeps): Promise<Response> {
  try {
    const auth = requireBearer(req);
    const input = parseRevokeApple(await readJsonObject(req));
    const caller = await deps.caller(auth);
    if (!caller) throw new HttpError(401, "auth_required");
    if (!caller.appleSub) {
      deps.log.info("revoke_apple.skipped", { code: "not_apple_user" });
      return json(409, { error: "not_apple_user" });
    }
    if (!deps.apple) {
      deps.log.warn(FAILED, { code: "not_configured" });
      return json(503, { error: "not_configured" });
    }

    // The code is single use: never retried.
    const tokens = await deps.apple.exchange(input.authorization_code);
    if (!tokens.ok) return appleFailure(deps, "exchange", tokens);
    if (tokens.sub !== caller.appleSub || tokens.aud !== deps.apple.clientId || tokens.iss !== APPLE_ISSUER) {
      // The code belongs to another Apple ID (or app): never revoke a token that is not the caller's.
      deps.log.warn(FAILED, { code: "account_mismatch" });
      return json(403, { error: "apple_account_mismatch" });
    }

    const kind = tokens.refreshToken ? "refresh_token" : tokens.accessToken ? "access_token" : null;
    const token = tokens.refreshToken ?? tokens.accessToken;
    if (!kind || !token) {
      deps.log.warn(FAILED, { code: "no_token" });
      return json(502, { error: "apple_unavailable" });
    }

    // Unlike the code, the token is reusable: one retry on network trouble / Apple 5xx.
    let revoked = await deps.apple.revoke(token, kind);
    if (!revoked.ok && revoked.kind === "unavailable") revoked = await deps.apple.revoke(token, kind);
    if (!revoked.ok) return appleFailure(deps, "revoke", revoked);

    deps.log.info("revoke_apple.done", { kind });
    return json(200, { revoked: true });
  } catch (e) {
    if (e instanceof HttpError) return errorResponse(e);
    deps.log.warn(FAILED, { code: "internal" });
    return errorResponse(e);
  }
}
