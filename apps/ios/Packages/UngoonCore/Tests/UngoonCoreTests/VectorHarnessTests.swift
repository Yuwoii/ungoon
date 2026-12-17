import Foundation
import Testing

@testable import UngoonCore

// Shared Swift/Kotlin test vectors (`testvectors/*.json` in the repo root). Swift is the reference: every area below
// builds its inputs (a systematic grid plus cases from a fixed seed) and works the answers out with UngoonCore.
// A normal run compares that with the files, byte for byte, so a changed rule, a lost case and an extra case all
// fail. The Android tests (`apps/android/core/src/test/.../vectors`) answer the same inputs and compare too.
//
// After a deliberate rule change, rewrite the files and then make Kotlin follow:
//   UNGOON_WRITE_VECTORS=1 swift test --filter SharedVectorTests
//
// Format: `{"area", "seed", "cases": [{"name", "in", "out", "android"?, "note"?}]}`, one case per line, sorted keys. Times are
// milliseconds since 1970, days `yyyy-MM-dd`. A field that is left out has its default value. Fractions of a second
// are multiples of 125 ms, which `Date` (a Double) holds exactly.

/// JSON without doubles, written the same way on every platform.
enum J: Equatable, Sendable {
  case null
  case bool(Bool)
  case int(Int)
  case str(String)
  case arr([J])
  case obj([String: J])

  /// An object without its nil fields.
  static func of(_ fields: KeyValuePairs<String, J?>) -> J {
    var object: [String: J] = [:]
    for (key, value) in fields where value != nil { object[key] = value }
    return .obj(object)
  }

  /// What differs from `base`; a field that is gone becomes null. Keeps long cases short and readable.
  func changes(from base: J) -> J {
    guard case .obj(let new) = self, case .obj(let old) = base else { return self }
    var result = new.filter { old[$0.key] != $0.value }
    for key in old.keys where new[key] == nil { result[key] = .null }
    return .obj(result)
  }
  func applying(_ changes: J) -> J {
    guard case .obj(var fields) = self, case .obj(let new) = changes else { return changes }
    for (key, value) in new { fields[key] = value == .null ? nil : value }
    return .obj(fields)
  }
  /// The state after every step: the first in full, then only what changed, also inside `state`.
  static func steps(_ all: [J]) -> J {
    .arr(
      all.enumerated().map { index, step in
        guard index > 0, case .obj(var fields) = step.changes(from: all[index - 1]) else {
          return step
        }
        if let state = step["state"], let before = all[index - 1]["state"], state != before {
          fields["state"] = state.changes(from: before)
        }
        return .obj(fields)
      })
  }

  var text: String {
    switch self {
    case .null: "null"
    case .bool(let value): value ? "true" : "false"
    case .int(let value): String(value)
    case .str(let value): Self.quoted(value)
    case .arr(let items): "[" + items.map(\.text).joined(separator: ",") + "]"
    case .obj(let fields):
      "{"
        + fields.sorted { $0.key < $1.key }.map { Self.quoted($0.key) + ":" + $0.value.text }
        .joined(separator: ",") + "}"
    }
  }

  /// ASCII only, so invisible characters stay visible in the files.
  private static func quoted(_ text: String) -> String {
    var out = "\""
    for unit in text.utf16 {
      switch unit {
      case 0x22: out += "\\\""
      case 0x5C: out += "\\\\"
      case 0x20..<0x7F: out += String(UnicodeScalar(UInt8(unit)))
      default:
        let hex = String(unit, radix: 16)
        out += "\\u" + String(repeating: "0", count: 4 - hex.count) + hex
      }
    }
    return out + "\""
  }

  // Reading an input. A missing or wrong field is a mistake in the vectors, so it stops the run.
  subscript(_ key: String) -> J? {
    guard case .obj(let fields) = self else { fatalError("not an object: \(text)") }
    return fields[key]
  }
  func req(_ key: String) -> J {
    guard let value = self[key] else { fatalError("no \(key) in \(text)") }
    return value
  }
  var asInt: Int {
    guard case .int(let value) = self else { fatalError("not a number: \(text)") }
    return value
  }
  var asStr: String {
    guard case .str(let value) = self else { fatalError("not a text: \(text)") }
    return value
  }
  var asBool: Bool {
    guard case .bool(let value) = self else { fatalError("not a bool: \(text)") }
    return value
  }
  var asArr: [J] {
    guard case .arr(let value) = self else { fatalError("not a list: \(text)") }
    return value
  }
  var asDate: Date { Date(timeIntervalSince1970: Double(asInt) / 1000) }
  var asDay: LocalDay {
    let parts = asStr.split(separator: "-").map { Int($0)! }
    return LocalDay(year: parts[0], month: parts[1], day: parts[2])
  }
  func int(_ key: String) -> Int { req(key).asInt }
  func str(_ key: String) -> String { req(key).asStr }
  func bool(_ key: String) -> Bool { req(key).asBool }
  func arr(_ key: String) -> [J] { req(key).asArr }
  func date(_ key: String) -> Date { req(key).asDate }
  func day(_ key: String) -> LocalDay { req(key).asDay }
  func flag(_ key: String) -> Bool { self[key]?.asBool ?? false }
  func count(_ key: String) -> Int { self[key]?.asInt ?? 0 }
  /// Left out: Zurich.
  var zoneName: String { self["zone"]?.asStr ?? TS.zurich }
  var calendar: Calendar { TS.calendar(zoneName) }
  var zone: TimeZone { TimeZone(identifier: zoneName)! }
}

extension J: ExpressibleByBooleanLiteral, ExpressibleByIntegerLiteral,
  ExpressibleByStringInterpolation, ExpressibleByArrayLiteral, ExpressibleByDictionaryLiteral
{
  init(booleanLiteral value: Bool) { self = .bool(value) }
  init(integerLiteral value: Int) { self = .int(value) }
  init(stringLiteral value: String) { self = .str(value) }
  init(arrayLiteral elements: J...) { self = .arr(elements) }
  init(dictionaryLiteral elements: (String, J)...) {
    self = .obj(Dictionary(uniqueKeysWithValues: elements))
  }
}

extension Date {
  var json: J { .int(Int((timeIntervalSince1970 * 1000).rounded())) }
}
extension LocalDay {
  var json: J { .str(description) }
}

/// SplitMix64: the same numbers on every platform for a given seed.
struct VectorRandom: RandomNumberGenerator {
  private var state: UInt64
  init(seed: UInt64) { state = seed }
  mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var z = state
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    return z ^ (z >> 31)
  }
  // Own arithmetic: the standard library does not promise the same `random(in:)` in every version.
  mutating func int(_ range: ClosedRange<Int>) -> Int {
    range.lowerBound + Int(next() % UInt64(range.upperBound - range.lowerBound + 1))
  }
  mutating func pick<T>(_ items: [T]) -> T { items[int(0...(items.count - 1))] }
  mutating func chance(_ percent: Int) -> Bool { int(1...100) <= percent }
}

struct VectorCase {
  let name: String
  let input: J
}

/// One file. `answer` sees the input JSON only, so the file holds everything the answer depends on.
struct VectorArea {
  let name: String
  let seed: UInt64
  let cases: (inout VectorRandom) -> [VectorCase]
  let answer: (J) -> J
  /// Where Android must answer differently: its answer for this input, and why (`android` and `note` in the file).
  /// Either Swift is wrong there (reported, not yet fixed) or the platforms differ on purpose.
  var android: (J) -> (out: J, note: String)? = { _ in nil }

  func render() -> (text: String, count: Int) {
    var random = VectorRandom(seed: seed)
    let all = cases(&random)
    #expect(Set(all.map(\.name)).count == all.count, "\(name): case names must be unique")
    let lines = all.map { item in
      var input = item.input
      if case .obj(var fields) = input, fields["zone"] == .str(TS.zurich) {
        fields["zone"] = nil
        input = .obj(fields)
      }
      let out = answer(input)
      let other = android(input).flatMap { $0.out == out ? nil : $0 }
      return J.of([
        "name": .str(item.name), "in": input, "out": out, "android": other?.out,
        "note": other.map { .str($0.note) },
      ]).text
    }
    let head = "{\"area\":\"\(name)\",\"seed\":\(seed),\"cases\":[\n"
    return (head + lines.joined(separator: ",\n") + "\n]}\n", all.count)
  }
}

/// `name/0001` …
func numbered(_ name: String, _ count: Int, _ make: (Int) -> J) -> [VectorCase] {
  (0..<count).map { index in
    let number = String(index + 1)
    let padded = String(repeating: "0", count: max(0, 4 - number.count)) + number
    return VectorCase(name: "\(name)/\(padded)", input: make(index))
  }
}

enum VectorAreas {
  static var all: [VectorArea] {
    [
      unlock, gate, pending, cooldown, time, runtime, lock, days, requests, phase, streaks,
      squadWeek, squadRules,
      squadStreak, invite, payloads, consent, helplines, text, constants,
    ]
  }
  static let names = [
    "unlock", "gate", "pending", "cooldown", "time", "runtime", "lock", "days", "requests", "phase",
    "streaks", "squad-week", "squad-rules", "squad-streak", "invite", "payloads", "consent",
    "helplines", "text",
    "constants",
  ]

  static var directory: URL {
    var url = URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
    // UngoonCoreTests / Tests / UngoonCore / Packages / ios / apps / repo
    for _ in 0..<7 { url.deleteLastPathComponent() }
    return url.appendingPathComponent("testvectors", isDirectory: true)
  }
  static func file(_ name: String) -> URL { directory.appendingPathComponent("\(name).json") }
  static var writes: Bool { ProcessInfo.processInfo.environment["UNGOON_WRITE_VECTORS"] == "1" }
}

@Suite("Shared Swift/Kotlin vectors", .serialized)
struct SharedVectorTests {
  @Test(arguments: VectorAreas.names)
  func answersMatchTheFile(_ name: String) throws {
    let area = try #require(VectorAreas.all.first { $0.name == name })
    let expected = area.render().text
    if VectorAreas.writes {
      try expected.write(to: VectorAreas.file(name), atomically: true, encoding: .utf8)
      return
    }
    let stored = try String(contentsOf: VectorAreas.file(name), encoding: .utf8)
    guard stored != expected else { return }
    let old = stored.split(separator: "\n", omittingEmptySubsequences: false)
    let new = expected.split(separator: "\n", omittingEmptySubsequences: false)
    let line =
      zip(old, new).enumerated().first { $0.element.0 != $0.element.1 }?.offset
      ?? min(old.count, new.count)
    Issue.record(
      """
      \(name).json, line \(line + 1) of \(old.count) (Swift gives \(new.count) lines):
      file:  \(line < old.count ? old[line] : "(end)")
      Swift: \(line < new.count ? new[line] : "(end)")
      """)
  }

  /// `index.json` tells the Android tests how many cases each file must have; no other file may lie around.
  @Test func theIndexListsEveryFile() throws {
    #expect(VectorAreas.all.map(\.name) == VectorAreas.names)
    let counts = VectorAreas.all.map { ($0.name, J.int($0.render().count)) }
    let index = J.obj(Dictionary(uniqueKeysWithValues: counts)).text + "\n"
    let url = VectorAreas.file("index")
    if VectorAreas.writes { try index.write(to: url, atomically: true, encoding: .utf8) }
    #expect(try String(contentsOf: url, encoding: .utf8) == index)
    let present = try FileManager.default.contentsOfDirectory(atPath: VectorAreas.directory.path)
      .filter { $0.hasSuffix(".json") }.sorted()
    #expect(present == (VectorAreas.names + ["index"]).map { "\($0).json" }.sorted())
  }
}
