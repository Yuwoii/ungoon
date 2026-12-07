// Step 7 slice 0 (Safari blocker spike). Hands Safari the rule file the app wrote to the App Group; if it is
// missing or unreadable, the bundled canary-only fallback. No parsing, no networking, no domains in any log.
import Foundation

final class ContentBlockerRequestHandler: NSObject, NSExtensionRequestHandling {
  private static let appGroupID = "group.ch.phish.ungoon"

  func beginRequest(with context: NSExtensionContext) {
    let files = FileManager.default
    let folder = files.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroupID)?
      .appendingPathComponent("blocker", isDirectory: true)
    let rules = folder?.appendingPathComponent("rules.json")
    let fallback = Bundle.main.url(forResource: "fallback", withExtension: "json")
    let usesRules = rules.map { files.isReadableFile(atPath: $0.path) } ?? false
    let item = NSExtensionItem()
    if let url = usesRules ? rules : fallback, let provider = NSItemProvider(contentsOf: url) {
      item.attachments = [provider]
    }
    // Spike only: how often and when Safari asked for the rules (a count, a time and which file; nothing else).
    if let folder {
      let marker = folder.appendingPathComponent("served.txt")
      let old = (try? String(contentsOf: marker, encoding: .utf8)) ?? ""
      let count = (Int(old.split(separator: " ").first ?? "") ?? 0) + 1
      let line =
        "\(count) \(ISO8601DateFormatter().string(from: Date())) \(usesRules ? "rules" : "fallback")"
      try? line.write(to: marker, atomically: true, encoding: .utf8)
    }
    context.completeRequest(returningItems: [item], completionHandler: nil)
  }
}
