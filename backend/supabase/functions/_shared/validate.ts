// Input validation for every Edge Function (PR-1: typed, allowlisted fields only — unknown keys are REJECTED,
// so a client can never smuggle extra data such as an app or site identifier through the API).
import { HttpError } from "./errors.ts";

export const MODULE_KINDS = ["social", "gaming", "gambling", "porn", "custom"] as const; // MO-1
export const LEVELS = ["nudge", "commit", "lockdown"] as const; // LV-1
export const UNLOCK_MINUTES = [5, 15, 30, 60] as const; // UR-1 (Proposed)
export const REASON_CODES = ["work", "talking", "other"] as const; // UR-1 preset codes
export const AUTH_STATUSES = ["approved", "denied", "not_determined"] as const; // TA-2
/** Note 09 §8: state of the Safari content blocker. A state only — never which list or what it blocks. */
export const WEB_BLOCKER_STATES = ["not_set_up", "on", "off", "fault"] as const;
export const CLIENT_TAMPER_KINDS = [
  "auth_revoked", "module_weakened", "weakening_started", "weakening_cancelled", "selfcheck_mismatch",
  "web_blocker_off", // note 09 §8: Safari content blocker switched off in Settings; carries nothing but the time
] as const; // TA-1/4/5, LV-11 (heartbeat_missing is server-only; threshold_raised is dormant since 2026-12-05, never client-sent)
export const WEAKENING_TAMPER_KINDS = ["module_weakened", "weakening_started", "weakening_cancelled"] as const;
/** LV-10 / LV-11 / TA-4: the KIND of a weakening (mirrors UngoonCore `WeakeningReason`), never its target. */
export const WEAKEN_CHANGES = [
  "lower_level", "disable_module", "delete_module", "remove_targets", "raise_allowance", "raise_open_cap",
  "narrow_schedule", "shorten_pause", "shorten_cooldown", "web_filter_off",
  "remove_custom_domain", // privacy-ok: a change KIND; the domain itself never leaves the device
] as const; // unpairing is not a weakening (PA-5, owner decision 2026-12-04)
export const REQUEST_KINDS = ["unlock", "weakening"] as const;

export type ModuleKind = typeof MODULE_KINDS[number];
export type Level = typeof LEVELS[number];
export type ReasonCode = typeof REASON_CODES[number];
export type AuthStatus = typeof AUTH_STATUSES[number];
export type WebBlockerState = typeof WEB_BLOCKER_STATES[number];
export type ClientTamperKind = typeof CLIENT_TAMPER_KINDS[number];
export type WeakenChange = typeof WEAKEN_CHANGES[number];
export type RequestKind = typeof REQUEST_KINDS[number];

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const ISO_TS = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,6})?(Z|[+-]\d{2}:\d{2})$/;
const APP_VERSION = /^[0-9]{1,4}(\.[0-9]{1,4}){0,3}( \([0-9]{1,8}\))?$/;
const INVITE_CODE = /^[A-Za-z0-9 -]{8,12}$/;

function bad(field: string): never {
  throw new HttpError(400, "invalid_input", field);
}

export function onlyKeys(body: Record<string, unknown>, allowed: readonly string[]): void {
  for (const k of Object.keys(body)) if (!allowed.includes(k)) bad(k);
}

export function oneOf<T extends string>(body: Record<string, unknown>, k: string, set: readonly T[]): T {
  const v = body[k];
  if (typeof v !== "string" || !(set as readonly string[]).includes(v)) bad(k);
  return v as T;
}

export function optOneOf<T extends string>(body: Record<string, unknown>, k: string, set: readonly T[]): T | null {
  return body[k] === undefined || body[k] === null ? null : oneOf(body, k, set);
}

export function int(body: Record<string, unknown>, k: string, min: number, max: number): number {
  const v = body[k];
  if (typeof v !== "number" || !Number.isInteger(v) || v < min || v > max) bad(k);
  return v;
}

export function optInt(body: Record<string, unknown>, k: string, min: number, max: number, dflt: number | null) {
  return body[k] === undefined || body[k] === null ? dflt : int(body, k, min, max);
}

export function intIn(body: Record<string, unknown>, k: string, set: readonly number[]): number {
  const v = body[k];
  if (typeof v !== "number" || !set.includes(v)) bad(k);
  return v;
}

export function uuid(body: Record<string, unknown>, k: string): string {
  const v = body[k];
  if (typeof v !== "string" || !UUID.test(v)) bad(k);
  return v.toLowerCase();
}

export function timestamp(body: Record<string, unknown>, k: string): string {
  const v = body[k];
  if (typeof v !== "string" || !ISO_TS.test(v) || Number.isNaN(Date.parse(v))) bad(k);
  return new Date(v).toISOString();
}

/** MO-1 (Proposed): presets use slot 0 (default); Custom modules must name slot 1..3 (`custom_1` … `custom_3`). */
function slot(body: Record<string, unknown>, kind: ModuleKind): number {
  if (kind !== "custom") {
    if ((optInt(body, "module_slot", 0, 0, 0) as number) !== 0) bad("module_slot");
    return 0;
  }
  const s = optInt(body, "module_slot", 1, 3, null);
  if (s === null) bad("module_slot");
  return s as number;
}

// ---------- per-function bodies ----------

export type UnlockRequestInput =
  | {
    request_kind: "unlock";
    module_kind: ModuleKind;
    module_slot: number;
    level: Level;
    requested_minutes: number;
    reason_code: ReasonCode | null;
  }
  | {
    request_kind: "weakening";
    module_kind: ModuleKind;
    module_slot: number;
    level: Level;
    weaken_change: WeakenChange;
    level_to: Level | null;
    reason_code: ReasonCode | null;
  };
/**
 * UR-1: module kind/slot, level, minutes, optional preset reason code. LV-11 "Ask partner" (request_kind
 * "weakening"): the change KIND and, for lower_level only, the target level. No target, app, site or free text.
 */ // privacy-ok: describes what is forbidden
export function parseUnlockRequest(body: Record<string, unknown>): UnlockRequestInput {
  const request_kind = body.request_kind === undefined ? "unlock" : oneOf(body, "request_kind", REQUEST_KINDS);
  const module_kind = oneOf(body, "module_kind", MODULE_KINDS);
  const level = oneOf(body, "level", LEVELS);
  if (request_kind === "unlock") {
    onlyKeys(body, ["request_kind", "module_kind", "module_slot", "level", "requested_minutes", "reason_code"]);
    return {
      request_kind,
      module_kind,
      module_slot: slot(body, module_kind),
      level,
      requested_minutes: intIn(body, "requested_minutes", UNLOCK_MINUTES),
      reason_code: optOneOf(body, "reason_code", REASON_CODES),
    };
  }
  onlyKeys(body, ["request_kind", "module_kind", "module_slot", "level", "weaken_change", "level_to", "reason_code"]);
  const weaken_change = oneOf(body, "weaken_change", WEAKEN_CHANGES);
  let level_to: Level | null = null;
  if (weaken_change === "lower_level") {
    level_to = oneOf(body, "level_to", LEVELS);
    if (LEVELS.indexOf(level_to) >= LEVELS.indexOf(level)) bad("level_to");
  } else if (body.level_to !== undefined) bad("level_to");
  return {
    request_kind,
    module_kind,
    module_slot: slot(body, module_kind),
    level,
    weaken_change,
    level_to,
    reason_code: optOneOf(body, "reason_code", REASON_CODES),
  };
}

export interface UnlockRespondInput {
  request_id: string;
  approve: boolean;
  granted_minutes: number | null;
}
/** UR-2: approve (optionally for 5/15/30/60 min) or deny. */
export function parseUnlockRespond(body: Record<string, unknown>): UnlockRespondInput {
  onlyKeys(body, ["request_id", "decision", "granted_minutes"]);
  const decision = oneOf(body, "decision", ["approve", "deny"] as const);
  const granted = body.granted_minutes === undefined || body.granted_minutes === null
    ? null
    : intIn(body, "granted_minutes", UNLOCK_MINUTES);
  if (decision === "deny" && granted !== null) bad("granted_minutes");
  return { request_id: uuid(body, "request_id"), approve: decision === "approve", granted_minutes: granted };
}

export const DEVICE_PLATFORMS = ["ios", "android"] as const;
export type DevicePlatform = typeof DEVICE_PLATFORMS[number];

export interface HeartbeatInput {
  device_id: string;
  sent_at: string;
  auth_status: AuthStatus;
  shields_expected_count: number;
  shields_applied_count: number;
  enabled_nudge_count: number;
  enabled_commit_count: number;
  enabled_lockdown_count: number;
  app_version: string;
  /** Note 09 §8; null = not sent (app versions before build 5). */
  web_blocker_state: WebBlockerState | null;
  /** B3; null = not sent (the iPhone app). Android always sends it. */
  platform: DevicePlatform | null;
}
/**
 * TA-2: exactly timestamp, authorisation state, counts and app version, plus (note 09 §8, optional) the Safari
 * content blocker's state as one of four enum words and (B3, optional) the platform, ios or android.
 */
export function parseHeartbeat(body: Record<string, unknown>): HeartbeatInput {
  onlyKeys(body, [
    "device_id", "sent_at", "auth_status", "shields_expected_count", "shields_applied_count",
    "enabled_nudge_count", "enabled_commit_count", "enabled_lockdown_count", "app_version", "web_blocker_state",
    "platform",
  ]);
  const v = body.app_version;
  if (typeof v !== "string" || !APP_VERSION.test(v)) bad("app_version");
  return {
    device_id: uuid(body, "device_id"),
    sent_at: timestamp(body, "sent_at"),
    auth_status: oneOf(body, "auth_status", AUTH_STATUSES),
    shields_expected_count: int(body, "shields_expected_count", 0, 1000),
    shields_applied_count: int(body, "shields_applied_count", 0, 1000),
    enabled_nudge_count: optInt(body, "enabled_nudge_count", 0, 50, 0) as number,
    enabled_commit_count: optInt(body, "enabled_commit_count", 0, 50, 0) as number,
    enabled_lockdown_count: optInt(body, "enabled_lockdown_count", 0, 50, 0) as number,
    app_version: v,
    web_blocker_state: optOneOf(body, "web_blocker_state", WEB_BLOCKER_STATES),
    platform: optOneOf(body, "platform", DEVICE_PLATFORMS),
  };
}

export interface TamperReportInput {
  kind: ClientTamperKind;
  detected_at: string;
  module_kind: ModuleKind | null;
  module_slot: number | null;
  weaken_change: WeakenChange | null;
  level_from: Level | null;
  level_to: Level | null;
  effective_at: string | null;
  mismatch_count: number | null;
}
/**
 * TA-1 / TA-4 / TA-5 / LV-11. Weakening kinds carry the change KIND (every WeakeningReason), plus the module,
 * levels only for lower_level, and effective_at only for weakening_started. auth_revoked and web_blocker_off
 * (note 09 §8) carry nothing but the time.
 */
export function parseTamperReport(body: Record<string, unknown>): TamperReportInput {
  onlyKeys(body, ["kind", "detected_at", "module_kind", "module_slot", "weaken_change", "level_from", "level_to",
    "effective_at", "mismatch_count"]);
  const kind = oneOf(body, "kind", CLIENT_TAMPER_KINDS);
  const detected_at = timestamp(body, "detected_at");
  const none: TamperReportInput = { kind, detected_at, module_kind: null, module_slot: null, weaken_change: null,
    level_from: null, level_to: null, effective_at: null, mismatch_count: null };
  if ((WEAKENING_TAMPER_KINDS as readonly string[]).includes(kind)) {
    if (body.mismatch_count !== undefined) bad("mismatch_count");
    const weaken_change = oneOf(body, "weaken_change", WEAKEN_CHANGES);
    const out: TamperReportInput = { ...none, weaken_change };
    out.module_kind = oneOf(body, "module_kind", MODULE_KINDS);
    out.module_slot = slot(body, out.module_kind);
    if (weaken_change === "lower_level") {
      out.level_from = oneOf(body, "level_from", LEVELS);
      out.level_to = oneOf(body, "level_to", LEVELS);
      if (LEVELS.indexOf(out.level_to) >= LEVELS.indexOf(out.level_from)) bad("level_to"); // must be weaker (LV-10)
    } else {
      for (const k of ["level_from", "level_to"]) if (body[k] !== undefined) bad(k);
    }
    if (kind === "weakening_started") out.effective_at = timestamp(body, "effective_at");
    else if (body.effective_at !== undefined) bad("effective_at");
    return out;
  }
  for (const k of ["module_kind", "module_slot", "weaken_change", "level_from", "level_to", "effective_at"]) {
    if (body[k] !== undefined) bad(k);
  }
  if (kind === "selfcheck_mismatch") return { ...none, mismatch_count: int(body, "mismatch_count", 1, 1000) };
  if (body.mismatch_count !== undefined) bad("mismatch_count");
  return none;
}

export interface SosInput {
  module_kind: ModuleKind | null;
}
/** SO-4: nothing but an optional, opt-in module kind. */
export function parseSos(body: Record<string, unknown>): SosInput {
  onlyKeys(body, ["module_kind"]);
  return { module_kind: optOneOf(body, "module_kind", MODULE_KINDS) };
}

export type PairingInput =
  | { action: "create_invite" }
  | { action: "accept"; code: string }
  | { action: "lookup"; code: string }
  | { action: "end"; partnership_id: string }
  | { action: "request_back"; partnership_id: string }
  | { action: "respond_back"; request_id: string; accept: boolean }
  | { action: "cancel_back"; request_id: string };
/** PA-1 / PA-2 (accept, lookup for P4-Confirm) / PA-5. */
export function parsePairing(body: Record<string, unknown>): PairingInput {
  const action = oneOf(body, "action",
    ["create_invite", "accept", "lookup", "end", "request_back", "respond_back", "cancel_back"] as const);
  if (action === "create_invite") {
    onlyKeys(body, ["action"]);
    return { action };
  }
  if (action === "accept" || action === "lookup") {
    onlyKeys(body, ["action", "code"]);
    const c = body.code;
    if (typeof c !== "string" || !INVITE_CODE.test(c)) bad("code");
    return { action, code: c };
  }
  if (action === "respond_back") { // PA-3 partner-back (build 8)
    onlyKeys(body, ["action", "request_id", "accept"]);
    if (typeof body.accept !== "boolean") bad("accept");
    return { action, request_id: uuid(body, "request_id"), accept: body.accept as boolean };
  }
  if (action === "cancel_back") {
    onlyKeys(body, ["action", "request_id"]);
    return { action, request_id: uuid(body, "request_id") };
  }
  onlyKeys(body, ["action", "partnership_id"]);
  return { action, partnership_id: uuid(body, "partnership_id") };
}

/** Vault "11 Squads" §7: the 10 frozen actions of the `squad` Edge Function (K0; UngoonCore `SquadAction`). */
export const SQUAD_ACTIONS = [
  "create", "invite", "join", "leave", "remove", "checkin", "set_sharing", "cheer", "block", "unblock",
] as const;
/** D11: the Weekly check-in mood (`squad_week_mood`); absent / null = "Just checking in" or not shared. */
export const SQUAD_MOODS = ["good", "mixed", "rough"] as const;
export type SquadMood = typeof SQUAD_MOODS[number];

const ISO_DAY = /^(\d{4})-(\d{2})-(\d{2})$/;

/** SQ-6: a real calendar day `yyyy-MM-dd` that is a Monday (the server also checks the ±1 day window). */
function weekStart(body: Record<string, unknown>, k: string): string {
  const v = body[k];
  const m = typeof v === "string" ? ISO_DAY.exec(v) : null;
  if (!m) bad(k);
  const d = new Date(Date.UTC(Number(m[1]), Number(m[2]) - 1, Number(m[3])));
  if (Number.isNaN(d.getTime()) || d.toISOString().slice(0, 10) !== v || d.getUTCDay() !== 1) bad(k);
  return v as string;
}

function optBool(body: Record<string, unknown>, k: string): boolean | null {
  const v = body[k];
  if (v === undefined || v === null) return null;
  if (typeof v !== "boolean") bad(k);
  return v;
}

export type SquadInput =
  | { action: "create" | "invite" | "leave" }
  | { action: "join"; code: string }
  | { action: "remove" | "cheer" | "block" | "unblock"; user_id: string }
  | { action: "checkin"; week_start: string; mood: SquadMood | null }
  | { action: "set_sharing"; share_streak: boolean | null; share_struggling_signal: boolean | null };
/**
 * 11 Squads §7. Every body is an action word plus at most: an invite code (join), another member's opaque account
 * id (remove, cheer, block, unblock), a Monday and a mood enum (checkin) or two booleans (set_sharing). No name, no
 * text, no time of day, never a module kind (D7). `set_sharing` without either flag changes nothing and returns
 * the current flags (K6 reads its toggles this way).
 */
export function parseSquad(body: Record<string, unknown>): SquadInput {
  const action = oneOf(body, "action", SQUAD_ACTIONS);
  if (action === "create" || action === "invite" || action === "leave") {
    onlyKeys(body, ["action"]);
    return { action };
  }
  if (action === "join") {
    onlyKeys(body, ["action", "code"]);
    const c = body.code;
    if (typeof c !== "string" || !INVITE_CODE.test(c)) bad("code");
    return { action, code: c };
  }
  if (action === "checkin") {
    onlyKeys(body, ["action", "week_start", "mood"]);
    return { action, week_start: weekStart(body, "week_start"), mood: optOneOf(body, "mood", SQUAD_MOODS) };
  }
  if (action === "set_sharing") {
    onlyKeys(body, ["action", "share_streak", "share_struggling_signal"]);
    return {
      action,
      share_streak: optBool(body, "share_streak"),
      share_struggling_signal: optBool(body, "share_struggling_signal"),
    };
  }
  onlyKeys(body, ["action", "user_id"]);
  return { action, user_id: uuid(body, "user_id") };
}

/** SQ-3: the same normalisation as `lookup_invite` / `accept_invite` (spaces and dashes dropped, upper case); the
 *  database only ever sees the SHA-256 hex of the result (`squad_join(p_hash)`), never the code. */
export async function squadCodeHash(code: string): Promise<string> {
  const norm = code.replace(/[\s-]/g, "").toUpperCase();
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(norm));
  return Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, "0")).join("");
}

export interface RevokeAppleInput {
  authorization_code: string;
}

/** revoke-apple: Apple's one-time authorization code (opaque, from Apple, never stored or logged). Apple does not
 *  document its alphabet, so only printable ASCII without spaces, 1..2048 chars. */
export function parseRevokeApple(body: Record<string, unknown>): RevokeAppleInput {
  onlyKeys(body, ["authorization_code"]);
  const v = body.authorization_code;
  if (typeof v !== "string" || v.length < 1 || v.length > 2048 || !/^[\x21-\x7e]+$/.test(v)) bad("authorization_code");
  return { authorization_code: v };
}
