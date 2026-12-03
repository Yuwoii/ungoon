// Test doubles for the Deps seam (no network, no database).
import type { DeviceTarget, PushResult, PushSender } from "../_shared/apns.ts";
import type { Deps, RpcResult, Store } from "../_shared/deps.ts";
import type { OutboxRow } from "../_shared/push.ts";
import { memoryLogger } from "../_shared/log.ts";

export const ALICE = "11111111-1111-4111-8111-111111111111";
export const BOB = "22222222-2222-4222-8222-222222222222";
export const CLEO = "33333333-3333-4333-8333-333333333333";

export interface Sent {
  target: DeviceTarget;
  payload: Record<string, unknown>;
}

export class FakePush implements PushSender {
  readonly configured = true;
  sent: Sent[] = [];
  constructor(public result: PushResult["status"] = "sent") {}
  send(target: DeviceTarget, payload: Record<string, unknown>): Promise<PushResult> {
    this.sent.push({ target, payload });
    return Promise.resolve({ status: this.result } as PushResult);
  }
}

export type RpcHandler = (fn: string, args: Record<string, unknown>, auth?: string) => RpcResult;

export function fakeDeps(opts: {
  userRpc?: RpcHandler;
  serviceRpc?: RpcHandler;
  /** Rows public.claim_notifications returns (filtered by p_subject like the database does). */
  outbox?: OutboxRow[];
  names?: Record<string, { displayName: string; discreet: boolean; overall?: boolean }>;
  tokens?: Record<string, DeviceTarget[]>;
  push?: FakePush;
} = {}) {
  const calls: Array<{ kind: "user" | "service"; fn: string; args: Record<string, unknown> }> = [];
  const deleted: string[] = [];
  const names = opts.names ?? {
    [ALICE]: { displayName: "Alice", discreet: false },
    [BOB]: { displayName: "Bob", discreet: false },
    [CLEO]: { displayName: "Cleo", discreet: true },
  };
  const tokens = opts.tokens ?? {
    [ALICE]: [{ token: "a".repeat(64), env: "sandbox" }],
    [BOB]: [{ token: "b".repeat(64), env: "sandbox" }],
    [CLEO]: [{ token: "c".repeat(64), env: "production" }],
  };
  const store: Store = {
    subject: (u) => Promise.resolve(names[u] ?? null),
    deviceTokens: (ids) => Promise.resolve(ids.flatMap((i) => tokens[i] ?? [])),
    deleteDeviceTokens: (t) => {
      deleted.push(...t);
      return Promise.resolve();
    },
  };
  const push = opts.push ?? new FakePush();
  const log = memoryLogger();
  const deps: Deps = {
    userRpc: <T>(auth: string, fn: string, args: Record<string, unknown>) => {
      calls.push({ kind: "user", fn, args });
      return Promise.resolve((opts.userRpc ?? (() => ({ data: null, error: { message: "UG_NOT_FOUND" } })))(fn, args, auth) as RpcResult<T>);
    },
    serviceRpc: <T>(fn: string, args: Record<string, unknown>) => {
      calls.push({ kind: "service", fn, args });
      if (fn === "claim_notifications" && !opts.serviceRpc) {
        const rows = (opts.outbox ?? []).filter((r) => args.p_subject == null || r.subject_id === args.p_subject);
        return Promise.resolve({ data: rows, error: null } as RpcResult<T>);
      }
      return Promise.resolve((opts.serviceRpc ?? (() => ({ data: 1, error: null })))(fn, args) as RpcResult<T>);
    },
    store,
    push,
    log,
  };
  return { deps, calls, deleted, push, log };
}

export function post(body: unknown, headers: Record<string, string> = { authorization: "Bearer test.jwt.token" }) {
  return new Request("http://local/fn", {
    method: "POST",
    headers: { "content-type": "application/json", ...headers },
    body: typeof body === "string" ? body : JSON.stringify(body),
  });
}

/** Every key and string value anywhere inside a JSON value. */
export function walk(v: unknown, keys: string[] = [], strings: string[] = []): { keys: string[]; strings: string[] } {
  if (typeof v === "string") strings.push(v);
  else if (Array.isArray(v)) v.forEach((x) => walk(x, keys, strings));
  else if (v && typeof v === "object") {
    for (const [k, x] of Object.entries(v)) {
      keys.push(k);
      walk(x, keys, strings);
    }
  }
  return { keys, strings };
}

/** An outbox row with defaults (alice → bob). */
export function row(type: string, extra: Partial<OutboxRow> = {}): OutboxRow {
  return {
    id: 1, type, recipient_id: BOB, subject_id: ALICE, module_owner_id: ALICE, module_kind: null, weaken_change: null,
    level_from: null, level_to: null, minutes: null, hours_from: null, hours_to: null, request_id: null, event_id: null,
    ...extra,
  };
}
