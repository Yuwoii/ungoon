// App <-> extension state in the App Group (screen-time-adapter skill). Compiled into the app AND the three
// extensions, ONLY by project.screentime.yml (flag UNGOON_FAMILY_CONTROLS). Device-only: none of this is uploaded,
// and extensions never make network calls (flows G-rules: the app sends everything).
#if UNGOON_FAMILY_CONTROLS
  import FamilyControls
  import Foundation
  import UngoonCore

  /// What the shield extensions need per module: level + the opaque selection (to find which module a token is in).
  nonisolated enum ShieldSharedState {
    /// Final App Group (brief D1, 2026-12-03): must match Entitlements/*.entitlements.
    static let appGroupID = "group.ch.phish.ungoon"

    static var defaults: UserDefaults? { UserDefaults(suiteName: appGroupID) }

    private static func levelKey(_ slot: ModuleSlot) -> String { "shield.level.\(slot.rawValue)" }
    private static func selectionKey(_ slot: ModuleSlot) -> String {
      "shield.selection.\(slot.rawValue)"
    }
    private static let handoffKey = "shield.handoffs"
    private static let heartbeatKey = "monitor.heartbeat"

    static func write(slot: ModuleSlot, level: Level, selection: Data) {
      defaults?.set(level.rawValue, forKey: levelKey(slot))
      defaults?.set(selection, forKey: selectionKey(slot))
    }

    static func remove(slot: ModuleSlot) {
      defaults?.removeObject(forKey: levelKey(slot))
      defaults?.removeObject(forKey: selectionKey(slot))
    }

    static func level(for slot: ModuleSlot) -> Level? {
      defaults?.string(forKey: levelKey(slot)).flatMap(Level.init(rawValue:))
    }

    static func selection(for slot: ModuleSlot) -> FamilyActivitySelection {
      FamilyActivitySelectionCoding.decode(defaults?.data(forKey: selectionKey(slot)) ?? Data())
    }

    /// MO-6: the module(s) a token belongs to; the strictest level wins.
    static func slot(containing match: (FamilyActivitySelection) -> Bool) -> ModuleSlot? {
      ModuleSlot.allCases
        .filter { level(for: $0) != nil && match(selection(for: $0)) }
        .max { (level(for: $0) ?? .nudge) < (level(for: $1) ?? .nudge) }
    }

    // MARK: Hand-off (flows FL-05): the action extension records, the app picks it up.

    nonisolated enum HandoffKind: String, Codable, Sendable {
      /// S1 Nudge "Pause, then choose": the app runs the pause and lifts (flows Q4 fallback).
      case nudgePause
      /// S6: type the Commit reason in the app.
      case commitReason
      /// S7: Ask partner / SOS / my why (S1-CapReached, S3 "Get help").
      case help
    }

    nonisolated struct Handoff: Codable, Sendable, Equatable {
      var slot: ModuleSlot
      var kind: HandoffKind
      var at: Date
    }

    static func appendHandoff(_ handoff: Handoff) {
      var list = handoffs()
      list.append(handoff)
      if let data = try? JSONEncoder().encode(Array(list.suffix(20))) {
        defaults?.set(data, forKey: handoffKey)
      }
    }

    static func handoffs() -> [Handoff] {
      guard let data = defaults?.data(forKey: handoffKey) else { return [] }
      return (try? JSONDecoder().decode([Handoff].self, from: data)) ?? []
    }

    /// The app takes the queue when it opens (S5).
    static func takeHandoffs() -> [Handoff] {
      let list = handoffs()
      defaults?.removeObject(forKey: handoffKey)
      return list
    }

    // MARK: Heartbeat (TA-2): the monitor writes, the app relays.

    static func recordHeartbeat(_ date: Date) {
      defaults?.set(date.timeIntervalSince1970, forKey: heartbeatKey)
    }

    static func lastHeartbeat() -> Date? {
      guard let value = defaults?.object(forKey: heartbeatKey) as? Double else { return nil }
      return Date(timeIntervalSince1970: value)
    }
  }

  /// Opaque <-> FamilyActivitySelection (property list). Shared by the app's picker, the real adapter and the
  /// extensions.
  nonisolated enum FamilyActivitySelectionCoding {
    static func decode(_ data: Data) -> FamilyActivitySelection {
      guard !data.isEmpty else { return FamilyActivitySelection() }
      return (try? PropertyListDecoder().decode(FamilyActivitySelection.self, from: data))
        ?? FamilyActivitySelection()
    }

    static func encode(_ selection: FamilyActivitySelection) -> Data {
      (try? PropertyListEncoder().encode(selection)) ?? Data()
    }

    static func counts(_ selection: FamilyActivitySelection) -> TargetCounts {
      TargetCounts(
        applications: selection.applicationTokens.count, categories: selection.categoryTokens.count,
        webDomains: selection.webDomainTokens.count)
    }

    static func removed(from old: FamilyActivitySelection, to new: FamilyActivitySelection) -> Int {
      old.applicationTokens.subtracting(new.applicationTokens).count
        + old.categoryTokens.subtracting(new.categoryTokens).count
        + old.webDomainTokens.subtracting(new.webDomainTokens).count
    }
  }
#endif
