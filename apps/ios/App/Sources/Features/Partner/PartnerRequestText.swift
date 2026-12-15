import Foundation
import UngoonCore

/// A friend's open request as one line (P5 and M1-Supporter). Without the friend's consent to show module kinds
/// (PA-8) it says "a module".
enum PartnerRequestText {
  /// "Request: Gaming 15 min" / "Request: a module, 15 min".
  static func line(_ request: PartnerRequest) -> String {
    guard let slot = request.slot else {
      switch request.kind {
      case .unlock(let minutes, _):
        return String(localized: "Request: a module, \(String(minutes)) min")
      case .weakening:
        return String(localized: "Request: make a module less strict")
      }
    }
    let module = ModuleText.partnerFacingName(slot)
    switch request.kind {
    case .unlock(let minutes, _):
      return String(localized: "Request: \(module) \(String(minutes)) min")
    case .weakening:
      return String(localized: "Request: make \(module) less strict")
    }
  }
}
