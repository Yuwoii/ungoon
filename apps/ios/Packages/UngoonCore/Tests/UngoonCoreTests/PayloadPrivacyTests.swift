import Foundation
import Testing

@testable import UngoonCore

/// PR-1 / PR-2 / MO-4 / ST-3 / TA-2 / UR-1: outbound payloads carry counts, levels, states and timestamps only.
@Suite("PR-1 outbound payload privacy")
struct PayloadPrivacyTests {
  /// Any key component matching one of these could carry app/site identity or free text (D7). A defect.
  static let forbiddenKeyWords: Set<String> = [
    "app", "apps", "application", "applications", "bundle", "site", "sites", "domain", "domains",
    "url", "urls",
    "host", "web", "token", "tokens", "category", "categories", "label", "name", "title", "text",
    "note", "notes",
    "selection", "browser", "history", "screenshot", "path", "target", "targets", "query",
    "content", "message",
    "description", "comment", "opaque", "data", "blob",
  ]
  /// Keys that contain a forbidden word but are reviewed and safe: `app_version` is **Ungoon's own** version,
  /// validated as digits/dots only (TA-2). `web_blocker_state` (note 09 §8, name fixed by the spec) is the state of
  /// the Safari content blocker: its value is one of the four `WireWebBlockerState` words and nothing else
  /// (`PayloadWebBlockerTests` pins that).
  static let reviewedKeys: Set<String> = ["app_version", "web_blocker_state"]

  static let device = UUID(uuidString: "0B7C1E1A-3F7D-4C2E-9A51-6F2D8E4B1C90")!
  static let user = UUID(uuidString: "5D0F7A52-8A3E-4F0E-B7A4-2A9C3E1D6B11")!

  static func samplePayloads() throws -> [(String, any Encodable)] {
    var custom = TS.module(.custom2, targets: TS.targets(apps: 12, categories: 2, web: 3))
    custom.customLabel = "Reddit"
    custom.webFilter.customDomains = ["reddit.com"]
    let modules = [TS.module(.social), TS.module(.gaming), TS.module(.porn), custom]
    let payloads: [(String, any Encodable)] = [
      (
        "heartbeat",
        try HeartbeatPayload.make(
          deviceID: device, modules: modules, authorization: .approved,
          selfCheck: SelfCheckReport(
            discrepancies: [.missing(.custom2)], expectedShieldCount: 4, appliedShieldCount: 3),
          appVersion: "1.0.3", now: TS.now)
      ),
      (
        "unlock",
        try UnlockRequestPayload(
          slot: .custom2, level: .lockdown, requestedMinutes: 15, reason: .work)
      ),
      (
        "unlock-no-reason",
        try UnlockRequestPayload(slot: .porn, level: .lockdown, requestedMinutes: 60, reason: nil)
      ),
      (
        "streak",
        try StreakCountPayload(
          userID: user, slot: .custom2, summary: StreakSummary(current: 4, best: 9),
          day: LocalDay(year: 2026, month: 12, day: 3))
      ),
      (
        "tamper",
        try TamperEventPayload.weakening(
          .moduleWeakened, change: .lowerLevel, slot: .gambling, levels: (.lockdown, .commit),
          at: TS.now)
      ),
      (
        "tamper-started",
        try TamperEventPayload.weakening(
          .weakeningStarted, change: .removeCustomDomain, slot: .custom2,
          effectiveAt: TS.now + TS.hours(24), at: TS.now)
      ),
      (
        "weakening-request",
        try WeakeningRequestPayload(
          slot: .custom2, level: .lockdown, change: .lowerLevel, levelTo: .commit, reason: .work)
      ),
      ("tamper-revoked", TamperEventPayload.authRevoked(at: TS.now)),
      ("tamper-selfcheck", try TamperEventPayload.selfcheckMismatch(count: 2, at: TS.now)),
    ]
    return try payloads + webBlockerSamples(modules: modules) + moduleStateSamples(modules: modules)
  }

  /// Build 8 (PA-4, ST-4): one `publish_module_states` element per module. A Lockdown module with an active lock
  /// period (`lock_until` set) and the Custom module with a label and own sites (`lock_until` null).
  static func moduleStateSamples(modules: [Module]) -> [(String, any Encodable)] {
    let locked = TS.module(.porn, level: .lockdown, lock: TS.lock(days: 7))
    let states = ModuleStatePayload.list(from: [locked] + modules, now: TS.now)
    return states.enumerated().map { ("module-state-\($0.offset)", $0.element) }
  }

  /// Note 09 §8 (build 5): the heartbeat with the Safari blocker's state and the `web_blocker_off` tamper report.
  /// Part of `samplePayloads()`, so every privacy and contract test above and below covers them too.
  static func webBlockerSamples(modules: [Module]) throws -> [(String, any Encodable)] {
    [
      (
        "heartbeat-web-blocker",
        try HeartbeatPayload.make(
          deviceID: device, modules: modules, authorization: .approved, selfCheck: nil,
          appVersion: "1.0.5 (5)", now: TS.now, webBlockerState: .off)
      ),
      ("tamper-web-blocker-off", TamperEventPayload.webBlockerOff(at: TS.now)),
    ]
  }

  static func json(_ value: any Encodable) throws -> (Any, String) {
    let data = try OutboundPayloadKeys.encoder().encode(value)
    return (try JSONSerialization.jsonObject(with: data), String(decoding: data, as: UTF8.self))
  }

  static func keys(in object: Any) -> [String] {
    if let dict = object as? [String: Any] {
      return dict.keys.map { $0 } + dict.values.flatMap { keys(in: $0) }
    }
    if let array = object as? [Any] { return array.flatMap { keys(in: $0) } }
    return []
  }

  static func stringValues(in object: Any) -> [String] {
    if let dict = object as? [String: Any] { return dict.values.flatMap { stringValues(in: $0) } }
    if let array = object as? [Any] { return array.flatMap { stringValues(in: $0) } }
    if let text = object as? String { return [text] }
    return []
  }

  @Test func noKeyMatchesAnIdentityPattern() throws {
    for (name, payload) in try Self.samplePayloads() {
      let (object, _) = try Self.json(payload)
      for key in Self.keys(in: object) {
        let words = Set(key.lowercased().split(separator: "_").map(String.init))
        #expect(
          Self.reviewedKeys.contains(key) || words.isDisjoint(with: Self.forbiddenKeyWords),
          "\(name): key \(key) could carry identity")
        #expect(
          OutboundPayloadKeys.allowlist.contains(key),
          "\(name): key \(key) is not on the PR-1 allowlist")
      }
    }
  }

  @Test func payloadsAreFlat() throws {
    for (name, payload) in try Self.samplePayloads() {
      let (object, _) = try Self.json(payload)
      let dict = try #require(object as? [String: Any])
      for (key, value) in dict {
        #expect(!(value is [String: Any]) && !(value is [Any]), "\(name): \(key) is nested")
      }
    }
  }

  @Test func everyStringValueIsAnEnumDateVersionOrUUID() throws {
    let enums = Set(ModuleKind.allCases.map(\.rawValue))
      .union(Level.allCases.map(\.rawValue))
      .union(WireAuthStatus.allCases.map(\.rawValue))
      .union(WireWebBlockerState.allCases.map(\.rawValue))
      .union(UnlockPresetReason.allCases.map(\.rawValue))
      .union(TamperEventKind.allCases.map(\.rawValue))
      .union(WeakeningReason.allCases.map(\.wireCode))
      .union(["weakening"])
    let isoDate = /^\d{4}-\d{2}-\d{2}(T\d{2}:\d{2}:\d{2}Z)?$/
    let version = /^\d+(\.\d+){0,3}( \(\d+\))?$/
    let uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/
    for (name, payload) in try Self.samplePayloads() {
      let (object, _) = try Self.json(payload)
      for value in Self.stringValues(in: object) {
        let ok =
          enums.contains(value) || value.wholeMatch(of: isoDate) != nil
          || value.wholeMatch(of: version) != nil || value.wholeMatch(of: uuid) != nil
        #expect(ok, "\(name): unexpected free-form value \(value)")
      }
    }
  }

  /// D7 / Step 1: the hand-off target and the session token stay in the App Group. No outbound payload has a field
  /// that could hold them, and their bytes never show up in what is sent.
  @Test func handoffTargetAndSessionTokenNeverLeave() throws {
    let token = Data("TOKEN-BYTES-0xC0FFEE".utf8)
    let handoff = ShieldHandoffRecord(slot: .social, target: token, at: TS.now)
    let session = SessionRequest(slot: .social, target: token, until: TS.now + 600, kind: .nudge)
    #expect(handoff.target == token)
    #expect(session.target == token)
    let needles = [
      token.base64EncodedString(), String(decoding: token, as: UTF8.self),
      token.map { String(format: "%02x", $0) }.joined(),
    ]
    for (name, payload) in try Self.samplePayloads() {
      let (object, text) = try Self.json(payload)
      for needle in needles { #expect(!text.contains(needle), "\(name)") }
      for key in Self.keys(in: object) {
        let words = Set(key.lowercased().split(separator: "_").map(String.init))
        #expect(
          words.isDisjoint(with: ["target", "token", "handoff", "session"]), "\(name): \(key)")
      }
      // No stored property of a payload is raw bytes or an optional of raw bytes.
      for child in Mirror(reflecting: payload).children {
        let type = String(describing: Swift.type(of: child.value))
        #expect(!type.contains("Data"), "\(name): \(child.label ?? "?") is \(type)")
        let label = (child.label ?? "").lowercased()
        #expect(!label.contains("target") && !label.contains("token"), "\(name): \(label)")
      }
    }
  }

  /// D7 / WB-4 (Round 1 Step 4): web filters reach the backend only as counts (enabled modules, shields) or as a
  /// weakening code (`webFilterOff`, `removeCustomDomain`), never as a domain: not the user's own sites and not the
  /// shipped gambling list.
  @Test func webFiltersLeaveOnlyAsCountsOrCodes() throws {
    let own = ["my-casino.example", "missed-adult.example"]
    let list = ["mycasino.ch", "jackpots.ch", "bet.example"]
    var porn = TS.module(.porn)
    porn.webFilter = WebFilterSetting(adultFilter: true, customDomains: [own[1]])
    var gambling = TS.module(.gambling, targets: .empty)
    gambling.webFilter = WebFilterSetting(gamblingList: true, customDomains: [own[0]])
    var unfiltered = [porn, gambling]
    unfiltered[0].webFilter = .off
    unfiltered[1].webFilter = WebFilterSetting(gamblingList: true)
    func heartbeat(_ modules: [Module]) throws -> String {
      try Self.json(
        try HeartbeatPayload.make(
          deviceID: Self.device, modules: modules, authorization: .approved,
          selfCheck: SelfCheckReport(
            discrepancies: [], expectedShieldCount: 2, appliedShieldCount: 2),
          appVersion: "1.0.3", now: TS.now)
      ).1
    }
    // The heartbeat does not change at all when own sites are added: they are not even counted.
    #expect(try heartbeat([porn, gambling]) == heartbeat(unfiltered))
    let payloads: [(String, any Encodable)] =
      try [
        ("heartbeat-web", try HeartbeatPayload.make(
          deviceID: Self.device, modules: [porn, gambling], authorization: .approved,
          selfCheck: nil, appVersion: "1.0.3", now: TS.now)),
        ("tamper-filter-off", try TamperEventPayload.weakening(
          .weakeningStarted, change: .webFilterOff, slot: .porn,
          effectiveAt: TS.now + TS.hours(24), at: TS.now)),
        ("tamper-site-removed", try TamperEventPayload.weakening(
          .moduleWeakened, change: .removeCustomDomain, slot: .gambling, at: TS.now)),
        ("request-site-removed", try WeakeningRequestPayload(
          slot: .gambling, level: .lockdown, change: .removeCustomDomain, levelTo: nil,
          reason: nil)),
      ] + Self.samplePayloads()
    for (name, payload) in payloads {
      let (object, text) = try Self.json(payload)
      for needle in own + list { #expect(!text.contains(needle), "\(name): \(needle)") }
      for value in Self.stringValues(in: object) {
        #expect(DomainValidator.normalise(value) == nil, "\(name): \(value) reads as a domain")
        #expect(DomainValidator.suggestion(for: value) == nil, "\(name): \(value) holds a domain")
      }
      if let dict = object as? [String: Any] {
        for (key, value) in dict where key.contains("count") {
          #expect(value is NSNumber, "\(name): \(key) is not a number")
        }
      }
    }
  }

  /// SO-3 / PR-2 (Round 1 Step 6): why media and anything derived from it (count, size, "has media" flag) never
  /// leave the device. No key or allowlist entry may even name it.
  static let mediaKeyWords = [
    "media", "photo", "video", "why", "caption", "thumb", "image", "picture", "attachment",
    "file", "size", "bytes", "duration",
  ]

  @Test func noOutboundKeyNamesWhyMedia() throws {
    let sent = try Self.samplePayloads().flatMap { name, payload in
      Self.keys(in: try Self.json(payload).0).map { (name, $0) }
    }
    let all = sent + OutboundPayloadKeys.allowlist.map { ("allowlist", $0) }
    for (name, key) in all {
      for word in Self.mediaKeyWords {
        #expect(!key.lowercased().contains(word), "\(name): key \(key) names why media (\(word))")
      }
    }
  }

  /// No stored property of an outbound payload, at any depth, is raw bytes or a URL (Step 6: the media bytes and the
  /// media folder can never ride along).
  @Test func noOutboundPayloadHasDataOrURLField() throws {
    func walk(_ value: Any, path: String, depth: Int, name: String) {
      guard depth < 6 else { return }
      for child in Mirror(reflecting: value).children {
        let type = String(describing: Swift.type(of: child.value))
        let here = "\(path).\(child.label ?? "?")"
        #expect(!type.contains("Data"), "\(name): \(here) is \(type)")
        #expect(!type.contains("URL"), "\(name): \(here) is \(type)")
        walk(child.value, path: here, depth: depth + 1, name: name)
      }
    }
    for (name, payload) in try Self.samplePayloads() {
      walk(payload, path: name, depth: 0, name: name)
    }
  }

  @Test func customLabelAndDomainsNeverLeave() throws {
    for (name, payload) in try Self.samplePayloads() {
      let (_, text) = try Self.json(payload)
      #expect(!text.lowercased().contains("reddit"), "\(name)")
    }
  }

  @Test func exactShapes() throws {
    let (_, heartbeat) = try Self.json(
      try HeartbeatPayload(
        deviceID: Self.device, sentAt: TS.date(2026, 12, 3, 9, tz: "UTC"),
        authStatus: .notDetermined, shieldsExpected: 3, shieldsApplied: 2,
        enabled: LevelCounts(nudge: 1, commit: 2, lockdown: 1), appVersion: "1.0"))
    #expect(
      heartbeat
        == #"{"app_version":"1.0","auth_status":"not_determined","device_id":"0b7c1e1a-3f7d-4c2e-9a51-6f2d8e4b1c90","enabled_commit_count":2,"enabled_lockdown_count":1,"enabled_nudge_count":1,"sent_at":"2026-12-03T09:00:00Z","shields_applied_count":2,"shields_expected_count":3}"#
    )
    let (_, streak) = try Self.json(
      try StreakCountPayload(
        userID: Self.user, slot: .custom1, summary: StreakSummary(current: 2, best: 5),
        day: LocalDay(year: 2026, month: 1, day: 9)))
    #expect(
      streak
        == #"{"as_of_date":"2026-01-09","best_streak":5,"current_streak":2,"module_kind":"custom","module_slot":1,"user_id":"5d0f7a52-8a3e-4f0e-b7a4-2a9c3e1d6b11"}"#
    )
    let (_, unlock) = try Self.json(
      try UnlockRequestPayload(
        slot: .gaming, level: .commit, requestedMinutes: 30, reason: .talkingToSomeone))
    #expect(
      unlock
        == #"{"level":"commit","module_kind":"gaming","module_slot":0,"reason_code":"talking","requested_minutes":30}"#
    )
    let (_, locked) = try Self.json(
      ModuleStatePayload(
        TS.module(.custom3, level: .lockdown, lock: TS.lock(days: 7)), now: TS.now))
    #expect(
      locked
        == #"{"enabled":true,"level":"lockdown","lock_until":"2026-12-10T09:00:00Z","module_kind":"custom","module_slot":3}"#
    )
    var off = TS.module(.gaming)
    off.isEnabled = false
    let (_, unlocked) = try Self.json(ModuleStatePayload(off, now: TS.now))
    #expect(
      unlocked
        == #"{"enabled":false,"level":"commit","lock_until":null,"module_kind":"gaming","module_slot":0}"#
    )
    let (_, tamper) = try Self.json(
      TamperEventPayload.authRevoked(at: TS.date(2026, 12, 3, 9, tz: "UTC")))
    #expect(tamper == #"{"detected_at":"2026-12-03T09:00:00Z","kind":"auth_revoked"}"#)
  }

  /// Build 8 (PA-4, ST-4): `publish_module_states(p_modules jsonb)` elements carry exactly these five keys.
  static let moduleStateKeys: Set<String> = [
    "module_kind", "module_slot", "enabled", "level", "lock_until",
  ]

  @Test func moduleStateHasExactlyFiveKeys() throws {
    let samples = Self.moduleStateSamples(modules: [TS.module(.social), TS.module(.custom1)])
    #expect(samples.count == 3)
    for (name, payload) in samples {
      let dict = try #require(try Self.json(payload).0 as? [String: Any])
      #expect(Set(dict.keys) == Self.moduleStateKeys, "\(name)")
    }
  }

  /// `lock_until` is the end of an ACTIVE lock period only (LV-8): an ended period, or a stored period on a module
  /// that is no longer at Lockdown, sends null.
  @Test func moduleStateLockUntilOnlyWhileLocked() {
    let lock = TS.lock(days: 7)
    let locked = TS.module(.porn, level: .lockdown, lock: lock)
    #expect(ModuleStatePayload(locked, now: TS.now).lockUntil == lock.end)
    #expect(ModuleStatePayload(locked, now: lock.end).lockUntil == nil)
    var lowered = locked
    lowered.level = .commit
    #expect(ModuleStatePayload(lowered, now: TS.now).lockUntil == nil)
    #expect(ModuleStatePayload(TS.module(.social), now: TS.now).lockUntil == nil)
  }

  @Test func moduleStateListKeepsSlotOrderAndOneEntryPerSlot() {
    // A duplicate slot (corrupt state) sends its first entry only: the RPC upserts one row per slot.
    let list = ModuleStatePayload.list(
      from: [
        TS.module(.custom2), TS.module(.porn), TS.module(.social),
        TS.module(.porn, level: .nudge),
      ],
      now: TS.now)
    #expect(list.map(\.module) == [WireModule(.social), WireModule(.porn), WireModule(.custom2)])
    #expect(list.map(\.level) == [.nudge, .lockdown, .nudge])
    #expect(list.allSatisfy { $0.enabled })
  }

  @Test func wireModuleSplitsSlots() {
    #expect(WireModule(.porn) == WireModule(kind: .porn, number: 0))
    #expect(WireModule(.custom3) == WireModule(kind: .custom, number: 3))
    for slot in ModuleSlot.allCases { #expect(WireModule(slot).slot == slot) }
    #expect(WireModule(kind: .custom, number: 0).slot == nil)
    #expect(WireModule(kind: .porn, number: 2).slot == nil)
  }

  @Test func levelCountsOnlyEnabledModules() {
    var off = TS.module(.porn)
    off.isEnabled = false
    let counts = LevelCounts.enabled(in: [
      TS.module(.social), TS.module(.gaming), TS.module(.gambling), off,
    ])
    #expect(counts == LevelCounts(nudge: 1, commit: 1, lockdown: 1))
  }

  @Test(arguments: [
    "", "1.0 beta", "v1.0", "1..0", "1.0.0.0.0", "Steam 1.0", "１.０", "1.0-reddit", "12345.0",
    "1.0 (abc)", "1.0 ()", "1.0 (123456789)",
  ])
  func freeTextVersionRejected(version: String) {
    #expect(throws: RuleError.invalidClientVersion) {
      try HeartbeatPayload(
        deviceID: Self.device, sentAt: TS.now, authStatus: .approved, shieldsExpected: 0,
        shieldsApplied: 0, enabled: LevelCounts(), appVersion: version)
    }
  }

  @Test(arguments: ["1", "1.0.3", "1.2.3.4", "1.0.3 (42)"])
  func numericVersionsAccepted(version: String) throws {
    _ = try HeartbeatPayload(
      deviceID: Self.device, sentAt: TS.now, authStatus: .approved, shieldsExpected: 0,
      shieldsApplied: 0, enabled: LevelCounts(), appVersion: version)
  }

  @Test func invalidCountsRejected() {
    #expect(throws: RuleError.invalidUnlockDuration) {
      try UnlockRequestPayload(slot: .porn, level: .lockdown, requestedMinutes: 7, reason: nil)
    }
    #expect(throws: RuleError.invalidStreakCount) {
      try StreakCountPayload(
        userID: Self.user, slot: .porn, summary: StreakSummary(current: 5, best: 2),
        day: StreakTests.day)
    }
    #expect(throws: RuleError.invalidStreakCount) {
      try StreakCountPayload(
        userID: Self.user, slot: .porn, summary: StreakSummary(current: -1, best: 2),
        day: StreakTests.day)
    }
    #expect(throws: RuleError.invalidPayloadCount) {
      try HeartbeatPayload(
        deviceID: Self.device, sentAt: TS.now, authStatus: .approved, shieldsExpected: 1001,
        shieldsApplied: 0, enabled: LevelCounts(), appVersion: "1.0")
    }
    #expect(throws: RuleError.invalidPayloadCount) {
      try TamperEventPayload.selfcheckMismatch(count: 0, at: TS.now)
    }
    #expect(throws: RuleError.levelNotLowered) {
      try TamperEventPayload.weakening(
        .moduleWeakened, change: .lowerLevel, slot: .porn, levels: (.commit, .lockdown), at: TS.now)
    }
    #expect(throws: RuleError.levelNotLowered) {
      try TamperEventPayload.weakening(
        .moduleWeakened, change: .lowerLevel, slot: .porn, levels: (.commit, .commit), at: TS.now)
    }
    // Per-kind field rules of the API.
    #expect(throws: RuleError.notAWeakening) {
      try TamperEventPayload.weakening(
        .weakeningStarted, change: .removeTargets, slot: .porn, at: TS.now)  // needs effectiveAt
    }
    #expect(throws: RuleError.notAWeakening) {
      try TamperEventPayload.weakening(
        .moduleWeakened, change: .removeTargets, slot: .porn, levels: (.lockdown, .commit),
        at: TS.now)  // levels only for lower_level
    }
    #expect(throws: RuleError.notAWeakening) {
      try TamperEventPayload.weakening(
        .authRevoked, change: .removeTargets, slot: .porn, at: TS.now)
    }
    #expect(throws: RuleError.levelNotLowered) {
      try WeakeningRequestPayload(slot: .porn, level: .lockdown, change: .lowerLevel)
    }
    // Unpairing is not a weakening (owner decision 2026-12-04): the retired code no longer decodes.
    #expect(WeakeningReason(wireCode: "unpair_with_lockdown") == nil)
  }

  @Test func payloadsRoundTrip() throws {
    for (name, payload) in try Self.samplePayloads() {
      let data = try OutboundPayloadKeys.encoder().encode(payload)
      let decoder = OutboundPayloadKeys.decoder()
      let again: any Encodable =
        switch payload {
        case is HeartbeatPayload: try decoder.decode(HeartbeatPayload.self, from: data)
        case is UnlockRequestPayload: try decoder.decode(UnlockRequestPayload.self, from: data)
        case is StreakCountPayload: try decoder.decode(StreakCountPayload.self, from: data)
        case is WeakeningRequestPayload:
          try decoder.decode(WeakeningRequestPayload.self, from: data)
        case is ModuleStatePayload: try decoder.decode(ModuleStatePayload.self, from: data)
        default: try decoder.decode(TamperEventPayload.self, from: data)
        }
      #expect(try OutboundPayloadKeys.encoder().encode(again) == data, "\(name)")
    }
  }
}

/// D3 / PR-1: the Swift payloads ARE the wire contract in `api/openapi.yaml`. Decodes every example from the spec,
/// re-encodes it byte-for-byte equivalent, and checks every encoded key against the schema's `properties` /
/// `required`, so the allowlist test above and the server contract cannot drift apart.
@Suite("PR-1 payloads match api/openapi.yaml")
struct PayloadContractTests {
  struct Schema {
    var properties: Set<String> = []
    var required: Set<String> = []
    var examples: [String] = []
    var text = ""
  }

  /// `…/apps/ios/Packages/UngoonCore/Tests/UngoonCoreTests/<file>` → repo root → `api/openapi.yaml`.
  static func specText() throws -> String {
    var url = URL(fileURLWithPath: #filePath)
    for _ in 0..<7 { url.deleteLastPathComponent() }
    return try String(contentsOf: url.appendingPathComponent("api/openapi.yaml"), encoding: .utf8)
  }

  /// Minimal reader for `components.schemas.<name>` in our own spec layout (4-space schema names, 6-space keys,
  /// 8-space properties / example items).
  static func schema(_ name: String) throws -> Schema {
    let lines = try specText().components(separatedBy: "\n")
    let start = try #require(lines.firstIndex(of: "    \(name):"), "schema \(name) missing")
    var schema = Schema()
    var section = ""
    for line in lines[(start + 1)...] {
      let indent = line.prefix { $0 == " " }.count
      if !line.trimmingCharacters(in: .whitespaces).isEmpty && indent <= 4 { break }
      schema.text += line + "\n"
      if indent == 6 {
        let key = String(line.dropFirst(6).prefix { $0 != ":" })
        section = key
        if key == "required", let open = line.firstIndex(of: "["),
          let close = line.firstIndex(of: "]")
        {
          schema.required = Set(
            line[line.index(after: open)..<close].split(separator: ",").map {
              $0.trimmingCharacters(in: .whitespaces)
            })
        }
      } else if indent == 8 {
        let body = line.dropFirst(8)
        if section == "properties" {
          schema.properties.insert(String(body.prefix { $0 != ":" }))
        } else if section == "examples", body.hasPrefix("- ") {
          schema.examples.append(String(body.dropFirst(2)))
        }
      }
    }
    return schema
  }

  static func object(_ json: some StringProtocol) throws -> NSDictionary {
    try #require(
      try JSONSerialization.jsonObject(with: Data(String(json).utf8)) as? NSDictionary)
  }

  static func checkKeys(_ payload: some Encodable, against schema: Schema, _ name: String) throws {
    let data = try OutboundPayloadKeys.encoder().encode(payload)
    let keys = Set(
      try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any]).keys)
    #expect(keys.isSubset(of: schema.properties), "\(name): \(keys.subtracting(schema.properties))")
    #expect(
      schema.required.isSubset(of: keys), "\(name): missing \(schema.required.subtracting(keys))")
    #expect(keys.isSubset(of: OutboundPayloadKeys.allowlist), "\(name): not on the allowlist")
  }

  static func roundTrip<T: Codable>(_ type: T.Type, schemaName: String) throws -> Int {
    let schema = try schema(schemaName)
    #expect(!schema.examples.isEmpty, "\(schemaName) has no examples")
    for example in schema.examples {
      let value = try OutboundPayloadKeys.decoder().decode(T.self, from: Data(example.utf8))
      let encoded = try OutboundPayloadKeys.encoder().encode(value)
      let back = try #require(try JSONSerialization.jsonObject(with: encoded) as? NSDictionary)
      #expect(back == (try object(example)), "\(schemaName): \(example)")
      try checkKeys(value, against: schema, schemaName)
    }
    return schema.examples.count
  }

  @Test func specExamplesDecodeAndReEncodeExactly() throws {
    // Heartbeat: one example without and one with `web_blocker_state` (note 09 §8).
    #expect(try Self.roundTrip(HeartbeatPayload.self, schemaName: "Heartbeat") >= 2)
    let heartbeat = try Self.schema("Heartbeat")
    #expect(heartbeat.examples.contains { $0.contains(#""web_blocker_state""#) })
    #expect(heartbeat.examples.contains { !$0.contains(#""web_blocker_state""#) })
    #expect(!heartbeat.required.contains("web_blocker_state"))
    #expect(try Self.roundTrip(TamperEventPayload.self, schemaName: "TamperReport") >= 3)
    let reports = try Self.schema("TamperReport")
    #expect(reports.examples.contains { $0.contains(#""web_blocker_off""#) })
    // UnlockRequestCreate holds both request kinds: decode each example with the matching type.
    let unlock = try Self.schema("UnlockRequestCreate")
    #expect(unlock.examples.count >= 2)
    for example in unlock.examples {
      let decoder = OutboundPayloadKeys.decoder()
      let value: any Encodable =
        example.contains(#""request_kind": "weakening""#)
        ? try decoder.decode(WeakeningRequestPayload.self, from: Data(example.utf8))
        : try decoder.decode(UnlockRequestPayload.self, from: Data(example.utf8))
      let encoded = try OutboundPayloadKeys.encoder().encode(value)
      let back = try #require(try JSONSerialization.jsonObject(with: encoded) as? NSDictionary)
      #expect(back == (try Self.object(example)), "UnlockRequestCreate: \(example)")
      try Self.checkKeys(value, against: unlock, "UnlockRequestCreate")
    }
    #expect(try Self.roundTrip(StreakCountPayload.self, schemaName: "StreakCountUpsert") >= 1)
  }

  @Test func everySwiftPayloadFitsItsSchema() throws {
    let names = [
      "heartbeat": "Heartbeat", "unlock": "UnlockRequestCreate",
      "unlock-no-reason": "UnlockRequestCreate", "streak": "StreakCountUpsert",
      "tamper": "TamperReport", "tamper-revoked": "TamperReport",
      "tamper-selfcheck": "TamperReport", "tamper-started": "TamperReport",
      "tamper-unpair": "TamperReport", "weakening-request": "UnlockRequestCreate",
      "heartbeat-web-blocker": "Heartbeat", "tamper-web-blocker-off": "TamperReport",
    ]
    for (name, payload) in try PayloadPrivacyTests.samplePayloads() {
      // Checked in `moduleStatesFitTheUpsertSchema`: the RPC element has no user_id.
      if name.hasPrefix("module-state-") { continue }
      try Self.checkKeys(payload, against: try Self.schema(try #require(names[name])), name)
    }
  }

  /// Build 8: a `publish_module_states` element is `ModuleStateUpsert` without `user_id` (the RPC takes the caller's
  /// `auth.uid()`), so its keys are a subset of that schema and exactly the five the RPC reads.
  @Test func moduleStatesFitTheUpsertSchema() throws {
    let schema = try Self.schema("ModuleStateUpsert")
    #expect(schema.properties == PayloadPrivacyTests.moduleStateKeys.union(["user_id"]))
    let samples = try PayloadPrivacyTests.samplePayloads().filter {
      $0.0.hasPrefix("module-state-")
    }
    #expect(!samples.isEmpty)
    for (name, payload) in samples {
      let data = try OutboundPayloadKeys.encoder().encode(payload)
      let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
      let keys = Set(object.keys)
      #expect(keys == PayloadPrivacyTests.moduleStateKeys, "\(name)")
      #expect(keys.isSubset(of: OutboundPayloadKeys.allowlist), "\(name)")
    }
  }

  @Test func allowlistIsExactlyTheRequestProperties() throws {
    let all = try [
      "Heartbeat", "UnlockRequestCreate", "TamperReport", "StreakCountUpsert", "ModuleStateUpsert",
    ].reduce(
      into: Set<String>()
    ) { $0.formUnion(try Self.schema($1).properties) }
    // Squads (K2): the data keys of the squad bodies; the control keys (`action`, `code`, `share_*`) carry no user
    // data and stay out, like the pairing control keys.
    let squadControl: Set<String> = ["action", "code", "share_streak", "share_struggling_signal"]
    let squadSchemas = [
      "SquadCheckIn", "SquadMemberAction", "SquadJoin", "SquadSetSharing", "SquadNoArgs",
    ]
    let squad = try squadSchemas.reduce(into: Set<String>()) {
      $0.formUnion(try Self.schema($1).properties)
    }
    .subtracting(squadControl)
    let stats = try Self.inlineRequestProperties("/rest/v1/rpc/publish_squad_stats")
    #expect(stats == ["p_current", "p_best", "p_as_of"])
    // Only Android sends `platform`; left out means iPhone (see Heartbeat in the spec).
    let androidOnly: Set<String> = ["platform"]
    #expect(all.isSuperset(of: androidOnly))
    #expect(OutboundPayloadKeys.allowlist.isDisjoint(with: androidOnly))
    #expect(
      all.union(squad).union(stats).subtracting(androidOnly) == OutboundPayloadKeys.allowlist)
  }

  /// The `properties` of an operation's inline JSON request body (`publish_squad_stats` has no named schema).
  static func inlineRequestProperties(_ path: String) throws -> Set<String> {
    let lines = try specText().components(separatedBy: "\n")
    let start = try #require(lines.firstIndex(of: "  \(path):"), "path \(path) missing")
    var keys = Set<String>()
    var propertiesIndent: Int?
    for line in lines[(start + 1)...] {
      let indent = line.prefix { $0 == " " }.count
      let body = line.trimmingCharacters(in: .whitespaces)
      if !body.isEmpty && indent <= 2 { break }
      if let open = propertiesIndent {
        if body.isEmpty { continue }
        if indent <= open { break }
        if indent == open + 2 { keys.insert(String(body.prefix { $0 != ":" })) }
      } else if body == "properties:" {
        propertiesIndent = indent
      }
    }
    return keys
  }

  @Test func enumValuesMatchTheSpec() throws {
    let tamper = try Self.schema("TamperReport").text
    #expect(
      tamper.contains("enum: [\(TamperEventKind.allCases.map(\.rawValue).joined(separator: ", "))]")
    )
    let unlock = try Self.schema("UnlockRequestCreate").text
    #expect(
      unlock.contains(
        "enum: [\(UnlockPresetReason.allCases.map(\.rawValue).joined(separator: ", ")), null]"))
    let changes = try Self.schema("WeakenChange").text
    #expect(
      changes.contains(
        "enum: [\(WeakeningReason.allCases.map(\.wireCode).joined(separator: ", "))]"))
    // YAML reads a bare `on` / `off` as a boolean in some parsers, so the spec quotes those two.
    let blocker = try Self.schema("WebBlockerState").text.replacingOccurrences(of: "'", with: "")
    #expect(
      blocker.contains(
        "enum: [\(WireWebBlockerState.allCases.map(\.rawValue).joined(separator: ", "))]"))
    #expect(try Self.schema("Heartbeat").text.contains("#/components/schemas/WebBlockerState"))
    let auth = try Self.schema("AuthStatus").text
    #expect(
      auth.contains("enum: [\(WireAuthStatus.allCases.map(\.rawValue).joined(separator: ", "))]"))
    let kinds = try Self.schema("ModuleKind").text
    #expect(
      kinds.contains("enum: [\(ModuleKind.allCases.map(\.rawValue).joined(separator: ", "))]"))
    let levels = try Self.schema("Level").text
    #expect(levels.contains("enum: [\(Level.allCases.map(\.rawValue).joined(separator: ", "))]"))
  }

  @Test func invalidExamplesAreRejectedOnDecode() throws {
    let decoder = OutboundPayloadKeys.decoder()
    let bad = [
      #"{"kind":"module_weakened","detected_at":"2026-12-03T09:00:00Z","module_kind":"porn","weaken_change":"lower_level","level_from":"commit","level_to":"lockdown"}"#,
      #"{"kind":"module_weakened","detected_at":"2026-12-03T09:00:00Z","module_kind":"porn","weaken_change":"remove_targets","level_from":"lockdown","level_to":"commit"}"#,
      #"{"kind":"weakening_started","detected_at":"2026-12-03T09:00:00Z","module_kind":"porn","weaken_change":"remove_targets"}"#,
      #"{"kind":"weakening_cancelled","detected_at":"2026-12-03T09:00:00Z","weaken_change":"remove_targets"}"#,
      #"{"kind":"weakening_cancelled","detected_at":"2026-12-03T09:00:00Z","module_slot":1,"weaken_change":"remove_targets"}"#,
      #"{"kind":"level_weakened","detected_at":"2026-12-03T09:00:00Z"}"#,
      #"{"kind":"auth_revoked","detected_at":"2026-12-03T09:00:00Z","module_kind":"porn"}"#,
      #"{"kind":"selfcheck_mismatch","detected_at":"2026-12-03T09:00:00Z"}"#,
      #"{"kind":"web_blocker_off","detected_at":"2026-12-03T09:00:00Z","module_kind":"porn"}"#,
      #"{"kind":"web_blocker_off","detected_at":"2026-12-03T09:00:00Z","weaken_change":"web_filter_off"}"#,
      #"{"kind":"web_blocker_off","detected_at":"2026-12-03T09:00:00Z","mismatch_count":2}"#,
      #"{"kind":"web_blocker_on","detected_at":"2026-12-03T09:00:00Z"}"#,
    ]
    for json in bad {
      #expect(throws: (any Error).self) {
        try decoder.decode(TamperEventPayload.self, from: Data(json.utf8))
      }
    }
    #expect(throws: (any Error).self) {
      try decoder.decode(
        UnlockRequestPayload.self,
        from: Data(
          #"{"module_kind":"porn","module_slot":2,"level":"lockdown","requested_minutes":15}"#.utf8)
      )
    }
  }
}
