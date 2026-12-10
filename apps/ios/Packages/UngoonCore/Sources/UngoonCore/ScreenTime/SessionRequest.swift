import Foundation

/// Which open lifted a block (LV-2, LV-4, LV-6). Device-only.
public enum SessionKind: String, Sendable, Codable, Hashable, CaseIterable {
  /// LV-2: Nudge "Open for 10 min" after the pause (S10).
  case nudge
  /// LV-4 / LV-5 / LV-6: Commit open (or 5-min extension) after the wait and the reason (S6).
  case commit
  /// UR-3: a partner's approval, applied from S9 (the whole module, for the approved minutes; any level, Lockdown
  /// included). Added in build 6 (Step 2D); older stored sessions never carry it.
  case partnerGrant
}

/// One open: lift a block for one target (or the whole module) until `until` (05 User Flows G11, 03 Tech
/// Architecture §4.1 / §6.1 `shield.session.<slot>`).
///
/// `target` is the opaque token bytes from the hand-off record (App Group only). UngoonCore never interprets them and
/// they must never reach the snapshot or any `Outbound*` payload (brief D7, PR-1). `nil` = lift the module's whole
/// per-slot store (no usable token, or the block came from a category).
public struct SessionRequest: Sendable, Codable, Hashable {
  public var slot: ModuleSlot
  public var target: Data?
  public var until: Date
  public var kind: SessionKind

  public init(slot: ModuleSlot, target: Data? = nil, until: Date, kind: SessionKind) {
    self.slot = slot
    self.target = target
    self.until = until
    self.kind = kind
  }

  /// The open is over at `now` (the block must be back).
  public func isExpired(at now: Date) -> Bool { now >= until }

  /// The one-off re-shield monitor for this open (G11).
  public var reshieldSchedule: ReshieldSchedule { ReshieldSchedule(for: self) }
}

/// G11: the one-off, non-repeating DeviceActivity schedule that brings a block back after an open.
///
/// It **starts when the open ends** (`until`, rounded up to a whole second so it never fires early) and lasts at
/// least `RuleConstants.reshieldMinimumIntervalSeconds` (DeviceActivity rejects short intervals with
/// `intervalTooShort`; the 15-min figure is **UNVERIFIED**, forum 783153). The Monitor extension re-applies the slot
/// in `intervalDidStart`; the app's self-check is the safety net (PF-18).
public struct ReshieldSchedule: Sendable, Hashable {
  /// Prefix of every re-shield monitor name; the Monitor extension routes `intervalDidStart` on it.
  public static let namePrefix = "ungoon.reshield."

  public let slot: ModuleSlot
  /// `DeviceActivityName` raw value: `ungoon.reshield.<slot raw value>`.
  public let name: String
  public let start: Date
  public let end: Date

  public init(
    for request: SessionRequest,
    minimumSeconds: TimeInterval = RuleConstants.reshieldMinimumIntervalSeconds
  ) {
    slot = request.slot
    name = Self.name(for: request.slot)
    let seconds = request.until.timeIntervalSinceReferenceDate.rounded(.up)
    start = Date(timeIntervalSinceReferenceDate: seconds)
    end = start.addingTimeInterval(
      max(minimumSeconds, RuleConstants.reshieldMinimumIntervalSeconds))
  }

  public static func name(for slot: ModuleSlot) -> String { namePrefix + slot.rawValue }

  /// The slot a monitor name belongs to, or nil when it is not a re-shield monitor.
  public static func slot(fromName name: String) -> ModuleSlot? {
    guard name.hasPrefix(namePrefix) else { return nil }
    return ModuleSlot(rawValue: String(name.dropFirst(namePrefix.count)))
  }

  public var duration: TimeInterval { end.timeIntervalSince(start) }

  /// `DeviceActivitySchedule(intervalStart:intervalEnd:repeats: false)` components, down to the second.
  public func components(in calendar: Calendar) -> (start: DateComponents, end: DateComponents) {
    let units: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
    return (calendar.dateComponents(units, from: start), calendar.dateComponents(units, from: end))
  }
}

/// What the ShieldConfiguration extension may show as a block-screen subtitle (S1–S3). Written by the app to
/// `shield.subtitleState.<slot>`, read-only in the extension (03 Tech Architecture §6.1). Never leaves the device.
public enum ShieldSubtitleState: Sendable, Codable, Hashable {
  /// No extra line (the default).
  case plain
  /// S1-CapReached: "No opens left today". Valid until `until` (the end of that local day, when the count resets,
  /// LV-3); later it reads as `.plain`.
  case capReached(until: Date)
  /// S2-AllowanceUsed: "Today's minutes are used" (FL-04 step 2, LV-6). Valid until the end of that local day.
  case allowanceUsed(until: Date)
  /// S3-LockedUntil: "Locked until 3 Mar, 14:00". Reads as `.plain` once the date has passed.
  case lockedUntil(Date)
  /// S3-RequestPending: "Request sent at 14:02". Reads as `.plain` once the request would have expired unanswered
  /// (`sentAt` + 30 min, UR-4).
  case requestPending(sentAt: Date)

  /// The state as the block screen may show it at `now`. The extension cannot rewrite the App Group, so a state the
  /// app wrote stays there until Ungoon is next in front: a day-bound state past its day, or a lock end that has
  /// passed, is shown as `.plain` instead of a stale line.
  public func effective(at now: Date) -> ShieldSubtitleState {
    switch self {
    case .capReached(let until), .allowanceUsed(let until), .lockedUntil(let until):
      now >= until ? .plain : self
    case .requestPending(let sentAt):
      now >= sentAt.addingTimeInterval(RuleConstants.unlockRequestExpirySeconds) ? .plain : self
    case .plain:
      self
    }
  }
}

/// App Group `UserDefaults` keys shared by the app and the three extensions (03 Tech Architecture §6.1).
public enum ShieldAppGroupKeys {
  /// Hand-off queue (v2 records, `ShieldHandoffRecord`). Same key as v1: v1 records still decode.
  public static let handoffs = "shield.handoffs"

  /// The open session of one slot (`SessionRequest`, JSON).
  public static func session(_ slot: ModuleSlot) -> String { "shield.session.\(slot.rawValue)" }

  /// The block-screen subtitle state of one slot (`ShieldSubtitleState`, JSON).
  public static func subtitleState(_ slot: ModuleSlot) -> String {
    "shield.subtitleState.\(slot.rawValue)"
  }

  /// Block-screen style Hearth · B · C · Plain from the TestFlight debug row (`ShieldStyleVariant`; `"B"`, `"C"`,
  /// `"off"`, removed = Hearth; missing, `"A"` or unknown read as Hearth). Written by the app only; the
  /// ShieldConfiguration extension only reads it. Removed with the other debug rows before the first App Store build.
  public static let debugShieldStyleVariant = "debug.shieldStyleVariant"

  /// Whether a partner exists, as one boolean (`ShieldPairedFlag`; no name, no id). Written by the app only; the
  /// ShieldConfiguration extension reads it for the Lockdown button text (issue 11). Missing = not paired.
  public static let paired = "shield.paired"
}
