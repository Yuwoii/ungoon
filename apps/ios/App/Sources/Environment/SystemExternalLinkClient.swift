import UIKit

/// The real client: asks iOS to open the link (Phone for `tel:`, the browser for `https:`).
struct SystemExternalLinkClient: ExternalLinkClient {
  func open(_ link: URL) async -> Bool {
    await UIApplication.shared.open(link)
  }
}
