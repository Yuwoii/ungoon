import Foundation

// Backlog B1 (PRD MO-7, 05 User Flows FL-10 step 6a, 03 Tech Architecture R-3): Screen Time tokens can expire on
// iOS 26.5+. The app (the only writer of a module's selection, R-8) hears `ManagedSettingsStore.TokenExpiryMessage`
// while it runs, asks the adapter to refresh each module's stored tokens, saves what comes back and re-applies the
// slot; a refresh that fails marks the module "Needs re-picking" (M1-NeedsRepick). The Monitor extension never
// refreshes. Nothing here carries a token in a form that could reach a log or the backend (D7): events have no token
// at all, results carry the opaque `ShieldTargetSet` the module record already holds on the device.

/// One token-expiry message as the app sees it. Carries no token and no app or site identity (D7).
///
/// `slot` is nil when the platform does not say which module's tokens expired. What Apple's message carries is
/// undocumented (**UNVERIFIED**, FL-10 6a), so the real adapter always sends nil and the app refreshes every enabled
/// module. The fake can name a slot.
public struct TokenExpiryEvent: Sendable, Hashable {
  public var slot: ModuleSlot?

  public init(slot: ModuleSlot? = nil) {
    self.slot = slot
  }
}

/// What `ScreenTimeAdapter.refreshTokens(slot:)` did with one module's stored tokens.
public enum TokenRefreshResult: Sendable, Hashable {
  /// Every stored token came back. The adapter saved the refreshed selection (App Group) and re-applied the slot's
  /// per-slot store through `ShieldApplier` (unless an open lifts it right now: `endSession` re-applies the saved
  /// selection then). The app stores `targets` in the module record.
  case refreshed(ShieldTargetSet)
  /// Every stored token came back exactly as it was (the usual answer for tokens that have not expired, e.g. the
  /// daily fallback). Nothing was written or re-applied and the module record keeps its targets: re-encoding the
  /// same tokens would give different bytes (the selection's token sets encode in a per-process order), which
  /// would look like a change and re-base open weakenings for nothing (review fix, Step 4).
  case unchanged
  /// Fewer tokens came back than were stored. What came back was saved and re-applied like `.refreshed`; the rest is
  /// lost, so the module also needs re-picking (MO-7).
  case partial(ShieldTargetSet)
  /// `refresh` threw or returned no token. Nothing was written: the module needs re-picking (MO-7).
  case failed
  /// Nothing to refresh: the slot holds no stored selection (module off, cleared, outside its schedule, no Screen
  /// Time access) or only a web filter (string domains do not expire).
  case notApplied

  /// Classifies the outcome of a refresh that did not throw.
  public static func classify(before: TargetCounts, after: ShieldTargetSet) -> TokenRefreshResult {
    if after.counts.isEmpty { return .failed }
    return after.counts.isAtLeast(before) ? .refreshed(after) : .partial(after)
  }

  /// MO-7: the module shows "Needs re-picking".
  public var needsRepick: Bool {
    switch self {
    case .partial, .failed: true
    case .refreshed, .unchanged, .notApplied: false
    }
  }

  /// The refreshed selection the app saves in the module record, if any.
  public var targets: ShieldTargetSet? {
    switch self {
    case .refreshed(let targets), .partial(let targets): targets
    case .unchanged, .failed, .notApplied: nil
    }
  }
}

/// B1 / MO-7: an open weakening (LV-11 pending change or "Ask partner" request) carries a full copy of the module,
/// computed against the selection that has just been refreshed. Without a rebase it would no longer match the live
/// module and be dropped silently, or (were it applied) write the expired tokens back.
public enum TokenRefreshRebase {
  /// The rebased proposal. `proposalHasOwnSelection` is true when the proposal changed the selection itself: its
  /// tokens are as old as the expired ones and cannot be refreshed here, so the module must show "Needs re-picking"
  /// once the proposal applies.
  public struct Outcome: Sendable, Hashable {
    public var proposed: Module
    public var proposalHasOwnSelection: Bool
  }

  /// `before` = the module's targets the refresh started from; `refreshed` = what came back.
  public static func rebase(proposed: Module, before: ShieldTargetSet, refreshed: ShieldTargetSet)
    -> Outcome
  {
    guard proposed.targets == before else {
      return Outcome(proposed: proposed, proposalHasOwnSelection: true)
    }
    var rebased = proposed
    rebased.targets = refreshed
    return Outcome(proposed: rebased, proposalHasOwnSelection: false)
  }
}

/// TestFlight Debug row "Token expiries" (B1 device check): one entry per expiry message, counts and dates only,
/// never a token, a module name or an app or site (D7). Device-only; never part of an outbound payload.
public struct TokenExpiryLog: Sendable, Codable, Hashable {
  public struct Entry: Sendable, Codable, Hashable {
    public var at: Date
    /// Modules whose tokens all came back.
    public var refreshed: Int
    /// Modules that now need re-picking (`.partial` or `.failed`).
    public var needsRepick: Int
    /// True when the once-a-day fallback refresh found something, not an expiry message (nil = a message; also in
    /// entries written before the fallback existed).
    public var dailyCheck: Bool?

    public init(at: Date, refreshed: Int, needsRepick: Int, dailyCheck: Bool = false) {
      self.at = at
      self.refreshed = refreshed
      self.needsRepick = needsRepick
      self.dailyCheck = dailyCheck ? true : nil
    }
  }

  /// Only the newest entries are kept.
  public static let maxEntries = 50

  /// Oldest first.
  public private(set) var entries: [Entry]
  /// Every message ever recorded (also those dropped from `entries`).
  public private(set) var total: Int

  public init(entries: [Entry] = [], total: Int? = nil) {
    self.entries = Array(entries.suffix(Self.maxEntries))
    self.total = max(total ?? entries.count, entries.count)
  }

  public mutating func record(_ entry: Entry) {
    entries.append(entry)
    if entries.count > Self.maxEntries { entries.removeFirst(entries.count - Self.maxEntries) }
    total += 1
  }

  public var isEmpty: Bool { total == 0 }
  public var last: Entry? { entries.last }
}
