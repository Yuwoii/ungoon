import Foundation

/// Build 6: where the live backend is. Read from the app's Info.plist keys `UngoonSupabaseURL` and
/// `UngoonSupabaseAnonKey`, which only `project.screentime.yml` sets (the Simulator build has none and stays on the
/// fake). The anon (publishable) key is public by design: row-level security is the protection, and it grants nothing
/// by itself (`api/openapi.yaml` `apiKey`). A service-role or secret key is refused, so it can never ship.
nonisolated struct LiveBackendConfig: Sendable, Equatable {
  static let projectKey = "UngoonSupabaseURL"  // privacy-ok: backend address
  static let anonKeyKey = "UngoonSupabaseAnonKey"

  /// `https://<ref>.supabase.co`.
  let project: URL  // privacy-ok: the backend's own address
  let anonKey: String

  init?(info: [String: Any]) {
    guard let text = info[Self.projectKey] as? String,
      let project = URL(string: text),  // privacy-ok: the backend's own address
      project.scheme == "https",
      !(project.host() ?? "").isEmpty,  // privacy-ok: backend address
      let key = (info[Self.anonKeyKey] as? String)?.trimmingCharacters(in: .whitespaces),
      !key.isEmpty, !key.hasPrefix("$("), !Self.isSecret(key)
    else { return nil }
    self.project = project
    self.anonKey = key
  }

  /// The app's own Info.plist; nil when the keys are missing or not usable.
  static func fromMainBundle() -> LiveBackendConfig? {
    Bundle.main.infoDictionary.flatMap { LiveBackendConfig(info: $0) }
  }

  /// A key the app must never hold: the new-style secret key, or a JWT whose role is `service_role`.
  static func isSecret(_ key: String) -> Bool {
    if key.hasPrefix("sb_secret_") { return true }
    let parts = key.split(separator: ".")
    guard parts.count == 3 else { return false }
    var payload = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(
      of: "_", with: "/")
    payload += String(repeating: "=", count: (4 - payload.count % 4) % 4)
    guard let data = Data(base64Encoded: payload),
      let claims = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    else { return true }  // a JWT we cannot read is not used
    return (claims["role"] as? String) != "anon"
  }
}
