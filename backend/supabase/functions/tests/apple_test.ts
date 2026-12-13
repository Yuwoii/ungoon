// Sign in with Apple client (revoke-apple). The signing key is generated per test run; no key is ever committed.
// Apple is faked with an injected fetch: no network.
import { assert, assertEquals } from "jsr:@std/assert@1";
import { type AppleConfig, appleConfigFromEnv, appleFromEnv, AppleRestClient, createClientSecret } from "../_shared/apple.ts";
import { pemToPkcs8 } from "../_shared/apns.ts";
import { walk } from "./fakes.ts";

const TOKEN_EP = "https://appleid.apple.com/auth/token"; // privacy-ok: Apple endpoint in a fake fetch
const REVOKE_EP = "https://appleid.apple.com/auth/revoke"; // privacy-ok: Apple endpoint in a fake fetch
const ISS = "https://appleid.apple.com"; // privacy-ok: Apple issuer
const CODE = "c0de.one-time_AUTH-code";
const NOW = 1_800_000_000;

function pemOf(der: Uint8Array): string {
  const b64 = btoa(String.fromCharCode(...der)).replace(/(.{64})/g, "$1\n");
  return `-----BEGIN PRIVATE KEY-----\n${b64}\n-----END PRIVATE KEY-----`;
}
async function testKey(curve = "P-256"): Promise<{ pem: string; publicKey: CryptoKey }> {
  const kp = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: curve }, true, ["sign", "verify"]) as CryptoKeyPair;
  return { pem: pemOf(new Uint8Array(await crypto.subtle.exportKey("pkcs8", kp.privateKey))), publicKey: kp.publicKey };
}
const b64urlDecode = (s: string) =>
  Uint8Array.from(atob(s.replace(/-/g, "+").replace(/_/g, "/") + "===".slice((s.length + 3) % 4)), (c) => c.charCodeAt(0));
const b64urlJson = (v: unknown) =>
  btoa(JSON.stringify(v)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const decodeJson = (s: string) => JSON.parse(new TextDecoder().decode(b64urlDecode(s)));
const idToken = (claims: Record<string, unknown>) => `${b64urlJson({ alg: "RS256", kid: "x" })}.${b64urlJson(claims)}.c2ln`;

const cfg = (pem: string): AppleConfig => ({ keyId: "ABC123DEFG", teamId: "TEAM123456", clientId: "ch.phish.ungoon", privateKeyPem: pem });

interface Seen { url: string; method: string; contentType: string | null; form: URLSearchParams } // privacy-ok: Apple endpoint in a fake fetch
function fakeFetch(answer: () => Response | Promise<Response>) {
  const seen: Seen[] = [];
  const fn = (async (url: string, init: RequestInit) => { // privacy-ok: Apple endpoint in a fake fetch
    seen.push({
      url, // privacy-ok: Apple endpoint in a fake fetch
      method: String(init.method),
      contentType: new Headers(init.headers).get("content-type"),
      form: new URLSearchParams(String(init.body)),
    });
    return await answer();
  }) as unknown as typeof fetch;
  return { fn, seen };
}
const jsonRes = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json" } });

Deno.test("appleConfigFromEnv: all four variables, 10-char ids, \\n in the PEM", () => {
  const env: Record<string, string> = { APPLE_SIWA_KEY_ID: "ABC123DEFG", APPLE_TEAM_ID: "TEAM123456", APPLE_CLIENT_ID: "ch.phish.ungoon" };
  assertEquals(appleConfigFromEnv((k) => env[k]), null, "missing key");
  assertEquals(appleFromEnv((k) => env[k]), null);
  env.APPLE_SIWA_PRIVATE_KEY = "-----BEGIN PRIVATE KEY-----\\nAAAA\\n-----END PRIVATE KEY-----";
  const c = appleConfigFromEnv((k) => env[k]);
  assertEquals(c?.privateKeyPem, "-----BEGIN PRIVATE KEY-----\nAAAA\n-----END PRIVATE KEY-----");
  assertEquals(c?.clientId, "ch.phish.ungoon");
  assert(appleFromEnv((k) => env[k]) instanceof AppleRestClient);
  assertEquals(appleConfigFromEnv((k) => ({ ...env, APPLE_SIWA_KEY_ID: "abc123defg" })[k]), null, "lower-case key id");
  assertEquals(appleConfigFromEnv((k) => ({ ...env, APPLE_TEAM_ID: "TEAM12345" })[k]), null, "9-char team id");
  assertEquals(appleConfigFromEnv((k) => ({ ...env, APPLE_CLIENT_ID: " " })[k]), null, "blank client id");
});

Deno.test("appleConfigFromEnv: falls back to the existing APNs secrets; APPLE_* wins when set", () => {
  const apns: Record<string, string> = {
    APNS_KEY_ID: "APNSKEY123", APNS_TEAM_ID: "TEAM123456", APNS_TOPIC: "ch.phish.ungoon",
    APNS_PRIVATE_KEY: "-----BEGIN PRIVATE KEY-----\\nBBBB\\n-----END PRIVATE KEY-----",
  };
  const c = appleConfigFromEnv((k) => apns[k]);
  assertEquals(c, {
    keyId: "APNSKEY123", teamId: "TEAM123456", clientId: "ch.phish.ungoon",
    privateKeyPem: "-----BEGIN PRIVATE KEY-----\nBBBB\n-----END PRIVATE KEY-----",
  });
  const both: Record<string, string> = { ...apns, APPLE_SIWA_KEY_ID: "SIWAKEY123", APPLE_SIWA_PRIVATE_KEY: "PEM2", APPLE_CLIENT_ID: " " };
  const d = appleConfigFromEnv((k) => both[k]);
  assertEquals([d?.keyId, d?.privateKeyPem, d?.clientId], ["SIWAKEY123", "PEM2", "ch.phish.ungoon"]);
});

Deno.test("client secret: ES256 header + exact claims, 64-byte signature that verifies with the public key", async () => {
  const { pem, publicKey } = await testKey();
  const key = await crypto.subtle.importKey("pkcs8", pemToPkcs8(pem), { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const jwt = await createClientSecret(key, cfg(pem), NOW);
  const [h, c, s] = jwt.split(".");
  assertEquals(decodeJson(h), { alg: "ES256", kid: "ABC123DEFG" });
  assertEquals(decodeJson(c), { iss: "TEAM123456", iat: NOW, exp: NOW + 300, aud: ISS, sub: "ch.phish.ungoon" });
  const sig = b64urlDecode(s);
  assertEquals(sig.length, 64, "raw r||s, not DER");
  assert(await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, publicKey, sig, new TextEncoder().encode(`${h}.${c}`)));
});

Deno.test("exchange: request shape and token parsing", async () => {
  const { pem, publicKey } = await testKey();
  const f = fakeFetch(() =>
    jsonRes(200, {
      access_token: "a-tok", token_type: "Bearer", expires_in: 3600, refresh_token: "r-tok",
      id_token: idToken({ iss: ISS, aud: "ch.phish.ungoon", sub: "000123.abc.0456", exp: NOW + 600 }),
    })
  );
  const client = new AppleRestClient(cfg(pem), f.fn, () => NOW);
  assertEquals(await client.exchange(CODE), {
    ok: true, sub: "000123.abc.0456", aud: "ch.phish.ungoon", iss: ISS, refreshToken: "r-tok", accessToken: "a-tok",
  });
  const req = f.seen[0];
  assertEquals([req.url, req.method, req.contentType], [TOKEN_EP, "POST", "application/x-www-form-urlencoded"]); // privacy-ok: Apple endpoint in a fake fetch
  assertEquals([...req.form.keys()].sort(), ["client_id", "client_secret", "code", "grant_type"], "no redirect_uri"); // privacy-ok: OAuth parameter name
  assertEquals(req.form.get("client_id"), "ch.phish.ungoon");
  assertEquals(req.form.get("code"), CODE);
  assertEquals(req.form.get("grant_type"), "authorization_code");
  const [h, c, s] = req.form.get("client_secret")!.split(".");
  assertEquals(decodeJson(c).sub, "ch.phish.ungoon");
  assert(await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, publicKey, b64urlDecode(s), new TextEncoder().encode(`${h}.${c}`)));
});

Deno.test("exchange: Apple errors map to rejected / unavailable, error_description is dropped", async () => {
  const { pem } = await testKey();
  let answer: () => Response | Promise<Response> = () => jsonRes(400, { error: "invalid_grant", error_description: "The code has expired or has been revoked." });
  const f = fakeFetch(() => answer());
  const client = new AppleRestClient(cfg(pem), f.fn, () => NOW);
  const results: unknown[] = [];
  const r1 = await client.exchange(CODE);
  results.push(r1);
  assertEquals(r1, { ok: false, kind: "rejected", error: "invalid_grant", http: 400 });
  answer = () => jsonRes(400, { error: "something_new" });
  assertEquals(await client.exchange(CODE), { ok: false, kind: "rejected", error: "other", http: 400 });
  answer = () => jsonRes(503, { error: "server_error" });
  assertEquals(await client.exchange(CODE), { ok: false, kind: "unavailable", http: 503 });
  answer = () => new Response("<html>oops</html>", { status: 502 });
  assertEquals(await client.exchange(CODE), { ok: false, kind: "unavailable", http: 502 });
  answer = () => new Response("not json", { status: 200 });
  assertEquals(await client.exchange(CODE), { ok: false, kind: "unavailable", http: 200 });
  answer = () => jsonRes(200, { access_token: "a", id_token: "not-a-jwt" });
  assertEquals(await client.exchange(CODE), { ok: false, kind: "unavailable", http: 200 }, "no usable id_token");
  answer = () => jsonRes(200, { access_token: "a", id_token: idToken({ iss: ISS, aud: "ch.phish.ungoon" }) });
  assertEquals(await client.exchange(CODE), { ok: false, kind: "unavailable", http: 200 }, "id_token without sub");
  answer = () => Promise.reject(new TypeError("network"));
  const r2 = await client.exchange(CODE);
  results.push(r2);
  assertEquals(r2, { ok: false, kind: "unavailable", http: 0 });
  // Nothing secret or Apple's prose in what the client returns.
  const secrets = f.seen.map((s) => s.form.get("client_secret")!);
  for (const s of walk(results).strings) {
    assert(!s.includes(CODE) && !s.includes("expired") && !secrets.some((x) => s.includes(x)));
  }
});

Deno.test("revoke: request shape, 200 with empty body = ok, 400 = rejected", async () => {
  const { pem } = await testKey();
  let status = 200;
  const f = fakeFetch(() => status === 200 ? new Response(null, { status }) : jsonRes(status, { error: "invalid_client" }));
  const client = new AppleRestClient(cfg(pem), f.fn, () => NOW);
  assertEquals(await client.revoke("r-tok", "refresh_token"), { ok: true });
  const req = f.seen[0];
  assertEquals([req.url, req.method, req.contentType], [REVOKE_EP, "POST", "application/x-www-form-urlencoded"]); // privacy-ok: Apple endpoint in a fake fetch
  assertEquals([...req.form.keys()].sort(), ["client_id", "client_secret", "token", "token_type_hint"]);
  assertEquals([req.form.get("token"), req.form.get("token_type_hint"), req.form.get("client_id")], ["r-tok", "refresh_token", "ch.phish.ungoon"]);
  status = 400;
  assertEquals(await client.revoke("r-tok", "refresh_token"), { ok: false, kind: "rejected", error: "invalid_client", http: 400 });
});

Deno.test("a key that is not a P-256 PKCS#8 key -> unconfigured, and Apple is never called", async () => {
  const p384 = (await testKey("P-384")).pem;
  for (const pem of ["-----BEGIN PRIVATE KEY-----\n!!not base64!!\n-----END PRIVATE KEY-----", pemOf(new Uint8Array([1, 2, 3])), p384]) {
    const f = fakeFetch(() => jsonRes(200, {}));
    const client = new AppleRestClient(cfg(pem), f.fn, () => NOW);
    assertEquals(await client.exchange(CODE), { ok: false, kind: "unconfigured" });
    assertEquals(await client.revoke("r-tok", "refresh_token"), { ok: false, kind: "unconfigured" }, "failure cached");
    assertEquals(f.seen.length, 0);
  }
});
