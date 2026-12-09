// Step 7 Safari content blocker (note 09 §6.2, ADR-0003). Built only by project.screentime.yml.
//
// A dumb file server: Safari asks (by itself 3–4 s after the switch goes on, or after the app's reload) and this hands
// it the rule file the app wrote to the App Group (`group.ch.phish.ungoon/blocker/rules.json`). When that file is
// missing or unreadable (fresh install, delete + reinstall, the app never created the `blocker/` folder) it hands the
// bundled `fallback.json`, which holds only its own canary (`cb-fb-…`, review H2, different from the built rules'
// canary so "Test now" can tell the two apart): never an over-blocking default, never empty (§9.1).
//
// No parsing, no networking, no writing, nothing read but the two files. The only log line says which of the two was
// served (no domain, no rule, D7).
import Foundation
import os

final class ContentBlockerRequestHandler: NSObject, NSExtensionRequestHandling {
  private static let appGroupID = "group.ch.phish.ungoon"
  private static let log = Logger(subsystem: "ch.phish.ungoon.SafariBlocker", category: "rules")

  func beginRequest(with context: NSExtensionContext) {
    let item = NSExtensionItem()
    if let provider = Self.appGroupRules() {
      item.attachments = [provider]
      Self.log.info("served App Group rules")
    } else if let url = Bundle.main.url(forResource: "fallback", withExtension: "json"),
      let provider = NSItemProvider(contentsOf: url)
    {
      item.attachments = [provider]
      Self.log.notice("served fallback")
    } else {
      // Cannot happen with a correct bundle (fallback.json is a resource of this target).
      Self.log.error("no rules and no fallback")
    }
    context.completeRequest(returningItems: [item], completionHandler: nil)
  }

  /// The App Group rule file, or nil. Does not create or require the `blocker/` folder (§9.1 spike bug).
  private static func appGroupRules() -> NSItemProvider? {
    guard
      let container = FileManager.default.containerURL(
        forSecurityApplicationGroupIdentifier: appGroupID)
    else { return nil }
    let rules = container.appendingPathComponent("blocker", isDirectory: true)
      .appendingPathComponent("rules.json", isDirectory: false)
    guard FileManager.default.isReadableFile(atPath: rules.path) else { return nil }
    return NSItemProvider(contentsOf: rules)
  }
}
