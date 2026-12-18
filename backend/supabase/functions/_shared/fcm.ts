// Firebase Cloud Messaging sender for Android (HTTP v1).
//
// Configuration comes ONLY from one environment variable — never commit it:
//   FCM_SERVICE_ACCOUNT  the service account JSON (project_id, client_email, private_key). Use an account of its own
//                        with the role roles/firebasecloudmessaging.admin, not the Firebase admin key.
// Absent or unreadable → NoopAndroidPushSender: it logs "push.skipped", the outbox row counts as done and iPhones are
// served as usual. Nothing here throws, for the same reason.
//
// Google can read what is sent (no end-to-end encryption), so the message holds text keys, the message type and
// opaque ids only. It is built in push.ts buildAndroidPush(); addresses and tokens are never logged.
import { b64url, pemToPkcs8, type PushResult } from "./apns.ts";
import type { Logger } from "./log.ts";

export interface AndroidTarget {
  platform: "android";
  /** Firebase Installation ID, or a legacy registration id (never logged). */
  address: string;
  kind: "fid" | "fcm_token";
}

/** What differs between messages; the wire format stays in this file (so `android_v2` can replace it at GA). */
export interface AndroidPush {
  titleKey?: string;
  bodyKey: string;
  channel: "hard_moment" | "request" | "partner" | "squad";
  /** Only for what a person is waiting for; Google downgrades apps that overuse it. */
  high: boolean;
  ttlSeconds: number;
  /** While the phone is offline Google keeps the newest message per key, at most 4 keys per phone. */
  collapseKey: string;
  /** Replaces an already shown notification with the same tag (a retry never shows twice). */
  tag?: string;
  data: Record<string, string>;
}

export interface AndroidPushSender {
  readonly configured: boolean;
  send(target: AndroidTarget, push: AndroidPush): Promise<PushResult>;
}

export interface FcmConfig {
  projectId: string;
  clientEmail: string;
  privateKeyPem: string;
}

const SECRET = "FCM_SERVICE_ACCOUNT";

export function fcmConfigFromEnv(get: (k: string) => string | undefined = (k) => Deno.env.get(k)): FcmConfig | null {
  try {
    const j = JSON.parse(get(SECRET) ?? "");
    const { project_id, client_email, private_key } = j ?? {};
    if (typeof project_id !== "string" || !/^[a-z][a-z0-9-]{4,28}[a-z0-9]$/.test(project_id)) return null;
    if (typeof client_email !== "string" || !client_email || typeof private_key !== "string" || !private_key) return null;
    return { projectId: project_id, clientEmail: client_email, privateKeyPem: private_key.replace(/\\n/g, "\n") };
  } catch {
    return null; // absent or not JSON; the parser's message could quote the secret, so it goes nowhere
  }
}

const TOKEN_ENDPOINT = "https://oauth2.googleapis.com/token"; // privacy-ok: Google endpoint, not user data
const SEND_ENDPOINT = "https://fcm.googleapis.com/v1/projects/"; // privacy-ok: Google endpoint, not user data
const SCOPE = "https://www.googleapis.com/auth/firebase.messaging"; // privacy-ok: OAuth scope, not user data
const TIMEOUT_MS = 5000;

export class NoopAndroidPushSender implements AndroidPushSender {
  readonly configured = false;
  constructor(private readonly log: Logger) {}
  send(): Promise<PushResult> {
    this.log.info("push.skipped", { result: "fcm_not_configured" });
    return Promise.resolve({ status: "skipped" });
  }
}

/** The request body. `android` (not the pre-GA `android_v2`) with text keys the phone translates. */
export function fcmBody(target: AndroidTarget, p: AndroidPush): Record<string, unknown> {
  return {
    message: {
      [target.kind === "fid" ? "fid" : "token"]: target.address,
      data: p.data,
      android: {
        priority: p.high ? "high" : "normal",
        ttl: `${p.ttlSeconds}s`,
        collapse_key: p.collapseKey,
        notification: {
          ...(p.titleKey ? { title_loc_key: p.titleKey } : {}),
          body_loc_key: p.bodyKey,
          channel_id: p.channel,
          ...(p.tag ? { tag: p.tag } : {}),
        },
      },
    },
  };
}

interface FcmError {
  code: string;
  /** The address itself was refused as malformed. */
  badAddress: boolean;
}

async function readError(res: Response): Promise<FcmError> {
  try {
    const error = (await res.json())?.error;
    const details: Array<Record<string, unknown>> = Array.isArray(error?.details) ? error.details : [];
    const fcm = details.find((d) => String(d["@type"]).endsWith("google.firebase.fcm.v1.FcmError"));
    const fields = details.flatMap((d) => Array.isArray(d.fieldViolations) ? d.fieldViolations : []);
    return {
      code: String(fcm?.errorCode ?? error?.status ?? ""),
      badAddress: fields.some((f) => f?.field === "message.fid" || f?.field === "message.token"),
    };
  } catch {
    return { code: "", badAddress: false };
  }
}

export class FcmSender implements AndroidPushSender {
  readonly configured = true;
  private access: { value: string; until: number } | null = null;
  private key: Promise<CryptoKey> | null = null;
  private failures = 0;
  private pausedUntil = 0;
  /** A send has worked with these credentials: our project is right, so a sender mismatch is about the address. */
  private delivered = false;

  constructor(
    private readonly cfg: FcmConfig,
    private readonly log: Logger,
    private readonly fetchFn: typeof fetch = fetch,
    private readonly nowSec: () => number = () => Math.floor(Date.now() / 1000),
  ) {}

  /** Swap a self-signed RS256 JWT for an access token (valid 1 h, kept for 55 min). Null = not possible now. */
  private async accessToken(): Promise<string | null> {
    const now = this.nowSec();
    if (this.access && now < this.access.until) return this.access.value;
    try {
      this.key ??= crypto.subtle.importKey("pkcs8", pemToPkcs8(this.cfg.privateKeyPem),
        { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
      const enc = new TextEncoder();
      const part = (v: unknown) => b64url(enc.encode(JSON.stringify(v)));
      const input = `${part({ alg: "RS256", typ: "JWT" })}.${
        part({ iss: this.cfg.clientEmail, scope: SCOPE, aud: TOKEN_ENDPOINT, iat: now, exp: now + 3600 })
      }`;
      const sig = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", await this.key, enc.encode(input));
      const res = await this.fetchFn(TOKEN_ENDPOINT, {
        method: "POST",
        headers: { "content-type": "application/x-www-form-urlencoded" },
        body: new URLSearchParams({
          grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
          assertion: `${input}.${b64url(new Uint8Array(sig))}`,
        }).toString(),
        signal: AbortSignal.timeout(TIMEOUT_MS),
      });
      if (res.status !== 200) {
        await res.body?.cancel();
        this.log.warn("push.auth_failed", { code: "fcm", http_status: res.status });
        return null;
      }
      const j = await res.json();
      if (typeof j?.access_token !== "string" || !j.access_token) return null;
      const life = typeof j.expires_in === "number" ? j.expires_in : 3600;
      this.access = { value: j.access_token, until: now + Math.max(0, life - 300) };
      return this.access.value;
    } catch {
      this.log.warn("push.auth_failed", { code: "fcm" }); // no error text: it could quote key material
      return null;
    }
  }

  private async post(target: AndroidTarget, push: AndroidPush, token: string): Promise<Response | null> {
    try {
      return await this.fetchFn(`${SEND_ENDPOINT}${this.cfg.projectId}/messages:send`, {
        method: "POST",
        headers: { authorization: `Bearer ${token}`, "content-type": "application/json" },
        body: JSON.stringify(fcmBody(target, push)),
        signal: AbortSignal.timeout(TIMEOUT_MS),
      });
    } catch {
      return null;
    }
  }

  /** A Google outage must not hold up iPhones in the same outbox run: after a 429 (or any Retry-After) at once, and
   *  after three failures in a row, sends fail without a request for a while. The outbox retries every 15 min.
   *  Only failures of Google or of our own sign-in count (`outage`): network, 5xx, 429, OAuth. An answer about one
   *  address (any other 4xx) never pauses the sender, or one account could hold up everybody's pushes. */
  private fail(httpStatus?: number, reason?: string, retryAfter?: string | null, outage = true): PushResult {
    if (!outage) return { status: "failed", httpStatus, reason };
    this.failures++;
    if (retryAfter || httpStatus === 429 || this.failures >= 3) {
      const asked = Number(retryAfter);
      this.pausedUntil = this.nowSec() + (asked > 0 ? Math.min(asked, 900) : 60);
    }
    return { status: "failed", httpStatus, reason };
  }

  async send(target: AndroidTarget, push: AndroidPush): Promise<PushResult> {
    if (!/^[A-Za-z0-9_:-]{16,512}$/.test(target.address)) return { status: "unregistered" };
    if (this.nowSec() < this.pausedUntil) return { status: "failed", reason: "paused" };

    let res: Response | null = null;
    for (let attempt = 0; attempt < 2; attempt++) {
      const token = await this.accessToken();
      if (!token) return this.fail(undefined, "auth");
      res = await this.post(target, push, token);
      if (res?.status !== 401) break;
      this.access = null; // expired or revoked early: one new token, then give up
      if (attempt === 0) await res.body?.cancel();
    }
    if (!res) {
      this.log.warn("push.network_error", { code: "fcm" });
      return this.fail();
    }
    if (res.status === 200) {
      await res.body?.cancel();
      this.failures = 0;
      this.delivered = true;
      return { status: "sent" };
    }
    const err = await readError(res);
    // Only Google's explicit word deletes an address. A plain 404 or 403 can be our own wrong project or key, and
    // must not wipe every Android phone.
    if (err.code === "UNREGISTERED" || (res.status === 400 && err.badAddress)) {
      this.failures = 0;
      this.log.info("push.unregistered", { http_status: res.status });
      return { status: "unregistered" };
    }
    // The address belongs to another Firebase project (anyone can register one). Final for this message: settled, no
    // retry, no pause. Deleted only once a send with our credentials has worked, so a wrong project of OUR OWN (every
    // address would answer the same) never wipes all phones.
    if (err.code === "SENDER_ID_MISMATCH") {
      this.log.info("push.sender_mismatch", { http_status: res.status, deleted: this.delivered });
      return { status: this.delivered ? "unregistered" : "skipped" };
    }
    this.log.warn("push.failed", { http_status: res.status, code: err.code.toLowerCase() });
    const outage = res.status === 429 || res.status === 401 || res.status >= 500;
    return this.fail(res.status, err.code, res.headers.get("retry-after"), outage);
  }
}

export function androidPushFromEnv(log: Logger, get: (k: string) => string | undefined = (k) => Deno.env.get(k)): AndroidPushSender {
  const cfg = fcmConfigFromEnv(get);
  if (cfg) return new FcmSender(cfg, log);
  if (get(SECRET)?.trim()) log.warn("push.config_invalid", { code: "fcm" });
  return new NoopAndroidPushSender(log);
}
