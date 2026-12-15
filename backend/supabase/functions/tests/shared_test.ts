import { assert, assertEquals, assertThrows } from "jsr:@std/assert@1";
import { HttpError, fromDbError } from "../_shared/errors.ts";
import { sanitize } from "../_shared/log.ts";
import { buildPayload, type Message, notify, type OutboxRow, outboxMessage } from "../_shared/push.ts";
import {
  MODULE_KINDS, parseHeartbeat, parsePairing, parseSos, parseTamperReport, parseUnlockRequest, parseUnlockRespond,
} from "../_shared/validate.ts";
import { ALICE, BOB, fakeDeps, FakePush, walk } from "./fakes.ts";

function fieldOf(fn: () => unknown): string | undefined {
  try {
    fn();
  } catch (e) {
    if (e instanceof HttpError) return e.field ?? e.code;
    throw e;
  }
  return undefined;
}

// ---------- validation (PR-1: unknown keys are rejected) ----------
Deno.test("UR-1 unlock request: valid minimal body", () => {
  assertEquals(parseUnlockRequest({ module_kind: "gaming", level: "lockdown", requested_minutes: 15 }), {
    request_kind: "unlock", module_kind: "gaming", module_slot: 0, level: "lockdown", requested_minutes: 15, reason_code: null,
  });
});
Deno.test("PR-1 unlock request: any extra field (app/site identity) is rejected", () => { // privacy-ok: test title naming what is rejected
  for (const k of ["bundle_id", "app", "domain", "url", "reason", "note", "target"]) { // privacy-ok: negative test — proves the field is REJECTED
    assertEquals(fieldOf(() => parseUnlockRequest({ module_kind: "gaming", level: "lockdown", requested_minutes: 15, [k]: "x" })), k);
  }
});
Deno.test("UR-1 unlock request: minutes, kind, level, slot, reason validated", () => {
  const base = { module_kind: "custom", module_slot: 1, level: "commit", requested_minutes: 60 };
  assertEquals(fieldOf(() => parseUnlockRequest({ ...base, requested_minutes: 20 })), "requested_minutes");
  assertEquals(fieldOf(() => parseUnlockRequest({ ...base, module_kind: "steam" })), "module_kind");
  assertEquals(fieldOf(() => parseUnlockRequest({ ...base, level: "max" })), "level");
  assertEquals(fieldOf(() => parseUnlockRequest({ ...base, module_slot: 10 })), "module_slot");
  assertEquals(fieldOf(() => parseUnlockRequest({ ...base, module_slot: 4 })), "module_slot", "MO-1: Custom 1..3");
  assertEquals(fieldOf(() => parseUnlockRequest({ ...base, module_slot: 0 })), "module_slot", "Custom needs a slot");
  assertEquals(fieldOf(() => parseUnlockRequest({ ...base, module_slot: undefined })), "module_slot", "Custom needs a slot");
  assertEquals(fieldOf(() => parseUnlockRequest({ ...base, module_kind: "porn", module_slot: 1 })), "module_slot");
  assertEquals(fieldOf(() => parseUnlockRequest({ ...base, reason_code: "I was bored" })), "reason_code");
  assertEquals(parseUnlockRequest({ ...base, module_slot: 3, reason_code: "work" }).module_slot, 3);
});
Deno.test("UR-2 respond: decision + optional minutes; deny takes no minutes", () => {
  const id = "0000000a-0000-4000-8000-00000000000A";
  assertEquals(parseUnlockRespond({ request_id: id, decision: "approve", granted_minutes: 30 }),
    { request_id: id.toLowerCase(), approve: true, granted_minutes: 30 });
  assertEquals(fieldOf(() => parseUnlockRespond({ request_id: id, decision: "deny", granted_minutes: 30 })), "granted_minutes");
  assertEquals(fieldOf(() => parseUnlockRespond({ request_id: "nope", decision: "deny" })), "request_id");
  assertEquals(fieldOf(() => parseUnlockRespond({ request_id: id, decision: "maybe" })), "decision");
});
Deno.test("TA-2 heartbeat: exactly the allowlisted fields", () => {
  const hb = {
    device_id: "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa", sent_at: "2026-12-03T10:00:00Z", auth_status: "approved",
    shields_expected_count: 3, shields_applied_count: 2, app_version: "0.1.0 (12)",
  };
  const p = parseHeartbeat(hb);
  assertEquals(p.enabled_lockdown_count, 0);
  assertEquals(p.sent_at, "2026-12-03T10:00:00.000Z");
  assertEquals(fieldOf(() => parseHeartbeat({ ...hb, blocked_apps: 3 })), "blocked_apps"); // privacy-ok: negative test — proves the field is REJECTED
  assertEquals(fieldOf(() => parseHeartbeat({ ...hb, app_version: "Instagram 300" })), "app_version");
  assertEquals(fieldOf(() => parseHeartbeat({ ...hb, sent_at: "yesterday" })), "sent_at");
  assertEquals(fieldOf(() => parseHeartbeat({ ...hb, shields_applied_count: -1 })), "shields_applied_count");
  assertEquals(fieldOf(() => parseHeartbeat({ ...hb, auth_status: "revoked" })), "auth_status");
});
Deno.test("note 09 §8 heartbeat: web_blocker_state is optional and one of four state words", () => {
  const hb = {
    device_id: "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa", sent_at: "2026-12-03T10:00:00Z", auth_status: "approved",
    shields_expected_count: 3, shields_applied_count: 3, app_version: "0.1.0 (12)",
  };
  assertEquals(parseHeartbeat(hb).web_blocker_state, null, "app versions before build 5 send nothing");
  assertEquals(parseHeartbeat({ ...hb, web_blocker_state: null }).web_blocker_state, null);
  for (const state of ["not_set_up", "on", "off", "fault"]) {
    assertEquals(parseHeartbeat({ ...hb, web_blocker_state: state }).web_blocker_state, state);
  }
  // Anything that is not one of the four words is rejected: free text, booleans, objects, lists.
  for (const bad of ["disabled", "On", "", "off: some list", true, 1, { state: "off" }, ["off"]]) {
    assertEquals(fieldOf(() => parseHeartbeat({ ...hb, web_blocker_state: bad })), "web_blocker_state");
  }
  // No sibling field can ride along with it.
  for (const k of ["web_blocker_list", "web_blocker_count", "blocked_sites"]) { // privacy-ok: negative test — proves the field is REJECTED
    assertEquals(fieldOf(() => parseHeartbeat({ ...hb, web_blocker_state: "off", [k]: "x" })), k);
  }
});
Deno.test("TA-1/4/5 tamper report shapes", () => {
  const at = "2026-12-03T10:00:00Z";
  assertEquals(parseTamperReport({ kind: "auth_revoked", detected_at: at }).module_kind, null);
  assertEquals(fieldOf(() => parseTamperReport({ kind: "heartbeat_missing", detected_at: at })), "kind");
  assertEquals(fieldOf(() => parseTamperReport({ kind: "threshold_raised", detected_at: at })), "kind");
  assertEquals(fieldOf(() => parseTamperReport({ kind: "auth_revoked", detected_at: at, module_kind: "porn" })), "module_kind");
  const lw = { kind: "module_weakened", detected_at: at, module_kind: "gambling", weaken_change: "lower_level" };
  assertEquals(parseTamperReport({ ...lw, level_from: "lockdown", level_to: "nudge" }).level_to, "nudge");
  assertEquals(fieldOf(() => parseTamperReport({ ...lw, level_from: "nudge", level_to: "commit" })), "level_to");
  assertEquals(fieldOf(() => parseTamperReport({ ...lw })), "level_from");
  assertEquals(selfcheck(at), 2);
  assertEquals(fieldOf(() => parseTamperReport({ kind: "selfcheck_mismatch", detected_at: at })), "mismatch_count");
});
Deno.test("note 09 §8 tamper report: web_blocker_off carries nothing but the time", () => {
  const at = "2026-12-03T10:00:00Z";
  assertEquals(parseTamperReport({ kind: "web_blocker_off", detected_at: at }), {
    kind: "web_blocker_off", detected_at: "2026-12-03T10:00:00.000Z", module_kind: null, module_slot: null,
    weaken_change: null, level_from: null, level_to: null, effective_at: null, mismatch_count: null,
  });
  for (const [k, v] of Object.entries({ module_kind: "porn", module_slot: 0, weaken_change: "web_filter_off",
    level_from: "lockdown", level_to: "commit", effective_at: "2026-12-04T10:00:00Z", mismatch_count: 2 })) {
    assertEquals(fieldOf(() => parseTamperReport({ kind: "web_blocker_off", detected_at: at, [k]: v })), k);
  }
  for (const k of ["list", "target", "note"]) { // privacy-ok: negative test — proves the field is REJECTED
    assertEquals(fieldOf(() => parseTamperReport({ kind: "web_blocker_off", detected_at: at, [k]: "x" })), k);
  }
});
function selfcheck(at: string) {
  return parseTamperReport({ kind: "selfcheck_mismatch", detected_at: at, mismatch_count: 2 }).mismatch_count;
}
Deno.test("TA-4: every weakening kind can be reported, never with a target", () => {
  const at = "2026-12-03T10:00:00Z";
  for (const c of ["disable_module", "delete_module", "remove_targets", "raise_allowance", "raise_open_cap",
    "narrow_schedule", "shorten_pause", "shorten_cooldown", "web_filter_off", "remove_custom_domain"]) {
    const r = parseTamperReport({ kind: "module_weakened", detected_at: at, module_kind: "porn", weaken_change: c });
    assertEquals([r.weaken_change, r.level_from, r.level_to], [c, null, null]);
  }
  assertEquals(fieldOf(() => parseTamperReport({ kind: "module_weakened", detected_at: at, module_kind: "porn",
    weaken_change: "disable_module", level_from: "lockdown" })), "level_from");
  assertEquals(fieldOf(() => parseTamperReport({ kind: "module_weakened", detected_at: at, module_kind: "porn",
    weaken_change: "remove_targets", target: "x" })), "target");
  // Weakening kinds always carry the module; unpairing is not a weakening (PA-5, owner decision 2026-12-04).
  assertEquals(fieldOf(() => parseTamperReport({ kind: "module_weakened", detected_at: at,
    weaken_change: "remove_targets" })), "module_kind");
  assertEquals(fieldOf(() => parseTamperReport({ kind: "module_weakened", detected_at: at, module_kind: "porn",
    weaken_change: "unpair_with_lockdown" })), "weaken_change");
  const started = parseTamperReport({ kind: "weakening_started", detected_at: at, module_kind: "social",
    weaken_change: "disable_module", effective_at: "2026-12-04T10:00:00Z" });
  assertEquals(started.effective_at, "2026-12-04T10:00:00.000Z");
  assertEquals(fieldOf(() => parseTamperReport({ kind: "weakening_started", detected_at: at, module_kind: "social",
    weaken_change: "disable_module" })), "effective_at");
});
Deno.test("LV-11 weakening request + SO-4 SOS bodies", () => {
  const w = parseUnlockRequest({ request_kind: "weakening", module_kind: "gaming", level: "lockdown",
    weaken_change: "lower_level", level_to: "commit" });
  assertEquals(w.request_kind, "weakening");
  assertEquals(fieldOf(() => parseUnlockRequest({ request_kind: "weakening", module_kind: "gaming", level: "lockdown",
    weaken_change: "disable_module", requested_minutes: 15 })), "requested_minutes");
  assertEquals(fieldOf(() => parseUnlockRequest({ request_kind: "weakening", module_kind: "gaming", level: "lockdown",
    weaken_change: "unpair_with_lockdown" })), "weaken_change");
  assertEquals(parseSos({}), { module_kind: null });
  assertEquals(parseSos({ module_kind: "gambling" }), { module_kind: "gambling" });
  assertEquals(fieldOf(() => parseSos({ note: "help" })), "note"); // privacy-ok: negative test, free text rejected
});
Deno.test("PA pairing actions", () => {
  assertEquals(parsePairing({ action: "create_invite" }), { action: "create_invite" });
  assertEquals(parsePairing({ action: "accept", code: "ABCD-EFGH" }), { action: "accept", code: "ABCD-EFGH" });
  assertEquals(fieldOf(() => parsePairing({ action: "accept", code: "x" })), "code");
  assertEquals(fieldOf(() => parsePairing({ action: "create_invite", partner_email: "a@b.c" })), "partner_email");
  assertEquals(fieldOf(() => parsePairing({ action: "end" })), "partnership_id");
});

// ---------- errors ----------
Deno.test("DB error mapping: UG codes map, anything else is a generic 500", () => {
  assertEquals(fromDbError({ message: "UG_TOO_SOON" }).status, 429);
  assertEquals(fromDbError({ message: "UG_EXPIRED" }).code, "expired");
  const e = fromDbError({ message: 'duplicate key value violates unique constraint "x" Key (display_name)=(Alice)' });
  assertEquals([e.status, e.code], [500, "internal"]);
  assertThrows(() => {
    throw fromDbError({ message: "UG_NOT_FOUND" });
  }, HttpError);
});

// ---------- logging ----------
Deno.test("log sanitize drops names, ids, tokens and free text", () => {
  const out = sanitize({
    type: "unlock_requested", count: 3, ok: true, display_name: "Alice", user_id: ALICE, code: "Alice Smith",
    token: "a".repeat(64), kind: "auth_revoked",
  });
  assertEquals(out, { type: "unlock_requested", count: 3, ok: true, kind: "auth_revoked" });
});
Deno.test("log sanitize drops vice categories (module kinds) under any key (03 §6.4)", () => {
  for (const k of MODULE_KINDS) {
    assertEquals(sanitize({ kind: k, type: k, result: k, status: k, n: 1 }), { n: 1 });
  }
});

// ---------- push payloads (PR-5, TA-6) ----------
const ALL: Message[] = [
  { type: "unlock_requested", requestId: "r1", moduleKind: "gaming", minutes: 15 },
  { type: "unlock_approved", requestId: "r1", moduleKind: "porn", minutes: 30 },
  { type: "unlock_denied", requestId: "r1", moduleKind: "social" },
  { type: "unlock_expired", requestId: "r1", moduleKind: "custom" },
  { type: "partner_paired" },
  { type: "partner_back_requested", requestId: "r1" },
  { type: "partner_unpaired" },
  { type: "auth_revoked", eventId: "e1" },
  { type: "web_blocker_off", eventId: "e1" },
  { type: "heartbeat_missing", eventId: "e1", thresholdHours: 36 },
  { type: "module_weakened", eventId: "e1", moduleKind: "gambling", change: "lower_level", from: "lockdown", to: "commit" },
  { type: "module_weakened", eventId: "e1", moduleKind: "porn", change: "web_filter_off", from: null, to: null },
  { type: "weakening_started", eventId: "e1", moduleKind: "social", change: "disable_module", from: null, to: null },
  { type: "weakening_cancelled", eventId: "e1", moduleKind: "porn", change: "disable_module", from: null, to: null },
  { type: "weakening_requested", requestId: "r1", moduleKind: "gaming", change: "lower_level", from: "lockdown", to: "commit" },
  { type: "weakening_approved", requestId: "r1", moduleKind: "gaming" },
  { type: "weakening_denied", requestId: "r1", moduleKind: "gaming" },
  { type: "weakening_expired", requestId: "r1", moduleKind: "gaming" },
  { type: "threshold_raised", eventId: "e1", fromHours: 36, toHours: 72 }, // dormant since 2026-12-05 (fixed 36 h); shape kept
  { type: "sos", moduleKind: null },
  { type: "sos", moduleKind: "gambling" },
  { type: "back_online", eventId: "e1" },
  { type: "protection_restored", eventId: "e1" },
];
const ALLOWED_KEYS = new Set(["aps", "alert", "loc-key", "loc-args", "title-loc-key", "sound", "thread-id", "category", "ungoon", "type", "request_id", "event_id"]); // privacy-ok: APNs notification category (action set), not an app category

Deno.test("PR-5: every payload uses only allowlisted keys", () => {
  for (const m of ALL) {
    const { keys } = walk(buildPayload(m, { displayName: "Alice", discreet: false }));
    for (const k of keys) assert(ALLOWED_KEYS.has(k), `${m.type}: unexpected key ${k}`);
  }
});
Deno.test("PR-5: payload strings are only the name, numbers, loc-keys, enum words and ids", () => {
  for (const m of ALL) {
    const { strings } = walk(buildPayload(m, { displayName: "Alice", discreet: false }));
    for (const s of strings) {
      assert(s === "Alice" || /^\d+$/.test(s) || /^push\.[a-z_.]+$/.test(s) || /^[a-z_]+$/.test(s) || /^[A-Z_]+$/.test(s) ||
        s === "r1" || s === "e1", `${m.type}: unexpected string ${s}`);
    }
  }
});
Deno.test("PR-5: discreet replaces the module kind", () => {
  const m: Message = { type: "module_weakened", eventId: "e1", moduleKind: "gambling", change: "lower_level", from: "lockdown", to: "commit" };
  const plain = JSON.stringify(buildPayload(m, { displayName: "A", discreet: false }));
  const discreet = JSON.stringify(buildPayload(m, { displayName: "A", discreet: true }));
  assert(plain.includes("push.module_weakened.gambling.lower_level.lockdown_commit"));
  assert(discreet.includes("push.module_weakened.discreet.lower_level.lockdown_commit"));
  assert(!discreet.includes("gambling"));
});
Deno.test("PA-4 overall view: no module kind, change kind or levels in any push", () => {
  for (const m of ALL) {
    const text = JSON.stringify(buildPayload(m, { displayName: "A", discreet: false, overall: true }));
    for (const k of MODULE_KINDS) assert(!text.includes(`.${k}`), `${m.type} leaks ${k}`);
    assert(!/web_filter_off|lower_level|lockdown_commit/.test(text), `${m.type} leaks the change`);
  }
});
Deno.test("UR-2: unlock request push carries the action category and minutes", () => { // privacy-ok: APNs notification category (action set), not an app category
  const p = buildPayload(ALL[0], { displayName: "Alice", discreet: false }) as {
    aps: { category: string; alert: { "loc-key": string; "loc-args": string[] } }; // privacy-ok: APNs notification category (action set), not an app category
  };
  assertEquals(p.aps.category, "UNLOCK_REQUEST"); // privacy-ok: APNs notification category (action set), not an app category
  assertEquals(p.aps.alert["loc-key"], "push.unlock_requested.gaming");
  assertEquals(p.aps.alert["loc-args"], ["Alice", "15"]);
});
Deno.test("SO-4 / Round 1 Step 3: the hard-moment push says no \"SOS\", has the title key push.sos.title; loc-keys unchanged", () => {
  const subject = { displayName: "Alice", discreet: false };
  for (const moduleKind of [null, "gambling"] as const) {
    const p = buildPayload({ type: "sos", moduleKind }, subject) as {
      aps: { category: string; "thread-id": string; alert: { "loc-key": string; "loc-args": string[]; "title-loc-key": string } }; // privacy-ok: APNs notification category (action set), not an app category
      ungoon: Record<string, string>;
    };
    assertEquals(p.aps.alert["title-loc-key"], "push.sos.title"); // the app's catalog words it "Hard moment"
    assertEquals(p.aps.category, "HARD_MOMENT"); // privacy-ok: APNs notification category (action set), not an app category
    assertEquals(p.aps["thread-id"], "partner");
    assertEquals(p.aps.alert["loc-key"], moduleKind ? "push.sos.gambling" : "push.sos.none");
    assertEquals(p.aps.alert["loc-args"], ["Alice"]);
    assertEquals(p.ungoon, { type: "sos" });
    assert(!JSON.stringify(p).includes("SOS"), "no upper-case SOS in the payload");
  }
  const discreet = buildPayload({ type: "sos", moduleKind: "gambling" }, { displayName: "Alice", discreet: true });
  assertEquals((discreet as { aps: { alert: { "loc-key": string } } }).aps.alert["loc-key"], "push.sos.discreet");
  // Only the hard-moment push has a title key.
  const other = buildPayload(ALL[0], subject) as { aps: { alert: Record<string, unknown> } };
  assert(!("title-loc-key" in other.aps.alert));
});
const ROW: OutboxRow = { id: 1, type: "heartbeat_missing", recipient_id: BOB, subject_id: ALICE, module_owner_id: ALICE,
  module_kind: null, weaken_change: null, level_from: null, level_to: null, minutes: 36, hours_from: null, hours_to: null,
  request_id: null, event_id: "e" };
Deno.test("outbox rows map to messages; malformed rows map to nothing", () => {
  assertEquals(outboxMessage(ROW), { type: "heartbeat_missing", eventId: "e", thresholdHours: 36 }); // TA-3: fixed 36 h
  assertEquals(outboxMessage({ ...ROW, type: "selfcheck_mismatch" }), null);
  assertEquals(outboxMessage({ ...ROW, type: "module_weakened" }), null, "weakening without change kind");
  assertEquals(outboxMessage({ ...ROW, type: "sos", event_id: null }), { type: "sos", moduleKind: null });
});
Deno.test("note 09 §7.2: web_blocker_off is tamper-style like auth_revoked — name + event id, no list, no module", () => {
  type P = { aps: Record<string, unknown>; ungoon: Record<string, string> };
  const revoked = buildPayload({ type: "auth_revoked", eventId: "e1" }, { displayName: "Alice", discreet: false }) as P;
  // Discreet changes nothing: there is no module kind to hide. Without the PA-8 consent: see the next test.
  for (const subject of [{ displayName: "Alice", discreet: false }, { displayName: "Alice", discreet: true }]) {
    const off = buildPayload({ type: "web_blocker_off", eventId: "e1" }, subject) as P;
    assertEquals(off.aps.alert, { "loc-key": "push.web_blocker_off", "loc-args": ["Alice"] });
    assertEquals(off.ungoon, { type: "web_blocker_off", event_id: "e1" });
    assertEquals(off.aps["thread-id"], revoked.aps["thread-id"]);
    assertEquals(off.aps.category, revoked.aps.category); // privacy-ok: APNs notification category (action set)
    assertEquals(off.aps.sound, revoked.aps.sound);
    const text = JSON.stringify(off);
    for (const k of MODULE_KINDS) assert(!text.includes(k), `web_blocker_off leaks ${k}`);
  }
  assertEquals(outboxMessage({ ...ROW, type: "web_blocker_off" }), { type: "web_blocker_off", eventId: "e" });
  // PA-3 partner-back (build 8): name + request id only
  assertEquals(outboxMessage({ ...ROW, type: "partner_back_requested", request_id: "p1" }),
    { type: "partner_back_requested", requestId: "p1" });
  assertEquals(outboxMessage({ ...ROW, type: "partner_back_requested", request_id: null }), null);
  assertEquals(outboxMessage({ ...ROW, type: "web_blocker_off", event_id: null }), null);
  // Even a malformed row with a module kind cannot put it into the push.
  const withKind = outboxMessage({ ...ROW, type: "web_blocker_off", module_kind: "porn" });
  assertEquals(withKind, { type: "web_blocker_off", eventId: "e" });
});
Deno.test("PA-8: without consent web_blocker_off is a neutral weakening, in the loc-key and in the data", () => {
  for (const discreet of [true, false]) {
    const p = buildPayload({ type: "web_blocker_off", eventId: "e1" }, { displayName: "Alice", discreet, overall: true }) as
      { aps: Record<string, unknown>; ungoon: Record<string, string> };
    assertEquals(p.aps.alert, { "loc-key": "push.module_weakened.discreet.change", "loc-args": ["Alice"] });
    assertEquals(p.ungoon, { type: "module_weakened", event_id: "e1" });
    assertEquals(p.aps.category, "TAMPER_ALERT"); // privacy-ok: APNs notification category (action set)
    assert(!/web|safari|filter/i.test(JSON.stringify(p)));
    // The same payload as a real weakening: the two cannot be told apart.
    const weakened = buildPayload({ type: "module_weakened", eventId: "e1", moduleKind: "porn", change: "lower_level",
      from: "lockdown", to: "commit" }, { displayName: "Alice", discreet, overall: true });
    assertEquals(p as unknown, weakened as unknown);
  }
});
Deno.test("PA-8: notify fails closed: an unknown module owner or a missing answer never names a module", async () => {
  const msg: Message = { type: "unlock_requested", requestId: "r1", moduleKind: "gambling", minutes: 15 };
  const cases: Array<Record<string, { displayName: string; discreet: boolean }>> = [
    {}, { [ALICE]: { displayName: "Alice", discreet: false } }];
  for (const names of cases) {
    const f = fakeDeps({ names });
    await notify(f.deps, [BOB], msg, ALICE);
    const text = JSON.stringify(f.push.sent[0].payload);
    assert(text.includes("push.unlock_requested.discreet"));
    assert(!text.includes("gambling"));
  }
  const agreed = fakeDeps();
  await notify(agreed.deps, [BOB], msg, ALICE);
  assert(JSON.stringify(agreed.push.sent[0].payload).includes("push.unlock_requested.gambling"));
});
Deno.test("notify: fans out to every device and deletes unregistered tokens", async () => {
  const push = new FakePush("unregistered");
  const f = fakeDeps({ push });
  const s = await notify(f.deps, [BOB], { type: "partner_paired" }, ALICE);
  assertEquals([s.targets, s.unregistered], [1, 1]);
  assertEquals(f.deleted, ["b".repeat(64)]);
});
Deno.test("notify: no recipients → no lookups, no sends", async () => {
  const f = fakeDeps();
  const s = await notify(f.deps, [], { type: "partner_paired" }, ALICE);
  assertEquals(s.targets, 0);
  assertEquals(f.push.sent.length, 0);
});

Deno.test("PA-5: partner_unpaired is tamper-style like auth_revoked (name + time only)", () => {
  const subject = { displayName: "Alice", discreet: false };
  const unpaired = buildPayload({ type: "partner_unpaired" }, subject) as { aps: Record<string, unknown>; ungoon: Record<string, string> };
  const revoked = buildPayload({ type: "auth_revoked", eventId: "e1" }, subject) as { aps: Record<string, unknown>; ungoon: Record<string, string> };
  assertEquals(unpaired.aps["thread-id"], revoked.aps["thread-id"]);
  assertEquals(unpaired.aps.category, revoked.aps.category); // privacy-ok: APNs notification category (action set)
  assertEquals(unpaired.aps.sound, revoked.aps.sound);
  assertEquals(unpaired.aps["interruption-level"], revoked.aps["interruption-level"]);
  assertEquals(unpaired.aps.alert, { "loc-key": "push.partner_unpaired", "loc-args": ["Alice"] });
  assertEquals(unpaired.ungoon, { type: "partner_unpaired" });
});

Deno.test("PA-3 partner-back push: name only, request id deep link, partner thread, no category", () => {
  const p = buildPayload({ type: "partner_back_requested", requestId: "r1" }, { displayName: "Bob", discreet: true }) as {
    aps: { alert: Record<string, unknown>; "thread-id": string; category?: string }; // privacy-ok: APNs action category
    ungoon: Record<string, string>;
  };
  assertEquals(p.aps.alert, { "loc-key": "push.partner_back_requested", "loc-args": ["Bob"] });
  assertEquals(p.aps["thread-id"], "partner");
  assertEquals(p.aps.category, undefined); // privacy-ok: APNs action category
  assertEquals(p.ungoon, { type: "partner_back_requested", request_id: "r1" });
});
