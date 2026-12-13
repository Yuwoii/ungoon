import Foundation

/// T7 "Privacy policy" row (R2-3). The address comes from the Info.plist key `UngoonPrivacyPolicyURL`, which
/// `project.yml` fills from the build setting `UNGOON_PRIVACY_POLICY_URL`. That setting is **empty** until the app
/// name and the policy page are decided (R2-12 sets the one value); while it is empty, or not an absolute `https`
/// address with a host, there is no row (no placeholder text in a store build).
nonisolated enum PrivacyPolicyLink {
  static let infoKey = "UngoonPrivacyPolicyURL"

  /// The policy address from an Info.plist dictionary; nil when missing, empty, an unexpanded `$(…)` or not https.
  static func url(info: [String: Any]?) -> URL? {
    guard let text = (info?[infoKey] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
      !text.isEmpty, !text.hasPrefix("$("),
      let link = URL(string: text), link.scheme?.lowercased() == "https",
      !(link.host() ?? "").isEmpty
    else { return nil }
    return link
  }

  /// The app's own value (nil today: the setting is empty).
  static let current: URL? = url(info: Bundle.main.infoDictionary)
}
