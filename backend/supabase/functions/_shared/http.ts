import { HttpError } from "./errors.ts";

export function json(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" },
  });
}

export function errorResponse(e: unknown): Response {
  if (e instanceof HttpError) {
    return json(e.status, e.field ? { error: e.code, field: e.field } : { error: e.code });
  }
  return json(500, { error: "internal" });
}

/** The caller's `Authorization: Bearer <jwt>` header (the gateway already verified it when verify_jwt = true). */
export function requireBearer(req: Request): string {
  const h = req.headers.get("authorization") ?? "";
  if (!/^Bearer\s+\S+$/i.test(h)) throw new HttpError(401, "auth_required");
  return h;
}

const MAX_BODY_BYTES = 4096;

export async function readJsonObject(req: Request): Promise<Record<string, unknown>> {
  if (req.method !== "POST") throw new HttpError(405, "method_not_allowed");
  const text = await req.text();
  if (text.length > MAX_BODY_BYTES) throw new HttpError(413, "body_too_large");
  let v: unknown;
  try {
    v = text.length ? JSON.parse(text) : {};
  } catch {
    throw new HttpError(400, "invalid_json");
  }
  if (typeof v !== "object" || v === null || Array.isArray(v)) throw new HttpError(400, "invalid_json");
  return v as Record<string, unknown>;
}
