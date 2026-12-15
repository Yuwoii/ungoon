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
  /// `AppModel.everApprovedScreenTime` (ON-3, FL-01b): Screen Time access was `.approved` at least once. Stored
  /// under its original key, so every snapshot written so far keeps its value.
  var everApproved = false
  /// FL-01: how the first run ended (nil in snapshots written before Round 1 Step 2, read as `.unknown`).
  var firstRunIntent: FirstRunIntent?
  var whyNote = ""
  var moduleWhy: [ModuleSlot: String] = [:]
  var timeReference = TimeReference()
  /// TA-2: opaque per-install UUID sent in heartbeats (nil in snapshots written before it existed).
  var deviceID: UUID?
  var urgeRecords: [UrgeRecord] = []
  var unlockHistory: [UnlockRequestRecord] = []
  /// O7 triggers already offered, stored by raw value (`PrePromptTrigger.shownKey`). Plain strings so a value this
  /// build no longer knows (build 1's `shieldHandoff`, retired 2026-12-05) never makes the snapshot unreadable; such
  /// values are dropped when read.
  var shownPrePrompts: Set<String> = []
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
  /// Issue 11 §3: the reason being typed in S6 while the wait runs, by module, kept as long as the wait is
  /// (`ModuleRuntime.keepsCommitReasonDraft`). On this device only, never sent (PR-2). nil when there is none, and in
  /// snapshots written before it existed.
  var commitReasonDrafts: [ModuleSlot: CommitReasonDraft]?
  /// SO-3 / PR-4 (Round 1 Step 6): the why photos and videos, as **references only** (`WhyMediaRef`: id, kind, scope,
  /// date, duration, caption). The bytes stay in `WhyMediaStore` (`Application Support/WhyMedia/`) and never go into
  /// this snapshot: every save rewrites the whole file, and set-aside copies would multiply them. Private journal,
  /// never sent (PR-2). nil when there are none, and in snapshots written before it existed.
  var whyMedia: [WhyMediaRef]?
  /// TA-2: the latest self-check's counts (two numbers, no target), so a heartbeat from a cold background launch
  /// reports them instead of 0 / 0 (nil before the first self-check, and in snapshots written before it existed).
  var lastShieldCounts: StoredShieldCounts?
  /// FL-01b: the modules saved off by "Don't Allow" (M1-NeedsAccess) that still wait for their targets. Only these
  /// are offered by O3-Resume and "Allow…"; a module that is merely off with nothing picked (build 1's lock-period
  /// Lockdown, or one switched off before picking) is not. nil when none, and in snapshots written before it existed.
  var awaitingAccessSlots: Set<ModuleSlot>?
  /// SO-2 / X3-Ask: when the urge guide ended with its outcome still unanswered (`AppModel.urgeOutcomePendingSince`),
  /// so a kill on X3-Ask does not lose the session. nil when nothing is pending, and in snapshots written before it
  /// existed. A time only (PR-4, never sent).
  var urgeOutcomePendingSince: Date?
  /// MO-7 / B1: modules whose expired tokens could not be refreshed ("Needs re-picking" until re-picked or refreshed).
  /// nil when none, and in snapshots written before it existed.
  var tokenRepickSlots: Set<ModuleSlot>?
  /// B1 TestFlight Debug row "Token expiries": counts and dates only, never a token (D7). nil before the first
  /// expiry message, and in snapshots written before it existed.
  var tokenExpiryLog: TokenExpiryLog?
  /// MO-7 / B1: modules whose open weakening carries its own selection picked before a token refresh
  /// (`AppModel.tokenRepickProposalSlots`). nil when none, and in snapshots written before it existed.
  var tokenRepickProposalSlots: Set<ModuleSlot>?
  /// B1 fallback: when the once-a-day token refresh last ran. A date only. nil before the first run, and in snapshots
  /// written before it existed.
  var lastDailyTokenRefresh: Date?
  /// Step 7 (plan 09 §6.4): every own site in the order it was added, with its module (`OwnSiteList`, up to 500).
  /// The first 10 are also in their module's `webFilter.customDomains` (Screen Time). Device-only, never sent
  /// (D7, PR-2). nil when there are none, and in snapshots written before it existed: the app then builds it from
  /// the modules' own sites, so nobody loses a site.
  var ownSites: OwnSiteList?
  /// S8 / S9 (UR-1 … UR-5, build 6): the latest own unlock request per module, with the grant once applied here
  /// (`AppModel.unlockRequests`). Slot, minutes, preset reason, status and times only, all of which the backend
  /// already has (PR-1). nil when there are none, and in snapshots written before it existed.
  var unlockRequests: [ModuleSlot: OutgoingUnlockRequest]?
  /// Squads (SQ-6, SQ-7, D5): my own weekly answer with its week and the shown-once flags. Device-only, never sent.
  /// nil when there is nothing to keep (no squad), and in snapshots written before it existed.
  var squad: SquadLocalState?
  /// R2-5 (ST-1, ST-6): per module, the streak arithmetic of the closed days that left `streakDays` because they are
  /// older than the 90-day history (`StreakHistoryBuilder.trim`), so a streak longer than 90 days is not cut. Two
  /// counts per module, never sent as such. nil when none, and in snapshots written before it existed.
  var streakBaselines: [ModuleSlot: StreakSummary]?
  /// PA-8: my answer whether my partner may see module kinds, the kinds it covers and the view last stored on the
  /// server. On this phone only. nil when never asked, and in snapshots written before it existed: both mean "no
  /// kinds" (`PartnerKindConsent` fails closed).
  var partnerConsent: PartnerKindConsent?
  /// PA-8: weakening alerts waiting until the server hides a kind I did not agree to show
  /// (`AppModel.heldTamperEvents`). The payloads the partner service sends anyway (D7). nil when there are none, and
  /// in snapshots written before it existed.
  var heldTamperEvents: [TamperEventPayload]?
}

/// The two TA-5 counts a heartbeat carries (`shields_expected_count`, `shields_applied_count`).
nonisolated struct StoredShieldCounts: Codable, Sendable, Equatable {
  var expected: Int
  var applied: Int

  init(expected: Int, applied: Int) {
    self.expected = expected
    self.applied = applied
  }

  init(_ report: SelfCheckReport) {
    self.init(expected: report.expectedShieldCount, applied: report.appliedShieldCount)
  }

  /// A report with only the counts (no discrepancies: those are not kept).
  var report: SelfCheckReport {
    SelfCheckReport(discrepancies: [], expectedShieldCount: expected, appliedShieldCount: applied)
  }
}

/// TA-3b: the little a heartbeat needs, kept in its own file next to the snapshot with a weaker protection class
/// (readable after the first unlock since boot), so a background check-in on a locked phone can still send a
/// heartbeat with the right device ID. Nothing private (D7): no module names, custom labels, targets or tokens, no
/// why text or journal. The per-install device ID is the one the heartbeat sends anyway.
nonisolated struct HeartbeatContext: Codable, Sendable, Equatable {
  var deviceID: UUID
  /// Whether the user had a partner of their own the last time this was known.
  var hasPartner: Bool
  /// Enabled modules per level (the heartbeat's three counts).
  var enabled: LevelCounts
  /// The latest self-check's two counts (nil before the first self-check).
  var shieldCounts: StoredShieldCounts?
  /// PA-8: true while the server may still show my partner more than I want (an answer that is not saved yet). The
  /// state of the Safari list is left out then. Says nothing about which kinds. nil = saved.
  var isPartnerViewUnsaved: Bool?

  var hasEnabledModule: Bool { enabled.nudge + enabled.commit + enabled.lockdown > 0 }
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

/// S6 (issue 11 §3): the reason typed so far for the Commit open of `step`, not submitted yet. Same privacy rule as
/// `CommitReasonRecord`: local snapshot only, never in a payload, a backend call or the App Group (D7, PR-2).
nonisolated struct CommitReasonDraft: Codable, Sendable, Equatable {
  var text: String
  /// `DayUsage.commitOpens` when it was typed: the cooldown step the draft belongs to.
  var step: Int
}

/// FL-01 (Round 1 Step 2): how the first run ended. Stays on the device; nothing is uploaded.
/// `unknown` = an install from before the field existed (or a value this build does not know).
nonisolated enum FirstRunIntent: String, Codable, Sendable, Hashable, CaseIterable {
  case cutBack, support, skipped, unknown

  /// A value written by a newer build decodes as `.unknown` instead of making the whole snapshot unreadable.
  init(from decoder: any Decoder) throws {
    let raw = try decoder.singleValueContainer().decode(String.self)
    self = FirstRunIntent(rawValue: raw) ?? .unknown
  }
}

/// T4 settings, plus two kept-for-later fields.
nonisolated struct UserSettings: Codable, Sendable, Equatable {
  /// Legacy (T3, retired 2026-12-05): the check-in threshold is fixed at 36 h (TA-3) and the client never sends
  /// it. Snapshots written before then may carry 24 / 48 / 72; they still decode and the value is ignored (always
  /// 36 after decoding). It is still written so an older build can read a newer snapshot.
  let heartbeatThresholdHours = RuleConstants.heartbeatThresholdHours
  /// Kept for a later "overall state only" privacy option (brief D6: not offered in v1).
  var overallStateOnly = false
  var discreetNotifications = true

  private enum CodingKeys: String, CodingKey {
    case heartbeatThresholdHours, overallStateOnly, discreetNotifications
  }

  init() {}

  /// The stored threshold is read (a wrong type still fails like any other damaged field) and then dropped.
  init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    _ = try container.decodeIfPresent(Int.self, forKey: .heartbeatThresholdHours)
    overallStateOnly = try container.decode(Bool.self, forKey: .overallStateOnly)
    discreetNotifications = try container.decode(Bool.self, forKey: .discreetNotifications)
  }
}

/// X3: one urge check-out (SO-2). Part of the private on-device journal (PR-4): the outcome and feeling never leave
/// the phone (PR-2, D7); only a session count may be shared (ST-3).
///
/// Snapshots written before Round 1 Step 3 carry the old 1–5 `rating`. It is still **read** (a wrong type fails like
/// any other damaged field), then dropped and never written again: such records count as sessions only.
nonisolated struct UrgeRecord: Codable, Sendable, Equatable {
  var endedAt: Date
  /// nil = X3 was skipped, or a record from before the yes / no outcome.
  var outcome: UrgeOutcome?
  /// X3's optional "The urge now".
  var feeling: UrgeFeeling?

  init(endedAt: Date, outcome: UrgeOutcome? = nil, feeling: UrgeFeeling? = nil) {
    self.endedAt = endedAt
    self.outcome = outcome
    self.feeling = feeling
  }

  private enum CodingKeys: String, CodingKey {
    case endedAt, outcome, feeling
    /// Legacy (build 1): decoded only.
    case rating
  }

  init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    endedAt = try container.decode(Date.self, forKey: .endedAt)
    outcome = try container.decodeIfPresent(UrgeOutcome.self, forKey: .outcome)
    feeling = try container.decodeIfPresent(UrgeFeeling.self, forKey: .feeling)
    _ = try container.decodeIfPresent(Int.self, forKey: .rating)
  }

  func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(endedAt, forKey: .endedAt)
    try container.encodeIfPresent(outcome, forKey: .outcome)
    try container.encodeIfPresent(feeling, forKey: .feeling)
  }

  /// The month summary's view of this record ("You got through N of M urges this month").
  var summaryEntry: UrgeMonthSummary.Entry { .init(endedAt: endedAt, outcome: outcome) }
}

/// M1-Repaired / T5-Repaired: which modules a self-check repaired, and when.
nonisolated struct RepairNotice: Codable, Sendable, Equatable {
  var slots: [ModuleSlot]
  var at: Date
}

/// O7 variants: each pre-prompt is shown at most once (ON-7).
/// `O7-ShieldHandoff` is deleted (minimum iOS 26.5, Round 1 Step 1); a stored "shieldHandoff" from build 1 is dropped
/// on read (see `DeviceSnapshot.shownPrePrompts`).
nonisolated enum PrePromptTrigger: String, Codable, Sendable, Hashable, CaseIterable, Identifiable {
  case pairing, partner, allowance
  /// O7-Partner on the supporter path (FL-09b step 5): same screen and once-only record as `partner`, named after
  /// the friend the supporter just paired with.
  case supporter
  /// O7-Squad (✅ owner 2026-12-15): after a squad was created or joined. Its own once-only record, so a swiped-away
  /// partner pre-prompt does not stop it.
  case squad
  var id: Self { self }

  /// The "already offered" record: the supporter path shares O7-Partner's, so it is never asked twice and an older
  /// build never reads an unknown value.
  var shownKey: PrePromptTrigger { self == .supporter ? .partner : self }

  var variantID: String {
    switch self {
    case .pairing: "O7-Pairing"
    case .partner, .supporter: "O7-Partner"
    case .allowance: "O7-Allowance"
    case .squad: "O7-Squad"
    }
  }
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
  /// TA-3b: the heartbeat context (see `HeartbeatContext`); nil when none is stored or it cannot be read.
  func loadHeartbeatContext() -> HeartbeatContext?
  /// False when nothing was written.
  @discardableResult func saveHeartbeatContext(_ context: HeartbeatContext) -> Bool
}

extension LocalStateStorage {
  func removeSetAsideCopies() {}
  func loadHeartbeatContext() -> HeartbeatContext? { nil }
  @discardableResult func saveHeartbeatContext(_ context: HeartbeatContext) -> Bool { false }
}

/// JSON file in Application Support, complete file protection (so it cannot be read while the device is locked:
/// `load()` then reports `.unreadable`, never `.missing`).
struct FileLocalStateStorage: LocalStateStorage {
  /// How many set-aside copies are kept; the oldest go first.
  static let setAsideLimit = 3

  var url: URL = URL.applicationSupportDirectory.appending(path: "ungoon-state.json")
  /// Moves the undecodable file aside. A seam for tests (a move that fails while the directory is writable).
  var moveItem: (URL, URL) throws -> Void = { try FileManager.default.moveItem(at: $0, to: $1) }

  /// TA-3b: the heartbeat context file (`<state name>-heartbeat.json`, same directory). Protected until the first
  /// unlock after boot only, so a background run can read it while the phone is locked; it holds nothing private.
  var heartbeatContextURL: URL {
    url.deletingLastPathComponent().appending(
      path: "\(url.deletingPathExtension().lastPathComponent)-heartbeat.json")
  }

  func loadHeartbeatContext() -> HeartbeatContext? {
    guard let data = try? Data(contentsOf: heartbeatContextURL) else { return nil }
    return try? JSONDecoder().decode(HeartbeatContext.self, from: data)
  }

  @discardableResult
  func saveHeartbeatContext(_ context: HeartbeatContext) -> Bool {
    guard let data = try? JSONEncoder().encode(context) else { return false }
    do {
      try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try data.write(
        to: heartbeatContextURL,
        options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
      return true
    } catch {
      return false
    }
  }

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
  private(set) var heartbeatContext: HeartbeatContext?
  init(snapshot: DeviceSnapshot? = nil) { self.snapshot = snapshot }
  func loadHeartbeatContext() -> HeartbeatContext? { heartbeatContext }
  @discardableResult
  func saveHeartbeatContext(_ context: HeartbeatContext) -> Bool {
    heartbeatContext = context
    return true
  }
  func load() -> LocalStateLoad { snapshot.map(LocalStateLoad.loaded) ?? .missing }
  @discardableResult
  func save(_ snapshot: DeviceSnapshot) -> Bool {
    self.snapshot = snapshot
    return true
  }
}
