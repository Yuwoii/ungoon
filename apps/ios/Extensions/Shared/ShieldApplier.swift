// Writes and lifts a module's block in its own per-slot ManagedSettingsStore (03 Tech Architecture §4.4; Improvement
// Round 1 shared conventions "Applying shields"). Compiled into the app AND the three extensions, ONLY by
// project.screentime.yml (flag UNGOON_FAMILY_CONTROLS). Used by the app's real adapter (apply, open, end, so also the
// launch self-check) and by the Monitor extension's re-shield (G11).
//
// Scope rule: only the per-slot store `ungoon.module.<slot>` and only `shield.*` (applications, web domains,
// categories). The shared web-content store is owned by the app's adapter alone and is never named or touched here
// (PF-13): re-shielding must leave `webContent.blockedByFilter` exactly as it was.
//
// UNVERIFIED until the Mac/device checks (Step 1): that a named store written from the Monitor extension enforces
// like one written by the app (WWDC22 110336: named stores are shared between the app and its extensions), and that
// reading `store.shield.*` back returns what was written (flows Q9).
#if UNGOON_FAMILY_CONTROLS
  import FamilyControls
  import Foundation
  import ManagedSettings
  import UngoonCore

  /// The opaque `target` of a hand-off / `SessionRequest`: one token, tagged with the handler that saw it. JSON in the
  /// App Group only (`shield.handoffs`, `shield.session.<slot>`); never in the snapshot, a payload or a log (D7).
  nonisolated enum ShieldTargetToken: Codable {
    case application(ApplicationToken)
    case webDomain(WebDomainToken)
    case category(ActivityCategoryToken)

    var kind: ShieldTargetKind {
      switch self {
      case .application: .application
      case .webDomain: .webDomain
      case .category: .category
      }
    }

    /// UNVERIFIED on a device: tokens round-trip through `Codable` (they are `Codable`, which is how
    /// `FamilyActivitySelection` is stored), and a decoded token still compares equal to the live one. Tokens can
    /// also expire on iOS 26.5+ (PF-07 / B1); a token that no longer decodes lifts the whole module.
    func encoded() -> Data? { try? JSONEncoder().encode(self) }

    static func decode(_ data: Data?) -> ShieldTargetToken? {
      guard let data, !data.isEmpty else { return nil }
      return try? JSONDecoder().decode(ShieldTargetToken.self, from: data)
    }
  }

  /// The only way `ShieldApplier` reaches ManagedSettings: one module's per-slot store, `shield.*` only. It has no
  /// `webContent` (or any other) member, so the apply / lift / re-shield path cannot touch the shared web filter
  /// (`webContent.blockedByFilter` in `ungoon.web`, PF-13) without a compile error. Keep it that way: never expose the
  /// wrapped store, and never add a non-shield setting here.
  nonisolated struct ShieldOnlyStore {
    private let store: ManagedSettingsStore

    init(_ slot: ModuleSlot) {
      store = ManagedSettingsStore(named: ShieldApplier.storeName(slot))
    }

    var applications: Set<ApplicationToken>? {
      get { store.shield.applications }
      nonmutating set { store.shield.applications = newValue }
    }

    var applicationCategories: ShieldSettings.ActivityCategoryPolicy<Application>? {
      get { store.shield.applicationCategories }
      nonmutating set { store.shield.applicationCategories = newValue }
    }

    var webDomains: Set<WebDomainToken>? {
      get { store.shield.webDomains }
      nonmutating set { store.shield.webDomains = newValue }
    }

    var webDomainCategories: ShieldSettings.ActivityCategoryPolicy<WebDomain>? {
      get { store.shield.webDomainCategories }
      nonmutating set { store.shield.webDomainCategories = newValue }
    }
  }

  nonisolated enum ShieldApplier {
    /// `ungoon.module.<slot raw value>`, one store per module so clearing one never touches another.
    static func storeName(_ slot: ModuleSlot) -> ManagedSettingsStore.Name {
      ManagedSettingsStore.Name("ungoon.module.\(slot.rawValue)")
    }

    /// Writes a module's whole `shield.*` from its selection (LV-7, TA-5). An empty set is written as nil.
    static func apply(_ selection: FamilyActivitySelection, to slot: ModuleSlot) {
      let store = ShieldOnlyStore(slot)
      store.applications =
        selection.applicationTokens.isEmpty ? nil : selection.applicationTokens
      store.applicationCategories =
        selection.categoryTokens.isEmpty ? nil : .specific(selection.categoryTokens)
      store.webDomains = selection.webDomainTokens.isEmpty ? nil : selection.webDomainTokens
      store.webDomainCategories =
        selection.categoryTokens.isEmpty ? nil : .specific(selection.categoryTokens)
    }

    /// G11 re-shield: re-applies the selection the app last wrote to the App Group (`ShieldSharedState`), if the
    /// module is still applied. Returns false (and writes nothing) for a module that was switched off meanwhile.
    @discardableResult
    static func reapplyStoredSelection(for slot: ModuleSlot) -> Bool {
      guard ShieldSharedState.level(for: slot) != nil else { return false }
      apply(ShieldSharedState.selection(for: slot), to: slot)
      return true
    }

    /// Clears every `shield.*` setting of the slot's store (the open of a whole module).
    static func liftAll(_ slot: ModuleSlot) {
      let store = ShieldOnlyStore(slot)
      store.applications = nil
      store.applicationCategories = nil
      store.webDomains = nil
      store.webDomainCategories = nil
    }

    /// LV-2 / LV-4 / LV-6: lifts one target, or the whole module when the rule says so (`ShieldLiftScope.decide`:
    /// no or unreadable target, a category, a token matched only through a category, or a module that also shields
    /// categories). Returns what was lifted.
    @discardableResult
    static func lift(_ target: ShieldTargetToken?, from slot: ModuleSlot) -> ShieldLiftScope {
      let selection = ShieldSharedState.selection(for: slot)
      let inSelection: Bool
      switch target {
      case .application(let token)?: inSelection = selection.applicationTokens.contains(token)
      case .webDomain(let token)?: inSelection = selection.webDomainTokens.contains(token)
      case .category(let token)?: inSelection = selection.categoryTokens.contains(token)
      case nil: inSelection = false
      }
      let scope = ShieldLiftScope.decide(
        target: target?.kind, targetInSelection: inSelection,
        moduleHasCategories: !selection.categoryTokens.isEmpty)
      let store = ShieldOnlyStore(slot)
      switch (scope, target) {
      case (.application, .application(let token)?):
        var applications = store.applications ?? []
        applications.remove(token)
        store.applications = applications.isEmpty ? nil : applications
      case (.webDomain, .webDomain(let token)?):
        var webDomains = store.webDomains ?? []
        webDomains.remove(token)
        store.webDomains = webDomains.isEmpty ? nil : webDomains
      default:
        liftAll(slot)
        return .wholeModule
      }
      return scope
    }
  }
#endif
