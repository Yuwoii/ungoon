// Handler tests with fake deps: auth, validation, DB error mapping, outbox draining (push routing, lease
// settlement, retries) and log privacy.
import { assert, assertEquals } from "jsr:@std/assert@1";
import { handle as heartbeat } from "../heartbeat/handler.ts";
import { handle as pairing } from "../pairing/handler.ts";
import { handle as sos } from "../sos/handler.ts";
import { handle as tamperReport } from "../tamper-report/handler.ts";
import { handle as watchdog } from "../tamper-watchdog/handler.ts";
import { handle as unlockRequest } from "../unlock-request/handler.ts";
import { handle as unlockRespond } from "../unlock-respond/handler.ts";
import { MODULE_KINDS } from "../_shared/validate.ts";
import { ALICE, BOB, CLEO, fakeDeps, FakePush, post, row, walk } from "./fakes.ts";

const REQ_ROW = {
  id: "0000000a-0000-4000-8000-00000000000a", requester_id: ALICE, partner_id: BOB,
  partnership_id: "0000000f-0000-4000-8000-00000000000f", request_kind: "unlock", module_kind: "gaming", module_slot: 0,
  level: "lockdown", requested_minutes: 15, weaken_change: null, level_to: null, reason_code: "work", status: "pending",
  granted_minutes: null, created_at: "2026-12-03T10:00:00Z", expires_at: "2026-12-03T10:30:00Z", responded_at: null,
};
const locKey = (p: Record<string, unknown>) => (p.aps as { alert: { "loc-key": string } }).alert["loc-key"];
const finish = (calls: Array<{ fn: string; args: Record<string, unknown> }>) =>
  calls.find((c) => c.fn === "finish_notifications")?.args;

// ---------- unlock-request ----------
Deno.test("unlock-request: 401 without bearer, 405 on GET, 400 on unknown field", async () => {
  const f = fakeDeps();
  assertEquals((await unlockRequest(post({}, {}), f.deps)).status, 401);
  assertEquals((await unlockRequest(new Request("http://x", { headers: { authorization: "Bearer x" } }), f.deps)).status, 405);
  const r = await unlockRequest(post({ module_kind: "gaming", level: "lockdown", requested_minutes: 15, app: "Steam" }), f.deps);
  assertEquals([r.status, await r.json()], [400, { error: "invalid_input", field: "app" }]);
  assertEquals(f.calls.length, 0, "nothing reaches the database");
});
Deno.test("unlock-request: rate limit from the DB maps to 429 (UR-4)", async () => {
  const f = fakeDeps({ userRpc: () => ({ data: null, error: { message: "UG_TOO_SOON" } }) });
  const r = await unlockRequest(post({ module_kind: "gaming", level: "lockdown", requested_minutes: 15 }), f.deps);
  assertEquals([r.status, await r.json()], [429, { error: "too_soon" }]);
  assertEquals(f.push.sent.length, 0);
});
Deno.test("unlock-request: creates via RPC as the user and drains the partner push the DB queued (UR-2)", async () => {
  const f = fakeDeps({
    userRpc: (fn) => fn === "create_unlock_request" ? { data: REQ_ROW, error: null } : { data: null, error: null },
    outbox: [row("unlock_requested", { id: 7, request_id: REQ_ROW.id, module_kind: "gaming", minutes: 15 })],
  });
  const r = await unlockRequest(post({ module_kind: "gaming", level: "lockdown", requested_minutes: 15, reason_code: "work" }), f.deps);
  assertEquals(r.status, 201);
  const body = await r.json();
  assertEquals([body.request.status, body.push.sent], ["pending", 1]);
  assertEquals(f.calls[0].args, { p_module_kind: "gaming", p_module_slot: 0, p_level: "lockdown", p_requested_minutes: 15, p_reason_code: "work" });
  assertEquals(f.calls[1], { kind: "service", fn: "claim_notifications", args: { p_subject: ALICE, p_limit: 200 } });
  assertEquals(f.push.sent[0].target.token, "b".repeat(64), "sent to bob's device");
  assertEquals(locKey(f.push.sent[0].payload), "push.unlock_requested.gaming");
  assertEquals(finish(f.calls), { p_sent: [7], p_retry: [] });
});
Deno.test("unlock-request: LV-11 weakening request goes to create_weakening_request", async () => {
  const f = fakeDeps({ userRpc: () => ({ data: { ...REQ_ROW, request_kind: "weakening", requested_minutes: null,
    weaken_change: "lower_level", level_to: "commit" }, error: null }) });
  const r = await unlockRequest(post({ request_kind: "weakening", module_kind: "gaming", level: "lockdown",
    weaken_change: "lower_level", level_to: "commit" }), f.deps);
  assertEquals(r.status, 201);
  assertEquals(f.calls[0].fn, "create_weakening_request");
  assertEquals(f.calls[0].args.p_weaken_change, "lower_level");
});
Deno.test("unlock-request: a failed push stays queued for the watchdog (lease released)", async () => {
  const f = fakeDeps({
    push: new FakePush("failed"),
    userRpc: () => ({ data: REQ_ROW, error: null }),
    outbox: [row("unlock_requested", { id: 7, request_id: REQ_ROW.id, module_kind: "gaming", minutes: 15 })],
  });
  assertEquals((await unlockRequest(post({ module_kind: "gaming", level: "lockdown", requested_minutes: 15 }), f.deps)).status, 201);
  assertEquals(finish(f.calls), { p_sent: [], p_retry: [7] });
});

// ---------- unlock-respond ----------
Deno.test("unlock-respond: approval drains the requester push with the partner's name", async () => {
  const f = fakeDeps({
    userRpc: (_fn, args) => ({ data: { ...REQ_ROW, status: "approved", granted_minutes: args.p_granted_minutes ?? 15, responded_at: "2026-12-03T10:01:00Z" }, error: null }),
    outbox: [row("unlock_approved", { id: 3, recipient_id: ALICE, subject_id: BOB, module_owner_id: ALICE,
      request_id: REQ_ROW.id, module_kind: "gaming", minutes: 30 })],
  });
  const r = await unlockRespond(post({ request_id: REQ_ROW.id, decision: "approve", granted_minutes: 30 }), f.deps);
  assertEquals(r.status, 200);
  assertEquals((await r.json()).request.granted_minutes, 30);
  assertEquals(f.calls[1].args.p_subject, BOB, "drains rows the answering partner caused");
  assertEquals(f.push.sent[0].target.token, "a".repeat(64));
  const p = f.push.sent[0].payload as { aps: { alert: { "loc-key": string; "loc-args": string[] } } };
  assertEquals(p.aps.alert["loc-key"], "push.unlock_approved.gaming");
  assertEquals(p.aps.alert["loc-args"], ["Bob", "30"]);
});
Deno.test("unlock-respond: PA-8 without consent the reply to the partner names no module", async () => {
  const f = fakeDeps({
    names: { [ALICE]: { displayName: "Alice", discreet: false, overall: true }, [BOB]: { displayName: "Bob", discreet: false } },
    userRpc: () => ({ data: { ...REQ_ROW, status: "approved", granted_minutes: 15, module_kind: null, module_slot: null, level: null }, error: null }),
  });
  const r = await unlockRespond(post({ request_id: REQ_ROW.id, decision: "approve" }), f.deps);
  const { request } = await r.json();
  assertEquals([r.status, request.status, request.granted_minutes], [200, "approved", 15]);
  assertEquals([request.module_kind, request.module_slot, request.level, request.weaken_change, request.level_to],
    [null, null, null, null, null]);
});
Deno.test("unlock-respond: not-your-request and expired map to 404 / 410", async () => {
  for (const [msg, status] of [["UG_NOT_FOUND", 404], ["UG_EXPIRED", 410], ["UG_NOT_PENDING", 409]] as const) {
    const f = fakeDeps({ userRpc: () => ({ data: null, error: { message: msg } }) });
    assertEquals((await unlockRespond(post({ request_id: REQ_ROW.id, decision: "deny" }), f.deps)).status, status);
  }
});

// ---------- heartbeat ----------
const HB = {
  device_id: "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa", sent_at: "2026-12-03T10:00:00Z", auth_status: "approved",
  shields_expected_count: 3, shields_applied_count: 3, enabled_lockdown_count: 2, app_version: "0.1.0",
};
Deno.test("heartbeat: quiet check-in sends nothing and claims nothing", async () => {
  const f = fakeDeps({ userRpc: () => ({ data: { ok: true, user_id: ALICE, notifications: [] }, error: null }) });
  const r = await heartbeat(post(HB), f.deps);
  assertEquals([r.status, await r.json()], [200, { ok: true, notifications: [] }]);
  assertEquals(f.push.sent.length, 0);
  assert(!f.calls.some((c) => c.fn === "claim_notifications"));
});
Deno.test("heartbeat: queued back_online + auth_revoked are delivered to the partner and settled", async () => {
  const f = fakeDeps({
    userRpc: () => ({ data: { ok: true, user_id: ALICE, notifications: [
      { type: "back_online", event_id: "e1" }, { type: "auth_revoked", event_id: "e2" }] }, error: null }),
    outbox: [row("back_online", { id: 1, event_id: "e1" }), row("auth_revoked", { id: 2, event_id: "e2" })],
  });
  await heartbeat(post({ ...HB, auth_status: "denied" }), f.deps);
  assertEquals(f.push.sent.map((s) => locKey(s.payload)), ["push.back_online", "push.auth_revoked"]);
  assertEquals(finish(f.calls), { p_sent: [1, 2], p_retry: [] });
});
Deno.test("heartbeat: web_blocker_state goes to the RPC only when the app sent it (note 09 §8)", async () => {
  const quiet = () => ({ data: { ok: true, user_id: ALICE, notifications: [] }, error: null });
  const old = fakeDeps({ userRpc: quiet });
  await heartbeat(post(HB), old.deps);
  assert(!("p_web_blocker_state" in old.calls[0].args), "app before build 5: same RPC call as before");
  for (const state of ["not_set_up", "on", "off", "fault"]) {
    const f = fakeDeps({ userRpc: quiet });
    const r = await heartbeat(post({ ...HB, web_blocker_state: state }), f.deps);
    assertEquals(r.status, 200);
    assertEquals(f.calls[0].args.p_web_blocker_state, state);
  }
  const bad = fakeDeps({ userRpc: quiet });
  const r = await heartbeat(post({ ...HB, web_blocker_state: "some list" }), bad.deps);
  assertEquals(r.status, 400);
  assertEquals(bad.calls.length, 0);
});
Deno.test("heartbeat: platform goes to the RPC only when the app sent it (B3)", async () => {
  const quiet = () => ({ data: { ok: true, user_id: ALICE, notifications: [] }, error: null });
  const iphone = fakeDeps({ userRpc: quiet });
  await heartbeat(post(HB), iphone.deps);
  assert(!("p_platform" in iphone.calls[0].args), "installed iPhone app: same RPC call as before");
  const android = fakeDeps({ userRpc: quiet });
  assertEquals((await heartbeat(post({ ...HB, platform: "android" }), android.deps)).status, 200);
  assertEquals(android.calls[0].args.p_platform, "android");
  const bad = fakeDeps({ userRpc: quiet });
  assertEquals((await heartbeat(post({ ...HB, platform: "Pixel 9" }), bad.deps)).status, 400);
  assertEquals(bad.calls.length, 0);
});
Deno.test("heartbeat: queued web_blocker_off and its restore are delivered to the partner and settled", async () => {
  const off = fakeDeps({
    userRpc: () => ({ data: { ok: true, user_id: ALICE, notifications: [{ type: "web_blocker_off", event_id: "e3" }] }, error: null }),
    outbox: [row("web_blocker_off", { id: 3, event_id: "e3" })],
  });
  const r = await heartbeat(post({ ...HB, web_blocker_state: "off" }), off.deps);
  assertEquals(await r.json(), { ok: true, notifications: ["web_blocker_off"] });
  assertEquals(off.push.sent.map((s) => locKey(s.payload)), ["push.web_blocker_off"]);
  assertEquals(off.push.sent[0].payload.ungoon, { type: "web_blocker_off", event_id: "e3" });
  assertEquals(finish(off.calls), { p_sent: [3], p_retry: [] });
  const on = fakeDeps({
    userRpc: () => ({ data: { ok: true, user_id: ALICE, notifications: [{ type: "protection_restored", event_id: "e3" }] }, error: null }),
    outbox: [row("protection_restored", { id: 4, event_id: "e3" })],
  });
  await heartbeat(post({ ...HB, web_blocker_state: "on" }), on.deps);
  assertEquals(on.push.sent.map((s) => locKey(s.payload)), ["push.protection_restored"]);
});

// ---------- tamper-report ----------
const WEAKENED = { kind: "module_weakened", detected_at: "2026-12-03T10:00:00Z", module_kind: "gambling",
  weaken_change: "lower_level", level_from: "lockdown", level_to: "commit" };
const WEAK_ROW = row("module_weakened", { id: 9, event_id: "e9", module_kind: "gambling", weaken_change: "lower_level",
  level_from: "lockdown", level_to: "commit" });
Deno.test("tamper-report: weakening alert drained to the partner (TA-4)", async () => {
  const f = fakeDeps({ userRpc: () => ({ data: { ok: true, user_id: ALICE, event_id: "e9", notify: true }, error: null }), outbox: [WEAK_ROW] });
  const r = await tamperReport(post(WEAKENED), f.deps);
  assertEquals([r.status, (await r.json()).pushed], [201, 1]);
  assertEquals(locKey(f.push.sent[0].payload), "push.module_weakened.gambling.lower_level.lockdown_commit");
  assertEquals(f.calls[0].args.p_weaken_change, "lower_level");
});
Deno.test("tamper-report: web filter off is reportable and pushed (TA-4, every weakening)", async () => {
  const f = fakeDeps({ userRpc: () => ({ data: { ok: true, user_id: ALICE, event_id: "e8", notify: true }, error: null }),
    outbox: [row("module_weakened", { id: 8, event_id: "e8", module_kind: "porn", weaken_change: "web_filter_off" })] });
  const r = await tamperReport(post({ kind: "module_weakened", detected_at: "2026-12-03T10:00:00Z", module_kind: "porn", weaken_change: "web_filter_off" }), f.deps);
  assertEquals(r.status, 201);
  assertEquals(locKey(f.push.sent[0].payload), "push.module_weakened.porn.web_filter_off");
});
Deno.test("tamper-report: web_blocker_off is reportable with the time only and pushed (note 09 §8)", async () => {
  const f = fakeDeps({ userRpc: () => ({ data: { ok: true, user_id: ALICE, event_id: "e7", notify: true }, error: null }),
    outbox: [row("web_blocker_off", { id: 7, event_id: "e7" })] });
  const r = await tamperReport(post({ kind: "web_blocker_off", detected_at: "2026-12-03T10:00:00Z" }), f.deps);
  assertEquals([r.status, (await r.json()).pushed], [201, 1]);
  assertEquals(f.calls[0].args, { p_kind: "web_blocker_off", p_detected_at: "2026-12-03T10:00:00.000Z", p_module_kind: null,
    p_module_slot: null, p_weaken_change: null, p_level_from: null, p_level_to: null, p_effective_at: null,
    p_mismatch_count: null });
  assertEquals(locKey(f.push.sent[0].payload), "push.web_blocker_off");
  const bad = await tamperReport(post({ kind: "web_blocker_off", detected_at: "2026-12-03T10:00:00Z", module_kind: "porn" }), f.deps);
  assertEquals(bad.status, 400);
});
Deno.test("tamper-report: a transient push failure leaves the row for the watchdog retry", async () => {
  const f = fakeDeps({ push: new FakePush("failed"), userRpc: () => ({ data: { ok: true, user_id: ALICE, event_id: "e9", notify: true }, error: null }), outbox: [WEAK_ROW] });
  await tamperReport(post(WEAKENED), f.deps);
  assertEquals(finish(f.calls), { p_sent: [], p_retry: [9] });
});
Deno.test("tamper-report: discreet / overall module owner → no kind in the push (PR-5, PA-4)", async () => {
  for (const names of [{ [ALICE]: { displayName: "Alice", discreet: true } }, { [ALICE]: { displayName: "Alice", discreet: false, overall: true } }]) {
    const f = fakeDeps({ names, userRpc: () => ({ data: { ok: true, user_id: ALICE, event_id: "e9", notify: true }, error: null }), outbox: [WEAK_ROW] });
    await tamperReport(post(WEAKENED), f.deps);
    const { strings } = walk(f.push.sent[0].payload);
    assert(!strings.some((s) => s.includes("gambling")));
  }
});
Deno.test("tamper-report: notify=false (no partner / self-check) → nothing claimed", async () => {
  const f = fakeDeps({ userRpc: () => ({ data: { ok: true, user_id: ALICE, event_id: "e9", notify: false }, error: null }) });
  await tamperReport(post({ kind: "selfcheck_mismatch", detected_at: "2026-12-03T10:00:00Z", mismatch_count: 2 }), f.deps);
  assertEquals(f.push.sent.length, 0);
  assert(!f.calls.some((c) => c.fn === "claim_notifications"));
});

// ---------- sos ----------
Deno.test("sos: opt-in module kind only; push drained to the partner (SO-4)", async () => {
  const f = fakeDeps({ userRpc: () => ({ data: { ok: true, user_id: ALICE, sos_id: "s1", partners: 1 }, error: null }),
    outbox: [row("sos", { id: 4 })] });
  const r = await sos(post({}), f.deps);
  assertEquals([r.status, (await r.json()).push.sent], [201, 1]);
  assertEquals(f.calls[0].args, { p_module_kind: null });
  assertEquals(locKey(f.push.sent[0].payload), "push.sos.none");
  assertEquals((await sos(post({ reason: "x" }), fakeDeps().deps)).status, 400);
  const g = fakeDeps({ userRpc: () => ({ data: null, error: { message: "UG_TOO_SOON" } }) });
  assertEquals((await sos(post({}), g.deps)).status, 429);
});

// ---------- tamper-watchdog ----------
const SECRET = "f".repeat(64);
const cron = (s = SECRET) => post({}, { "x-ungoon-cron-secret": s });
const SCAN = { expired_unlocks: 1, new_silence_events: 1, pruned: 0 };
Deno.test("watchdog: rejects missing / wrong cron secret before scanning", async () => {
  const f = fakeDeps({ serviceRpc: (fn) => ({ data: fn === "verify_cron_secret" ? false : {}, error: null }) });
  assertEquals((await watchdog(post({}, {}), f.deps)).status, 401);
  assertEquals((await watchdog(cron(), f.deps)).status, 401);
  assert(!f.calls.some((c) => c.fn === "watchdog_scan"));
});
Deno.test("watchdog: scans, then drains EVERY queued row (incl. ones queued by direct RPC calls)", async () => {
  const outbox = [
    row("unlock_expired", { id: 1, recipient_id: ALICE, request_id: "r1", module_kind: "porn" }),
    row("heartbeat_missing", { id: 2, event_id: "e1", minutes: 36 }),
    row("partner_unpaired", { id: 3, subject_id: CLEO, module_owner_id: CLEO }), // queued by a direct /rest/v1/rpc call
  ];
  const f = fakeDeps({
    serviceRpc: (fn, args) => ({
      data: fn === "verify_cron_secret" ? true : fn === "watchdog_scan" ? SCAN
        : fn === "claim_notifications" ? (args.p_subject == null ? outbox : []) : 3,
      error: null,
    }),
  });
  const r = await watchdog(cron(), f.deps);
  assertEquals(await r.json(), { expired_unlocks: 1, new_silence_events: 1, pruned: 0, notified: 3, retry_later: 0 });
  assertEquals(f.push.sent.map((s) => locKey(s.payload)), ["push.unlock_expired.porn", "push.heartbeat_missing", "push.partner_unpaired"]);
  assertEquals(finish(f.calls), { p_sent: [1, 2, 3], p_retry: [] });
});
Deno.test("watchdog: nothing queued → nothing sent (idempotent second run)", async () => {
  const f = fakeDeps({
    serviceRpc: (fn) => ({ data: fn === "verify_cron_secret" ? true : fn === "watchdog_scan" ? { ...SCAN, expired_unlocks: 0, new_silence_events: 0 } : [], error: null }),
  });
  assertEquals(await (await watchdog(cron(), f.deps)).json(), { expired_unlocks: 0, new_silence_events: 0, pruned: 0, notified: 0, retry_later: 0 });
  assertEquals(f.push.sent.length, 0);
  assert(!f.calls.some((c) => c.fn === "finish_notifications"));
});
Deno.test("watchdog: failed push → retry_later, lease released", async () => {
  const f = fakeDeps({
    push: new FakePush("failed"),
    serviceRpc: (fn) => ({ data: fn === "verify_cron_secret" ? true : fn === "watchdog_scan" ? SCAN
      : fn === "claim_notifications" ? [row("auth_revoked", { id: 5, event_id: "e1" })] : 1, error: null }),
  });
  assertEquals((await (await watchdog(cron(), f.deps)).json()).retry_later, 1);
  assertEquals(finish(f.calls), { p_sent: [], p_retry: [5] });
});

// ---------- pairing ----------
Deno.test("pairing: create_invite returns the code once", async () => {
  const f = fakeDeps({ userRpc: () => ({ data: [{ invite_code: "ABCDEFGH", expires_at: "2026-12-04T10:00:00Z" }], error: null }) });
  const r = await pairing(post({ action: "create_invite" }), f.deps);
  assertEquals([r.status, await r.json()], [201, { invite_code: "ABCDEFGH", expires_at: "2026-12-04T10:00:00Z" }]);
});
Deno.test("pairing: accept errors map without enumeration; success drains the inviter push", async () => {
  for (const [err, status] of [["invalid_code", 404], ["rate_limited", 429], ["partner_limit", 409], ["unverified_account", 403]] as const) {
    const f = fakeDeps({ userRpc: () => ({ data: { ok: false, error: err }, error: null }) });
    const r = await pairing(post({ action: "accept", code: "ABCDEFGH" }), f.deps);
    assertEquals([r.status, (await r.json()).error], [status, err]);
  }
  const f = fakeDeps({
    userRpc: () => ({ data: { ok: true, partnership_id: "p", requester_id: ALICE, partner_id: BOB, mutual: false }, error: null }),
    outbox: [row("partner_paired", { id: 1, recipient_id: ALICE, subject_id: BOB, module_owner_id: BOB })],
  });
  assertEquals((await pairing(post({ action: "accept", code: "ABCDEFGH" }), f.deps)).status, 200);
  assertEquals(f.push.sent[0].target.token, "a".repeat(64));
  assertEquals((f.push.sent[0].payload as { aps: { alert: { "loc-args": string[] } } }).aps.alert["loc-args"], ["Bob"]);
});
Deno.test("pairing: lookup names the inviter (P4-Confirm), maps refusals like accept, never pushes", async () => {
  const calls: Array<[string, Record<string, unknown>]> = [];
  const f = fakeDeps({ userRpc: (fn, args) => {
    calls.push([fn, args]);
    return { data: { ok: true, status: "ok", display_name: "Alex", expires_at: "2026-12-11T10:00:00Z" }, error: null };
  } });
  const r = await pairing(post({ action: "lookup", code: "ABCDEFGH" }), f.deps);
  // A database without `kind` (before Squads K1) is a partner code.
  assertEquals([r.status, await r.json()], [200, { kind: "partner", status: "ok", display_name: "Alex", expires_at: "2026-12-11T10:00:00Z" }]);
  assertEquals(calls, [["lookup_invite", { p_code: "ABCDEFGH" }]]);
  assertEquals(f.push.sent.length, 0);
  for (const st of ["self_pairing", "inviter_has_partner", "partner_limit"]) {
    const g = fakeDeps({ userRpc: () => ({ data: { ok: true, status: st, display_name: "Alex", expires_at: "2026-12-11T10:00:00Z" }, error: null }) });
    const rr = await pairing(post({ action: "lookup", code: "ABCDEFGH" }), g.deps);
    assertEquals([rr.status, (await rr.json()).status], [200, st]);
  }
  for (const [err, status] of [["invalid_code", 404], ["unverified_account", 403]] as const) {
    const g = fakeDeps({ userRpc: () => ({ data: { ok: false, error: err }, error: null }) });
    const rr = await pairing(post({ action: "lookup", code: "ABCDEFGH" }), g.deps);
    assertEquals([rr.status, await rr.json()], [status, { error: err }]);
    // the refusal is logged under `error` (never `code`, which reads like the invite code)
    const line = g.log.lines.find((l) => l.event === "pairing.lookup_refused");
    assertEquals([line?.error, line && "code" in line], [err, false]);
  }
  const h = fakeDeps({ userRpc: () => ({ data: { ok: false, error: "rate_limited", retry_at: "2026-12-10T15:20:00Z" }, error: null }) });
  const rl = await pairing(post({ action: "lookup", code: "ABCDEFGH" }), h.deps);
  assertEquals([rl.status, await rl.json()], [429, { error: "rate_limited", retry_at: "2026-12-10T15:20:00Z" }]);
  // shape: code required, no extra keys, no display name ever leaks into the logs
  assertEquals((await pairing(post({ action: "lookup" }), f.deps)).status, 400);
  assertEquals((await pairing(post({ action: "lookup", code: "ABCDEFGH", name: "x" }), f.deps)).status, 400);
  assertEquals(JSON.stringify([...f.log.lines, ...h.log.lines]).includes("Alex"), false);
});
Deno.test("pairing: end drains the unpair push only when the pairing was active (PA-5)", async () => {
  const f = fakeDeps({
    userRpc: () => ({ data: { ok: true, was_active: true, ended_by_role: "partner", counterpart_id: ALICE, caller_id: BOB, requester_id: ALICE }, error: null }),
    outbox: [row("partner_unpaired", { id: 1, recipient_id: ALICE, subject_id: BOB, module_owner_id: BOB })],
  });
  await pairing(post({ action: "end", partnership_id: "0000000f-0000-4000-8000-00000000000f" }), f.deps);
  assertEquals(locKey(f.push.sent[0].payload), "push.partner_unpaired");
  const g = fakeDeps({ userRpc: () => ({ data: { ok: true, was_active: false, ended_by_role: "requester", counterpart_id: null, caller_id: ALICE, requester_id: ALICE }, error: null }) });
  await pairing(post({ action: "end", partnership_id: "0000000f-0000-4000-8000-00000000000f" }), g.deps);
  assertEquals(g.push.sent.length, 0);
});

Deno.test("pairing: partner-back request drains the push to the protected user only when created (PA-3, build 8)", async () => {
  const calls: Array<[string, Record<string, unknown>]> = [];
  const f = fakeDeps({
    userRpc: (fn, args) => {
      calls.push([fn, args]);
      return { data: { ok: true, request_id: "0000000b-0000-4000-8000-00000000000b", created: true,
        expires_at: "2026-12-19T10:00:00Z", caller_id: BOB }, error: null };
    },
    outbox: [row("partner_back_requested", { id: 3, recipient_id: ALICE, subject_id: BOB, module_owner_id: BOB,
      request_id: "0000000b-0000-4000-8000-00000000000b" })],
  });
  const r = await pairing(post({ action: "request_back", partnership_id: "0000000f-0000-4000-8000-00000000000f" }), f.deps);
  assertEquals([r.status, await r.json()], [201, { request_id: "0000000b-0000-4000-8000-00000000000b", created: true,
    expires_at: "2026-12-19T10:00:00Z" }]);
  assertEquals(calls, [["request_partner_back", { p_partnership_id: "0000000f-0000-4000-8000-00000000000f" }]]);
  assertEquals(f.push.sent[0].target.token, "a".repeat(64), "sent to alice's device");
  assertEquals(locKey(f.push.sent[0].payload), "push.partner_back_requested");
  assertEquals(finish(f.calls), { p_sent: [3], p_retry: [] });
  const g = fakeDeps({ userRpc: () => ({ data: { ok: true, request_id: "x", created: false, expires_at: "t", caller_id: BOB }, error: null }) });
  const rr = await pairing(post({ action: "request_back", partnership_id: "0000000f-0000-4000-8000-00000000000f" }), g.deps);
  assertEquals([rr.status, g.calls.some((c) => c.fn === "claim_notifications")], [200, false]);
  for (const [msg, status, code] of [["UG_ALREADY_MUTUAL", 409, "already_mutual"], ["UG_PARTNER_LIMIT", 409, "partner_limit"],
    ["UG_ALREADY_HAS_PARTNER", 409, "already_has_partner"], ["UG_NOT_FOUND", 404, "not_found"]] as const) {
    const h = fakeDeps({ userRpc: () => ({ data: null, error: { message: msg } }) });
    const e = await pairing(post({ action: "request_back", partnership_id: "0000000f-0000-4000-8000-00000000000f" }), h.deps);
    assertEquals([e.status, (await e.json()).error], [status, code]);
  }
});
Deno.test("pairing: partner-back respond / cancel (PA-3, build 8)", async () => {
  const calls: Array<[string, Record<string, unknown>]> = [];
  const f = fakeDeps({
    userRpc: (fn, args) => {
      calls.push([fn, args]);
      return { data: { ok: true, accepted: true, request_id: "r", mutual: true, caller_id: ALICE }, error: null };
    },
    outbox: [row("partner_paired", { id: 4, recipient_id: BOB, subject_id: ALICE, module_owner_id: ALICE })],
  });
  const r = await pairing(post({ action: "respond_back", request_id: "0000000b-0000-4000-8000-00000000000b", accept: true }), f.deps);
  assertEquals([r.status, await r.json()], [200, { request_id: "r", accepted: true, mutual: true }]);
  assertEquals(calls[0], ["respond_partner_back", { p_request_id: "0000000b-0000-4000-8000-00000000000b", p_accept: true }]);
  assertEquals(locKey(f.push.sent[0].payload), "push.partner_paired");
  assertEquals(f.push.sent[0].target.token, "b".repeat(64), "sent to bob's device");
  const d = fakeDeps({ userRpc: () => ({ data: { ok: true, accepted: false, request_id: "r", mutual: false, caller_id: ALICE }, error: null }) });
  await pairing(post({ action: "respond_back", request_id: "0000000b-0000-4000-8000-00000000000b", accept: false }), d.deps);
  assertEquals([d.push.sent.length, d.calls.some((c) => c.fn === "claim_notifications")], [0, false], "decline: no push");
  assertEquals((await pairing(post({ action: "respond_back", request_id: "0000000b-0000-4000-8000-00000000000b" }), f.deps)).status, 400);
  assertEquals((await pairing(post({ action: "respond_back", request_id: "0000000b-0000-4000-8000-00000000000b", accept: "yes" }), f.deps)).status, 400);
  const c = fakeDeps({ userRpc: () => ({ data: { ok: true, request_id: "r", partner_push_withdrawn: true }, error: null }) });
  const rc = await pairing(post({ action: "cancel_back", request_id: "0000000b-0000-4000-8000-00000000000b" }), c.deps);
  assertEquals([rc.status, await rc.json()], [200, { request_id: "r", partner_push_withdrawn: true }]);
  assertEquals((await pairing(post({ action: "cancel_back", request_id: "0000000b-0000-4000-8000-00000000000b", x: 1 }), c.deps)).status, 400);
});

// ---------- logs ----------
Deno.test("logs never contain names, ids, tokens or vice categories (03 §6.4)", async () => {
  const f = fakeDeps({ userRpc: () => ({ data: { ...REQ_ROW, module_kind: "gambling" }, error: null }),
    outbox: [row("unlock_requested", { id: 7, request_id: REQ_ROW.id, module_kind: "gambling", minutes: 15 })] });
  await unlockRequest(post({ module_kind: "gambling", level: "lockdown", requested_minutes: 15 }), f.deps);
  const g = fakeDeps({ userRpc: () => ({ data: { ok: true, user_id: ALICE, event_id: "e9", notify: true }, error: null }), outbox: [WEAK_ROW] });
  await tamperReport(post(WEAKENED), g.deps);
  const text = JSON.stringify([...f.log.lines, ...g.log.lines]);
  for (const bad of ["Bob", "Alice", ALICE, BOB, "b".repeat(64), ...MODULE_KINDS]) assert(!text.includes(`"${bad}"`), `log leaked ${bad}`);
});
