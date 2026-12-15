// Squads K2 (vault "11 Squads" §7, §9 "Deno"): the `squad` Edge Function (validation, one RPC per action, error
// mapping, which actions drain), the squad push keys (no kindKey, the discreet Rough variant, category SQUAD) and
// the digest drain through tamper-watchdog. Fake deps only: no network, no database.
import { assert, assertEquals } from "jsr:@std/assert@1";
import { handle as squad } from "../squad/handler.ts";
import { handle as watchdog } from "../tamper-watchdog/handler.ts";
import { buildPayload, type Message, outboxMessage } from "../_shared/push.ts";
import { MODULE_KINDS, squadCodeHash } from "../_shared/validate.ts";
import { ALICE, BOB, CLEO, fakeDeps, post, row, walk } from "./fakes.ts";

type Payload = { aps: { alert: { "loc-key": string; "loc-args": string[] }; category?: string; "thread-id": string };
  ungoon: Record<string, string> };
const p = (x: Record<string, unknown>) => x as unknown as Payload;
const finish = (calls: Array<{ fn: string; args: Record<string, unknown> }>) =>
  calls.find((c) => c.fn === "finish_notifications")?.args;
const drained = (calls: Array<{ fn: string }>) => calls.some((c) => c.fn === "claim_notifications");
const ok = (extra: Record<string, unknown> = {}) => ({ data: { ok: true, ...extra }, error: null });
const SQUAD_ID = "44444444-4444-4444-8444-444444444444";

// ---------- validation ----------
Deno.test("squad: 401 without bearer, 405 on GET, unknown action and unknown fields are rejected before the DB", async () => {
  const f = fakeDeps();
  assertEquals((await squad(post({ action: "create" }, {}), f.deps)).status, 401);
  assertEquals((await squad(new Request("http://x", { headers: { authorization: "Bearer x" } }), f.deps)).status, 405);
  const bad: Array<[Record<string, unknown>, string]> = [
    [{ action: "chat" }, "action"],
    [{}, "action"],
    [{ action: "create", name: "Night owls" }, "name"], // no squad names (no free text)
    [{ action: "invite", squad_id: SQUAD_ID }, "squad_id"],
    [{ action: "leave", user_id: BOB }, "user_id"],
    [{ action: "join" }, "code"],
    [{ action: "join", code: "AB" }, "code"],
    [{ action: "join", code: "ABCDEFGH", squad_id: SQUAD_ID }, "squad_id"],
    [{ action: "remove" }, "user_id"],
    [{ action: "cheer", user_id: "bob" }, "user_id"],
    [{ action: "cheer", user_id: BOB, message: "go!" }, "message"], // preset cheer only
    [{ action: "block", user_id: BOB, reason: "x" }, "reason"],
    [{ action: "checkin", week_start: "2026-12-08" }, "week_start"], // a Tuesday
    [{ action: "checkin", week_start: "2026-02-30" }, "week_start"], // not a date
    [{ action: "checkin", week_start: "2026-12-07T00:00:00Z" }, "week_start"], // never a time
    [{ action: "checkin", week_start: "2026-12-07", mood: "awful" }, "mood"],
    [{ action: "checkin", week_start: "2026-12-07", module_kind: "porn" }, "module_kind"], // D7
    [{ action: "set_sharing", share_streak: "yes" }, "share_streak"],
    [{ action: "set_sharing", share_struggling_signal: 1 }, "share_struggling_signal"],
    [{ action: "set_sharing", share_mood: true }, "share_mood"],
  ];
  for (const [body, field] of bad) {
    const r = await squad(post(body), f.deps);
    assertEquals([r.status, await r.json()], [400, { error: "invalid_input", field }], JSON.stringify(body));
  }
  assertEquals(f.calls.length, 0, "nothing reaches the database");
});

// ---------- create / invite ----------
Deno.test("squad create: squad_create as the caller → 201; one squad per user and verified accounts map", async () => {
  const f = fakeDeps({ userRpc: () => ok({ squad_id: SQUAD_ID }) });
  const r = await squad(post({ action: "create" }), f.deps);
  assertEquals([r.status, await r.json()], [201, { squad_id: SQUAD_ID }]);
  assertEquals(f.calls, [{ kind: "user", fn: "squad_create", args: {} }]);
  for (const [msg, status, code] of [
    ["UG_ALREADY_IN_SQUAD", 409, "already_in_squad"], ["UG_UNVERIFIED_ACCOUNT", 403, "unverified_account"],
    ["UG_PROFILE_REQUIRED", 409, "profile_required"], ["UG_AUTH_REQUIRED", 401, "auth_required"],
  ] as const) {
    const g = fakeDeps({ userRpc: () => ({ data: null, error: { message: msg } }) });
    const rr = await squad(post({ action: "create" }), g.deps);
    assertEquals([rr.status, await rr.json()], [status, { error: code }]);
  }
});

Deno.test("squad invite: the plain code is returned once and never logged; full / 3 open codes map to 409", async () => {
  const f = fakeDeps({ userRpc: () => ({ data: [{ invite_code: "K7M2Q9XP", expires_at: "2026-12-16T10:00:00Z" }], error: null }) });
  const r = await squad(post({ action: "invite" }), f.deps);
  assertEquals([r.status, await r.json()], [201, { invite_code: "K7M2Q9XP", expires_at: "2026-12-16T10:00:00Z" }]);
  assertEquals(f.calls[0].fn, "squad_invite_create");
  assertEquals(JSON.stringify(f.log.lines).includes("K7M2Q9XP"), false);
  for (const [msg, code] of [["UG_SQUAD_FULL", "squad_full"], ["UG_INVITE_LIMIT", "invite_limit"]] as const) {
    const g = fakeDeps({ userRpc: () => ({ data: null, error: { message: msg } }) });
    const rr = await squad(post({ action: "invite" }), g.deps);
    assertEquals([rr.status, await rr.json()], [409, { error: code }]);
  }
  const n = fakeDeps({ userRpc: () => ({ data: null, error: { message: "UG_NOT_FOUND" } }) });
  assertEquals((await squad(post({ action: "invite" }), n.deps)).status, 404);
});

// ---------- join ----------
Deno.test("squad join: only the SHA-256 of the normalised code reaches the DB; members get squad_member_joined at once", async () => {
  const outbox = [
    row("squad_member_joined", { id: 11, recipient_id: BOB, subject_id: ALICE, module_owner_id: ALICE }),
    row("squad_member_joined", { id: 12, recipient_id: CLEO, subject_id: ALICE, module_owner_id: ALICE }),
  ];
  const f = fakeDeps({ userRpc: () => ok({ squad_id: SQUAD_ID, caller_id: ALICE }), outbox });
  const r = await squad(post({ action: "join", code: "k7m2-q9xp" }), f.deps);
  assertEquals([r.status, await r.json()], [200, { squad_id: SQUAD_ID }]);
  const hash = await squadCodeHash("K7M2Q9XP");
  assertEquals(hash, await squadCodeHash(" k7m2 q9-xp"));
  assert(/^[0-9a-f]{64}$/.test(hash));
  assertEquals(f.calls[0], { kind: "user", fn: "squad_join", args: { p_hash: hash } });
  assertEquals(f.calls[1], { kind: "service", fn: "claim_notifications", args: { p_subject: ALICE, p_limit: 200 } });
  assertEquals(f.push.sent.map((s) => s.target.token), ["b".repeat(64), "c".repeat(64)]);
  const pay = p(f.push.sent[0].payload);
  assertEquals(pay.aps.alert, { "loc-key": "push.squad_member_joined", "loc-args": ["Alice"] });
  assertEquals([pay.aps.category, pay.aps["thread-id"]], ["SQUAD", "squad"]);
  assertEquals(pay.ungoon, { type: "squad_member_joined" });
  assertEquals(finish(f.calls), { p_sent: [11, 12], p_retry: [] });
  const logs = JSON.stringify(f.log.lines);
  for (const secret of ["K7M2", "k7m2", hash, ALICE, SQUAD_ID]) assertEquals(logs.includes(secret), false, secret);
});

Deno.test("squad join: refusals map like accept (D13 one generic invalid_code), never push", async () => {
  for (const [err, status] of [
    ["invalid_code", 404], ["rate_limited", 429], ["unverified_account", 403], ["in_squad", 409],
    ["something_new", 400],
  ] as const) {
    const f = fakeDeps({ userRpc: () => ({ data: { ok: false, error: err }, error: null }) });
    const r = await squad(post({ action: "join", code: "K7M2Q9XP" }), f.deps);
    const want = err === "something_new" ? "invalid_code" : err;
    assertEquals([r.status, await r.json()], [status, { error: want }]);
    assertEquals([f.push.sent.length, drained(f.calls)], [0, false]);
    const line = f.log.lines.find((l) => l.event === "squad.join_refused");
    assertEquals([line?.error, line && "code" in line], [err, false]);
  }
});

// ---------- leave / remove ----------
Deno.test("squad leave: silent (no push, no drain)", async () => {
  const f = fakeDeps({ userRpc: () => ok(), outbox: [row("squad_cheer", { id: 3 })] });
  const r = await squad(post({ action: "leave" }), f.deps);
  assertEquals([r.status, await r.json()], [200, { ok: true }]);
  assertEquals([f.calls.length, f.calls[0].fn, f.push.sent.length], [1, "squad_leave", 0]);
  const n = fakeDeps({ userRpc: () => ({ data: null, error: { message: "UG_NOT_FOUND" } }) });
  assertEquals(await (await squad(post({ action: "leave" }), n.deps)).json(), { error: "not_found" });
});

Deno.test("squad remove: the removed person gets the neutral squad_removed at once (no name)", async () => {
  const outbox = [row("squad_removed", { id: 21, recipient_id: BOB, subject_id: BOB, module_owner_id: BOB })];
  const f = fakeDeps({ userRpc: () => ok({ removed_user_id: BOB }), outbox });
  const r = await squad(post({ action: "remove", user_id: BOB.toUpperCase() }), f.deps);
  assertEquals([r.status, await r.json()], [200, { ok: true }]);
  assertEquals(f.calls[0].args, { p_user: BOB });
  assertEquals(f.calls[1].args, { p_subject: BOB, p_limit: 200 });
  const pay = p(f.push.sent[0].payload);
  assertEquals(pay.aps.alert, { "loc-key": "push.squad_removed", "loc-args": [] });
  assertEquals(pay.aps.category, "SQUAD");
  assertEquals(JSON.stringify(pay).includes("Bob"), false);
  assertEquals(finish(f.calls), { p_sent: [21], p_retry: [] });
  const g = fakeDeps({ userRpc: () => ({ data: null, error: { message: "UG_NOT_FOUND" } }) });
  const rr = await squad(post({ action: "remove", user_id: BOB }), g.deps);
  assertEquals([rr.status, await rr.json(), drained(g.calls)], [404, { error: "not_found" }, false]);
});

// ---------- checkin / set_sharing ----------
Deno.test("squad checkin: week + mood enum only; never drains (digest timing); the mood is never logged", async () => {
  const f = fakeDeps({ userRpc: () => ok({ week_start: "2026-12-14", mood_shared: true }),
    outbox: [row("squad_rough_week", { id: 9, subject_id: ALICE })] });
  const r = await squad(post({ action: "checkin", week_start: "2026-12-14", mood: "rough" }), f.deps);
  assertEquals([r.status, await r.json()], [200, { week_start: "2026-12-14", mood_shared: true }]);
  assertEquals(f.calls, [{ kind: "user", fn: "squad_checkin", args: { p_week_start: "2026-12-14", p_mood: "rough" } }]);
  assertEquals(f.push.sent.length, 0, "a queued digest row is not sent at the moment I answer (D7 item 4)");
  assertEquals(JSON.stringify(f.log.lines).includes("rough"), false);
  const just = fakeDeps({ userRpc: () => ok({ week_start: "2026-12-14", mood_shared: false }) });
  await squad(post({ action: "checkin", week_start: "2026-12-14" }), just.deps);
  assertEquals(just.calls[0].args, { p_week_start: "2026-12-14", p_mood: null });
  const late = fakeDeps({ userRpc: () => ({ data: null, error: { message: "UG_INVALID_WEEK" } }) });
  const rr = await squad(post({ action: "checkin", week_start: "2026-11-30", mood: null }), late.deps);
  assertEquals([rr.status, await rr.json()], [400, { error: "invalid_week" }]);
});

Deno.test("squad set_sharing: two booleans (null = unchanged); an empty call reads the flags back", async () => {
  const f = fakeDeps({ userRpc: (_fn, args) => ok({ share_streak: args.p_share_streak ?? true,
    share_struggling_signal: args.p_signal ?? false }) });
  const r = await squad(post({ action: "set_sharing", share_struggling_signal: true }), f.deps);
  assertEquals([r.status, await r.json()], [200, { share_streak: true, share_struggling_signal: true }]);
  assertEquals(f.calls[0], { kind: "user", fn: "squad_set_sharing", args: { p_share_streak: null, p_signal: true } });
  await squad(post({ action: "set_sharing" }), f.deps);
  assertEquals(f.calls[1].args, { p_share_streak: null, p_signal: null });
  assertEquals(drained(f.calls), false);
});

// ---------- cheer / block / unblock ----------
Deno.test("squad cheer / block / unblock: one RPC each with p_user, no drain; the cheer limit maps to 429", async () => {
  for (const [action, fn] of [["cheer", "squad_cheer"], ["block", "user_block"], ["unblock", "user_unblock"]] as const) {
    const f = fakeDeps({ userRpc: () => ok() });
    const r = await squad(post({ action, user_id: CLEO }), f.deps);
    assertEquals([r.status, await r.json()], [200, { ok: true }]);
    assertEquals(f.calls, [{ kind: "user", fn, args: { p_user: CLEO } }]);
    assertEquals(f.log.lines.at(-1), { level: "info", event: "squad.member_action", action });
  }
  const g = fakeDeps({ userRpc: () => ({ data: null, error: { message: "UG_DAILY_LIMIT" } }) });
  const rr = await squad(post({ action: "cheer", user_id: CLEO }), g.deps);
  assertEquals([rr.status, await rr.json()], [429, { error: "daily_limit" }]);
  // Unknown database errors are never echoed.
  const h = fakeDeps({ userRpc: () => ({ data: null, error: { message: 'duplicate key value "x"' } }) });
  const hr = await squad(post({ action: "block", user_id: CLEO }), h.deps);
  assertEquals([hr.status, await hr.json()], [500, { error: "internal" }]);
  assertEquals(JSON.stringify(h.log.lines).includes("duplicate"), false);
});

// ---------- push keys ----------
const SQUAD_MESSAGES: Message[] = [
  { type: "squad_member_joined" }, { type: "squad_rough_week" }, { type: "squad_cheer" }, { type: "squad_removed" },
  { type: "squad_week_complete", weekCount: 3 },
];

Deno.test("squad pushes: no kindKey (no module word anywhere), category SQUAD, thread squad, no ids", () => {
  for (const subject of [{ displayName: "Alex", discreet: false }, { displayName: "Alex", discreet: true },
    { displayName: "Alex", discreet: true, overall: true }]) {
    for (const msg of SQUAD_MESSAGES) {
      const pay = buildPayload(msg, subject);
      const { keys, strings } = walk(pay);
      for (const k of MODULE_KINDS) {
        assert(!strings.some((s) => s.includes(k)), `${msg.type}: ${k}`);
      }
      assert(!strings.some((s) => s.endsWith(".any") || s.includes(".none")), msg.type);
      assertEquals(p(pay).aps.category, "SQUAD");
      assertEquals(p(pay).aps["thread-id"], "squad");
      assertEquals(p(pay).ungoon, { type: msg.type });
      assert(!keys.includes("request_id") && !keys.includes("event_id"));
    }
  }
});

Deno.test("squad pushes: Rough week names the member unless they are discreet; counts and removal carry no name", () => {
  const open = { displayName: "Alex", discreet: false };
  const quiet = { displayName: "Alex", discreet: true };
  const alert = (m: Message, s: typeof open) => p(buildPayload(m, s)).aps.alert;
  assertEquals(alert({ type: "squad_rough_week" }, open), { "loc-key": "push.squad_rough_week", "loc-args": ["Alex"] });
  assertEquals(alert({ type: "squad_rough_week" }, quiet), { "loc-key": "push.squad_rough_week.discreet", "loc-args": [] });
  assertEquals(alert({ type: "squad_cheer" }, open), { "loc-key": "push.squad_cheer", "loc-args": ["Alex"] });
  assertEquals(alert({ type: "squad_member_joined" }, quiet), { "loc-key": "push.squad_member_joined", "loc-args": ["Alex"] });
  assertEquals(alert({ type: "squad_removed" }, open), { "loc-key": "push.squad_removed", "loc-args": [] });
  assertEquals(alert({ type: "squad_week_complete", weekCount: 12 }, open),
    { "loc-key": "push.squad_week_complete", "loc-args": ["12"] });
});

Deno.test("squad outbox rows: typed week_count; a squad row never picks up a module kind; malformed rows settle", () => {
  assertEquals(outboxMessage(row("squad_week_complete", { week_count: 4 })), { type: "squad_week_complete", weekCount: 4 });
  assertEquals(outboxMessage(row("squad_week_complete")), null);
  assertEquals(outboxMessage(row("squad_week_complete", { week_count: 0 })), null);
  // The outbox CHECK forbids it; even so the message would carry no kind.
  assertEquals(outboxMessage(row("squad_cheer", { module_kind: "gambling", minutes: 15 })), { type: "squad_cheer" });
  for (const t of ["squad_member_joined", "squad_rough_week", "squad_removed"]) {
    assertEquals(outboxMessage(row(t)), { type: t } as Message);
  }
});

// ---------- digest drain (11 Squads §7: run_squad_digest → tamper-watchdog) ----------
Deno.test("digest: the watchdog drains the released squad rows like any other row (discreet subject → .discreet)", async () => {
  const outbox = [
    row("squad_cheer", { id: 31, recipient_id: BOB, subject_id: ALICE, module_owner_id: ALICE }),
    row("squad_rough_week", { id: 32, recipient_id: BOB, subject_id: CLEO, module_owner_id: CLEO }),
    row("squad_rough_week", { id: 33, recipient_id: CLEO, subject_id: ALICE, module_owner_id: ALICE }),
    row("squad_week_complete", { id: 34, recipient_id: ALICE, subject_id: ALICE, module_owner_id: ALICE, week_count: 5 }),
    row("squad_week_complete", { id: 35, recipient_id: ALICE, subject_id: ALICE, module_owner_id: ALICE }), // malformed
  ];
  const f = fakeDeps({
    serviceRpc: (fn, args) => ({
      data: fn === "verify_cron_secret" ? true
        : fn === "watchdog_scan" ? { expired_unlocks: 0, new_silence_events: 0, pruned: 0 }
        : fn === "claim_notifications" ? (args.p_subject == null ? outbox : []) : 5,
      error: null,
    }),
  });
  const r = await watchdog(post({}, { "x-ungoon-cron-secret": "f".repeat(64) }), f.deps);
  assertEquals((await r.json()).notified, 5);
  assertEquals(f.push.sent.map((s) => [s.target.token[0], p(s.payload).aps.alert]), [
    ["b", { "loc-key": "push.squad_cheer", "loc-args": ["Alice"] }],
    ["b", { "loc-key": "push.squad_rough_week.discreet", "loc-args": [] }], // Cleo is discreet (PR-5)
    ["c", { "loc-key": "push.squad_rough_week", "loc-args": ["Alice"] }],
    ["a", { "loc-key": "push.squad_week_complete", "loc-args": ["5"] }],
  ]);
  // Sent rows are settled (finish_notifications then deletes squad_* rows); the malformed one too, never looping.
  assertEquals(finish(f.calls), { p_sent: [31, 32, 33, 34, 35], p_retry: [] });
});
