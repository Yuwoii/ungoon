// Android push: FCM HTTP v1 against a fake Google, the neutral payload, and mixed iPhone + Android fan-out.
// The RSA key is made per test run; nothing here touches the network.
import { assert, assertEquals } from "jsr:@std/assert@1";
import { androidPushFromEnv, type AndroidTarget, fcmConfigFromEnv, FcmSender, NoopAndroidPushSender } from "../_shared/fcm.ts";
import { appleSubOf } from "../_shared/apple.ts";
import { type LogFields, memoryLogger } from "../_shared/log.ts";
import { drainOutbox } from "../_shared/outbox.ts";
import { buildAndroidPush, type Message, outboxMessage } from "../_shared/push.ts";
import { MODULE_KINDS, WEAKEN_CHANGES } from "../_shared/validate.ts";
import { ALICE, BOB, FakeAndroidPush, fakeDeps, FakePush, row, walk } from "./fakes.ts";

const PROJECT = "loggout-test";
const FID = "cXyZ_0123-abcdefGHIJKL";
const FID2 = "dXyZ_0123-abcdefGHIJKL";
const TARGET: AndroidTarget = { platform: "android", address: FID, kind: "fid" };
const ID = "99999999-9999-4999-8999-999999999999";
const PUSH = buildAndroidPush({ type: "sos", moduleKind: "gambling" });

const pair = await crypto.subtle.generateKey(
  { name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" },
  true, ["sign", "verify"]);
const pem = `-----BEGIN PRIVATE KEY-----\n${
  btoa(String.fromCharCode(...new Uint8Array(await crypto.subtle.exportKey("pkcs8", pair.privateKey)))).replace(/(.{64})/g, "$1\n")
}\n-----END PRIVATE KEY-----\n`;
const ACCOUNT = JSON.stringify({ type: "service_account", project_id: PROJECT, client_email: "sender@example.test", private_key: pem });

type Reply = { status: number; body?: unknown; headers?: Record<string, string> } | "down";
const fcmError = (status: number, word: string, errorCode?: string, field?: string): Reply => ({
  status,
  body: { error: { code: status, status: word, message: `refused ${FID}`, details: [
    ...(errorCode ? [{ "@type": "type.googleapis.com/google.firebase.fcm.v1.FcmError", errorCode }] : []),
    ...(field ? [{ "@type": "type.googleapis.com/google.rpc.BadRequest", fieldViolations: [{ field, description: "x" }] }] : []),
  ] } },
});

/** Fake Google: the token endpoint answers `auth`, the send endpoint takes the next of `sends` (the last repeats). */
function google(sends: Reply[], auth: Reply[] = [{ status: 200, body: { access_token: "at", expires_in: 3600 } }]) {
  const tokenCalls: string[] = [];
  const sendCalls: Array<{ path: string; bearer: string; body: Record<string, any> }> = []; // deno-lint-ignore no-explicit-any
  const answer = (list: Reply[], i: number) => {
    const r = list[Math.min(i, list.length - 1)];
    if (r === "down") return Promise.reject(new TypeError(`connection refused ${FID}`));
    return Promise.resolve(new Response(r.body === undefined ? null : JSON.stringify(r.body), { status: r.status, headers: r.headers }));
  };
  const fetchFn = ((endpoint: string, init: RequestInit) => {
    if (endpoint === "https://oauth2.googleapis.com/token") { // privacy-ok: Google endpoint in a fake fetch
      tokenCalls.push(String(init.body));
      return answer(auth, tokenCalls.length - 1);
    }
    sendCalls.push({ path: endpoint, bearer: new Headers(init.headers).get("authorization") ?? "", body: JSON.parse(String(init.body)) });
    return answer(sends, sendCalls.length - 1);
  }) as unknown as typeof fetch;
  const log = memoryLogger();
  const clock = { now: 1_800_000_000 };
  const sender = new FcmSender(fcmConfigFromEnv(() => ACCOUNT)!, log, fetchFn, () => clock.now);
  return { sender, tokenCalls, sendCalls, log, clock };
}
const OK: Reply = { status: 200, body: { name: "projects/x/messages/1" } };
const logText = (log: { lines: Array<{ event: string; fields?: LogFields }> }) => JSON.stringify(log.lines);
const b64urlDecode = (s: string) =>
  Uint8Array.from(atob(s.replace(/-/g, "+").replace(/_/g, "/") + "===".slice((s.length + 3) % 4)), (c) => c.charCodeAt(0));

// ---------- configuration ----------
Deno.test("FCM: no credentials → no-op that logs and skips", async () => {
  const log = memoryLogger();
  const sender = androidPushFromEnv(log, () => undefined);
  assertEquals(sender instanceof NoopAndroidPushSender, true);
  assertEquals(await sender.send(TARGET, PUSH), { status: "skipped" });
  assertEquals(log.lines.map((l) => l.event), ["push.skipped"]);
});
Deno.test("FCM: unreadable credentials → no-op with one warning that quotes nothing", () => {
  for (const bad of ["{not json secret", "{}", JSON.stringify({ project_id: "../evil", client_email: "a", private_key: "secret" })]) {
    const log = memoryLogger();
    assertEquals(androidPushFromEnv(log, () => bad).configured, false);
    assertEquals(log.lines.map((l) => l.event), ["push.config_invalid"]);
    assert(!logText(log).includes("secret"));
  }
});
Deno.test("FCM: a key that does not load fails softly (no throw, nothing sent)", async () => {
  const log = memoryLogger();
  const sender = new FcmSender({ projectId: PROJECT, clientEmail: "a", privateKeyPem: "nonsense" }, log,
    (() => { throw new Error("must not be called"); }) as unknown as typeof fetch);
  assertEquals((await sender.send(TARGET, PUSH)).status, "failed");
});

// ---------- the request ----------
Deno.test("FCM success: signed token request, then HTTP v1 send; access token reused, then renewed", async () => {
  const g = google([OK]);
  assertEquals(await g.sender.send(TARGET, PUSH), { status: "sent" });
  const form = new URLSearchParams(g.tokenCalls[0]);
  assertEquals(form.get("grant_type"), "urn:ietf:params:oauth:grant-type:jwt-bearer");
  const [h, c, s] = form.get("assertion")!.split(".");
  assertEquals(JSON.parse(new TextDecoder().decode(b64urlDecode(h))), { alg: "RS256", typ: "JWT" });
  assertEquals(JSON.parse(new TextDecoder().decode(b64urlDecode(c))), {
    iss: "sender@example.test", scope: "https://www.googleapis.com/auth/firebase.messaging", // privacy-ok: OAuth scope
    aud: "https://oauth2.googleapis.com/token", iat: 1_800_000_000, exp: 1_800_003_600, // privacy-ok: Google endpoint
  });
  assert(await crypto.subtle.verify("RSASSA-PKCS1-v1_5", pair.publicKey, b64urlDecode(s), new TextEncoder().encode(`${h}.${c}`)));
  assertEquals(g.sendCalls[0].path, `https://fcm.googleapis.com/v1/projects/${PROJECT}/messages:send`); // privacy-ok: Google endpoint
  assertEquals(g.sendCalls[0].bearer, "Bearer at");
  assertEquals(g.sendCalls[0].body, {
    message: {
      fid: FID,
      data: { type: "sos" },
      android: {
        priority: "high", ttl: "3600s", collapse_key: "hard_moment",
        notification: { title_loc_key: "push_sos_title", body_loc_key: "push_sos_none_generic", channel_id: "hard_moment" },
      },
    },
  });
  await g.sender.send({ ...TARGET, kind: "fcm_token" }, PUSH);
  assertEquals(g.sendCalls[1].body.message.token, FID, "a legacy id goes into `token`");
  assertEquals(g.sendCalls[1].body.message.fid, undefined);
  assertEquals(g.tokenCalls.length, 1, "token cached");
  g.clock.now += 3301;
  await g.sender.send(TARGET, PUSH);
  assertEquals(g.tokenCalls.length, 2, "renewed before it expires");
});

// ---------- answers ----------
Deno.test("FCM unregistered: only Google's explicit word deletes an address", async () => {
  assertEquals((await google([fcmError(404, "NOT_FOUND", "UNREGISTERED")]).sender.send(TARGET, PUSH)).status, "unregistered");
  assertEquals((await google([fcmError(400, "INVALID_ARGUMENT", "INVALID_ARGUMENT", "message.fid")]).sender.send(TARGET, PUSH)).status, "unregistered");
  assertEquals((await google([fcmError(404, "NOT_FOUND")]).sender.send(TARGET, PUSH)).status, "failed", "wrong project id");
  assertEquals((await google([fcmError(403, "PERMISSION_DENIED", "SENDER_ID_MISMATCH")]).sender.send(TARGET, PUSH)).status, "skipped",
    "another project's address: final, but kept while our own project is unproven");
  assertEquals((await google([fcmError(400, "INVALID_ARGUMENT", "INVALID_ARGUMENT", "message.android")]).sender.send(TARGET, PUSH)).status, "failed", "our payload is wrong");
  const g = google([OK]);
  assertEquals((await g.sender.send({ ...TARGET, address: "bad address" }, PUSH)).status, "unregistered");
  assertEquals(g.tokenCalls.length + g.sendCalls.length, 0, "a malformed address never reaches the network");
});
Deno.test("FCM 401: one fresh token and one retry, then failed", async () => {
  const good = google([{ status: 401 }, OK]);
  assertEquals((await good.sender.send(TARGET, PUSH)).status, "sent");
  assertEquals([good.tokenCalls.length, good.sendCalls.length], [2, 2]);
  const bad = google([{ status: 401 }]);
  assertEquals((await bad.sender.send(TARGET, PUSH)).status, "failed");
  assertEquals(bad.sendCalls.length, 2);
});
Deno.test("FCM token endpoint refuses: failed, nothing sent, nothing thrown", async () => {
  for (const auth of [{ status: 400, body: { error: "invalid_grant" } }, { status: 200, body: {} }, "down"] as Reply[]) {
    const g = google([OK], [auth]);
    assertEquals((await g.sender.send(TARGET, PUSH)).status, "failed");
    assertEquals(g.sendCalls.length, 0);
  }
});
Deno.test("FCM 429: pauses at once, honours Retry-After (at most 15 min), then works again", async () => {
  const g = google([{ status: 429, headers: { "retry-after": "120" } }, OK]);
  assertEquals((await g.sender.send(TARGET, PUSH)).status, "failed");
  g.clock.now += 119;
  assertEquals((await g.sender.send(TARGET, PUSH)).status, "failed");
  assertEquals(g.sendCalls.length, 1, "no request while paused");
  g.clock.now += 1;
  assertEquals((await g.sender.send(TARGET, PUSH)).status, "sent");
  const long = google([{ status: 429, headers: { "retry-after": "999999" } }, OK]);
  await long.sender.send(TARGET, PUSH);
  long.clock.now += 900;
  assertEquals((await long.sender.send(TARGET, PUSH)).status, "sent");
});
Deno.test("FCM 5xx / network down: one hiccup does not pause, three in a row do", async () => {
  for (const r of [fcmError(503, "UNAVAILABLE", "UNAVAILABLE"), { status: 500 }, "down"] as Reply[]) {
    const g = google([r]);
    for (let i = 0; i < 5; i++) assertEquals((await g.sender.send(TARGET, PUSH)).status, "failed");
    assertEquals(g.sendCalls.length, 3);
    const once = google([r, OK]);
    await once.sender.send(TARGET, PUSH);
    assertEquals((await once.sender.send(TARGET, PUSH)).status, "sent");
  }
});
Deno.test("FCM: an address of another Firebase project never pauses the sender (review B3-2 #3)", async () => {
  const mismatch = fcmError(403, "PERMISSION_DENIED", "SENDER_ID_MISMATCH");
  const g = google([mismatch, mismatch, mismatch, mismatch, OK, OK, OK]);
  for (let i = 0; i < 4; i++) assertEquals((await g.sender.send(TARGET, PUSH)).status, "skipped", "settled, not retried");
  for (let i = 0; i < 3; i++) assertEquals((await g.sender.send({ ...TARGET, address: FID2 }, PUSH)).status, "sent", "healthy addresses still go out");
  assertEquals(g.sendCalls.length, 7, "no send was held back");
  // once our project is proven by a delivery, a mismatching address is deleted
  const after = google([OK, mismatch]);
  assertEquals((await after.sender.send(TARGET, PUSH)).status, "sent");
  assertEquals((await after.sender.send({ ...TARGET, address: FID2 }, PUSH)).status, "unregistered");
  // other answers about one address (4xx) are retried later but do not pause either
  for (const r of [fcmError(404, "NOT_FOUND"), fcmError(400, "INVALID_ARGUMENT", "INVALID_ARGUMENT", "message.android"), { status: 403 }] as Reply[]) {
    const o = google([r, r, r, r, OK]);
    for (let i = 0; i < 4; i++) assertEquals((await o.sender.send(TARGET, PUSH)).status, "failed");
    assertEquals((await o.sender.send(TARGET, PUSH)).status, "sent", "not paused");
    assertEquals(o.sendCalls.length, 5);
  }
});
Deno.test("drain: another project's address settles the row and does not delay the others", async () => {
  const mismatch = fcmError(403, "PERMISSION_DENIED", "SENDER_ID_MISMATCH");
  const g = google([mismatch, mismatch, mismatch, OK]);
  const f = fakeDeps({ androidPush: g.sender,
    tokens: { [BOB]: [TARGET, { ...TARGET, address: FID2 }] }, outbox: [row("partner_paired")] });
  const d = await drainOutbox(f.deps, ALICE);
  assertEquals(d.retry, 0, "a mismatch is final for this message");
  assertEquals(f.deletedAddresses, [], "not deleted while no send has worked yet");
});
Deno.test("FCM logs: no address, token, project, account or server text", async () => {
  const all: string[] = [];
  for (const r of [OK, fcmError(404, "NOT_FOUND", "UNREGISTERED"), fcmError(500, "INTERNAL", "INTERNAL"), { status: 401 }, "down"] as Reply[]) {
    const g = google([r]);
    await g.sender.send(TARGET, PUSH);
    all.push(logText(g.log));
  }
  for (const secret of [FID, "\"at\"", PROJECT, "example.test", "refused", "PRIVATE"]) assert(!all.join().includes(secret), secret);
});

// ---------- payload ----------
/** One message of every type, with the most telling content each can carry. */
const MESSAGES: Message[] = [
  { type: "unlock_requested", requestId: ID, moduleKind: "gambling", minutes: 15 },
  { type: "unlock_approved", requestId: ID, moduleKind: "gambling", minutes: 15 },
  { type: "unlock_denied", requestId: ID, moduleKind: "porn" },
  { type: "unlock_expired", requestId: ID, moduleKind: "porn" },
  { type: "weakening_requested", requestId: ID, moduleKind: "porn", change: "lower_level", from: "lockdown", to: "nudge" },
  { type: "weakening_approved", requestId: ID, moduleKind: "porn" },
  { type: "weakening_denied", requestId: ID, moduleKind: "porn" },
  { type: "weakening_expired", requestId: ID, moduleKind: "porn" },
  { type: "partner_paired" },
  { type: "partner_back_requested", requestId: ID },
  { type: "partner_unpaired" },
  { type: "auth_revoked", eventId: ID },
  { type: "web_blocker_off", eventId: ID },
  { type: "heartbeat_missing", eventId: ID, thresholdHours: 36 },
  { type: "back_online", eventId: ID },
  { type: "protection_restored", eventId: ID },
  { type: "module_weakened", eventId: ID, moduleKind: "gambling", change: "web_filter_off", from: null, to: null },
  { type: "weakening_started", eventId: ID, moduleKind: "gambling", change: "disable_module", from: null, to: null },
  { type: "weakening_cancelled", eventId: ID, moduleKind: "gambling", change: "disable_module", from: null, to: null },
  { type: "threshold_raised", eventId: ID, fromHours: 24, toHours: 36 },
  { type: "sos", moduleKind: "gambling" },
  { type: "squad_member_joined" },
  { type: "squad_rough_week" },
  { type: "squad_cheer" },
  { type: "squad_removed" },
  { type: "squad_week_complete", weekCount: 4 },
];
Deno.test("Android payload: keys, channels and priority equal backend/android-push-keys.json", async () => {
  const file = JSON.parse(await Deno.readTextFile(new URL("../../../android-push-keys.json", import.meta.url)));
  const actual = Object.fromEntries(MESSAGES.map((m) => {
    const p = buildAndroidPush(m);
    return [m.type, { body: p.bodyKey, ...(p.titleKey ? { title: p.titleKey } : {}), channel: p.channel, high: p.high }];
  }));
  assertEquals(file.messages, actual);
});
Deno.test("Android payload: nothing personal, no number, no kind, no change — whatever the person shares", () => {
  for (const m of MESSAGES) {
    const p = buildAndroidPush(m);
    assertEquals(Object.keys(p.data).filter((k) => !["type", "request_id", "event_id"].includes(k)), []);
    const { strings } = walk(p);
    for (const word of [...MODULE_KINDS, ...WEAKEN_CHANGES, "nudge", "commit", "lockdown", "web_blocker"]) {
      assert(!strings.some((s) => s.includes(word)), `${m.type}: ${word}`);
    }
    assert(/^push_[a-z_]+$/.test(p.bodyKey));
    assert(p.ttlSeconds <= 86400);
  }
  assert(new Set(MESSAGES.map((m) => buildAndroidPush(m).collapseKey)).size <= 4, "Google keeps at most 4 collapse keys per phone");
});

// ---------- mixed devices ----------
const IPHONE = { token: "b".repeat(64), env: "production" as const };
const mixed = (push: FakePush, androidPush: FakeAndroidPush | NoopAndroidPushSender | FcmSender, over = {}) =>
  fakeDeps({ push, androidPush, tokens: { [BOB]: [TARGET, IPHONE] }, outbox: [row("sos", { module_kind: "gambling", ...over })] });

Deno.test("drain: iPhone and Android each get their own payload", async () => {
  const android = new FakeAndroidPush();
  const f = mixed(new FakePush(), android);
  const d = await drainOutbox(f.deps, ALICE);
  assertEquals([d.targets, d.sent, d.retry], [2, 2, 0]);
  assertEquals(f.push.sent.length, 1);
  assert(JSON.stringify(f.push.sent[0].payload).includes("Alice"), "the iPhone text is unchanged");
  assertEquals(android.sent.map((s) => s.target.address), [FID]);
  assert(!JSON.stringify(android.sent).includes("Alice"));
});
Deno.test("drain: no Google credentials → the row is done and the iPhone got it", async () => {
  const f = mixed(new FakePush(), new NoopAndroidPushSender(memoryLogger()));
  const d = await drainOutbox(f.deps, ALICE);
  assertEquals([d.sent, d.retry], [1, 0]);
  assertEquals(f.calls.at(-1)!.args, { p_sent: [1], p_retry: [] });
  const only = fakeDeps({ androidPush: new NoopAndroidPushSender(memoryLogger()), tokens: { [BOB]: [TARGET] }, outbox: [row("sos")] });
  assertEquals((await drainOutbox(only.deps, ALICE)).retry, 0, "an Android-only person does not block the queue either");
});
Deno.test("drain: Google down → only Android is retried, the iPhone does not ring again", async () => {
  const f = mixed(new FakePush(), new FakeAndroidPush("failed"));
  assertEquals((await drainOutbox(f.deps, ALICE)).retry, 1);
  assertEquals(f.calls.slice(-2).map((c) => [c.fn, c.args]), [
    ["limit_notification_platform", { p_ids: [1], p_platform: "android" }],
    ["finish_notifications", { p_sent: [], p_retry: [1] }],
  ]);
  const again = mixed(new FakePush(), new FakeAndroidPush(), { only_platform: "android" });
  assertEquals((await drainOutbox(again.deps, ALICE)).sent, 1);
  assertEquals(again.push.sent.length, 0);
});
Deno.test("drain: Apple down → only the iPhone is retried; both down or iPhones only → the whole row as before", async () => {
  const limits = (f: ReturnType<typeof mixed>) => f.calls.filter((c) => c.fn === "limit_notification_platform").map((c) => c.args.p_platform);
  const apple = mixed(new FakePush("failed"), new FakeAndroidPush());
  await drainOutbox(apple.deps, ALICE);
  assertEquals(limits(apple), ["ios"]);
  const both = mixed(new FakePush("failed"), new FakeAndroidPush("failed"));
  await drainOutbox(both.deps, ALICE);
  assertEquals(limits(both), []);
  const iphones = fakeDeps({ push: new FakePush("failed"), outbox: [row("sos")] });
  await drainOutbox(iphones.deps, ALICE);
  assertEquals(iphones.calls.map((c) => c.fn), ["claim_notifications", "finish_notifications"]);
});
Deno.test("drain: an unregistered Android address is deleted, the iPhone token stays", async () => {
  const f = fakeDeps({ androidPush: google([fcmError(404, "NOT_FOUND", "UNREGISTERED")]).sender,
    tokens: { [BOB]: [IPHONE, TARGET, { ...TARGET, address: FID2 }] }, outbox: [row("partner_paired")] });
  assertEquals((await drainOutbox(f.deps, ALICE)).retry, 0);
  assertEquals(f.deletedAddresses, [FID, FID2]);
  assertEquals(f.deleted, []);
});
Deno.test("every outbox type the database can queue maps to an Android push", () => {
  for (const m of MESSAGES) {
    const r = row(m.type, { request_id: ID, event_id: ID, module_kind: "gambling", weaken_change: "disable_module", minutes: 15,
      hours_from: 24, hours_to: 36, week_count: 4 });
    assertEquals(buildAndroidPush(outboxMessage(r)!).bodyKey, buildAndroidPush(m).bodyKey, m.type);
  }
});

// ---------- revoke-apple with other sign-in methods ----------
Deno.test("appleSubOf: Apple only, Google only, both, none, ambiguous", () => {
  const apple = { id: "a", provider: "apple", identity_data: { sub: "a" } };
  const googleId = { id: "g", provider: "google", identity_data: { sub: "g" } };
  assertEquals(appleSubOf([apple]), "a");
  assertEquals(appleSubOf([googleId]), null, "→ 409 not_apple_user, the app goes on with the deletion");
  assertEquals(appleSubOf([googleId, apple]), "a");
  assertEquals(appleSubOf([{ id: "a", provider: "apple" }]), "a", "falls back to the provider id");
  assertEquals(appleSubOf([apple, { ...apple, id: "a2" }]), null);
  assertEquals(appleSubOf(undefined), null);
});
