import Foundation
import Observation
import UngoonCore

/// What a picker hands back: the opaque on-device selection, its counts, and how many previously picked items were
/// removed (MO-2; the gate treats an unknown removal as a weakening). Never leaves the device (D7).
nonisolated struct PickerSelection: Sendable, Hashable {
  var opaque: Data
  var counts: TargetCounts
  var removed: Int?

  init(opaque: Data = Data(), counts: TargetCounts = .zero, removed: Int? = 0) {
    self.opaque = opaque
    self.counts = counts
    self.removed = removed
  }

  init(targets: ShieldTargetSet) {
    self.init(opaque: targets.opaque, counts: targets.counts, removed: 0)
  }
}

/// M3 Target picker: wraps SYS-Picker (or the Phase 0 fake) and enforces the token cap (MO-3).
@Observable
final class TargetPickerStore {
  enum Variant: String {
    case picking = "M3-Picking"
    case nearCap = "M3-NearCap"
    case overCap = "M3-OverCap"
  }

  let moduleName: String
  /// The module's kind: Porn and Gambling get the picker header line (M3-Picking, Porn variant). nil = no header.
  let kind: ModuleKind?
  /// The module's web filter (M9). The header says websites are already blocked only while the matching filter is
  /// on: Apple's adult filter for Porn, {{APP}}'s list for Gambling (WB-1 honesty rule). Neither claims full coverage:
  /// Apple's filter blocks "most" adult sites, the 40-site list "the main" gambling sites (review fix).
  let webFilter: WebFilterSetting
  let original: ShieldTargetSet
  var selection: PickerSelection

  init(
    moduleName: String, kind: ModuleKind? = nil, webFilter: WebFilterSetting = .off,
    targets: ShieldTargetSet
  ) {
    self.moduleName = moduleName
    self.kind = kind
    self.webFilter = webFilter
    original = targets
    selection = PickerSelection(targets: targets)
  }

  /// M3-Picking, Porn variant (05 User Flows M3, 06 Wireframes; Step 4): the line Apple's picker shows as its own
  /// `headerText`, telling the user that websites are already handled and that the picker's Websites list (which
  /// {{APP}} cannot hide) can be ignored. Never promises a {{APP}} block screen for websites (S4-Filter). nil for
  /// every other kind. With the module's filter switched off (M9 → M7) the first sentence would be untrue, so only
  /// the Websites-list sentence is shown.
  var pickerHeader: String? {
    let first: String?
    switch kind {
    case .porn?:
      first =
        webFilter.adultFilter
        ? String(localized: "Pick apps here. Apple's filter already blocks most adult sites.")
        : nil
    case .gambling?:
      first =
        webFilter.gamblingList
        ? String(
          localized:
            "Pick apps here. \(AppBrand.name)'s list already blocks the main Swiss and foreign gambling sites; add others in Web blocking."
        )
        : nil
    case .social?, .gaming?, .custom?, nil:
      return nil
    }
    let second = String(
      localized:
        "The Websites list comes from this phone, not from \(AppBrand.name). You can ignore it.")
    guard let first else { return second }
    return "\(first) \(second)"
  }

  var limitStatus: TokenLimitStatus { TokenLimit.status(for: selection.counts) }

  var variant: Variant {
    switch limitStatus {
    case .ok: .picking
    case .nearLimit: .nearCap
    case .overLimit: .overCap
    }
  }

  var canSave: Bool { variant != .overCap }

  /// ⚙ Q11: removing targets is a weakening, so Done becomes "Continue" (routes to M7).
  var removesTargets: Bool {
    guard selection.opaque != original.opaque else { return false }
    return (selection.removed ?? 1) > 0 || !selection.counts.isAtLeast(original.counts)
  }

  /// "6 apps · 1 category · 1 site".
  var countLine: String {
    TargetText.counts(selection.counts)
  }

  /// The cap is per type (brief F2, MO-3, PF-07): apps, categories and sites each have their own 50.
  var largestTypeCount: Int {
    max(selection.counts.applications, selection.counts.categories, selection.counts.webDomains)
  }

  /// The type with the most picks (apps first on a tie): the one the footer counts against the cap.
  var fullestType: TokenType {
    let counts = selection.counts
    if counts.applications >= counts.categories, counts.applications >= counts.webDomains {
      return .applications
    }
    return counts.categories >= counts.webDomains ? .categories : .webDomains
  }

  /// "6 of 50 apps": the fullest type against exactly 50, never the sum of all picks (MO-3).
  var capLine: String {
    let count = String(largestTypeCount)
    let cap = String(TokenLimit.perType)
    switch fullestType {
    case .applications: return String(localized: "\(count) of \(cap) apps")
    case .categories: return String(localized: "\(count) of \(cap) categories")
    case .webDomains: return String(localized: "\(count) of \(cap) sites")
    }
  }

  /// M3-Picking: "Most of one kind: 6 of 50 apps".
  var mostOfOneKindLine: String { String(localized: "Most of one kind: \(capLine)") }

  /// M3-NearCap: "43 of 50 apps. iOS stops shielding past the limit."
  var nearCapTitle: String {
    String(localized: "\(capLine). iOS stops shielding past the limit.")
  }

  var overCapExcess: Int {
    if case .overLimit(let excess) = limitStatus { return excess.values.reduce(0, +) }
    return 0
  }

  /// M3-OverCap: "54 apps. Remove 4 to save." Names every type that is over the cap.
  var overCapTitle: String {
    guard case .overLimit(let excess) = limitStatus else { return "" }
    var over = TargetCounts.zero
    if excess[.applications] != nil { over.applications = selection.counts.applications }
    if excess[.categories] != nil { over.categories = selection.counts.categories }
    if excess[.webDomains] != nil { over.webDomains = selection.counts.webDomains }
    return String(
      localized: "\(TargetText.counts(over)). Remove \(String(overCapExcess)) to save.")
  }
}

enum TargetText {
  /// "iOS can shield at most 50 of each kind per module." (M3-OverCap and the gate's rejection, MO-3).
  static var capRule: String {
    let cap = String(TokenLimit.perType)
    return String(localized: "iOS can shield at most \(cap) of each kind per module.")
  }

  static func counts(_ counts: TargetCounts) -> String {
    var parts: [String] = []
    if counts.applications > 0 {
      parts.append(String(localized: "\(counts.applications) apps"))
    }
    if counts.categories > 0 {
      parts.append(String(localized: "\(counts.categories) categories"))
    }
    if counts.webDomains > 0 {
      parts.append(String(localized: "\(counts.webDomains) sites"))
    }
    if parts.isEmpty { return String(localized: "Nothing picked") }
    return parts.joined(separator: " · ")
  }
}
