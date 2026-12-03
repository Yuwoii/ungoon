import Foundation
import UngoonCore

/// Everything the app keeps on the device (brief D7: none of this is uploaded as such). Payloads for the backend are
/// built only through UngoonCore's `Privacy/Payloads.swift` types.
nonisolated struct DeviceSnapshot: Codable, Sendable, Equatable {
  var modules: [Module] = []
  var runtimes: [ModuleSlot: ModuleRuntime] = [:]
  var pending = PendingChanges()
  var streakDays: [ModuleSlot: [StreakDay]] = [:]
  var onboardingComplete = false
  var everApproved = false
  var whyNote = ""
  var moduleWhy: [ModuleSlot: String] = [:]
  var timeReference = TimeReference()
  /// TA-2: opaque per-install UUID sent in heartbeats (nil in snapshots written before it existed).
  var deviceID: UUID?
  var urgeRecords: [UrgeRecord] = []
  var unlockHistory: [UnlockRequestRecord] = []
  var shownPrePrompts: Set<PrePromptTrigger> = []
  var settings = UserSettings()
  var pendingUnpairAt: Date?
  var repairNotice: RepairNotice?
  var repairsThisMonth: [Date] = []
  /// TA-1: when a revocation was handled (cleared when access is back), so it is reported once.
  var revokedAt: Date?
}

/// T3 / T4 settings.
nonisolated struct UserSettings: Codable, Sendable, Equatable {
  var heartbeatThresholdHours = RuleConstants.heartbeatThresholdDefaultHours
  var overallStateOnly = false
  var discreetNotifications = true
}

/// X3: one urge check-out. The rating stays on the device (PR-2); only a session count may be shared (ST-3).
nonisolated struct UrgeRecord: Codable, Sendable, Equatable {
  var endedAt: Date
  var rating: Int?
}

/// M1-Repaired / T5-Repaired: which modules a self-check repaired, and when.
nonisolated struct RepairNotice: Codable, Sendable, Equatable {
  var slots: [ModuleSlot]
  var at: Date
}

/// O7 variants: each pre-prompt is shown at most once (ON-7).
nonisolated enum PrePromptTrigger: String, Codable, Sendable, Hashable, CaseIterable, Identifiable {
  case pairing, partner, allowance, shieldHandoff
  var id: Self { self }
}

protocol LocalStateStorage {
  func load() -> DeviceSnapshot?
  func save(_ snapshot: DeviceSnapshot)
}

/// JSON file in Application Support, complete file protection.
struct FileLocalStateStorage: LocalStateStorage {
  var url: URL = URL.applicationSupportDirectory.appending(path: "ungoon-state.json")

  func load() -> DeviceSnapshot? {
    guard let data = try? Data(contentsOf: url) else { return nil }
    return try? JSONDecoder().decode(DeviceSnapshot.self, from: data)
  }

  func save(_ snapshot: DeviceSnapshot) {
    guard let data = try? JSONEncoder().encode(snapshot) else { return }
    try? FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? data.write(to: url, options: [.atomic, .completeFileProtection])
  }
}

final class InMemoryLocalStateStorage: LocalStateStorage {
  private(set) var snapshot: DeviceSnapshot?
  init(snapshot: DeviceSnapshot? = nil) { self.snapshot = snapshot }
  func load() -> DeviceSnapshot? { snapshot }
  func save(_ snapshot: DeviceSnapshot) { self.snapshot = snapshot }
}
