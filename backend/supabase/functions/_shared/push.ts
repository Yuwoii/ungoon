// Notification catalogue + fan-out (PR-5, TA-6, UR-2, PA-2, PA-5, NFR-9).
//
// iPhone payloads (Android: buildAndroidPush, far less) carry ONLY: a localisation key, the subject's display name, minutes/hours numbers, the squad streak
// count (squad_week_complete), and opaque ids for
// the in-app deep link. The module kind is encoded in the loc-key (so the app's String Catalog words it), and is
// replaced by `discreet` when the module owner turned on discreet notifications (PR-5) or did not
// agree to share kinds with the partner (PA-8, partner_view overall; then the change kind and levels are dropped too
// and web_blocker_off goes out as module_weakened). Never an app, site,
// domain, token, reason text or Custom label (PR-1, PR-2). The app's catalog must define every key built here
// (pattern documented in backend/README.md "Push catalogue").
import type { DeviceTarget, PushSender } from "./apns.ts";
import type { AndroidPush, AndroidPushSender, AndroidTarget } from "./fcm.ts";
import type { Level, ModuleKind, WeakenChange } from "./validate.ts";
import type { Logger } from "./log.ts";

type Req = { requestId: string; moduleKind: ModuleKind };
type Weak = { eventId: string; moduleKind: ModuleKind | null; change: WeakenChange; from: Level | null; to: Level | null };
export type Message =
  | ({ type: "unlock_requested"; minutes: number } & Req) // UR-2 → partner
  | ({ type: "unlock_approved"; minutes: number } & Req) // UR-2 → user
  | ({ type: "unlock_denied" } & Req) // UR-2 → user
  | ({ type: "unlock_expired" } & Req) // UR-4 → user ("No answer")
  | ({ type: "weakening_requested"; change: WeakenChange; from: Level | null; to: Level | null } & Req) // LV-11 → partner
  | ({ type: "weakening_approved" } & Req) // LV-11 → user
  | ({ type: "weakening_denied" } & Req) // LV-11 → user
  | ({ type: "weakening_expired" } & Req) // LV-11 → user
  | { type: "partner_paired" } // PA-2 → inviter; build 8: also → B when A accepts B's partner-back request
  // PA-3 (build 8) → A: "{name} asks you to be their partner too." requestId = the partner-back request
  // (partnerships.id) for the deep link to the accept/decline card; name only.
  | { type: "partner_back_requested"; requestId: string }
  | { type: "partner_unpaired" } // PA-5 → the other side; tamper-style like auth_revoked (name + time only)
  | { type: "auth_revoked"; eventId: string } // TA-1 → partner
  // Note 09 §7.2 → partner: "{name}'s Safari website list was switched off." Name + event id only — the payload
  // never says which list or what it blocks. The restore reuses protection_restored.
  | { type: "web_blocker_off"; eventId: string }
  | { type: "heartbeat_missing"; eventId: string; thresholdHours: number } // TA-3 → partner
  | { type: "back_online"; eventId: string } // TA-3 → partner
  | { type: "protection_restored"; eventId: string } // TA-7 → partner
  | ({ type: "module_weakened" } & Weak) // TA-4 → partner
  | ({ type: "weakening_started" } & Weak) // TA-4 / LV-11 → partner
  | ({ type: "weakening_cancelled" } & Weak) // LV-11 → partner
  // TA-3: DORMANT since 2026-12-05 (threshold fixed at 36 h, migration 20261205000100) — nothing queues it any more;
  // kept because the Postgres enum value cannot be dropped and an old outbox row must still map.
  | { type: "threshold_raised"; eventId: string; fromHours: number; toHours: number }
  | { type: "sos"; moduleKind: ModuleKind | null } // SO-4 → partner
  // Squads (vault "11 Squads" §7, K2). Never a module kind, level, change or time: the name and, for a completed
  // week, the squad streak count. Category SQUAD, thread `squad`. Immediate: member_joined (→ existing members),
  // removed (→ the removed person, no name). Daily 18:00 digest: rough_week, cheer, week_complete.
  | { type: "squad_member_joined" } // SQ-3: "{name} joined your squad."
  | { type: "squad_rough_week" } // SQ-8: "{name} could use some encouragement this week." (.discreet: no name)
  | { type: "squad_cheer" } // SQ-9: "{name} is cheering you on."
  | { type: "squad_removed" } // SQ-11: neutral, no name
  | { type: "squad_week_complete"; weekCount: number }; // SQ-7: everyone checked in; weeks in a row

export interface Subject {
  displayName: string;
  /** PR-5: the module owner's discreet setting → module kind replaced by `discreet`. */
  discreet: boolean;
  /** PA-8: the module owner did not agree to share kinds → also no module kind, change kind or levels. */
  overall?: boolean;
}

const CATEGORY: Partial<Record<Message["type"], string>> = { // privacy-ok: APNs notification category (action set), not an app category
  unlock_requested: "UNLOCK_REQUEST", // actions Approve / Deny / Approve for… (UR-2), defined in the app
  weakening_requested: "WEAKENING_REQUEST", // actions Approve / Deny (LV-11)
  auth_revoked: "TAMPER_ALERT",
  web_blocker_off: "TAMPER_ALERT", // note 09 §7.2: partner-alerting like auth_revoked
  partner_unpaired: "TAMPER_ALERT", // PA-5 (owner decision 2026-12-04): unpairing alerts like a tamper event
  heartbeat_missing: "TAMPER_ALERT",
  module_weakened: "TAMPER_ALERT",
  weakening_started: "TAMPER_ALERT",
  threshold_raised: "TAMPER_ALERT",
  squad_member_joined: "SQUAD", // 11 Squads §7: no actions; a tap opens K1
  squad_rough_week: "SQUAD",
  squad_cheer: "SQUAD",
  squad_removed: "SQUAD",
  squad_week_complete: "SQUAD",
  sos: "HARD_MOMENT", // SO-4 "hard moment" message (Round 1 Step 3: no "SOS" anywhere the partner sees); loc-keys stay push.sos.*
};

function kindKey(kind: ModuleKind | null, s: Subject): string {
  if (s.discreet || s.overall) return "discreet";
  return kind ?? "any";
}

/** `<change>` or, for lower_level, `lower_level.<from>_<to>`; `change` when the owner chose the overall view. */
function changeKey(change: WeakenChange, from: Level | null, to: Level | null, s: Subject): string {
  if (s.overall) return "change";
  return change === "lower_level" && from && to ? `lower_level.${from}_${to}` : change;
}

/** 11 Squads §7: the Rough-week push names nobody when the subject turned on discreet notifications (PR-5). */
function squadDiscreet(s: Subject): string {
  return s.discreet ? ".discreet" : "";
}

/** Squad pushes carry no module, so no kind key; the thread keeps them apart from partner alerts. */
export function isSquadType(type: string): boolean {
  return type.startsWith("squad_");
}

/** Build the APNs payload for one message. Pure; unit-tested for the privacy allowlist. */
export function buildPayload(msg: Message, subject: Subject): Record<string, unknown> {
  // PA-8: only modules with a Safari list can cause web_blocker_off, so without consent it goes out as the neutral
  // weakening (same event id, no list, no kind). The app words it "{name} made a module less strict."
  if (msg.type === "web_blocker_off" && subject.overall) {
    return buildPayload(
      { type: "module_weakened", eventId: msg.eventId, moduleKind: null, change: "web_filter_off", from: null, to: null },
      subject,
    );
  }
  const name = subject.displayName;
  let locKey: string;
  let args: string[] = [name];
  const data: Record<string, string> = { type: msg.type };
  switch (msg.type) {
    case "unlock_requested":
    case "unlock_approved":
      locKey = `push.${msg.type}.${kindKey(msg.moduleKind, subject)}`;
      args = [name, String(msg.minutes)];
      data.request_id = msg.requestId;
      break;
    case "weakening_requested":
      locKey = `push.weakening_requested.${kindKey(msg.moduleKind, subject)}.${changeKey(msg.change, msg.from, msg.to, subject)}`;
      data.request_id = msg.requestId;
      break;
    case "unlock_denied":
    case "unlock_expired":
    case "weakening_approved":
    case "weakening_denied":
    case "weakening_expired":
      locKey = `push.${msg.type}.${kindKey(msg.moduleKind, subject)}`;
      data.request_id = msg.requestId;
      break;
    case "module_weakened":
    case "weakening_started":
    case "weakening_cancelled":
      locKey = `push.${msg.type}.${kindKey(msg.moduleKind, subject)}.${changeKey(msg.change, msg.from, msg.to, subject)}`;
      data.event_id = msg.eventId;
      break;
    case "heartbeat_missing":
      locKey = "push.heartbeat_missing";
      args = [name, String(msg.thresholdHours)];
      data.event_id = msg.eventId;
      break;
    case "threshold_raised":
      locKey = "push.threshold_raised";
      args = [name, String(msg.fromHours), String(msg.toHours)];
      data.event_id = msg.eventId;
      break;
    case "auth_revoked":
    case "web_blocker_off":
    case "back_online":
    case "protection_restored":
      locKey = `push.${msg.type}`;
      data.event_id = msg.eventId;
      break;
    case "partner_unpaired": // PA-5: tamper-style, same key family / thread / category as auth_revoked, no event id
      locKey = "push.partner_unpaired";
      break;
    case "sos":
      locKey = `push.sos.${msg.moduleKind ? kindKey(msg.moduleKind, subject) : "none"}`;
      break;
    case "partner_paired":
      locKey = "push.partner_paired";
      break;
    case "partner_back_requested": // PA-3 (build 8): name only, deep link to the request
      locKey = "push.partner_back_requested";
      data.request_id = msg.requestId;
      break;
    case "squad_member_joined": // 11 Squads §7: name only, no ids (one squad per user: a tap opens K1)
    case "squad_cheer":
      locKey = `push.${msg.type}`;
      break;
    case "squad_rough_week": // SQ-8 / PR-5: the discreet variant sends no name at all
      locKey = `push.squad_rough_week${squadDiscreet(subject)}`;
      args = subject.discreet ? [] : [name];
      break;
    case "squad_removed": // SQ-11: neutral, nobody named
      locKey = "push.squad_removed";
      args = [];
      break;
    case "squad_week_complete": // SQ-7: the squad streak count only
      locKey = "push.squad_week_complete";
      args = [String(msg.weekCount)];
      break;
  }
  const alert: Record<string, unknown> = { "loc-key": locKey, "loc-args": args };
  // SO-4 / FL-08 step 6: the hard-moment push carries the title "Hard moment" (never "SOS"), worded by the app's
  // String Catalog like the body.
  if (msg.type === "sos") alert["title-loc-key"] = "push.sos.title";
  const aps: Record<string, unknown> = {
    alert,
    sound: "default",
    "thread-id": isSquadType(msg.type)
      ? "squad"
      : msg.type.startsWith("unlock_") || msg.type.startsWith("weakening_r") ||
          msg.type === "weakening_approved" || msg.type === "weakening_denied" || msg.type === "weakening_expired"
      ? "request"
      : "partner",
  };
  const category = CATEGORY[msg.type]; // privacy-ok: APNs notification category (action set), not an app category
  if (category) aps.category = category; // privacy-ok: APNs notification category (action set), not an app category
  return { aps, ungoon: data };
}

// Priority high = someone is waiting for it right now: a partner who can answer, the person who asked, a hard moment.
const ANDROID_HIGH: ReadonlySet<Message["type"]> = new Set<Message["type"]>([
  "unlock_requested", "unlock_approved", "unlock_denied",
  "weakening_requested", "weakening_approved", "weakening_denied", "sos",
]);

/**
 * The same message for Android, through Google. Google can read it, so it is ALWAYS the neutral variant, whatever the
 * person agreed to share with the partner: no name, no number, no module kind, no change kind; a switched-off Safari
 * list is told as "a module". The app shows the details after a tap, from its own data.
 * Key = the iPhone key with dots → underscores. Where the iPhone text takes arguments, `_generic` is added: the
 * Android text of that key must work without any (backend/android-push-keys.json lists them all).
 */
export function buildAndroidPush(msg: Message): AndroidPush {
  const neutral: Message = msg.type === "sos" ? { ...msg, moduleKind: null } : msg;
  const payload = buildPayload(neutral, { displayName: "", discreet: true, overall: true });
  const aps = payload.aps as { alert: Record<string, unknown>; "thread-id": "request" | "partner" | "squad" };
  const key = (k: unknown) => String(k).replaceAll(".", "_");
  const title = aps.alert["title-loc-key"];
  const thread = aps["thread-id"];
  const channel = msg.type === "sos" ? "hard_moment" : thread;
  return {
    ...(title ? { titleKey: key(title) } : {}),
    bodyKey: key(aps.alert["loc-key"]) + ((aps.alert["loc-args"] as string[]).length ? "_generic" : ""),
    channel,
    high: ANDROID_HIGH.has(msg.type),
    // A request expires after 30 min; a hard moment told a day later would mislead; the rest may wait for a day.
    ttlSeconds: msg.type === "unlock_requested" || msg.type === "weakening_requested" ? 1800 : msg.type === "sos" ? 3600 : 86400,
    collapseKey: channel,
    tag: collapseIdFor(msg),
    data: payload.ungoon as Record<string, string>,
  };
}

export type Platform = "ios" | "android";
export type PushTarget = DeviceTarget | AndroidTarget;
const isAndroid = (t: PushTarget): t is AndroidTarget => "platform" in t;

export interface PushStore {
  /** Display name + discreet flag (service role). */
  subject(userId: string): Promise<Subject | null>;
  /** APNs tokens and Android push addresses of these users (service role). */
  deviceTokens(userIds: string[]): Promise<PushTarget[]>;
  /** Remove tokens APNs reported as unregistered. */
  deleteDeviceTokens(tokens: string[]): Promise<void>;
  /** Remove Android addresses Google reported as unregistered. */
  deletePushAddresses(addresses: string[]): Promise<void>;
}

export interface DeliverySummary {
  targets: number;
  sent: number;
  skipped: number;
  failed: number;
  unregistered: number;
  /** Set when only this platform failed and the person also has a device on the other one: retry only here. */
  retryOnly?: Platform;
}

/** "Delivered" for idempotency purposes: nothing failed transiently (skips and dead tokens are final). */
export function settled(s: DeliverySummary): boolean {
  return s.failed === 0;
}

/**
 * Send one message to every device of `recipients`. `nameOf` is whose display name is shown; `moduleOwner` whose
 * discreet flag applies (defaults to nameOf). Never throws for delivery problems.
 */
export async function notify(
  deps: { store: PushStore; push: PushSender; androidPush: AndroidPushSender; log: Logger },
  recipients: string[],
  msg: Message,
  nameOf: string,
  moduleOwner: string = nameOf,
  onlyPlatform: Platform | null = null,
): Promise<DeliverySummary> {
  const summary: DeliverySummary = { targets: 0, sent: 0, skipped: 0, failed: 0, unregistered: 0 };
  if (recipients.length === 0) return summary;
  const named = await deps.store.subject(nameOf);
  const owner = moduleOwner === nameOf ? named : await deps.store.subject(moduleOwner);
  const subject: Subject = { displayName: named?.displayName ?? "", discreet: owner?.discreet ?? true,
    overall: owner?.overall ?? true }; // PA-8: unknown consent never names a module
  const payload = buildPayload(msg, subject);
  const targets = (await deps.store.deviceTokens(recipients))
    .filter((t) => !onlyPlatform || isAndroid(t) === (onlyPlatform === "android"));
  const iphones = targets.filter((t): t is DeviceTarget => !isAndroid(t));
  const androids = targets.filter(isAndroid);
  summary.targets = targets.length;
  const deadTokens: string[] = [];
  const failed = new Set<Platform>();
  for (const t of iphones) { // first, so a slow Google never delays an iPhone
    const r = await deps.push.send(t, payload, { collapseId: collapseIdFor(msg) });
    summary[r.status]++;
    if (r.status === "unregistered") deadTokens.push(t.token);
    if (r.status === "failed") failed.add("ios");
  }
  const deadAddresses: string[] = [];
  const androidPush = androids.length ? buildAndroidPush(msg) : null;
  for (const t of androids) {
    const r = await deps.androidPush.send(t, androidPush!);
    summary[r.status]++;
    if (r.status === "unregistered") deadAddresses.push(t.address);
    if (r.status === "failed") failed.add("android");
  }
  if (deadTokens.length) await deps.store.deleteDeviceTokens(deadTokens);
  if (deadAddresses.length) await deps.store.deletePushAddresses(deadAddresses);
  if (failed.size === 1 && iphones.length && androids.length) summary.retryOnly = [...failed][0];
  deps.log.info("push.fanout", { type: msg.type, targets: summary.targets, sent: summary.sent,
    skipped: summary.skipped, failed: summary.failed, unregistered: summary.unregistered });
  return summary;
}

function collapseIdFor(msg: Message): string | undefined {
  if ("requestId" in msg) return `u-${msg.requestId}`;
  if ("eventId" in msg) return `t-${msg.eventId}`;
  return undefined;
}

/** One notification_outbox row (public.claim_notifications). Only enums, numbers, ids and timestamps. */
export interface OutboxRow {
  id: number;
  type: string;
  recipient_id: string;
  subject_id: string;
  module_owner_id: string;
  module_kind: ModuleKind | null;
  weaken_change: WeakenChange | null;
  level_from: Level | null;
  level_to: Level | null;
  minutes: number | null;
  hours_from: number | null;
  hours_to: number | null;
  request_id: string | null;
  event_id: string | null;
  /** Squads K1: the squad streak count, set only on `squad_week_complete` rows (1..5300). */
  week_count?: number | null;
  /** Set after a partly failed send: only this platform is still owed the message. */
  only_platform?: Platform | null;
}

/** Map an outbox row to its push message; null = nothing to send (malformed row, settled without a push). */
export function outboxMessage(r: OutboxRow): Message | null {
  const req = r.request_id && r.module_kind ? { requestId: r.request_id, moduleKind: r.module_kind } : null;
  const ev = r.event_id;
  switch (r.type) {
    case "unlock_requested":
    case "unlock_approved":
      return req && r.minutes ? { type: r.type, ...req, minutes: r.minutes } : null;
    case "unlock_denied":
    case "unlock_expired":
    case "weakening_approved":
    case "weakening_denied":
    case "weakening_expired":
      return req ? { type: r.type, ...req } : null;
    case "weakening_requested":
      return req && r.weaken_change
        ? { type: r.type, ...req, change: r.weaken_change, from: r.level_from, to: r.level_to }
        : null;
    case "module_weakened":
    case "weakening_started":
    case "weakening_cancelled":
      return ev && r.weaken_change
        ? { type: r.type, eventId: ev, moduleKind: r.module_kind, change: r.weaken_change, from: r.level_from, to: r.level_to }
        : null;
    case "heartbeat_missing":
      return ev ? { type: r.type, eventId: ev, thresholdHours: r.minutes ?? 36 } : null;
    case "threshold_raised":
      return ev && r.hours_from && r.hours_to ? { type: r.type, eventId: ev, fromHours: r.hours_from, toHours: r.hours_to } : null;
    case "auth_revoked":
    case "web_blocker_off":
    case "back_online":
    case "protection_restored":
      return ev ? { type: r.type, eventId: ev } : null;
    case "sos":
      return { type: "sos", moduleKind: r.module_kind };
    case "partner_paired":
    case "partner_unpaired":
      return { type: r.type };
    case "partner_back_requested":
      return r.request_id ? { type: r.type, requestId: r.request_id } : null;
    case "squad_member_joined":
    case "squad_rough_week":
    case "squad_cheer":
    case "squad_removed":
      return { type: r.type };
    case "squad_week_complete": // the outbox CHECK bounds week_count; a row without one is malformed
      return r.week_count && r.week_count >= 1 ? { type: r.type, weekCount: r.week_count } : null;
    default:
      return null;
  }
}
