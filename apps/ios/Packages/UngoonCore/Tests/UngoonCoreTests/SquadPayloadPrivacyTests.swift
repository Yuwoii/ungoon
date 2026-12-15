import Foundation
import Testing

@testable import UngoonCore

/// Note 11 §6 / D7 / PR-1: squad payloads carry enum words, bounded counts, Mondays and opaque account ids only.
@Suite("Squads D7: outbound squad payload privacy")
struct SquadPayloadPrivacyTests {
  static let me = SQ.id(1)
  static let friend = SQ.id(2)

  static func samples() throws -> [(String, any Encodable)] {
    var list: [(String, any Encodable)] = []
    for answer in SquadCheckInAnswer.allCases {
      for shares in [false, true] {
        list.append(
          (
            "checkin-\(answer.rawValue)-\(shares)",
            try SquadCheckInPayload(
              answer: answer, sharesAnswer: shares, now: TS.now, timeZone: SQ.zurich)
          ))
      }
    }
    list.append(("cheer", try SquadCheerPayload(to: friend, from: me)))
    list.append(
      (
        "stats",
        try SquadStatsPayload(
          summaries: [StreakSummary(current: 3, best: 40), StreakSummary(current: 12, best: 12)],
          day: SQ.day(2026, 12, 13))
      ))
    list.append(("stats-empty", try SquadStatsPayload(summaries: [], day: SQ.day(2026, 12, 13))))
    return list
  }

  @Test func noKeyCouldCarryIdentityAndEveryKeyIsAllowlisted() throws {
    for (name, payload) in try Self.samples() {
      let (object, _) = try PayloadPrivacyTests.json(payload)
      let dict = try #require(object as? [String: Any], "\(name) is flat")
      #expect(!dict.values.contains { $0 is [String: Any] || $0 is [Any] }, "\(name) is flat")
      for key in PayloadPrivacyTests.keys(in: object) {
        let words = Set(key.lowercased().split(separator: "_").map(String.init))
        #expect(words.isDisjoint(with: PayloadPrivacyTests.forbiddenKeyWords), "\(name): \(key)")
        #expect(SquadPayloadKeys.allowlist.contains(key), "\(name): \(key) not allowlisted")
      }
    }
  }

  @Test func allowlistHasNoForbiddenWordAndNoKindOrSlot() {
    for key in SquadPayloadKeys.allowlist {
      let words = Set(key.split(separator: "_").map(String.init))
      #expect(words.isDisjoint(with: PayloadPrivacyTests.forbiddenKeyWords), "\(key)")
      #expect(
        words.isDisjoint(with: ["kind", "slot", "module", "level", "reason", "time", "at"]),
        "\(key)")
    }
  }

  @Test func noModuleKindOrFreeTextInAnyValue() throws {
    let kinds = Set(ModuleKind.allCases.map(\.rawValue))
    let allowedStrings =
      Set(SquadAction.allCases.map(\.rawValue)).union(SquadWeekMood.allCases.map(\.rawValue))
    for (name, payload) in try Self.samples() {
      let (object, text) = try PayloadPrivacyTests.json(payload)
      for kind in kinds { #expect(!text.contains("\"\(kind)\""), "\(name) carries \(kind)") }
      for value in PayloadPrivacyTests.stringValues(in: object) {
        let isDay = LocalDay(wire: value) != nil
        let isUUID = UUID(uuidString: value) != nil && value == value.lowercased()
        #expect(isDay || isUUID || allowedStrings.contains(value), "\(name): free string \(value)")
      }
      // No time of day anywhere (week / day grain only, §6 item 4).
      #expect(
        PayloadPrivacyTests.stringValues(in: object).allSatisfy { !$0.contains(":") },
        "\(name): \(text)")
    }
  }

  @Test func payloadTypesHaveNoModuleField() throws {
    // D7: reflect over every stored property; none may be a module kind, slot or wire module.
    for (name, payload) in try Self.samples() {
      for child in Mirror(reflecting: payload).children {
        #expect(!(child.value is ModuleKind), "\(name).\(child.label ?? "?")")
        #expect(!(child.value is ModuleSlot), "\(name).\(child.label ?? "?")")
        #expect(!(child.value is WireModule), "\(name).\(child.label ?? "?")")
        #expect(!(child.value is [String: String]), "\(name).\(child.label ?? "?")")
      }
    }
  }

  @Test func exactWireShapes() throws {
    let checkin = try SquadCheckInPayload(
      answer: .rough, sharesAnswer: true, now: TS.now, timeZone: SQ.zurich)
    #expect(
      try PayloadPrivacyTests.json(checkin).1
        == #"{"action":"checkin","mood":"rough","week_start":"2026-11-30"}"#)
    let hidden = try SquadCheckInPayload(
      answer: .rough, sharesAnswer: false, now: TS.now, timeZone: SQ.zurich)
    #expect(
      try PayloadPrivacyTests.json(hidden).1 == #"{"action":"checkin","week_start":"2026-11-30"}"#)
    let justChecking = try SquadCheckInPayload(
      answer: .justCheckingIn, sharesAnswer: true, now: TS.now, timeZone: SQ.zurich)
    #expect(
      try PayloadPrivacyTests.json(justChecking).1
        == #"{"action":"checkin","week_start":"2026-11-30"}"#)
    let cheer = try SquadCheerPayload(to: Self.friend, from: Self.me)
    #expect(
      try PayloadPrivacyTests.json(cheer).1
        == #"{"action":"cheer","user_id":"\#(Self.friend.uuidString.lowercased())"}"#)
    let stats = try SquadStatsPayload(
      summaries: [StreakSummary(current: 3, best: 40), StreakSummary(current: 12, best: 12)],
      day: SQ.day(2026, 12, 13))
    #expect(
      try PayloadPrivacyTests.json(stats).1
        == #"{"p_as_of":"2026-12-13","p_best":40,"p_current":12}"#)
  }

  @Test func D5_moodNeverSentWithoutConsent() throws {
    for answer in SquadCheckInAnswer.allCases {
      let payload = try SquadCheckInPayload(
        answer: answer, sharesAnswer: false, now: TS.now, timeZone: SQ.zurich)
      #expect(payload.mood == nil)
      #expect(!(try PayloadPrivacyTests.json(payload).1.contains("mood")))
    }
  }

  @Test func checkInUsesTheLocalWeekAcrossSundayToMonday() throws {
    let sunday = TS.date(2026, 12, 13, 23, 30)
    let monday = TS.date(2026, 12, 14, 0, 30)
    #expect(
      try SquadCheckInPayload(answer: .good, sharesAnswer: true, now: sunday, timeZone: SQ.zurich)
        .weekStart
        == "2026-12-07")
    #expect(
      try SquadCheckInPayload(answer: .good, sharesAnswer: true, now: monday, timeZone: SQ.zurich)
        .weekStart
        == "2026-12-14")
    // Kiritimati (+14) on Monday 00:30 local is Sunday 10:30 UTC: still inside the server window.
    let kiri = TimeZone(identifier: "Pacific/Kiritimati")!
    let earlyMonday = TS.date(2026, 12, 14, 0, 30, tz: "Pacific/Kiritimati")
    #expect(
      try SquadCheckInPayload(answer: .good, sharesAnswer: true, now: earlyMonday, timeZone: kiri)
        .weekStart
        == "2026-12-14")
  }

  @Test func checkInRefusesWeeksOutsideTheWindow() {
    #expect(throws: SquadRefusal.weekNotAccepted) {
      try SquadCheckInPayload(week: SQ.lastWeek, mood: nil, now: TS.now)
    }
    #expect(throws: SquadRefusal.weekNotAccepted) {
      try SquadCheckInPayload(week: SQ.day(2026, 12, 2), mood: nil, now: TS.now)  // a Wednesday
    }
    // Next week, too early.
    #expect(throws: SquadRefusal.weekNotAccepted) {
      try SquadCheckInPayload(week: SQ.day(2026, 12, 7), mood: nil, now: TS.now)
    }
  }

  @Test func cheerToSelfIsRefused() {
    #expect(throws: SquadRefusal.cannotCheerSelf) {
      try SquadCheerPayload(to: Self.me, from: Self.me)
    }
  }

  @Test func statsBoundsAndOverall() throws {
    let day = SQ.day(2026, 12, 13)
    _ = try SquadStatsPayload(overall: StreakSummary(current: 36_600, best: 36_600), day: day)
    #expect(throws: RuleError.invalidStreakCount) {
      try SquadStatsPayload(overall: StreakSummary(current: 36_601, best: 36_601), day: day)
    }
    #expect(throws: RuleError.invalidStreakCount) {
      try SquadStatsPayload(overall: StreakSummary(current: -1, best: 0), day: day)
    }
    #expect(throws: RuleError.invalidStreakCount) {
      try SquadStatsPayload(overall: StreakSummary(current: 5, best: 4), day: day)
    }
    #expect(throws: RuleError.invalidStreakCount) {
      try SquadStatsPayload(overall: StreakSummary(current: 1, best: 1), day: SQ.day(2026, 2, 30))
    }
  }

  @Test func roundTripAndStrictDecoding() throws {
    let decoder = OutboundPayloadKeys.decoder()
    let encoder = OutboundPayloadKeys.encoder()
    for (name, payload) in try Self.samples() {
      let data = try encoder.encode(payload)
      let again: any Encodable =
        switch payload {
        case is SquadCheckInPayload: try decoder.decode(SquadCheckInPayload.self, from: data)
        case is SquadCheerPayload: try decoder.decode(SquadCheerPayload.self, from: data)
        default: try decoder.decode(SquadStatsPayload.self, from: data)
        }
      #expect(try encoder.encode(again) == data, "\(name)")
    }
    let bad = [
      #"{"action":"checkin","week_start":"2026-12-08"}"#,  // Tuesday
      #"{"action":"checkin","week_start":"2026-12-7"}"#,
      #"{"action":"cheer","week_start":"2026-12-07"}"#,
      #"{"action":"checkin","week_start":"2026-12-07","mood":"awful"}"#,
      #"{"action":"checkin","week_start":"2026-12-07T00:00:00Z"}"#,
    ]
    for json in bad {
      #expect(throws: (any Error).self, "\(json)") {
        try decoder.decode(SquadCheckInPayload.self, from: Data(json.utf8))
      }
    }
    #expect(throws: (any Error).self) {
      try decoder.decode(
        SquadCheerPayload.self, from: Data(#"{"action":"block","user_id":"x"}"#.utf8))
    }
    #expect(throws: (any Error).self) {
      try decoder.decode(
        SquadStatsPayload.self,
        from: Data(#"{"p_as_of":"2026-12-13","p_best":1,"p_current":2}"#.utf8))
    }
  }

  @Test func squadActionsAreTheFrozenTen() {
    #expect(
      SquadAction.allCases.map(\.rawValue) == [
        "create", "invite", "join", "leave", "remove", "checkin", "set_sharing", "cheer", "block",
        "unblock",
      ])
  }

  @Test func squadDataKeysAreInTheMainAllowlist() {
    // T7 lists `OutboundPayloadKeys.allowlist` (and K2-Explain uses the same list): every squad key that carries
    // data is on it; only the control key `action` is not (`allowlistIsExactlyTheRequestProperties` pins both to
    // api/openapi.yaml).
    let data = SquadPayloadKeys.allowlist.subtracting(["action"])
    #expect(data == ["week_start", "mood", "user_id", "p_current", "p_best", "p_as_of"])
    #expect(data.isSubset(of: OutboundPayloadKeys.allowlist))
    #expect(!OutboundPayloadKeys.allowlist.contains("action"))
  }
}
