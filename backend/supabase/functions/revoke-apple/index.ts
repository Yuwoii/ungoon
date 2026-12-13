// Edge Function entry point — see ./handler.ts for the logic and api/openapi.yaml for the contract.
import { realRevokeDeps } from "../_shared/supabase.ts";
import { handle } from "./handler.ts";

const deps = realRevokeDeps("revoke-apple");
Deno.serve((req) => handle(req, deps));
