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
  let original: ShieldTargetSet
  var selection: PickerSelection

  init(moduleName: String, targets: ShieldTargetSet) {
    self.moduleName = moduleName
    original = targets
    selection = PickerSelection(targets: targets)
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

  /// "7 of ~50 per kind": the fullest type against the cap, not the sum of all picks.
  var capLine: String {
    String(localized: "\(String(largestTypeCount)) of ~\(String(TokenLimit.perType)) per kind")
  }

  var overCapExcess: Int {
    if case .overLimit(let excess) = limitStatus { return excess.values.reduce(0, +) }
    return 0
  }
}

enum TargetText {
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
