import Foundation
import UngoonCore

/// Phase 0 only: a small JSON file that lets a fake remember its state across launches, the way the real system
/// does (Screen Time authorisation and shields survive a relaunch, and so does a signed-in session). Without it
/// every cold start of the Simulator build met a fresh, unauthorised fake next to persisted modules and looked like
/// a revocation (T6). Device-only, never sent anywhere; the real adapter and backend client do not use it, and
/// `AppEnvironment.live()` wires it only in the DEBUG build without `UNGOON_FAMILY_CONTROLS`.
nonisolated struct FakeStateFile<Value: Codable & Sendable>: Sendable {
  var location: URL

  init(location: URL) { self.location = location }

  /// A file in Application Support.
  init(name: String) { location = URL.applicationSupportDirectory.appending(path: name) }

  func load() -> Value? {
    guard let data = try? Data(contentsOf: location) else { return nil }
    return try? JSONDecoder().decode(Value.self, from: data)
  }

  func save(_ value: Value) {
    guard let data = try? JSONEncoder().encode(value) else { return }
    try? FileManager.default.createDirectory(
      at: location.deletingLastPathComponent(), withIntermediateDirectories: true)
    // Same protection as the main state file (`FileLocalStateStorage`): the session file holds display names.
    try? data.write(to: location, options: [.atomic, .completeFileProtection])
  }
}

/// What the fake Screen Time adapter remembers: the authorisation status and what each module's shield was
/// applied with (enough to apply it again after a relaunch).
nonisolated struct FakeScreenTimeMemory: Codable, Sendable, Equatable {
  nonisolated struct Shield: Codable, Sendable, Equatable {
    var level: Level
    var targets: ShieldTargetSet
    var webFilter: WebFilterSetting
  }

  var status: ScreenTimeAuthorization = .notDetermined
  var shields: [ModuleSlot: Shield] = [:]
}

/// The Simulator build's adapter: `FakeScreenTimeAdapter` plus a memory file. Every call is forwarded to the fake;
/// afterwards the fake's status and shields are written down, so whatever changed them (O2-Fake, the T1
/// "Simulate: Screen Time revoked" and "silently dropped" rows, a self-check repair) is still true after a
/// relaunch. A revoked or denied status is remembered like an approved one: revocation detection is untouched.
actor PersistingFakeScreenTimeAdapter: ScreenTimeAdapter {
  /// The scriptable fake (O2-Fake sheet, T1 debug rows, tests).
  nonisolated let fake: FakeScreenTimeAdapter
  private let file: FakeStateFile<FakeScreenTimeMemory>
  private var memory: FakeScreenTimeMemory
  private var restoreTask: Task<Void, Never>?

  init(file: FakeStateFile<FakeScreenTimeMemory>) {
    self.file = file
    let memory = file.load() ?? FakeScreenTimeMemory()
    self.memory = memory
    fake = FakeScreenTimeAdapter(status: memory.status, authorizationResponse: .approved)
  }

  func authorizationStatus() async -> ScreenTimeAuthorization {
    await restoreShields()
    let status = await fake.authorizationStatus()
    await remember()
    return status
  }

  /// The fake settles without waiting (`FakeScreenTimeAdapter.settledAuthorizationStatus`).
  func settledAuthorizationStatus() async -> ScreenTimeAuthorization {
    await restoreShields()
    let status = await fake.settledAuthorizationStatus()
    await remember()
    return status
  }

  func requestAuthorization() async throws(ScreenTimeError) -> ScreenTimeAuthorization {
    await restoreShields()
    let status = try await fake.requestAuthorization()
    await remember()
    return status
  }

  func applyShield(_ request: ShieldRequest) async throws(ScreenTimeError) {
    await restoreShields()
    try await fake.applyShield(request)
    memory.shields[request.slot] = FakeScreenTimeMemory.Shield(
      level: request.level, targets: request.targets, webFilter: request.webFilter)
    await remember(force: true)
  }

  func clearShield(for slot: ModuleSlot) async throws(ScreenTimeError) {
    await restoreShields()
    try await fake.clearShield(for: slot)
    await remember()
  }

  func appliedShields() async -> [ModuleSlot: AppliedShield] {
    await restoreShields()
    await remember()
    return await fake.appliedShields()
  }

  /// WB-3: the Simulator's fake re-applies every shield on launch, so its web plan always uses the current list.
  func reconcileWebPlan() async {
    await restoreShields()
    await fake.reconcileWebPlan()
  }

  /// Sessions are not written down: after a relaunch an open is simply over and the self-check re-applies the
  /// module if it was lifted (G11 safety net).
  func openSession(_ request: SessionRequest) async throws(ScreenTimeError) {
    await restoreShields()
    try await fake.openSession(request)
  }

  func endSession(for slot: ModuleSlot) async {
    await restoreShields()
    await fake.endSession(for: slot)
  }

  func openSessions() async -> [ModuleSlot: SessionRequest] { await fake.openSessions() }

  /// B1: the fake's expiry messages (T1 debug scripting only; the Simulator never posts any).
  func tokenExpiries() async -> AsyncStream<TokenExpiryEvent> { await fake.tokenExpiries() }

  /// B1: a refreshed selection is written down like an apply, so a relaunch replays the refreshed targets.
  func refreshTokens(slot: ModuleSlot) async -> TokenRefreshResult {
    await restoreShields()
    let result = await fake.refreshTokens(slot: slot)
    if let targets = result.targets, memory.shields[slot] != nil {
      memory.shields[slot]?.targets = targets
      await remember(force: true)
    }
    return result
  }

  /// Once per launch: puts back the shields that were applied when the app last ran (ManagedSettings keeps them
  /// across launches on a real device). Every call waits for the same replay.
  private func restoreShields() async {
    if restoreTask == nil {
      let shields = memory.shields
      let fake = fake
      restoreTask = Task {
        for slot in shields.keys.sorted() {
          guard let shield = shields[slot] else { continue }
          let request = ShieldRequest(
            slot: slot, level: shield.level, targets: shield.targets, webFilter: shield.webFilter)
          try? await fake.applyShield(request)
        }
      }
    }
    await restoreTask?.value
  }

  /// Writes down what the fake reports now. Shields the fake no longer holds (revocation, a silent drop, a clear)
  /// are forgotten.
  private func remember(force: Bool = false) async {
    // The fake's real status, not a read: a read would use up a scripted unsettled answer (PF-06).
    let status = await fake.status
    let applied = await fake.appliedShields()
    var next = memory
    next.status = status
    next.shields = next.shields.filter { applied[$0.key] != nil }
    guard force || next != memory else { return }
    memory = next
    file.save(next)
  }
}
