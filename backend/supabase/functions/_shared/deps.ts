// Dependency seam for the Edge Function handlers: the real implementation (supabase.ts) talks to PostgREST;
// the Deno unit tests (functions/tests) pass fakes. Handlers never import supabase-js directly.
import type { AppleClient } from "./apple.ts";
import type { PushSender } from "./apns.ts";
import type { AndroidPushSender } from "./fcm.ts";
import type { Logger } from "./log.ts";
import type { PushStore } from "./push.ts";

export interface RpcResult<T = unknown> {
  data: T | null;
  error: { message: string; code?: string } | null;
}

/** Recipients are chosen by the database (notification_outbox), so the store only resolves names and tokens. */
export type Store = PushStore;

export interface Deps {
  /** Call a database function AS THE CALLER (their JWT → auth.uid()); RLS and grants apply. */
  userRpc<T = unknown>(authorization: string, fn: string, args: Record<string, unknown>): Promise<RpcResult<T>>;
  /** Call a service-role-only database function (outbox draining, watchdog bookkeeping). */
  serviceRpc<T = unknown>(fn: string, args: Record<string, unknown>): Promise<RpcResult<T>>;
  store: Store;
  push: PushSender;
  androidPush: AndroidPushSender;
  log: Logger;
}

/** `revoke-apple` only (guideline 5.1.1(v)): needs no RPC, store or push, and holds no service-role client. */
export interface RevokeDeps {
  /** The caller from their JWT: null = not a valid session (401). appleSub null = no (or no unambiguous) Apple
   *  identity. The user id is never handed to the handler. */
  caller(authorization: string): Promise<{ appleSub: string | null } | null>;
  /** null = Sign in with Apple key not configured (503). */
  apple: AppleClient | null;
  log: Logger;
}
