import Foundation

/// Hands a `tel:` or `https:` link to the system (X6 helplines, SO-5). The link opens from the device only:
/// no backend event, nothing logged (PF-30, PR-1, brief D7). No Apple types cross this seam.
protocol ExternalLinkClient {
  /// False when the system could not open the link (a device without a phone, the Simulator for `tel:`).
  func open(_ link: URL) async -> Bool
}

/// Previews and tests: remembers what was asked for and opens nothing.
final class FakeExternalLinkClient: ExternalLinkClient {
  private(set) var opened: [URL] = []
  /// Schemes this fake device cannot open ("tel" on a device without a phone).
  var failingSchemes: Set<String>

  init(failingSchemes: Set<String> = []) {
    self.failingSchemes = failingSchemes
  }

  func open(_ link: URL) async -> Bool {
    guard let scheme = link.scheme, !failingSchemes.contains(scheme) else { return false }
    opened.append(link)
    return true
  }
}
