import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// A scripted store: what `load()` answers, and everything that was saved.
@MainActor
final class ScriptedStateStorage: LocalStateStorage {
  var answer: LocalStateLoad
  private(set) var saved: [DeviceSnapshot] = []
  /// TA-3b: the heartbeat context file (readable while the main state is not).
  var heartbeatContext: HeartbeatContext?
  private(set) var savedContexts: [HeartbeatContext] = []

  init(answer: LocalStateLoad, heartbeatContext: HeartbeatContext? = nil) {
    self.answer = answer
    self.heartbeatContext = heartbeatContext
  }

  func load() -> LocalStateLoad { answer }

  func loadHeartbeatContext() -> HeartbeatContext? { heartbeatContext }

  @discardableResult
  func saveHeartbeatContext(_ context: HeartbeatContext) -> Bool {
    savedContexts.append(context)
    heartbeatContext = context
    return true
  }

  @discardableResult
  func save(_ snapshot: DeviceSnapshot) -> Bool {
    saved.append(snapshot)
    return true
  }
}

@MainActor
func scratchDirectory() throws -> URL {
  let directory = FileManager.default.temporaryDirectory.appending(
    path: "ungoon-tests-\(UUID().uuidString)")
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  return directory
}

@MainActor
@Suite("Local state file: missing is not unreadable")
struct LocalStateFileTests {
  private func onboarded() -> DeviceSnapshot {
    var snapshot = DeviceSnapshot()
    snapshot.onboardingComplete = true
    snapshot.everApproved = true
    snapshot.whyNote = "For the flat."
    snapshot.modules = [.withDefaults(.social)]
    return snapshot
  }

  @Test("No file is a fresh install")
  func missing() throws {
    let storage = FileLocalStateStorage(url: try scratchDirectory().appending(path: "state.json"))
    #expect(storage.load() == .missing)
  }

  @Test("Saved state is read back; the directory is created on the first save")
  func roundTrip() throws {
    let url = try scratchDirectory().appending(path: "nested/state.json")
    let storage = FileLocalStateStorage(url: url)
    #expect(storage.save(onboarded()))
    #expect(storage.load() == .loaded(onboarded()))
  }

  @Test("A file that cannot be read is unreadable, not missing, and stays as it is")
  func unreadable() throws {
    let url = try scratchDirectory().appending(path: "state.json")
    let storage = FileLocalStateStorage(url: url)
    #expect(storage.save(onboarded()))
    let bytes = try Data(contentsOf: url)
    // No read permission: the same shape as complete file protection on a locked device.
    try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: url.path)
    defer {
      try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
    #expect(storage.load() == .unreadable)

    var env = AppEnvironment.fake()
    env.storage = storage
    let model = AppModel(environment: env)
    #expect(model.isStoredStateUnreadable)
    model.setWhy("typed while the file was locked")
    model.completeOnboarding()
    model.noteBackgrounded()

    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    #expect(try Data(contentsOf: url) == bytes, "the stored state must not be overwritten")
    #expect(storage.load() == .loaded(onboarded()))
  }

  @Test("A file that does not decode is set aside byte for byte, never overwritten")
  func undecodable() throws {
    let directory = try scratchDirectory()
    let url = directory.appending(path: "state.json")
    let storage = FileLocalStateStorage(url: url)
    let damaged = Data("{\"modules\": 42, \"whyNote\": \"keep me\"}".utf8)
    try damaged.write(to: url)

    #expect(storage.load() == .missing)
    #expect(!FileManager.default.fileExists(atPath: url.path))
    #expect(try Data(contentsOf: storage.setAsideURL(1)) == damaged)

    // The app starts fresh and may save again; the set-aside copy stays.
    #expect(storage.save(onboarded()))
    #expect(try Data(contentsOf: storage.setAsideURL(1)) == damaged)
    // The same damaged bytes again: one copy is enough.
    try damaged.write(to: url)
    #expect(storage.load() == .missing)
    #expect(!FileManager.default.fileExists(atPath: url.path))
    #expect(!FileManager.default.fileExists(atPath: storage.setAsideURL(2).path))
    // A different damaged file does not replace the first copy.
    let other = Data("not json at all".utf8)
    try other.write(to: url)
    #expect(storage.load() == .missing)
    #expect(try Data(contentsOf: storage.setAsideURL(2)) == other)
    #expect(try Data(contentsOf: storage.setAsideURL(1)) == damaged)
  }

  private struct MoveRefused: Error {}

  @Test("Undecodable and the move fails: the bytes are copied aside, then the app starts fresh")
  func undecodableMoveFails() throws {
    let url = try scratchDirectory().appending(path: "state.json")
    var storage = FileLocalStateStorage(url: url)
    storage.moveItem = { _, _ in throw MoveRefused() }
    let damaged = Data("{\"modules\": 42, \"whyNote\": \"keep me\"}".utf8)
    try damaged.write(to: url)

    #expect(storage.load() == .missing)
    #expect(try Data(contentsOf: storage.setAsideURL(1)) == damaged)
    #expect(!FileManager.default.fileExists(atPath: url.path))
    #expect(storage.save(onboarded()))
    #expect(storage.load() == .loaded(onboarded()))
  }

  @Test("Undecodable and no copy can be kept: file untouched, app works unsaved, then recovers")
  func undecodableNoCopyPossible() async throws {
    let directory = try scratchDirectory()
    let url = directory.appending(path: "state.json")
    let storage = FileLocalStateStorage(url: url)
    let damaged = Data("{\"modules\": 42}".utf8)
    try damaged.write(to: url)
    // Nothing can be created, moved or replaced in the directory; the file itself stays readable.
    try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: directory.path)
    defer {
      try? FileManager.default.setAttributes(
        [.posixPermissions: 0o755], ofItemAtPath: directory.path)
    }
    #expect(storage.load() == .damaged)
    #expect(storage.load() == .damaged)
    #expect(try Data(contentsOf: url) == damaged)

    let screenTime = FakeScreenTimeAdapter(status: .approved)
    var env = AppEnvironment.fake(screenTime: screenTime)
    env.storage = storage
    let model = AppModel(environment: env)
    // Not stuck: the app runs on an empty state (authorisation is checked), but saves nothing over the file.
    #expect(!model.isStoredStateUnreadable)
    #expect(model.isStoredStateDamaged)
    await model.refresh()
    #expect(model.authorization == .approved)
    model.setWhy("typed while the file was damaged")
    #expect(try Data(contentsOf: url) == damaged)

    // The directory takes writes again: the next foreground sets the file aside and saves what was done.
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.path)
    await model.refresh()
    #expect(!model.isStoredStateDamaged)
    #expect(try Data(contentsOf: storage.setAsideURL(1)) == damaged)
    guard case .loaded(let saved) = storage.load() else {
      Issue.record("nothing was saved after the recovery")
      return
    }
    #expect(saved.whyNote == "typed while the file was damaged")
  }

  @Test("Set-aside copies are capped, and deleting the account removes them (not the state itself)")
  func setAsideCopiesAreBoundedAndDeletable() async throws {
    let url = try scratchDirectory().appending(path: "state.json")
    let storage = FileLocalStateStorage(url: url)
    for round in 1...(FileLocalStateStorage.setAsideLimit + 2) {
      try Data("{\"modules\": \(round)}".utf8).write(to: url)
      #expect(storage.load() == .missing)
    }
    let files = FileManager.default
    let last = FileLocalStateStorage.setAsideLimit + 2
    // The newest copies stay, the oldest are gone.
    #expect(!files.fileExists(atPath: storage.setAsideURL(1).path))
    #expect(!files.fileExists(atPath: storage.setAsideURL(2).path))
    for index in 3...last { #expect(files.fileExists(atPath: storage.setAsideURL(index).path)) }
    #expect(try Data(contentsOf: storage.setAsideURL(last)) == Data("{\"modules\": \(last)}".utf8))

    #expect(storage.save(onboarded()))
    let partner = FakePartnerService()
    partner.account = PreviewData.alex
    var env = AppEnvironment.fake(partner: partner)
    env.storage = storage
    let model = AppModel(environment: env)
    await model.refresh()
    // Signing out keeps them: nothing was deleted.
    let account = AccountStore(app: model)
    await account.signOut()
    #expect(files.fileExists(atPath: storage.setAsideURL(last).path))
    partner.account = PreviewData.alex
    await model.refresh()
    await account.delete()
    #expect(account.phase == .deleted)
    for index in 1...last { #expect(!files.fileExists(atPath: storage.setAsideURL(index).path)) }
    // PR-4: the device state (modules, shields) stays until the app is removed.
    guard case .loaded(let kept) = storage.load() else {
      Issue.record("the device state must stay")
      return
    }
    #expect(kept.modules.map(\.id) == [.social])
  }
}

@MainActor
@Suite("AppModel never saves over state it could not read")
struct UnreadableStateTests {
  private func stored(now: Date, calendar: Calendar) -> DeviceSnapshot {
    var snapshot = DeviceSnapshot()
    snapshot.onboardingComplete = true
    snapshot.everApproved = true
    snapshot.modules = PreviewData.standardModules(now: now, calendar: calendar)
    return snapshot
  }

  @Test("Nothing stored: a fresh install that saves normally")
  func missingIsFresh() {
    let storage = ScriptedStateStorage(answer: .missing)
    var env = AppEnvironment.fake()
    env.storage = storage
    let model = AppModel(environment: env)
    #expect(!model.isStoredStateUnreadable)
    #expect(!model.onboardingComplete)
    model.setWhy("first note")
    #expect(storage.saved.last?.whyNote == "first note")
  }

  @Test("Unreadable at launch: no save, no check, no report until the state can be read")
  func unreadableThenReadable() async {
    let storage = ScriptedStateStorage(answer: .unreadable)
    let screenTime = FakeScreenTimeAdapter()
    let partner = FakePartnerService()
    partner.account = PreviewData.alex
    partner.partnerState = .paired(PreviewData.sam)
    var env = AppEnvironment.fake(screenTime: screenTime, partner: partner)
    env.storage = storage
    let model = AppModel(environment: env)

    #expect(model.isStoredStateUnreadable)
    await model.launch()
    model.setWhy("typed while locked")
    model.noteBackgrounded()
    #expect(storage.saved.isEmpty)
    #expect(partner.sentHeartbeats.isEmpty, "an empty state must not be reported")
    #expect(await screenTime.applyCount == 0)

    // Device unlocked: the next foreground reads the real state and carries on from it.
    storage.answer = .loaded(stored(now: env.clock.now, calendar: env.clock.calendar))
    await model.refresh()
    #expect(!model.isStoredStateUnreadable)
    #expect(model.onboardingComplete)
    #expect(model.modules.count == 4)
    #expect(await screenTime.appliedShields().count == 4)
    #expect(storage.saved.last?.modules.count == 4)
    #expect(partner.sentHeartbeats.count == 1)
  }

  @Test("Still unreadable on a later foreground: still nothing saved")
  func staysUnreadable() async {
    let storage = ScriptedStateStorage(answer: .unreadable)
    var env = AppEnvironment.fake()
    env.storage = storage
    let model = AppModel(environment: env)
    await model.refresh()
    await model.refresh()
    #expect(model.isStoredStateUnreadable)
    #expect(storage.saved.isEmpty)
  }
}

@MainActor
@Suite("Fmt.relative")
struct RelativeTimeTests {
  @Test("Past times keep their wording; now and future times never read as the future")
  func neverFuture() {
    let now = FixedClock.reference
    // The expected wording comes straight from the system formatter, not from `Fmt.relative` itself.
    let system = RelativeDateTimeFormatter()
    system.unitsStyle = .full
    let past = Fmt.relative(now.addingTimeInterval(-7200), now: now)
    #expect(past == system.localizedString(fromTimeInterval: -7200))
    #expect(
      Fmt.relative(now.addingTimeInterval(-3 * 86400), now: now)
        == system.localizedString(fromTimeInterval: -3 * 86400))
    if Locale.current.language.languageCode == .english { #expect(past == "2 hours ago") }
    let floor = Fmt.relative(now.addingTimeInterval(-1), now: now)
    #expect(floor == system.localizedString(fromTimeInterval: -1))
    #expect(past != floor)
    #expect(Fmt.relative(now, now: now) == floor)
    #expect(Fmt.relative(now.addingTimeInterval(3600), now: now) == floor)
  }
}
