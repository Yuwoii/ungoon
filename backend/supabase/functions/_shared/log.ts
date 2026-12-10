// Privacy-safe structured logging (brief D7, PR-1). Logs carry an event name plus counts, booleans and a small
// set of enum-like string fields. Anything else — names, ids, tokens, free text — is dropped, so a careless call
// cannot leak a display name, user id, APNs token or anything that could identify an app or site.

const ALLOWED_STRING_FIELDS = new Set(["fn", "type", "code", "error", "status", "action", "kind", "result"]);
const ENUMISH = /^[a-z][a-z0-9_.-]{0,40}$/;
// Vice categories (module kinds) are sensitive (they reveal e.g. a gambling problem) and logs sit next to the
// platform's request metadata (IP, time). 03 Tech Architecture §6.4: logs carry event type, status and counts only.
// So a module-kind value is dropped from every field, whatever key a caller used. (Kept in sync with
// validate.ts MODULE_KINDS; not imported to keep this module dependency-free.)
const MODULE_KIND_VALUES = new Set(["social", "gaming", "gambling", "porn", "custom"]);

export type LogFields = Record<string, string | number | boolean | null | undefined>;

export interface Logger {
  info(event: string, fields?: LogFields): void;
  warn(event: string, fields?: LogFields): void;
  error(event: string, fields?: LogFields): void;
}

export function sanitize(fields: LogFields = {}): Record<string, string | number | boolean> {
  const out: Record<string, string | number | boolean> = {};
  for (const [k, v] of Object.entries(fields)) {
    if (typeof v === "number" && Number.isFinite(v)) out[k] = v;
    else if (typeof v === "boolean") out[k] = v;
    else if (
      typeof v === "string" && ALLOWED_STRING_FIELDS.has(k) && ENUMISH.test(v) && !MODULE_KIND_VALUES.has(v)
    ) out[k] = v;
  }
  return out;
}

export function consoleLogger(fn: string): Logger {
  const emit = (level: string, event: string, fields?: LogFields) => {
    const line = JSON.stringify({ level, fn, event: ENUMISH.test(event) ? event : "event", ...sanitize(fields) });
    if (level === "error") console.error(line);
    else if (level === "warn") console.warn(line);
    else console.log(line);
  };
  return {
    info: (e, f) => emit("info", e, f),
    warn: (e, f) => emit("warn", e, f),
    error: (e, f) => emit("error", e, f),
  };
}

/** Test logger that records sanitized lines. */
export function memoryLogger(): Logger & { lines: Array<{ level: string; event: string } & Record<string, unknown>> } {
  const lines: Array<{ level: string; event: string } & Record<string, unknown>> = [];
  const rec = (level: string) => (event: string, fields?: LogFields) =>
    lines.push({ level, event, ...sanitize(fields) });
  return { lines, info: rec("info"), warn: rec("warn"), error: rec("error") };
}
