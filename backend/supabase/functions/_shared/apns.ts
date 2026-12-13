// APNs HTTP/2 provider-token sender (TA-*, UR-*, PA-* pushes; NFR-3).
//
// Configuration comes ONLY from environment variables — never commit a key:
//   APNS_KEY_ID       10-char key id of the .p8 auth key
//   APNS_TEAM_ID      10-char Apple Developer team id
//   APNS_TOPIC        app bundle id — `ch.phish.ungoon` (final, brief D1 2026-12-03, NFR-13)
//   APNS_PRIVATE_KEY  contents of the .p8 file (PKCS#8 PEM, ES256)
// Until the owner creates the APNs key and sets these as function secrets (brief D4 account active since 2026-12-03;
// docs/APPLE-ACCOUNT-DAY.md step 7), they are absent and pushFromEnv() returns the NoopPushSender, which logs
// "push.skipped" and does nothing.
//
// HTTP/2: Deno's fetch negotiates HTTP/2 via ALPN for https endpoints, which APNs requires.
import type { Logger } from "./log.ts";

export type ApnsEnv = "sandbox" | "production";

export interface DeviceTarget {
  token: string; // hex APNs device token (never logged)
  env: ApnsEnv;
}

export type PushResult =
  | { status: "sent" }
  | { status: "skipped" }
  | { status: "unregistered" } // 410 or BadDeviceToken → caller deletes the token
  | { status: "failed"; httpStatus?: number; reason?: string };

export interface PushSender {
  readonly configured: boolean;
  send(target: DeviceTarget, payload: Record<string, unknown>, opts?: { collapseId?: string }): Promise<PushResult>;
}

export interface ApnsConfig {
  keyId: string;
  teamId: string;
  topic: string;
  privateKeyPem: string;
}

export function apnsConfigFromEnv(get: (k: string) => string | undefined = (k) => Deno.env.get(k)): ApnsConfig | null {
  const keyId = get("APNS_KEY_ID")?.trim();
  const teamId = get("APNS_TEAM_ID")?.trim();
  const topic = get("APNS_TOPIC")?.trim();
  const privateKeyPem = get("APNS_PRIVATE_KEY")?.replace(/\\n/g, "\n").trim();
  if (!keyId || !teamId || !topic || !privateKeyPem) return null;
  return { keyId, teamId, topic, privateKeyPem };
}

const HOSTS: Record<ApnsEnv, string> = { // privacy-ok: Apple APNs endpoints
  sandbox: "https://api.sandbox.push.apple.com", // privacy-ok: Apple endpoint, not user data
  production: "https://api.push.apple.com", // privacy-ok: Apple endpoint, not user data
};

export function b64url(bytes: Uint8Array): string {
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

export function pemToPkcs8(pem: string): Uint8Array<ArrayBuffer> {
  const body = pem.replace(/-----BEGIN PRIVATE KEY-----|-----END PRIVATE KEY-----|\s+/g, "");
  const raw = atob(body);
  return Uint8Array.from(raw, (c) => c.charCodeAt(0));
}

export async function importApnsKey(pem: string): Promise<CryptoKey> {
  return await crypto.subtle.importKey(
    "pkcs8",
    pemToPkcs8(pem),
    { name: "ECDSA", namedCurve: "P-256" },
    false,
    ["sign"],
  );
}

/** ES256 provider token. WebCrypto returns the raw r||s (IEEE P1363) signature that JWS expects. */
export async function createProviderToken(key: CryptoKey, keyId: string, teamId: string, nowSec: number): Promise<string> {
  const enc = new TextEncoder();
  const header = b64url(enc.encode(JSON.stringify({ alg: "ES256", kid: keyId })));
  const claims = b64url(enc.encode(JSON.stringify({ iss: teamId, iat: nowSec })));
  const input = `${header}.${claims}`;
  const sig = new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, enc.encode(input)));
  return `${input}.${b64url(sig)}`;
}

export class NoopPushSender implements PushSender {
  readonly configured = false;
  constructor(private readonly log: Logger) {}
  send(_target: DeviceTarget, _payload: Record<string, unknown>): Promise<PushResult> {
    this.log.info("push.skipped", { result: "apns_not_configured" });
    return Promise.resolve({ status: "skipped" });
  }
}

export class ApnsSender implements PushSender {
  readonly configured = true;
  private token: { value: string; iat: number } | null = null;
  private key: Promise<CryptoKey> | null = null;

  constructor(
    private readonly cfg: ApnsConfig,
    private readonly log: Logger,
    private readonly fetchFn: typeof fetch = fetch,
    private readonly nowSec: () => number = () => Math.floor(Date.now() / 1000),
  ) {}

  /** Apple accepts a provider token for up to 60 min and rejects refreshes more often than every 20 min. */
  async providerToken(): Promise<string> {
    const now = this.nowSec();
    if (this.token && now - this.token.iat < 50 * 60) return this.token.value;
    this.key ??= importApnsKey(this.cfg.privateKeyPem);
    const value = await createProviderToken(await this.key, this.cfg.keyId, this.cfg.teamId, now);
    this.token = { value, iat: now };
    return value;
  }

  async send(target: DeviceTarget, payload: Record<string, unknown>, opts: { collapseId?: string } = {}): Promise<PushResult> {
    if (!/^[0-9a-f]{64,200}$/.test(target.token)) return { status: "unregistered" };
    const headers: Record<string, string> = {
      authorization: `bearer ${await this.providerToken()}`,
      "apns-topic": this.cfg.topic,
      "apns-push-type": "alert",
      "apns-priority": "10",
      "apns-expiration": String(this.nowSec() + 3600),
      "content-type": "application/json",
    };
    if (opts.collapseId) headers["apns-collapse-id"] = opts.collapseId.slice(0, 64);
    let res: Response;
    try {
      res = await this.fetchFn(`${HOSTS[target.env]}/3/device/${target.token}`, { // privacy-ok: Apple APNs endpoints
        method: "POST",
        headers,
        body: JSON.stringify(payload),
      });
    } catch {
      this.log.warn("push.network_error");
      return { status: "failed" };
    }
    if (res.status === 200) {
      await res.body?.cancel();
      return { status: "sent" };
    }
    let reason = "";
    try {
      reason = String((await res.json())?.reason ?? "");
    } catch { /* empty body */ }
    if (res.status === 410 || reason === "BadDeviceToken" || reason === "Unregistered") {
      this.log.info("push.unregistered", { http_status: res.status });
      return { status: "unregistered" };
    }
    if (reason === "ExpiredProviderToken") this.token = null;
    this.log.warn("push.failed", { http_status: res.status, code: reason.replace(/[^A-Za-z]/g, "").toLowerCase() });
    return { status: "failed", httpStatus: res.status, reason };
  }
}

export function pushFromEnv(log: Logger, get?: (k: string) => string | undefined): PushSender {
  const cfg = apnsConfigFromEnv(get);
  return cfg ? new ApnsSender(cfg, log) : new NoopPushSender(log);
}
