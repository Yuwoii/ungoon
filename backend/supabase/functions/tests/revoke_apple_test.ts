// revoke-apple handler (guideline 5.1.1(v)): auth, validation, Apple outcomes and log privacy. No network.
import { assert, assertEquals } from "jsr:@std/assert@1";
import { handle } from "../revoke-apple/handler.ts";
import { ACCESS, ALICE, APPLE_CLIENT, APPLE_SUB, FakeApple, fakeRevokeDeps, post, REFRESH, walk } from "./fakes.ts";

const CODE = "c0de.one-time_AUTH-code";
const ISS = "https://appleid.apple.com"; // privacy-ok: Apple issuer
const allLogs: unknown[] = [];
type F = ReturnType<typeof fakeRevokeDeps>;
async function run(f: F, body: unknown = { authorization_code: CODE }, headers?: Record<string, string>) {
  const r = await handle(post(body, headers), f.deps);
  allLogs.push(...f.log.lines);
  return [r.status, await r.json()] as const;
}
const tokens = (extra: Record<string, unknown> = {}) =>
  ({ ok: true as const, sub: APPLE_SUB, aud: APPLE_CLIENT, iss: ISS, refreshToken: REFRESH, accessToken: ACCESS, ...extra });

Deno.test("revoke-apple: 401 without bearer, 405 on GET, 400 on bad input; Apple never called", async () => {
  const f = fakeRevokeDeps();
  assertEquals((await run(f, { authorization_code: CODE }, {}))[0], 401);
  const g = await handle(new Request("http://x", { headers: { authorization: "Bearer x" } }), f.deps);
  assertEquals(g.status, 405);
  assertEquals(await run(f, { authorization_code: CODE, bundle: "x" }), [400, { error: "invalid_input", field: "bundle" }]);
  assertEquals(await run(f, {}), [400, { error: "invalid_input", field: "authorization_code" }]);
  assertEquals(await run(f, { authorization_code: "" }), [400, { error: "invalid_input", field: "authorization_code" }]);
  assertEquals(await run(f, { authorization_code: "has space" }), [400, { error: "invalid_input", field: "authorization_code" }]);
  assertEquals(await run(f, { authorization_code: 42 }), [400, { error: "invalid_input", field: "authorization_code" }]);
  assertEquals(await run(f, { authorization_code: "a".repeat(2049) }), [400, { error: "invalid_input", field: "authorization_code" }]);
  assertEquals((await run(f, { authorization_code: "a".repeat(2048) }))[0], 200, "2048 chars is allowed");
  assertEquals(f.apple!.exchanges.length, 1, "only the valid request reached Apple");
});

Deno.test("revoke-apple: 401 when the session is not valid", async () => {
  const f = fakeRevokeDeps({ caller: null });
  assertEquals(await run(f), [401, { error: "auth_required" }]);
  assertEquals(f.apple!.exchanges.length, 0);
  assertEquals(f.auths, ["Bearer test.jwt.token"], "the caller's own JWT is used");
});

Deno.test("revoke-apple: 409 not_apple_user for a non-Apple account; Apple never called", async () => {
  const f = fakeRevokeDeps({ caller: { appleSub: null } });
  assertEquals(await run(f), [409, { error: "not_apple_user" }]);
  assertEquals(f.apple!.exchanges.length, 0);
  assertEquals(f.log.lines, [{ level: "info", event: "revoke_apple.skipped", code: "not_apple_user" }]);
});

Deno.test("revoke-apple: 503 not_configured while the SIWA key is not set", async () => {
  const f = fakeRevokeDeps({ apple: null });
  assertEquals(await run(f), [503, { error: "not_configured" }]);
  assertEquals(f.log.lines, [{ level: "warn", event: "revoke_apple.failed", code: "not_configured" }]);
});

Deno.test("revoke-apple: 503 not_configured + key_invalid when the .p8 will not import", async () => {
  const f = fakeRevokeDeps({ apple: new FakeApple([{ ok: false, kind: "unconfigured" }]) });
  assertEquals(await run(f), [503, { error: "not_configured" }]);
  assertEquals(f.apple!.revokes.length, 0);
  assertEquals(f.log.lines, [{ level: "warn", event: "revoke_apple.failed", code: "key_invalid" }]);
});

Deno.test("revoke-apple: happy path exchanges the code and revokes the refresh token", async () => {
  const f = fakeRevokeDeps();
  assertEquals(await run(f), [200, { revoked: true }]);
  assertEquals(f.apple!.exchanges, [CODE]);
  assertEquals(f.apple!.revokes, [{ token: REFRESH, hint: "refresh_token" }]);
  assertEquals(f.log.lines, [{ level: "info", event: "revoke_apple.done", kind: "refresh_token" }]);
});

Deno.test("revoke-apple: no refresh token -> revokes the access token", async () => {
  const f = fakeRevokeDeps({ apple: new FakeApple([tokens({ refreshToken: undefined })]) });
  assertEquals(await run(f), [200, { revoked: true }]);
  assertEquals(f.apple!.revokes, [{ token: ACCESS, hint: "access_token" }]);
});

Deno.test("revoke-apple: no token at all -> 502 apple_unavailable", async () => {
  const f = fakeRevokeDeps({ apple: new FakeApple([tokens({ refreshToken: undefined, accessToken: undefined })]) });
  assertEquals(await run(f), [502, { error: "apple_unavailable" }]);
  assertEquals(f.apple!.revokes.length, 0);
  assertEquals(f.log.lines[0].code, "no_token");
});

Deno.test("revoke-apple: another Apple ID, app or issuer -> 403 and nothing revoked", async () => {
  for (const extra of [{ sub: "000999.other.0001" }, { aud: "ch.phish.other" }, { iss: "https://evil.example" }]) { // privacy-ok: test issuer
    const f = fakeRevokeDeps({ apple: new FakeApple([tokens(extra)]) });
    assertEquals(await run(f), [403, { error: "apple_account_mismatch" }]);
    assertEquals(f.apple!.revokes.length, 0);
    assertEquals(f.log.lines, [{ level: "warn", event: "revoke_apple.failed", code: "account_mismatch" }]);
  }
});

Deno.test("revoke-apple: exchange rejected -> 502 apple_rejected, never retried", async () => {
  const f = fakeRevokeDeps({ apple: new FakeApple([{ ok: false, kind: "rejected", error: "invalid_grant", http: 400 }]) });
  assertEquals(await run(f), [502, { error: "apple_rejected" }]);
  assertEquals(f.apple!.exchanges.length, 1);
  assertEquals(f.log.lines, [{ level: "warn", event: "revoke_apple.failed", code: "exchange_rejected", error: "invalid_grant", http: 400 }]);
});

Deno.test("revoke-apple: exchange unavailable -> 502 apple_unavailable, never retried", async () => {
  const f = fakeRevokeDeps({ apple: new FakeApple([{ ok: false, kind: "unavailable", http: 503 }]) });
  assertEquals(await run(f), [502, { error: "apple_unavailable" }]);
  assertEquals(f.apple!.exchanges.length, 1);
  assertEquals(f.log.lines, [{ level: "warn", event: "revoke_apple.failed", code: "exchange_unavailable", http: 503 }]);
});

Deno.test("revoke-apple: revoke unavailable is retried once", async () => {
  const once = fakeRevokeDeps({ apple: new FakeApple(undefined, [{ ok: false, kind: "unavailable", http: 0 }, { ok: true }]) });
  assertEquals(await run(once), [200, { revoked: true }]);
  assertEquals(once.apple!.revokes.length, 2);
  const twice = fakeRevokeDeps({ apple: new FakeApple(undefined, [{ ok: false, kind: "unavailable", http: 500 }]) });
  assertEquals(await run(twice), [502, { error: "apple_unavailable" }]);
  assertEquals(twice.apple!.revokes.length, 2);
  assertEquals(twice.log.lines, [{ level: "warn", event: "revoke_apple.failed", code: "revoke_unavailable", http: 500 }]);
});

Deno.test("revoke-apple: revoke rejected -> 502 apple_rejected, not retried", async () => {
  const f = fakeRevokeDeps({ apple: new FakeApple(undefined, [{ ok: false, kind: "rejected", error: "invalid_client", http: 400 }]) });
  assertEquals(await run(f), [502, { error: "apple_rejected" }]);
  assertEquals(f.apple!.revokes.length, 1);
  assertEquals(f.log.lines[0].code, "revoke_rejected");
  assertEquals(f.log.lines[0].error, "invalid_client");
});

Deno.test("revoke-apple: a thrown error -> 500 internal", async () => {
  const f = fakeRevokeDeps();
  f.deps.caller = () => Promise.reject(new Error(`network down for ${ALICE}`));
  assertEquals(await run(f), [500, { error: "internal" }]);
  assertEquals(f.log.lines, [{ level: "warn", event: "revoke_apple.failed", code: "internal" }]);
});

// Runs last (Deno runs tests in file order): every log line written above.
Deno.test("revoke-apple: logs never contain the code, a token, the Apple sub or a user id", () => {
  assert(allLogs.length > 10);
  const { strings } = walk(allLogs);
  for (const s of strings) {
    for (const secret of [CODE, REFRESH, ACCESS, APPLE_SUB, ALICE]) assert(!s.includes(secret), `log leaked ${secret}`);
  }
});
