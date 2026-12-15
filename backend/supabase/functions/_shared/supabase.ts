// Real dependencies for deployed / `supabase start` Edge Functions. Not imported by unit tests.
import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2.120.0";
import { pushFromEnv } from "./apns.ts";
import { appleFromEnv } from "./apple.ts";
import type { Deps, RevokeDeps, RpcResult, Store } from "./deps.ts";
import { consoleLogger } from "./log.ts";

function env(...names: string[]): string {
  for (const n of names) {
    const v = Deno.env.get(n);
    if (v) return v;
  }
  throw new Error("missing_env");
}

const url = () => env("SUPABASE_URL"); // privacy-ok: Supabase project URL (infrastructure)
const anonKey = () => env("SUPABASE_ANON_KEY", "SUPABASE_PUBLISHABLE_KEY");
const serviceKey = () => env("SUPABASE_SERVICE_ROLE_KEY", "SUPABASE_SECRET_KEY");

let service: SupabaseClient | null = null;
function serviceClient(): SupabaseClient {
  service ??= createClient(url(), serviceKey(), { auth: { persistSession: false, autoRefreshToken: false } }); // privacy-ok: Supabase project URL (infrastructure)
  return service;
}

function storeFor(db: SupabaseClient): Store {
  return {
    async subject(userId) {
      const { data, error } = await db.from("profiles").select("display_name, discreet_notifications, partner_view")
        .eq("id", userId).maybeSingle();
      if (error) throw new Error("store_subject");
      return data
        ? { displayName: data.display_name, discreet: data.discreet_notifications, overall: data.partner_view !== "per_module" }
        : null;
    },
    async deviceTokens(userIds) {
      if (!userIds.length) return [];
      const { data, error } = await db.from("device_tokens").select("apns_token, apns_env").in("user_id", userIds);
      if (error) throw new Error("store_tokens");
      return (data ?? []).map((r: { apns_token: string; apns_env: "sandbox" | "production" }) => ({
        token: r.apns_token,
        env: r.apns_env,
      }));
    },
    async deleteDeviceTokens(tokens) {
      if (tokens.length) await db.from("device_tokens").delete().in("apns_token", tokens);
    },
  };
}

export function realDeps(fn: string): Deps {
  const log = consoleLogger(fn);
  return {
    async userRpc<T>(authorization: string, name: string, args: Record<string, unknown>): Promise<RpcResult<T>> {
      const client = createClient(url(), anonKey(), { // privacy-ok: Supabase project URL (infrastructure)
        global: { headers: { Authorization: authorization } },
        auth: { persistSession: false, autoRefreshToken: false },
      });
      const { data, error } = await client.rpc(name, args);
      return { data: data as T, error: error ? { message: error.message, code: error.code } : null };
    },
    async serviceRpc<T>(name: string, args: Record<string, unknown>): Promise<RpcResult<T>> {
      const { data, error } = await serviceClient().rpc(name, args);
      return { data: data as T, error: error ? { message: error.message, code: error.code } : null };
    },
    store: storeFor(serviceClient()),
    push: pushFromEnv(log),
    log,
  };
}

/** revoke-apple: least privilege, no service-role client. The caller is read with a user-scoped anon client:
 *  GoTrue `GET /auth/v1/user` returns the caller's own `identities` and also rejects a JWT whose session was
 *  revoked (which the gateway's signature check alone does not). */
export function realRevokeDeps(fn: string): RevokeDeps {
  return {
    async caller(authorization: string) {
      const jwt = authorization.replace(/^Bearer\s+/i, "");
      const client = createClient(url(), anonKey(), { // privacy-ok: Supabase project URL (infrastructure)
        global: { headers: { Authorization: authorization } },
        auth: { persistSession: false, autoRefreshToken: false },
      });
      // An auth error (bad / revoked session) is null -> 401; a thrown network error ends as 500 `internal`.
      const { data, error } = await client.auth.getUser(jwt);
      if (error || !data?.user) return null;
      const apple = (data.user.identities ?? []).filter((i) => i.provider === "apple");
      // Exactly one Apple identity, else fail closed (never revoke when the binding is ambiguous).
      if (apple.length !== 1) return { appleSub: null };
      const sub = apple[0].identity_data?.sub;
      // supabase-js `UserIdentity.id` = GoTrue provider_id, which for Apple is the `sub`.
      const appleSub = typeof sub === "string" && sub ? sub : apple[0].id;
      return { appleSub: appleSub || null };
    },
    apple: appleFromEnv(),
    log: consoleLogger(fn),
  };
}
