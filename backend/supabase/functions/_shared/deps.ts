// Dependency seam for the Edge Function handlers: the real implementation (supabase.ts) talks to PostgREST;
// the Deno unit tests (functions/tests) pass fakes. Handlers never import supabase-js directly.
import type { PushSender } from "./apns.ts";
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
  log: Logger;
}
