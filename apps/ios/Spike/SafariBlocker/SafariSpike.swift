// Step 7 slice 0: Safari blocker spike (throw-away; docs/MAC-HANDOFF-SAFARI-SPIKE.md). Compiled only through
// project.screentime.yml with UNGOON_SAFARI_SPIKE. Builds the rule JSON on the device, writes it to the App Group,
// reloads the content blocker and reads its state. The log holds counts, times and error codes only, never domains.
import BackgroundTasks
import Foundation
import Observation
import SafariServices
import UIKit

enum SafariSpikeShape: String, CaseIterable, Sendable {
  case grouped = "A"
  case perDomain = "B"
}

enum SafariSpikeSize: Int, CaseIterable, Sendable {
  case small = 5000
  case medium = 47000
  case large = 100_000

  var label: String { "\(rawValue / 1000)k" }
}

enum SafariSpikeProbeMode: String, CaseIterable, Sendable {
  case hidden = "Hidden"
  case sheet = "Sheet"
}

nonisolated enum SafariSpikeRules {
  static let canary =
    #"{"trigger":{"url-filter":"^https?://example\\.com/.*ungoon-canary"},"action":{"type":"block"}}"#
  static let chunk = 5000

  /// The first `size` lines of the bundled test list (lowercase ASCII, one domain per line).
  static func domains(_ size: Int) -> [Substring] {
    guard let url = Bundle.main.url(forResource: "spike-domains", withExtension: "txt"),
      let text = try? String(contentsOf: url, encoding: .ascii)
    else { return [] }
    return Array(text.split(separator: "\n").prefix(size))
  }

  /// Rule JSON, canary first. Returns the bytes and the number of rules.
  static func build(shape: SafariSpikeShape, domains: [Substring]) -> (data: Data, rules: Int) {
    var json = "[" + canary
    var count = 1
    switch shape {
    case .grouped:
      var start = 0
      while start < domains.count {
        let end = min(start + chunk, domains.count)
        json += #",{"trigger":{"url-filter":".*","if-domain":["#
        json += domains[start..<end].map { "\"*\($0)\"" }.joined(separator: ",")
        json += #"]},"action":{"type":"block"}}"#
        count += 1
        start = end
      }
    case .perDomain:
      for domain in domains {
        let escaped = domain.replacingOccurrences(of: ".", with: #"\\."#)
        json += #",{"trigger":{"url-filter":"^[^:]+://+([^:/]+\\.)?"# + escaped
        json += #"[:/]","resource-type":["document"]},"action":{"type":"block"}}"#
        count += 1
      }
    }
    json += "]"
    return (Data(json.utf8), count)
  }
}

/// Files and system calls. Nonisolated so the background task can use it too.
nonisolated enum SafariSpikeSystem {
  static let extensionID = "ch.phish.ungoon.SafariBlocker"
  static let appGroupID = "group.ch.phish.ungoon"
  static let backgroundTaskID = "ch.phish.ungoon.safari-spike"

  static var blockerFolder: URL? {
    FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)?
      .appendingPathComponent("blocker", isDirectory: true)
  }

  static var logURL: URL {
    FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("safari-spike-log.txt")
  }

  /// Writes `rules.json.tmp`, then renames it over `rules.json` (atomic on the same volume).
  static func write(_ data: Data) throws {
    guard let folder = blockerFolder else { throw CocoaError(.fileNoSuchFile) }
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let temp = folder.appendingPathComponent("rules.json.tmp")
    let final = folder.appendingPathComponent("rules.json")
    try data.write(to: temp)
    if rename(temp.path, final.path) != 0 {
      throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
  }

  static func removeRules() {
    guard let folder = blockerFolder else { return }
    try? FileManager.default.removeItem(at: folder.appendingPathComponent("rules.json"))
  }

  static var servedLine: String {
    guard let folder = blockerFolder,
      let text = try? String(
        contentsOf: folder.appendingPathComponent("served.txt"), encoding: .utf8)
    else { return "never" }
    return text
  }

  /// nil = success, otherwise "domain code".
  static func reload() async -> String? {
    await withCheckedContinuation { continuation in
      SFContentBlockerManager.reloadContentBlocker(withIdentifier: extensionID) { error in
        continuation.resume(returning: error.map(describe))
      }
    }
  }

  /// "on", "off" or "error domain code".
  static func state() async -> String {
    await withCheckedContinuation { continuation in
      let manager = SFContentBlockerManager.self
      manager.getStateOfContentBlocker(withIdentifier: extensionID) { state, error in
        if let state {
          continuation.resume(returning: state.isEnabled ? "on" : "off")
        } else {
          continuation.resume(returning: "error " + (error.map(describe) ?? "nil state"))
        }
      }
    }
  }

  static func describe(_ error: Error) -> String {
    let error = error as NSError
    var text = "\(error.domain) \(error.code)"
    if let under = error.userInfo[NSUnderlyingErrorKey] as? NSError {
      text += " (under \(under.domain) \(under.code))"
    }
    return text
  }

  static func log(_ message: String) {
    let formatter = ISO8601DateFormatter()
    formatter.timeZone = .current
    let line = "\(formatter.string(from: Date())) \(message)\n"
    let url = logURL
    if let handle = try? FileHandle(forWritingTo: url) {
      defer { try? handle.close() }
      _ = try? handle.seekToEnd()
      try? handle.write(contentsOf: Data(line.utf8))
    } else {
      try? Data(line.utf8).write(to: url)
    }
  }

  static func seconds(_ duration: Duration) -> String {
    let value = Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
    return String(format: "%.2f s", value)
  }

  /// Test 9: state, reload, state inside a background run.
  static func runBackgroundTest(label: String = "BG") async {
    let protected = await MainActor.run { UIApplication.shared.isProtectedDataAvailable }
    let appState = await MainActor.run { UIApplication.shared.applicationState.rawValue }
    log(
      "\(label) start: protectedDataAvailable=\(protected) applicationState=\(appState) "
        + "(0 active, 1 inactive, 2 background)")
    log("\(label) state before: \(await state())")
    let clock = ContinuousClock()
    let begin = clock.now
    let failure = await reload()
    log("\(label) reload: \(failure ?? "ok") in \(seconds(clock.now - begin))")
    log("\(label) state after: \(await state()); served: \(servedLine)")
  }
}

@Observable
final class SafariSpikeStore {
  private struct Built: Sendable {
    let bytes: Int
    let rules: Int
    let error: String?
  }

  var shape: SafariSpikeShape = .grouped
  var size: SafariSpikeSize = .small
  var probeMode: SafariSpikeProbeMode = .hidden
  var isPolling = false
  private(set) var isBusy = false
  private(set) var stateText = "?"
  private(set) var lines: [String] = []
  private(set) var lastBuilt = UserDefaults.standard.string(forKey: "spike.lastBuilt") ?? "unknown"

  private var lastPolled = ""
  private let probe = SafariSpikeProbe()
  private static let canaryURL = URL(string: "https://example.com/?ungoon-canary")!
  private static let controlURL = URL(string: "https://example.com/")!

  var logURL: URL { SafariSpikeSystem.logURL }

  func note(_ message: String) {
    SafariSpikeSystem.log(message)
    reloadLines()
  }

  func reloadLines() {
    let text = (try? String(contentsOf: SafariSpikeSystem.logURL, encoding: .utf8)) ?? ""
    lines = text.split(separator: "\n").suffix(60).reversed().map(String.init)
  }

  func clearLog() {
    try? FileManager.default.removeItem(at: SafariSpikeSystem.logURL)
    reloadLines()
  }

  func logDevice() {
    let device = UIDevice.current
    let info = Bundle.main.infoDictionary
    let build = info?["CFBundleVersion"] as? String ?? "?"
    note("Device: iOS \(device.systemVersion), app build \(build)")
  }

  func refreshState(reason: String) async {
    stateText = await SafariSpikeSystem.state()
    note("State (\(reason)): \(stateText); served: \(SafariSpikeSystem.servedLine)")
  }

  /// Polls every 2 s while switched on and logs only changes.
  func poll() async {
    lastPolled = ""
    while isPolling, !Task.isCancelled {
      let now = await SafariSpikeSystem.state()
      stateText = now
      if now != lastPolled {
        note("Poll: state is \(now)")
        lastPolled = now
      }
      try? await Task.sleep(for: .seconds(2))
    }
  }

  func buildAndReload() async {
    guard !isBusy else { return }
    isBusy = true
    defer { isBusy = false }
    let shape = shape
    let size = size
    let clock = ContinuousClock()
    let begin = clock.now
    let built = await Task.detached { () -> Built in
      let domains = SafariSpikeRules.domains(size.rawValue)
      guard domains.count == size.rawValue else {
        return Built(bytes: 0, rules: 0, error: "list has \(domains.count) lines")
      }
      let result = SafariSpikeRules.build(shape: shape, domains: domains)
      do {
        try SafariSpikeSystem.write(result.data)
        return Built(bytes: result.data.count, rules: result.rules, error: nil)
      } catch {
        return Built(bytes: 0, rules: 0, error: SafariSpikeSystem.describe(error))
      }
    }.value
    let buildTime = clock.now - begin
    if let error = built.error {
      note("Build \(shape.rawValue) \(size.label): FAILED \(error)")
      return
    }
    lastBuilt = "\(shape.rawValue) \(size.label)"
    UserDefaults.standard.set(lastBuilt, forKey: "spike.lastBuilt")
    let reloadBegin = clock.now
    let failure = await SafariSpikeSystem.reload()
    let reloadTime = clock.now - reloadBegin
    stateText = await SafariSpikeSystem.state()
    note(
      "Shape \(shape.rawValue) \(size.label): \(built.rules) rules, \(built.bytes / 1024) KB, build "
        + "\(SafariSpikeSystem.seconds(buildTime)), reload \(SafariSpikeSystem.seconds(reloadTime)) → "
        + "\(failure ?? "ok"); state \(stateText); served: \(SafariSpikeSystem.servedLine)")
  }

  func reloadTwentyTimes() async {
    guard !isBusy else { return }
    isBusy = true
    defer { isBusy = false }
    let clock = ContinuousClock()
    var successes = 0
    var slowest = Duration.zero
    var total = Duration.zero
    var errors: [String: Int] = [:]
    note("Reload 20× start (file on disk: \(lastBuilt))")
    for index in 1...20 {
      let begin = clock.now
      let failure = await SafariSpikeSystem.reload()
      let took = clock.now - begin
      total += took
      slowest = max(slowest, took)
      if let failure {
        errors[failure, default: 0] += 1
        note("Reload \(index)/20: \(failure) after \(SafariSpikeSystem.seconds(took))")
      } else {
        successes += 1
      }
      if index < 20 { try? await Task.sleep(for: .seconds(3)) }
    }
    stateText = await SafariSpikeSystem.state()
    note(
      "Reload 20× done: \(successes)/20 ok, mean \(SafariSpikeSystem.seconds(total / 20)), slowest "
        + "\(SafariSpikeSystem.seconds(slowest)), errors \(errors.isEmpty ? "none" : "\(errors)"); state \(stateText)"
    )
  }

  func removeRulesAndReload() async {
    guard !isBusy else { return }
    isBusy = true
    defer { isBusy = false }
    SafariSpikeSystem.removeRules()
    let failure = await SafariSpikeSystem.reload()
    note("Rules file removed (fallback canary only), reload → \(failure ?? "ok")")
  }

  func openSetup() async {
    let failure: String? = await withCheckedContinuation { continuation in
      let ids = [SafariSpikeSystem.extensionID]
      SFSafariSettings.openExtensionsSettings(forIdentifiers: ids) { error in
        continuation.resume(returning: error.map(SafariSpikeSystem.describe))
      }
    }
    note("Open setup → \(failure ?? "ok")")
  }

  func testNow(times: Int) async {
    guard !isBusy else { return }
    isBusy = true
    defer { isBusy = false }
    var blocked = 0
    var outcomes: [String] = []
    for index in 1...times {
      let outcome = await probe.run(url: Self.canaryURL, mode: probeMode)
      outcomes.append(outcome.rawValue)
      if outcome == .failed { blocked += 1 }
      if index < times { try? await Task.sleep(for: .seconds(1)) }
    }
    let control = await probe.run(url: Self.controlURL, mode: probeMode)
    note(
      "Test now ×\(times) (\(probeMode.rawValue)): canary blocked \(blocked)/\(times) "
        + "[\(outcomes.joined(separator: ","))]; control: \(control.rawValue)")
  }

  /// Test 9 without a debugger (the phone has no cable): tap, lock the phone, and after 15 s the app reads the
  /// state and reloads from the background. iOS allows about 30 s in all.
  func lockedPhoneTest() {
    note("Locked test armed: lock the phone now; it runs in 15 s")
    let app = UIApplication.shared
    let token = app.beginBackgroundTask(withName: "safari-spike")
    Task {
      try? await Task.sleep(for: .seconds(15))
      await SafariSpikeSystem.runBackgroundTest(label: "LOCKED")
      app.endBackgroundTask(token)
    }
  }

  func copyLog() {
    UIPasteboard.general.string =
      (try? String(contentsOf: SafariSpikeSystem.logURL, encoding: .utf8)) ?? ""
  }

  func scheduleBackgroundTest() {
    let request = BGAppRefreshTaskRequest(identifier: SafariSpikeSystem.backgroundTaskID)
    request.earliestBeginDate = nil
    do {
      try BGTaskScheduler.shared.submit(request)
      note("BG test scheduled")
    } catch {
      note("BG test schedule FAILED \(SafariSpikeSystem.describe(error))")
    }
  }
}
