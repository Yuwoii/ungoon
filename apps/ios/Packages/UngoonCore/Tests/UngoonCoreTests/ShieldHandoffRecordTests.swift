import Foundation
import Testing

@testable import UngoonCore

/// G2 / architecture §6.1: hand-off records v2 in `shield.handoffs`, with v1 records still readable.
@Suite("G2 hand-off record v2")
struct ShieldHandoffRecordTests {
  /// What the v1 ShieldAction extension wrote (`JSONEncoder()` defaults: dates as seconds since 2001).
  static func v1(_ slot: String, _ kind: String, at: Date = TS.now) -> String {
    #"{"slot":"\#(slot)","kind":"\#(kind)","at":\#(at.timeIntervalSinceReferenceDate)}"#
  }

  @Test func legacyRecordsDecodeWithANewIdAndTheSingleKind() throws {
    let json =
      "[\(Self.v1("social", "nudgePause")),\(Self.v1("gaming", "commitReason")),\(Self.v1("gambling", "help"))]"
    let records = ShieldHandoffRecord.decodeQueue(Data(json.utf8))
    #expect(records.map(\.slot) == [.social, .gaming, .gambling])
    #expect(records.allSatisfy { $0.kind == .getHelp })
    #expect(records.allSatisfy { $0.target == nil })
    #expect(records.allSatisfy { $0.at == TS.now })
    #expect(Set(records.map(\.id)).count == 3)
  }

  @Test func unknownSlotDecodesAsNoSlot() {
    let records = ShieldHandoffRecord.decodeQueue(Data("[\(Self.v1("custom_9", "help"))]".utf8))
    #expect(records.count == 1)
    #expect(records.first?.slot == nil)
  }

  @Test func v2RoundTripsIdSlotTargetAndKind() throws {
    let record = ShieldHandoffRecord(
      id: UUID(uuidString: "6F1B5C1E-0000-4000-8000-000000000001")!, slot: nil,
      target: Data([7, 7, 7]), at: TS.now)
    let data = try #require(ShieldHandoffRecord.encodeQueue([record]))
    #expect(ShieldHandoffRecord.decodeQueue(data) == [record])
    let text = String(decoding: data, as: UTF8.self)
    #expect(text.contains(#""kind":"getHelp""#))
  }

  @Test func queueKeepsTheNewestTwenty() throws {
    let records = (0..<25).map { ShieldHandoffRecord(slot: .social, at: TS.now + TimeInterval($0)) }
    let data = try #require(ShieldHandoffRecord.encodeQueue(records))
    let kept = ShieldHandoffRecord.decodeQueue(data)
    #expect(kept.count == ShieldHandoffRecord.maxQueued)
    #expect(kept.first?.at == TS.now + 5)
  }

  @Test func unreadableQueueIsEmpty() {
    #expect(ShieldHandoffRecord.decodeQueue(Data("nope".utf8)).isEmpty)
  }
}
