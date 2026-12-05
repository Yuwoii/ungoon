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
  var repairNotice: RepairNotice?
  var repairsThisMonth: [Date] = []
  /// TA-1: when a revocation was handled (cleared when access is back), so it is reported once.
  var revokedAt: Date?
  /// LV-11: open "Ask partner" requests by module (nil when there are none, and in snapshots written before it
  /// existed).
  var weakeningRequests: [ModuleSlot: OpenWeakeningRequest]?
  /// LV-5 / PR-4: the Commit reasons typed in S6, part of the private on-device journal (never uploaded, PR-2; nil
  /// when there are none, and in snapshots written before it existed).
  var commitReasons: [CommitReasonRecord]?
}

/// S6: one typed Commit reason (LV-5). Private journal (PR-4): it stays in the local snapshot only and is never part
/// of an outbound payload or a backend call (brief D7, PR-2). No target token is kept with it, only the module.
nonisolated struct CommitReasonRecord: Codable, Sendable, Equatable {
  var slot: ModuleSlot
  var text: String
  var at: Date
  /// LV-6: the open was a 5-min extension after the allowance was used.
  var isExtension = false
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
/// `shieldHandoff` is never offered on iOS 26.5+ (O7-ShieldHandoff dropped); it stays so stored "already shown"
/// records still decode, and for Round 1 slice F (26.0–26.4) only.
nonisolated enum PrePromptTrigger: String, Codable, Sendable, Hashable, CaseIterable, Identifiable {
  case pairing, partner, allowance, shieldHandoff
  var id: Self { self }
}

/// What reading the stored state found. "Nothing stored" and "stored but not readable" must never be mixed up:
/// the first is a fresh install, the second must not be answered by saving an empty state over the file.
nonisolated enum LocalStateLoad: Sendable, Equatable {
  /// Nothing is stored (fresh install, or a damaged file of which a copy was set aside).
  case missing
  case loaded(DeviceSnapshot)
  /// A file exists but cannot be read right now (for example: complete file protection while the device is
  /// locked). The caller keeps its hands off the file and asks again later.
  case unreadable
  /// A file exists and was read, but it does not decode and no copy of it could be kept (neither moved nor
  /// copied aside). The caller may carry on with an empty state in memory, but must not save over the file: it
  /// asks again later, and saving starts once a copy exists.
  case damaged
}

protocol LocalStateStorage {
  func load() -> LocalStateLoad
  /// False when nothing was written.
  @discardableResult func save(_ snapshot: DeviceSnapshot) -> Bool
  /// "Delete account" (PR-4): removes the copies of undecodable state files that were set aside for recovery.
  func removeSetAsideCopies()
}

extension LocalStateStorage {
  func removeSetAsideCopies() {}
}

/// JSON file in Application Support, complete file protection (so it cannot be read while the device is locked:
/// `load()` then reports `.unreadable`, never `.missing`).
struct FileLocalStateStorage: LocalStateStorage {
  /// How many set-aside copies are kept; the oldest go first.
  static let setAsideLimit = 3

  var url: URL = URL.applicationSupportDirectory.appending(path: "ungoon-state.json")
  /// Moves the undecodable file aside. A seam for tests (a move that fails while the directory is writable).
  var moveItem: (URL, URL) throws -> Void = { try FileManager.default.moveItem(at: $0, to: $1) }

  func load() -> LocalStateLoad {
    let data: Data
    do {
      data = try Data(contentsOf: url)
    } catch {
      return Self.isMissingFile(error) ? .missing : .unreadable
    }
    if let snapshot = try? JSONDecoder().decode(DeviceSnapshot.self, from: data) {
      return .loaded(snapshot)
    }
    // Readable but not decodable (damaged, or written by an incompatible build): the bytes are kept next to
    // the state file for recovery instead of being overwritten by the next save. Without a copy the file is
    // left exactly as it is.
    return setAside(data) ? .missing : .damaged
  }

  @discardableResult
  func save(_ snapshot: DeviceSnapshot) -> Bool {
    guard let data = try? JSONEncoder().encode(snapshot) else { return false }
    do {
      try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try data.write(to: url, options: [.atomic, .completeFileProtection])
      return true
    } catch {
      return false
    }
  }

  /// Where an undecodable state file is moved to (`ungoon-state.unreadable-<n>.json`).
  func setAsideURL(_ index: Int) -> URL {
    url.deletingLastPathComponent().appending(path: "\(setAsidePrefix)\(index).json")
  }

  func removeSetAsideCopies() {
    for index in setAsideIndices() { try? FileManager.default.removeItem(at: setAsideURL(index)) }
  }

  private var setAsidePrefix: String {
    "\(url.deletingPathExtension().lastPathComponent).unreadable-"
  }

  /// The numbers of the set-aside copies that exist, oldest (lowest) first.
  private func setAsideIndices() -> [Int] {
    let names =
      (try? FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path))
      ?? []
    let prefix = setAsidePrefix
    return names.compactMap { name -> Int? in
      guard name.hasPrefix(prefix), name.hasSuffix(".json") else { return nil }
      return Int(name.dropFirst(prefix.count).dropLast(".json".count))
    }.sorted()
  }

  /// Keeps the undecodable bytes: moves the file aside, or, when the move fails, writes the bytes that were
  /// just read into the set-aside file. True only when a byte-for-byte copy exists; the original is never
  /// removed before that.
  private func setAside(_ data: Data) -> Bool {
    let files = FileManager.default
    let existing = setAsideIndices()
    // The same bytes were already copied on an earlier load (the original could not be removed then).
    if existing.contains(where: { (try? Data(contentsOf: setAsideURL($0))) == data }) {
      try? files.removeItem(at: url)
      return true
    }
    let target = setAsideURL((existing.last ?? 0) + 1)
    if (try? moveItem(url, target)) != nil {
      // Same protection as the state file: the copy holds why-notes, custom labels and selections.
      try? files.setAttributes(
        [.protectionKey: FileProtectionType.complete], ofItemAtPath: target.path)
    } else {
      guard (try? data.write(to: target, options: [.atomic, .completeFileProtection])) != nil,
        (try? Data(contentsOf: target)) == data
      else { return false }
      // A copy exists, so the original may go. If it cannot be removed, the next save replaces it.
      try? files.removeItem(at: url)
    }
    for index in setAsideIndices().dropLast(Self.setAsideLimit) {
      try? files.removeItem(at: setAsideURL(index))
    }
    return true
  }

  private static func isMissingFile(_ error: any Error) -> Bool {
    let cocoa = error as NSError
    if cocoa.domain == NSCocoaErrorDomain {
      return cocoa.code == NSFileReadNoSuchFileError || cocoa.code == NSFileNoSuchFileError
    }
    return cocoa.domain == NSPOSIXErrorDomain && cocoa.code == Int(ENOENT)
  }
}

final class InMemoryLocalStateStorage: LocalStateStorage {
  private(set) var snapshot: DeviceSnapshot?
  init(snapshot: DeviceSnapshot? = nil) { self.snapshot = snapshot }
  func load() -> LocalStateLoad { snapshot.map(LocalStateLoad.loaded) ?? .missing }
  @discardableResult
  func save(_ snapshot: DeviceSnapshot) -> Bool {
    self.snapshot = snapshot
    return true
  }
}
