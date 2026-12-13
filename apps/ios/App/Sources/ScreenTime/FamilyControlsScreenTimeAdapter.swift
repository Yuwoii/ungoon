// Real Screen Time adapter (ADR-0001, NFR-6). Compiled ONLY with UNGOON_FAMILY_CONTROLS (project.screentime.yml,
// PHASE 1: paid team + Family Controls capability). The default Simulator build never imports FamilyControls.
//
// Mapping (architecture §4.4):
// - one named ManagedSettingsStore per module slot ("ungoon.module.<slot raw value>", e.g. "ungoon.module.custom_1")
//   holding `shield.*` only, so clearing one module never touches another. It is written ONLY through `ShieldApplier`
//   (Extensions/Shared), which the Monitor extension's re-shield uses too (G11);
// - ONE shared store "ungoon.web" holding `webContent.blockedByFilter` (PF-13, R-9). Its plan is computed by
//   UngoonCore's `WebFilterPlanner` from the web filters of every module currently applied (persisted on the device
//   so a relaunch never loses another module's contribution): Porn on → `.auto(…)`, otherwise `.specific(…)`; 40
//   curated gambling + 10 custom domains share the 50-domain cap;
// - the opaque selection in `ShieldTargetSet.opaque` is a property-list-encoded FamilyActivitySelection (see
//   FamilyActivitySelectionCoding in Extensions/Shared/ShieldSharedState.swift); it never leaves the device (D7);
// - the shield extensions learn each module's level and selection from the App Group (`ShieldSharedState`), never
//   from the network.
// UNVERIFIED on a device (Mac/Phase 1 checks): ManagedSettingsStore read-back reflects enforcement (flows Q9),
// AuthorizationCenter actor isolation in the iOS 26 SDK, `.auto` web filter semantics with extra domains, the
// one-off re-shield monitor (G11, Step 1 check 4), lifting a single token that came back from the App Group, and the
// token-expiry observer and refresh (B1, see "Token expiry" below).
#if UNGOON_FAMILY_CONTROLS
  import DeviceActivity
  import FamilyControls
  import Foundation
  import ManagedSettings
  import UngoonCore
  import os

  actor FamilyControlsScreenTimeAdapter: ScreenTimeAdapter {
    init() {}

    // MARK: Authorisation (ON-2, TA-1)

    func authorizationStatus() async -> ScreenTimeAuthorization {
      await Self.currentStatus()
    }

    /// PF-06 (issue 10): `AuthorizationCenter`'s "initial value is always notDetermined", so the first read after a
    /// cold start can be wrong. Reads again for about 3 s (`AuthorizationSettle.standard`) while the answer is not
    /// approved. It only reads the status: no request, no prompt (TA-1). Device check: issue 10 criteria 3 and 4.
    func settledAuthorizationStatus() async -> ScreenTimeAuthorization {
      await AuthorizationSettle.standard.settled(read: { await Self.currentStatus() })
    }

    func requestAuthorization() async throws(ScreenTimeError) -> ScreenTimeAuthorization {
      do {
        try await Self.requestIndividual()
      } catch {
        // FL-01b: never branch on `.denied` alone. "Don't Allow" may throw and leave the status `.notDetermined`
        // (forum 747915, UNVERIFIED). Only real platform failures become an error (O2-Error); every other error
        // returns the status as it is now, and `AuthorizationStore` turns any non-`.approved` answer into O3-Denied
        // (the module is saved as "needs access"). Mac/device check: Step 2 on-device check 4.
        if let familyError = error as? FamilyControlsError {
          switch familyError {
          case .authorizationCanceled:
            throw .userCancelled
          case .restricted, .unavailable, .networkError, .invalidAccountType,
            .authenticationMethodUnavailable, .authorizationConflict:
            throw .notAuthorized
          // Every case of the iOS 27.2 SDK is named (checked 2026-12-05). `.unauthorized` (iOS 26.4) is documented
          // for the data-access APIs Ungoon never calls; like `.invalidArgument` it falls through to the status.
          case .invalidArgument, .unauthorized:
            break
          @unknown default:
            break
          }
        }
        return await Self.currentStatus()
      }
      return await Self.currentStatus()
    }

    @MainActor private static func currentStatus() -> ScreenTimeAuthorization {
      switch AuthorizationCenter.shared.authorizationStatus {
      // `.approvedWithDataAccess` (iOS 26.4, EU only, needs an entitlement Ungoon does not have) "grants everything
      // that `.approved` allows". Ungoon never asks for it and never reads `FamilyActivityData` (D7).
      case .approved, .approvedWithDataAccess: .approved
      case .denied: .denied
      case .notDetermined: .notDetermined
      @unknown default: .notDetermined
      }
    }

    @MainActor private static func requestIndividual() async throws {
      try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
    }

    // MARK: Shields (LV-7, TA-5, PF-07)

    func applyShield(_ request: ShieldRequest) async throws(ScreenTimeError) {
      guard await Self.currentStatus() == .approved else { throw .notAuthorized }
      if case .overLimit(let excess) = TokenLimit.status(for: request.targets.counts) {
        throw .tokenLimitExceeded(excess)
      }
      // PF-13: check the shared web cap across every module BEFORE writing anything.
      var filters = WebFilterLedger.load()
      filters[request.slot] = request.webFilter
      let plan = try Self.webPlan(filters)

      let selection = FamilyActivitySelectionCoding.decode(request.targets.opaque)
      ShieldApplier.apply(selection, to: request.slot)

      Self.write(plan)
      WebFilterLedger.save(filters)
      ShieldSharedState.write(
        slot: request.slot, level: request.level, selection: request.targets.opaque)
    }

    func clearShield(for slot: ModuleSlot) async throws(ScreenTimeError) {
      guard await Self.currentStatus() == .approved else { throw .notAuthorized }
      ManagedSettingsStore(named: ShieldApplier.storeName(slot)).clearAllSettings()
      ShieldSharedState.removeSession(for: slot)
      var filters = WebFilterLedger.load()
      filters.removeValue(forKey: slot)
      // Removing a module can only shrink the plan, so it always fits the cap.
      Self.write((try? Self.webPlan(filters)) ?? .off)
      WebFilterLedger.save(filters)
      ShieldSharedState.remove(slot: slot)
    }

    /// TA-5: read back what each named store holds. Counts only. A module's web filter counts as applied when it is
    /// in the ledger AND the shared web store holds a policy.
    func appliedShields() async -> [ModuleSlot: AppliedShield] {
      let webStoreOn =
        ManagedSettingsStore(named: Self.webStoreName).webContent.blockedByFilter != nil
      let filters = WebFilterLedger.load()
      var result: [ModuleSlot: AppliedShield] = [:]
      for slot in ModuleSlot.allCases {
        let store = ManagedSettingsStore(named: ShieldApplier.storeName(slot))
        let applications = store.shield.applications?.count ?? 0
        var categories = 0
        if case .specific(let tokens, _) = store.shield.applicationCategories {
          categories = tokens.count
        }
        let webDomains = store.shield.webDomains?.count ?? 0
        let filterOn = webStoreOn && (filters[slot]?.isActive ?? false)
        let counts = TargetCounts(
          applications: applications, categories: categories, webDomains: webDomains)
        if !counts.isEmpty || filterOn {
          result[slot] = AppliedShield(slot: slot, counts: counts, webFilterApplied: filterOn)
        }
      }
      return result
    }

    /// WB-2 / WB-3: an update with a new bundled gambling list (or an install that applied build 1's empty list)
    /// leaves `ungoon.web` on the old list, and the self-check cannot tell: the store still holds a policy. So on every
    /// foreground, when an applied module uses the list and the list version `write(_:)` last stored differs from the
    /// bundled one, the shared web store is re-written from the ledger. Per-slot stores are never touched here.
    func reconcileWebPlan() async {
      guard await Self.currentStatus() == .approved else { return }
      let filters = WebFilterLedger.load()
      // A bundle whose list cannot be read (nil version) never replaces a working one.
      guard let current = GamblingList.version, filters.values.contains(where: \.gamblingList),
        WebFilterLedger.appliedGamblingListVersion() != current
      else { return }
      // Shrinking or growing the list never changes the custom share, so this only fails if the ledger itself is
      // over the cap (defence in depth): then the store is left as it is.
      guard let plan = try? Self.webPlan(filters) else { return }
      Self.write(plan)
      Self.log.info("web plan re-written for gambling list version change")
    }

    // MARK: Opens (Improvement Round 1 Step 1, G11). Per-slot store only (`ShieldApplier`): the shared web store
    // is never touched here.

    /// LV-2 / LV-4 / LV-6: lifts the hand-off's target in the module's per-slot store (only that token; the whole
    /// store with no usable token, a category or a category-covered match, `ShieldLiftScope`), records
    /// `shield.session.<slot>`, then starts the one-off re-shield monitor `ungoon.reshield.<slot>` (G11). Monitor
    /// errors are logged, never thrown to the UI: the app's self-check ends the open on the next foreground anyway
    /// (PF-18 safety net).
    func openSession(_ request: SessionRequest) async throws(ScreenTimeError) {
      guard await Self.currentStatus() == .approved else { throw .notAuthorized }
      let scope = ShieldApplier.lift(ShieldTargetToken.decode(request.target), from: request.slot)
      ShieldSharedState.writeSession(request)
      Self.log.info(
        "open \(request.slot.rawValue, privacy: .public) scope \(String(describing: scope), privacy: .public)"
      )
      Self.startReshieldMonitor(request.reshieldSchedule)
    }

    /// G11: re-applies the slot's stored selection (if the module is still applied), clears its session key and
    /// stops its re-shield monitor. No-op without a session.
    func endSession(for slot: ModuleSlot) async {
      guard ShieldSharedState.session(for: slot) != nil else { return }
      ShieldApplier.reapplyStoredSelection(for: slot)
      ShieldSharedState.removeSession(for: slot)
      DeviceActivityCenter().stopMonitoring([DeviceActivityName(ReshieldSchedule.name(for: slot))])
    }

    func openSessions() async -> [ModuleSlot: SessionRequest] { ShieldSharedState.sessions() }

    // MARK: Token expiry (Backlog B1; PRD MO-7, FL-10 step 6a, R-3). App only: the Monitor extension never refreshes
    // (single writer, R-8).
    //
    // Delivery (iOS 27.2 SDK, ManagedSettings.swiftinterface, checked on the Mac 2026-12-05):
    // `ManagedSettingsStore.TokenExpiryMessage` (iOS 26.5) is a `NotificationCenter.AsyncMessage` with
    // `Subject = ManagedSettingsStore`, a `static var name` and the identifier `.tokensDidExpire`; it declares no
    // `makeMessage(_:)`, so Foundation's default (nil) applies. Measured with a stand-in message of the same shape
    // (macOS 27.2.1 Foundation): a typed `messages(of:for:)` observer only fires when the sender posts the message
    // itself; a `Notification.Name` observer fires for that AND for a plain `post(name:object:)`. How ManagedSettings
    // posts is not visible in the SDK, so this observes by name, the superset (`TokenExpiryNotification.name`).
    // The notification's contents are never read, so the event names no slot and the app refreshes every enabled
    // module.
    // Device check (B1, UNVERIFIED until then): that the observer fires at all, that `refresh(_:)` hands back
    // usable tokens that survive the property-list round trip of `FamilyActivitySelection`, and that refreshing
    // still-valid tokens takes the `.unchanged` branch (quiet days add no "daily check" entry). Fallback that does
    // not depend on this observer: `AppModel.refreshTokensDailyIfDue` runs the same refresh once a day on a
    // foreground.

    nonisolated func tokenExpiries() async -> AsyncStream<TokenExpiryEvent> {
      let (stream, continuation) = AsyncStream.makeStream(of: TokenExpiryEvent.self)
      let name = TokenExpiryNotification.name
      let task = Task {
        // Only the fact that a notification arrived is used: never its object or userInfo (D7).
        for await _ in NotificationCenter.default.notifications(named: name).map({ _ in () }) {
          Self.log.info("token expiry message")
          continuation.yield(TokenExpiryEvent())
        }
        continuation.finish()
      }
      continuation.onTermination = { _ in task.cancel() }
      return stream
    }

    /// MO-7: refreshes the slot's stored selection (App Group, `ShieldSharedState`) with the per-type
    /// `ManagedSettingsStore.refresh(_:)` overloads; when every token came back as it was it answers `.unchanged` and
    /// writes nothing. Otherwise it writes the refreshed selection back (the app is the only writer)
    /// and re-applies the slot through `ShieldApplier` (per-slot store only; `ungoon.web` is never touched). While an
    /// open lifts the slot it is not re-applied: `endSession` re-applies the saved (refreshed) selection. Logs carry
    /// the slot and the outcome only, never a token or the error text (D7).
    func refreshTokens(slot: ModuleSlot) async -> TokenRefreshResult {
      guard await Self.currentStatus() == .approved, let level = ShieldSharedState.level(for: slot)
      else { return .notApplied }
      let stored = ShieldSharedState.selection(for: slot)
      let before = FamilyActivitySelectionCoding.counts(stored)
      guard !before.isEmpty else { return .notApplied }
      var applications = Array(stored.applicationTokens)
      var categories = Array(stored.categoryTokens)
      var webDomains = Array(stored.webDomainTokens)
      do {
        if !applications.isEmpty { try ManagedSettingsStore.refresh(&applications) }
        if !categories.isEmpty { try ManagedSettingsStore.refresh(&categories) }
        if !webDomains.isEmpty { try ManagedSettingsStore.refresh(&webDomains) }
      } catch {
        Self.log.error("token refresh \(slot.rawValue, privacy: .public) failed")
        return .failed
      }
      // Decide "unchanged" on the token sets, never on encoded bytes: `PropertyListEncoder` writes a `Set` in its
      // iteration order, which Swift's per-process hash seeding randomises, so re-encoding the same tokens almost
      // never gives the stored bytes. Unchanged tokens are left as they are: no App Group write, no re-apply, and
      // the module record keeps its targets (no false "Needs re-picking" via a re-based weakening).
      if Set(applications) == stored.applicationTokens, Set(categories) == stored.categoryTokens,
        Set(webDomains) == stored.webDomainTokens
      {
        Self.log.info("token refresh \(slot.rawValue, privacy: .public) unchanged")
        return .unchanged
      }
      var refreshed = stored
      refreshed.applicationTokens = Set(applications)
      refreshed.categoryTokens = Set(categories)
      refreshed.webDomainTokens = Set(webDomains)
      let opaque = FamilyActivitySelectionCoding.encode(refreshed)
      let result = TokenRefreshResult.classify(
        before: before,
        after: ShieldTargetSet(
          opaque: opaque, counts: FamilyActivitySelectionCoding.counts(refreshed)))
      guard result.targets != nil else {
        Self.log.error("token refresh \(slot.rawValue, privacy: .public) returned nothing")
        return result
      }
      ShieldSharedState.write(slot: slot, level: level, selection: opaque)
      let lifted = ShieldSharedState.session(for: slot).map { !$0.isExpired(at: Date()) } ?? false
      if !lifted { ShieldApplier.apply(refreshed, to: slot) }
      Self.log.info(
        "token refresh \(slot.rawValue, privacy: .public) \(result.needsRepick ? "partial" : "ok", privacy: .public)"
      )
      return result
    }

    /// `stopMonitoring` first (a forum report says re-starting a live name breaks `intervalDidStart`, UNVERIFIED),
    /// then a non-repeating schedule from `until`, at least 15 min long (`ReshieldSchedule`; DeviceActivity rejects
    /// shorter intervals with `intervalTooShort`, 15 min UNVERIFIED). Date components are read in the device's current
    /// calendar and time zone (UNVERIFIED: whether DeviceActivity honours the `.second` component).
    private static func startReshieldMonitor(_ schedule: ReshieldSchedule) {
      let center = DeviceActivityCenter()
      let name = DeviceActivityName(schedule.name)
      center.stopMonitoring([name])
      let components = schedule.components(in: Calendar.current)
      do {
        try center.startMonitoring(
          name,
          during: DeviceActivitySchedule(
            intervalStart: components.start, intervalEnd: components.end, repeats: false))
      } catch {
        // Errors carry no token or app identity; the slot raw value is a module ID (D7-safe).
        log.error(
          "re-shield monitor \(schedule.slot.rawValue, privacy: .public) failed: \(String(describing: error), privacy: .public)"
        )
      }
    }

    // MARK: Shared web store (PF-13)

    private static func webPlan(_ filters: [ModuleSlot: WebFilterSetting]) throws(ScreenTimeError)
      -> WebFilterPlan
    {
      do {
        return try WebFilterPlanner.plan(
          filters: Array(filters.values), gamblingDomains: GamblingList.domains)
      } catch {
        throw .tooManyWebFilterDomains
      }
    }

    /// Writes `ungoon.web` and records which gambling list version the plan was computed with
    /// (`reconcileWebPlan`).
    private static func write(_ plan: WebFilterPlan) {
      defer { WebFilterLedger.saveAppliedGamblingListVersion(GamblingList.version) }
      let store = ManagedSettingsStore(named: webStoreName)
      switch plan {
      case .off:
        store.webContent.blockedByFilter = nil
      case .auto(let extra):
        // WB-1: Apple's adult filter plus the gambling/custom domains.
        store.webContent.blockedByFilter = .auto(Set(extra.map { WebDomain(domain: $0) }))
      case .specific(let domains):
        store.webContent.blockedByFilter = .specific(Set(domains.map { WebDomain(domain: $0) }))
      }
    }

    // Computed, not stored: `ManagedSettingsStore.Name` is not Sendable, so a shared static value is rejected.
    nonisolated static var webStoreName: ManagedSettingsStore.Name {
      ManagedSettingsStore.Name("ungoon.web")
    }

    // Computed, like `webStoreName`: a stored static `Logger` would need a Sendable check per SDK. Never logs a
    // token or a selection (D7).
    nonisolated static var log: Logger {
      Logger(subsystem: "ch.phish.ungoon", category: "screentime")
    }
  }

  /// Each applied module's web filter (domain strings, device-only, app sandbox: never the App Group, never uploaded,
  /// PR-2). Persisted so the shared web plan survives relaunches.
  nonisolated enum WebFilterLedger {
    private static let key = "ungoon.web.filters"

    static func load() -> [ModuleSlot: WebFilterSetting] {
      guard let data = UserDefaults.standard.data(forKey: key) else { return [:] }
      return (try? JSONDecoder().decode([ModuleSlot: WebFilterSetting].self, from: data)) ?? [:]
    }

    static func save(_ filters: [ModuleSlot: WebFilterSetting]) {
      guard let data = try? JSONEncoder().encode(filters) else { return }
      UserDefaults.standard.set(data, forKey: key)
    }

    /// WB-3: the bundled gambling list version `ungoon.web` was last written with. nil for installs that wrote it
    /// before this key existed (TestFlight 1: empty list), so they are re-written once.
    private static let listVersionKey = "ungoon.web.gamblingListVersion"

    static func appliedGamblingListVersion() -> Int? {
      UserDefaults.standard.object(forKey: listVersionKey) as? Int
    }

    static func saveAppliedGamblingListVersion(_ version: Int?) {
      if let version {
        UserDefaults.standard.set(version, forKey: listVersionKey)
      } else {
        UserDefaults.standard.removeObject(forKey: listVersionKey)
      }
    }
  }

  /// WB-2 curated gambling list (`App/Resources/gambling-domains.json`), in priority order (highest first;
  /// `WebFilterPlanner` keeps the top 40). Read and decoded lazily, once per process, on first use (a `static let`
  /// initialiser runs exactly once and is thread-safe). A missing, invalid or short file is a packaging bug: Debug
  /// stops at `assertionFailure`; Release logs it and blocks whatever valid domains there are (none if undecodable).
  nonisolated enum GamblingList {
    static let loaded: BundledGamblingList.Loaded = {
      let loaded = BundledGamblingList.load(data: BundledGamblingList.bundledData())
      if let problem = loaded.problem {
        // Log-safe: describes the bundled file only, never a user's site or token (D7).
        FamilyControlsScreenTimeAdapter.log.error(
          "gambling list: \(problem.logDescription, privacy: .public)")
        assertionFailure(problem.logDescription)
      }
      return loaded
    }()

    static var domains: [String] { loaded.domains }
    /// The list's version (nil when the file could not be decoded).
    static var version: Int? { loaded.summary?.version }
  }
#endif
