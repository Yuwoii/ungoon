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
    private static let handoffKey = ShieldAppGroupKeys.handoffs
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

    // MARK: Hand-off v2 (05 User Flows G2; architecture §6.1): the action extension records, the app picks it up.

    /// One kind since Step 1 (`.getHelp`); v1 raw values (`nudgePause`, `commitReason`, `help`) decode to it.
    typealias HandoffKind = ShieldHandoffRecord.Kind
    /// `{id, slot?, kind, target?, at}`; v1 records (no id) decode with a new id. `target` = opaque token bytes,
    /// App Group only (D7).
    typealias Handoff = ShieldHandoffRecord

    static func appendHandoff(_ handoff: Handoff) {
      var list = handoffs()
      list.append(handoff)
      if let data = ShieldHandoffRecord.encodeQueue(list) {
        defaults?.set(data, forKey: handoffKey)
      }
    }

    static func handoffs() -> [Handoff] {
      guard let data = defaults?.data(forKey: handoffKey) else { return [] }
      return ShieldHandoffRecord.decodeQueue(data)
    }

    /// The app takes the queue when it opens (G2).
    static func takeHandoffs() -> [Handoff] {
      let list = handoffs()
      defaults?.removeObject(forKey: handoffKey)
      return list
    }

    // MARK: Open sessions `shield.session.<slot>` (G11): written by the app's adapter, cleared at re-shield.

    static func writeSession(_ request: SessionRequest) {
      guard let data = try? JSONEncoder().encode(request) else { return }
      defaults?.set(data, forKey: ShieldAppGroupKeys.session(request.slot))
    }

    static func session(for slot: ModuleSlot) -> SessionRequest? {
      guard let data = defaults?.data(forKey: ShieldAppGroupKeys.session(slot)) else { return nil }
      return try? JSONDecoder().decode(SessionRequest.self, from: data)
    }

    static func sessions() -> [ModuleSlot: SessionRequest] {
      var result: [ModuleSlot: SessionRequest] = [:]
      for slot in ModuleSlot.allCases {
        if let request = session(for: slot) { result[slot] = request }
      }
      return result
    }

    static func removeSession(for slot: ModuleSlot) {
      defaults?.removeObject(forKey: ShieldAppGroupKeys.session(slot))
    }

    // MARK: Block-screen subtitle `shield.subtitleState.<slot>`: the app writes, ShieldConfiguration reads only.

    static func writeSubtitleState(_ state: ShieldSubtitleState, for slot: ModuleSlot) {
      guard state != .plain, let data = try? JSONEncoder().encode(state) else {
        defaults?.removeObject(forKey: ShieldAppGroupKeys.subtitleState(slot))
        return
      }
      defaults?.set(data, forKey: ShieldAppGroupKeys.subtitleState(slot))
    }

    static func subtitleState(for slot: ModuleSlot) -> ShieldSubtitleState {
      guard let data = defaults?.data(forKey: ShieldAppGroupKeys.subtitleState(slot)) else {
        return .plain
      }
      return (try? JSONDecoder().decode(ShieldSubtitleState.self, from: data)) ?? .plain
    }

    // MARK: `shield.paired` (issue 11): one boolean, no name, no id. The app writes, ShieldConfiguration reads only.

    /// `nil` = pairing state not known → the key is removed.
    static func writePaired(_ paired: Bool?) {
      guard let defaults else { return }
      ShieldPairedFlag.store(paired, in: defaults)
    }

    /// Missing key, no App Group container or a wrong type → `false`.
    static func isPaired() -> Bool {
      guard let defaults else { return false }
      return ShieldPairedFlag.stored(in: defaults)
    }

    // MARK: Debug block-screen style `debug.shieldStyleVariant` (TestFlight only, Round 1 Step 5; 06 Wireframes §2.2
    // "Debug switch"): Hearth · B · C · Plain. The app writes (`"B"`, `"C"`, `"off"`; Hearth removes the key),
    // ShieldConfiguration reads only (and only in DEBUG / DEBUG_TESTFLIGHT builds). A missing key, `"A"` (the old prep
    // value) or any unknown value is Hearth; `"off"` is Plain. Removed with the other debug rows before the first App
    // Store build. Compiled only into DEBUG and TestFlight (`DEBUG_TESTFLIGHT`) builds (R2-3): the App Store build
    // (Release) has no reader and no writer of the key.

    #if DEBUG || DEBUG_TESTFLIGHT
      static func writeDebugShieldStyleVariant(_ variant: ShieldStyleVariant) {
        guard let defaults else { return }
        variant.store(in: defaults)
      }

      static func debugShieldStyleVariant() -> ShieldStyleVariant {
        // No App Group container (misconfigured entitlement): the default look, never a comparison style.
        guard let defaults else { return .hearth }
        return ShieldStyleVariant.stored(in: defaults)
      }
    #endif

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
