// APNs provider token + sender. The signing key is generated per test run; no key is ever committed.
import { assert, assertEquals } from "jsr:@std/assert@1";
import { ApnsSender, apnsConfigFromEnv, createProviderToken, NoopPushSender, pushFromEnv } from "../_shared/apns.ts";
import { memoryLogger } from "../_shared/log.ts";

async function testKeyPem(): Promise<{ pem: string; publicKey: CryptoKey }> {
  const kp = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
  const der = new Uint8Array(await crypto.subtle.exportKey("pkcs8", kp.privateKey));
  const b64 = btoa(String.fromCharCode(...der)).replace(/(.{64})/g, "$1\n");
  return { pem: `-----BEGIN PRIVATE KEY-----\n${b64}\n-----END PRIVATE KEY-----`, publicKey: kp.publicKey };
}
const b64urlDecode = (s: string) => Uint8Array.from(atob(s.replace(/-/g, "+").replace(/_/g, "/") + "===".slice((s.length + 3) % 4)), (c) => c.charCodeAt(0));

Deno.test("APNS_* absent → NoopPushSender that logs and skips", async () => {
  const log = memoryLogger();
  const sender = pushFromEnv(log, () => undefined);
  assert(sender instanceof NoopPushSender);
  assertEquals(sender.configured, false);
  assertEquals(await sender.send({ token: "a".repeat(64), env: "sandbox" }, {}), { status: "skipped" });
  assertEquals(log.lines[0].event, "push.skipped");
});
Deno.test("apnsConfigFromEnv requires all four variables", () => {
  const env: Record<string, string> = { APNS_KEY_ID: "K", APNS_TEAM_ID: "T", APNS_TOPIC: "ch.phish.ungoon" };
  assertEquals(apnsConfigFromEnv((k) => env[k]), null);
  env.APNS_PRIVATE_KEY = "-----BEGIN PRIVATE KEY-----\\nAAAA\\n-----END PRIVATE KEY-----";
  assertEquals(apnsConfigFromEnv((k) => env[k])?.privateKeyPem.includes("\n"), true);
});
Deno.test("ES256 provider token verifies with the public key", async () => {
  const { pem, publicKey } = await testKeyPem();
  const sender = new ApnsSender({ keyId: "ABC123DEFG", teamId: "TEAM123456", topic: "ch.phish.ungoon", privateKeyPem: pem },
    memoryLogger(), fetch, () => 1_800_000_000);
  const jwt = await sender.providerToken();
  const [h, c, s] = jwt.split(".");
  assertEquals(JSON.parse(new TextDecoder().decode(b64urlDecode(h))), { alg: "ES256", kid: "ABC123DEFG" });
  assertEquals(JSON.parse(new TextDecoder().decode(b64urlDecode(c))), { iss: "TEAM123456", iat: 1_800_000_000 });
  const ok = await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, publicKey, b64urlDecode(s),
    new TextEncoder().encode(`${h}.${c}`));
  assert(ok);
  assertEquals(await sender.providerToken(), jwt, "token cached within 50 min");
});
Deno.test("ApnsSender: request shape and status mapping", async () => {
  const { pem } = await testKeyPem();
  const seen: Array<{ url: string; headers: Headers }> = []; // privacy-ok: APNs endpoint in a fake fetch
  let status = 200;
  let body = "";
  const fakeFetch = ((url: string, init: RequestInit) => { // privacy-ok: APNs endpoint in a fake fetch
    seen.push({ url, headers: new Headers(init.headers) }); // privacy-ok: APNs endpoint in a fake fetch
    return Promise.resolve(new Response(body || null, { status }));
  }) as unknown as typeof fetch;
  const sender = new ApnsSender({ keyId: "K", teamId: "T", topic: "ch.phish.ungoon", privateKeyPem: pem }, memoryLogger(), fakeFetch);
  const token = "ab".repeat(32);
  assertEquals((await sender.send({ token, env: "sandbox" }, { aps: {} }, { collapseId: "u-1" })).status, "sent");
  assertEquals(seen[0].url, `https://api.sandbox.push.apple.com/3/device/${token}`); // privacy-ok: APNs endpoint in a fake fetch
  assertEquals(seen[0].headers.get("apns-topic"), "ch.phish.ungoon");
  assertEquals(seen[0].headers.get("apns-push-type"), "alert");
  assertEquals(seen[0].headers.get("apns-collapse-id"), "u-1");
  assert(seen[0].headers.get("authorization")!.startsWith("bearer "));
  await sender.send({ token, env: "production" }, {});
  assertEquals(seen[1].url.startsWith("https://api.push.apple.com/"), true); // privacy-ok: APNs endpoint in a fake fetch
  status = 410;
  body = JSON.stringify({ reason: "Unregistered" });
  assertEquals((await sender.send({ token, env: "sandbox" }, {})).status, "unregistered");
  status = 500;
  body = JSON.stringify({ reason: "InternalServerError" });
  assertEquals((await sender.send({ token, env: "sandbox" }, {})).status, "failed");
  assertEquals((await sender.send({ token: "not-a-token", env: "sandbox" }, {})).status, "unregistered");
  assertEquals(seen.length, 4, "invalid token never hits the network");
});
Deno.test("createProviderToken is a three-part JWS", async () => {
  const kp = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, false, ["sign", "verify"]);
  assertEquals((await createProviderToken(kp.privateKey, "K", "T", 1)).split(".").length, 3);
});
