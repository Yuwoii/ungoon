// Sign in with Apple token revocation (App Store guideline 5.1.1(v), PR-4 "Delete account").
//
// Configuration comes ONLY from environment variables — never commit a key. By default it reuses the APNs secrets
// already set on the hosted project (APNS_KEY_ID, APNS_TEAM_ID, APNS_TOPIC = bundle id, APNS_PRIVATE_KEY), so no new
// secret is needed. Optional overrides, only for a separate Sign in with Apple key:
//   APPLE_SIWA_KEY_ID       10-char key id of the Sign in with Apple .p8 key
//   APPLE_TEAM_ID           10-char Apple Developer team id
//   APPLE_CLIENT_ID         the app's bundle id `ch.phish.ungoon` (native flow; NOT a Services ID)
//   APPLE_SIWA_PRIVATE_KEY  contents of the .p8 file (PKCS#8 PEM, ES256; "\n" escapes allowed, like APNS_PRIVATE_KEY)
// If neither set is complete, appleConfigFromEnv() returns null and `revoke-apple` answers 503 `not_configured`;
// account deletion still goes ahead (docs/APPLE-ACCOUNT-DAY.md step 8.2).
//
// The client secret is an ES256 JWT minted per request and valid for 5 minutes, so there is nothing to renew.
// Nothing Apple-related is stored. Tokens, codes, client secrets and Apple's `error_description` are never returned
// to the caller of this module beyond what the handler needs, and never logged here.
import { b64url, pemToPkcs8 } from "./apns.ts";

export interface AppleConfig {
  keyId: string;
  teamId: string;
  clientId: string;
  privateKeyPem: string;
}

const TEN_CHAR_ID = /^[A-Z0-9]{10}$/;

/** The APPLE_* names win when set; otherwise the existing APNs secrets are reused (one Apple key can carry both
 *  APNs and Sign in with Apple; APNS_TOPIC is the bundle ID, which is the native client_id). So no new secret is
 *  needed when key APNS_KEY_ID has "Sign in with Apple" ticked. If it has not, Apple answers invalid_client and
 *  the handler logs exchange_rejected; deletion still goes ahead. */
export function appleConfigFromEnv(get: (k: string) => string | undefined = (k) => Deno.env.get(k)): AppleConfig | null {
  const pick = (a: string, b: string) => get(a)?.trim() || get(b)?.trim() || undefined;
  const keyId = pick("APPLE_SIWA_KEY_ID", "APNS_KEY_ID");
  const teamId = pick("APPLE_TEAM_ID", "APNS_TEAM_ID");
  const clientId = pick("APPLE_CLIENT_ID", "APNS_TOPIC");
  const privateKeyPem = (get("APPLE_SIWA_PRIVATE_KEY")?.trim() ? get("APPLE_SIWA_PRIVATE_KEY") : get("APNS_PRIVATE_KEY"))
    ?.replace(/\\n/g, "\n").trim();
  if (!keyId || !teamId || !clientId || !privateKeyPem) return null;
  if (!TEN_CHAR_ID.test(keyId) || !TEN_CHAR_ID.test(teamId)) return null;
  return { keyId, teamId, clientId, privateKeyPem };
}

export const APPLE_ISSUER = "https://appleid.apple.com"; // privacy-ok: Apple endpoint, not user data
const TOKEN_ENDPOINT = "https://appleid.apple.com/auth/token"; // privacy-ok: Apple endpoint, not user data
const REVOKE_ENDPOINT = "https://appleid.apple.com/auth/revoke"; // privacy-ok: Apple endpoint, not user data
const TIMEOUT_MS = 8000;

/** ES256 client secret for Apple's token/revoke endpoints. WebCrypto returns the raw r||s signature JWS expects. */
export async function createClientSecret(key: CryptoKey, cfg: AppleConfig, nowSec: number): Promise<string> {
  const enc = new TextEncoder();
  const header = b64url(enc.encode(JSON.stringify({ alg: "ES256", kid: cfg.keyId })));
  const claims = b64url(enc.encode(JSON.stringify({
    iss: cfg.teamId,
    iat: nowSec,
    exp: nowSec + 300,
    aud: APPLE_ISSUER,
    sub: cfg.clientId,
  })));
  const input = `${header}.${claims}`;
  const sig = new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, enc.encode(input)));
  return `${input}.${b64url(sig)}`;
}

export type AppleErrorCode =
  | "invalid_request"
  | "invalid_client"
  | "invalid_grant"
  | "unauthorized_client"
  | "unsupported_grant_type"
  | "invalid_scope"
  | "other";

const APPLE_ERRORS: readonly AppleErrorCode[] = [
  "invalid_request", "invalid_client", "invalid_grant", "unauthorized_client", "unsupported_grant_type", "invalid_scope",
];

export type AppleFailure =
  | { ok: false; kind: "rejected"; error: AppleErrorCode; http: number } // 4xx + {"error": ...}
  | { ok: false; kind: "unavailable"; http: number } // 5xx, non-JSON, network, timeout (http 0)
  | { ok: false; kind: "unconfigured" }; // the .p8 would not import as a P-256 PKCS#8 key

export interface AppleTokens {
  ok: true;
  sub: string;
  aud: string;
  iss: string;
  refreshToken?: string;
  accessToken?: string;
}

export interface AppleClient {
  /** The client_id the tokens must be issued to (the handler checks the ID token's `aud` against it). */
  readonly clientId: string;
  /** POST /auth/token with grant_type=authorization_code (no redirect_uri: native code). Never retried. privacy-ok: OAuth parameter name, not user data */
  exchange(code: string): Promise<AppleTokens | AppleFailure>;
  /** POST /auth/revoke. Any 200 = ok (Apple also answers 200 for an already-invalid token). */
  revoke(token: string, hint: "refresh_token" | "access_token"): Promise<{ ok: true } | AppleFailure>;
}

type PostResult = { ok: true; status: number; res: Response } | AppleFailure;

function b64urlDecodeText(s: string): string {
  const b64 = s.replace(/-/g, "+").replace(/_/g, "/") + "===".slice((s.length + 3) % 4);
  return new TextDecoder().decode(Uint8Array.from(atob(b64), (c) => c.charCodeAt(0)));
}

/** The ID token's payload, read WITHOUT a signature check: it came straight from Apple over TLS in answer to our
 *  own authenticated request. Returns null when it is not a JWT with string `sub` / `aud` / `iss`. */
function idTokenClaims(idToken: unknown): { sub: string; aud: string; iss: string } | null {
  if (typeof idToken !== "string") return null;
  const parts = idToken.split(".");
  if (parts.length !== 3) return null;
  try {
    const c = JSON.parse(b64urlDecodeText(parts[1]));
    if (!c || typeof c !== "object") return null;
    const { sub, aud, iss } = c as Record<string, unknown>;
    if (typeof sub !== "string" || !sub || typeof aud !== "string" || typeof iss !== "string") return null;
    return { sub, aud, iss };
  } catch {
    return null;
  }
}

export class AppleRestClient implements AppleClient {
  readonly clientId: string;
  /** Cached per instance; null = the key would not import (cached as failed until the next cold start). */
  private key: Promise<CryptoKey | null> | null = null;

  constructor(
    private readonly cfg: AppleConfig,
    private readonly fetchFn: typeof fetch = fetch,
    private readonly nowSec: () => number = () => Math.floor(Date.now() / 1000),
  ) {
    this.clientId = cfg.clientId;
  }

  private signingKey(): Promise<CryptoKey | null> {
    this.key ??= (async () => {
      try {
        return await crypto.subtle.importKey(
          "pkcs8",
          pemToPkcs8(this.cfg.privateKeyPem),
          { name: "ECDSA", namedCurve: "P-256" },
          false,
          ["sign"],
        );
      } catch {
        return null; // bad base64, wrong key type or curve: no key material or error text leaves here
      }
    })();
    return this.key;
  }

  private async post(endpoint: string, form: Record<string, string>): Promise<PostResult> {
    const key = await this.signingKey();
    if (!key) return { ok: false, kind: "unconfigured" };
    const body = new URLSearchParams({
      client_id: this.cfg.clientId,
      client_secret: await createClientSecret(key, this.cfg, this.nowSec()),
      ...form,
    });
    let res: Response;
    try {
      res = await this.fetchFn(endpoint, {
        method: "POST",
        headers: { "content-type": "application/x-www-form-urlencoded", accept: "application/json" },
        body: body.toString(),
        signal: AbortSignal.timeout(TIMEOUT_MS),
      });
    } catch {
      return { ok: false, kind: "unavailable", http: 0 };
    }
    if (res.status === 200) return { ok: true, status: 200, res };
    let error: unknown;
    try {
      error = (await res.json())?.error;
    } catch {
      error = undefined;
    }
    if (res.status >= 400 && res.status < 500 && typeof error === "string") {
      const code = (APPLE_ERRORS as readonly string[]).includes(error) ? error as AppleErrorCode : "other";
      return { ok: false, kind: "rejected", error: code, http: res.status };
    }
    return { ok: false, kind: "unavailable", http: res.status };
  }

  async exchange(code: string): Promise<AppleTokens | AppleFailure> {
    const r = await this.post(TOKEN_ENDPOINT, { code, grant_type: "authorization_code" });
    if (!r.ok) return r;
    let data: Record<string, unknown>;
    try {
      const v = await r.res.json();
      if (!v || typeof v !== "object" || Array.isArray(v)) return { ok: false, kind: "unavailable", http: 200 };
      data = v as Record<string, unknown>;
    } catch {
      return { ok: false, kind: "unavailable", http: 200 };
    }
    const claims = idTokenClaims(data.id_token);
    if (!claims) return { ok: false, kind: "unavailable", http: 200 };
    const out: AppleTokens = { ok: true, sub: claims.sub, aud: claims.aud, iss: claims.iss };
    if (typeof data.refresh_token === "string" && data.refresh_token) out.refreshToken = data.refresh_token;
    if (typeof data.access_token === "string" && data.access_token) out.accessToken = data.access_token;
    return out;
  }

  async revoke(token: string, hint: "refresh_token" | "access_token"): Promise<{ ok: true } | AppleFailure> {
    const r = await this.post(REVOKE_ENDPOINT, { token, token_type_hint: hint });
    if (!r.ok) return r;
    await r.res.body?.cancel();
    return { ok: true };
  }
}

export function appleFromEnv(get?: (k: string) => string | undefined): AppleClient | null {
  const cfg = appleConfigFromEnv(get);
  return cfg ? new AppleRestClient(cfg) : null;
}

/** The caller's Apple `sub`, also when Google or email is linked to the same account. Null with no Apple identity, or
 *  with more than one: fail closed, never revoke when the binding is ambiguous. supabase-js `UserIdentity.id` is
 *  GoTrue's provider_id, which for Apple is the `sub`. */
export function appleSubOf(
  identities: ReadonlyArray<{ id: string; provider: string; identity_data?: Record<string, unknown> }> | null | undefined,
): string | null {
  const apple = (identities ?? []).filter((i) => i.provider === "apple");
  if (apple.length !== 1) return null;
  const sub = apple[0].identity_data?.sub;
  return (typeof sub === "string" && sub ? sub : apple[0].id) || null;
}
