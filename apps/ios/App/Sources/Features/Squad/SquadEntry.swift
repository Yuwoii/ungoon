import Foundation
import UngoonCore

/// The ways into K1 from P1 (Partner hub) and T1 (Settings): what they show and say. Works without a partner and
/// signed out (then: Start / Join, and K2 and P4 ask for the sign-in).
nonisolated enum SquadEntry: Sendable, Equatable {
  /// In a squad: "{owner}'s squad · 4 people" → K1.
  case squad(SquadSummary)
  /// In no squad, or signed out: Start / Join.
  case none
  /// Not read yet in this launch (offline): a plain "Squad" row → K1, which loads it or says why not.
  case unknown

  /// "Alex's squad" (no squad names, vault 11 Squads §1).
  private var name: String? {
    guard case .squad(let summary) = self else { return nil }
    guard let owner = summary.ownerName else { return String(localized: "Squad") }
    return String(localized: "\(owner)'s squad")
  }

  private var people: String? {
    guard case .squad(let summary) = self else { return nil }
    return String(localized: "\(summary.memberCount) people")
  }

  /// P1's row to K1; nil = the Start and Join buttons are shown instead.
  var hubRowTitle: String? {
    switch self {
    case .squad: "\(name ?? "") · \(people ?? "")"
    case .unknown: String(localized: "Squad")
    case .none: nil
    }
  }

  /// T1's value next to "Squad".
  var settingsValue: String? {
    switch self {
    case .squad: name
    case .none: String(localized: "Start or join")
    case .unknown: nil
    }
  }

  /// VoiceOver for the T1 row: "Squad, Alex's squad, 4 people" / "Squad, start or join".
  var settingsSpoken: String {
    let squad = String(localized: "Squad")
    switch self {
    case .squad: return [squad, name, people].compactMap { $0 }.joined(separator: ", ")
    case .none: return String(localized: "Squad, start or join")
    case .unknown: return squad
    }
  }
}

extension AppModel {
  var squadEntry: SquadEntry {
    if let squadSummary { return .squad(squadSummary) }
    return isInSquad == false ? .none : .unknown
  }
}
