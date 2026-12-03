// Edge Function entry point — see ./handler.ts for the logic and api/openapi.yaml for the contract.
import { realDeps } from "../_shared/supabase.ts";
import { handle } from "./handler.ts";

const deps = realDeps("tamper-watchdog");
Deno.serve((req) => handle(req, deps));
