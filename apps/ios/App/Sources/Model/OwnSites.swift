import Foundation
import UngoonCore

/// One own site (WB-4) and the module it was added in.
nonisolated struct OwnSiteEntry: Codable, Sendable, Hashable {
  /// Normalised by `DomainValidator`.
  var domain: String
  var slot: ModuleSlot
}

/// The user's own sites in the order they were added, oldest first (plan 09 §6.4): up to
/// `SafariBlockerRules.ownSiteCap` (500) distinct sites across all modules. All of them go into the Safari list; the
/// first `SafariBlockerRules.screenTimeOwnSiteCap` (10) also stay in Screen Time, in `WebFilterSetting.customDomains`
/// of their module, exactly as before Step 7.
///
/// Device-only (D7, PR-2): kept in the app's own state file (`DeviceSnapshot.ownSites`) and never part of a payload.
/// It is stored as a plain array, so a snapshot without it (written before Step 7) is migrated by `adopt`.
nonisolated struct OwnSiteList: Codable, Sendable, Equatable {
  private(set) var entries: [OwnSiteEntry] = []

  init() {}

  /// Drops entries that are not a normalised domain and repeats of the same site in the same module.
  init(entries: [OwnSiteEntry]) {
    var seen = Set<OwnSiteEntry>()
    self.entries = entries.filter {
      DomainValidator.normalise($0.domain) == $0.domain && seen.insert($0).inserted
    }
  }

  init(from decoder: any Decoder) throws {
    self.init(entries: try decoder.singleValueContainer().decode([OwnSiteEntry].self))
  }

  func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(entries)
  }

  var isEmpty: Bool { entries.isEmpty }

  // MARK: Reading

  /// One module's own sites, oldest first.
  func sites(for slot: ModuleSlot) -> [String] {
    entries.filter { $0.slot == slot }.map(\.domain)
  }

  /// The own sites of the given modules, oldest first, each site once (the builder's `ownSites`).
  func domains(in slots: Set<ModuleSlot>) -> [String] {
    var seen = Set<String>()
    return entries.compactMap { entry in
      slots.contains(entry.slot) && seen.insert(entry.domain).inserted ? entry.domain : nil
    }
  }

  /// Every own site of every module (on or off), oldest first, each site once.
  var allDomains: [String] {
    var seen = Set<String>()
    return entries.compactMap { seen.insert($0.domain).inserted ? $0.domain : nil }
  }

  func contains(_ domain: String, in slot: ModuleSlot) -> Bool {
    entries.contains(OwnSiteEntry(domain: domain, slot: slot))
  }

  /// How many more distinct own sites fit (0 = full; the cap is shared by all modules).
  var sitesLeft: Int { SafariBlockerOwnSites.sitesLeft(allDomains) }

  // MARK: Editing

  /// Adds `domain` (already normalised) at the end. False when the module already lists it, the domain is not
  /// normalised, or the shared cap is reached by a new site.
  @discardableResult
  mutating func append(_ domain: String, to slot: ModuleSlot) -> Bool {
    let entry = OwnSiteEntry(domain: domain, slot: slot)
    guard DomainValidator.normalise(domain) == domain, !entries.contains(entry),
      sitesLeft > 0 || allDomains.contains(domain)
    else { return false }
    entries.append(entry)
    return true
  }

  mutating func remove(_ domain: String, from slot: ModuleSlot) {
    entries.removeAll { $0 == OwnSiteEntry(domain: domain, slot: slot) }
  }

  /// MO-5: a deleted module takes its own sites with it.
  mutating func removeAll(for slot: ModuleSlot) {
    entries.removeAll { $0.slot == slot }
  }

  /// Drops the entries of modules that no longer exist.
  mutating func keep(slots: Set<ModuleSlot>) {
    entries.removeAll { !slots.contains($0.slot) }
  }

  /// Migration and repair: every Screen Time site a module holds gets an entry (modules in slot order, sites in
  /// byte order: a `Set` has no order of its own, and all of them are Screen Time sites anyway). Sites that already
  /// have an entry keep their place.
  mutating func adopt(screenTime: [ModuleSlot: Set<String>]) {
    for slot in screenTime.keys.sorted() {
      for domain in (screenTime[slot] ?? []).sorted() where !contains(domain, in: slot) {
        entries.append(OwnSiteEntry(domain: domain, slot: slot))
      }
    }
  }

  /// A module was edited through the existing path (M9's add / remove, a matured or approved weakening): its
  /// Screen Time sites went from `old` to `new`. A site that left Screen Time this way was removed by the user (after
  /// its gate), so its entry goes; a new one gets an entry at the end.
  mutating func reconcile(slot: ModuleSlot, old: Set<String>, new: Set<String>) {
    for domain in old.subtracting(new) { remove(domain, from: slot) }
    adopt(screenTime: [slot: new])
  }

  // MARK: Screen Time share

  /// Which own sites each module keeps in Screen Time (`WebFilterSetting.customDomains`), given what the modules
  /// hold now. A site that is in Screen Time stays there (nothing is ever taken out here: that would be a silent
  /// weakening); free places up to the cap are filled with the oldest sites not yet in. While the list is only
  /// edited through `AppModel`, that is exactly "the first 10 in the order they were added"
  /// (`SafariBlockerOwnSites.screenTime`).
  func screenTimeShare(current: [ModuleSlot: Set<String>]) -> [ModuleSlot: Set<String>] {
    var chosen = current.values.reduce(into: Set<String>()) { $0.formUnion($1) }
    for entry in entries where chosen.count < SafariBlockerRules.screenTimeOwnSiteCap {
      guard current[entry.slot] != nil else { continue }
      chosen.insert(entry.domain)
    }
    var share = current
    for entry in entries where chosen.contains(entry.domain) && share[entry.slot] != nil {
      share[entry.slot]?.insert(entry.domain)
    }
    return share
  }
}
