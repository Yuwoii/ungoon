// Step 7 (plan 09 §6.2, ADR-0003): the Safari content blocker extension. Built only by project.screentime.yml.
//
// It hands Safari the rule file the app wrote to the App Group (`blocker/rules.json`). When that file is missing,
// empty or unreadable (fresh install, delete + reinstall, the app never ran), Safari gets the bundled
// `fallback.json`, which holds only its own canary rule (a token the app's rule file never has, so "Test now" can
// tell the two apart): never an over-blocking default, never an empty answer.
//
// Deliberately nothing else: no parsing (the file can hold 47,000 sites; the extension must not load it into
// memory), no networking, no logging (a log line could carry a site, D7), no files written, and no dependence on
// the app having created the `blocker/` folder. The three names below are pinned against UngoonCore's
// `SafariBlockerFiles` by `SafariBlockerBundleTests`; this target does not link UngoonCore.
import Foundation

final class ContentBlockerRequestHandler: NSObject, NSExtensionRequestHandling {
  private static let appGroupID = "group.ch.phish.ungoon"
  private static let folder = "blocker"
  private static let rulesFile = "rules.json"

  func beginRequest(with context: NSExtensionContext) {
    let item = NSExtensionItem()
    if let provider = Self.rulesProvider() { item.attachments = [provider] }
    context.completeRequest(returningItems: [item], completionHandler: nil)
  }

  /// The app's rule file when it is there and not empty, otherwise the bundled fallback.
  private static func rulesProvider() -> NSItemProvider? {
    if let rules = storedRules(), let provider = NSItemProvider(contentsOf: rules) {
      return provider
    }
    guard let fallback = Bundle.main.url(forResource: "fallback", withExtension: "json") else {
      return nil
    }
    return NSItemProvider(contentsOf: fallback)
  }

  private static func storedRules() -> URL? {
    let files = FileManager.default
    guard let container = files.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)
    else { return nil }
    let rules = container.appendingPathComponent(folder, isDirectory: true)
      .appendingPathComponent(rulesFile, isDirectory: false)
    guard files.isReadableFile(atPath: rules.path),
      let size = (try? rules.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size > 0
    else { return nil }
    return rules
  }
}
