import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Step 7 (plan 09 §4, §6.2): what ships next to the code. The extension target is not built for the Simulator, so
/// its files are read from the checkout and pinned against UngoonCore here.
@MainActor
@Suite("Safari blocker: extension files, bundled lists, meta file")
struct SafariBlockerBundleTests {
  /// `apps/ios`.
  private static var ios: URL {
    URL(fileURLWithPath: #filePath).resolvingSymlinksInPath().deletingLastPathComponent()
      .deletingLastPathComponent()
  }

  private static var extensionFolder: URL { ios.appending(path: "Extensions/SafariBlocker") }

  /// `text` without its `//` comments.
  private static func code(_ text: String) -> String {
    text.split(separator: "\n", omittingEmptySubsequences: false)
      .map { line -> Substring in
        guard let comment = line.range(of: "//") else { return line }
        return line[..<comment.lowerBound]
      }
      .joined(separator: "\n")
  }

  // MARK: Extension

  @Test(
    "fallback.json is byte for byte SafariBlockerRules.fallbackOnly (its own canary, review H2)")
  func fallbackIsTheFallbackCanaryOnly() throws {
    let fallback = try Data(contentsOf: Self.extensionFolder.appending(path: "fallback.json"))
    #expect(fallback == SafariBlockerRules.fallbackOnly)
    // Never the built rules' canary: "Test now" must tell the two apart.
    #expect(fallback != SafariBlockerRules.canaryOnly)
    #expect(fallback.range(of: Data(SafariBlockerRules.canaryToken.utf8)) == nil)
    // And it is what Safari accepts: one JSON array with one block rule.
    let rules = try #require(try JSONSerialization.jsonObject(with: fallback) as? [[String: Any]])
    #expect(rules.count == 1)
    #expect((rules.first?["action"] as? [String: Any])?["type"] as? String == "block")
  }

  @Test("The extension reads the file the app writes: same App Group, folder and file name")
  func extensionNamesMatchTheApp() throws {
    let source = try String(
      contentsOf: Self.extensionFolder.appending(path: "ContentBlockerRequestHandler.swift"),
      encoding: .utf8)
    let code = Self.code(source)
    #expect(code.contains("appGroupID = \"group.ch.phish.ungoon\""))
    #expect(code.contains("folder = \"\(SafariBlockerFiles.folder)\""))
    #expect(code.contains("rulesFile = \"\(SafariBlockerFiles.rulesFile)\""))
    #expect(code.contains("forResource: \"fallback\", withExtension: \"json\""))
  }

  @Test("The extension parses nothing, logs nothing, writes nothing and has no network code")
  func extensionDoesNothingElse() throws {
    let source = try String(
      contentsOf: Self.extensionFolder.appending(path: "ContentBlockerRequestHandler.swift"),
      encoding: .utf8)
    let code = Self.code(source)
    let parsing = "JSONSerialization JSONDecoder Data( UserDefaults UngoonCore"
    let talking =
      "print( NSLog Logger os_log URLSession URLRequest write( createFile createDirectory"
    for needle in (parsing + " " + talking).split(separator: " ").map(String.init) {
      #expect(!code.contains(needle), "the extension mentions \(needle)")
    }
    #expect(code.contains("import Foundation"))
  }

  // MARK: Where sites may be mentioned (D7; privacy review of build 5)

  private static func swiftFiles(in folder: String) throws -> [URL] {
    try FileManager.default.contentsOfDirectory(
      at: ios.appending(path: folder), includingPropertiesForKeys: nil
    )
    .filter { $0.pathExtension == "swift" }
  }

  @Test(
    "The rule file holds own sites in the shared App Group: no other extension ever mentions it"
  )
  func otherExtensionsStayOutOfTheRuleFolder() throws {
    let targets = ["Shared", "ShieldAction", "ShieldConfiguration", "DeviceActivityMonitor"]
    var scanned = 0
    for target in targets {
      for file in try Self.swiftFiles(in: "Extensions/\(target)") {
        // Comments count too: these targets have no reason to name the folder at all.
        let text = try String(contentsOf: file, encoding: .utf8).lowercased()
        #expect(!text.contains("blocker"), "\(file.lastPathComponent) mentions the blocker folder")
        #expect(!text.contains("rules.json"), "\(file.lastPathComponent) mentions the rule file")
        scanned += 1
      }
    }
    #expect(scanned >= 6)
  }

  @Test(
    "No log line and no network code in the files that hold own sites and the rule file"
  )
  func ownSiteFilesNeitherLogNorTalk() throws {
    var files =
      try Self.swiftFiles(in: "App/Sources/SafariBlocker")
      + Self.swiftFiles(in: "Packages/UngoonCore/Sources/UngoonCore/SafariBlocker")
      + Self.swiftFiles(in: "App/Sources/Features/Modules").filter {
        $0.lastPathComponent.hasPrefix("SafariListStore")
      }
    files.append(Self.ios.appending(path: "App/Sources/Model/AppModel+SafariBlocker.swift"))
    files.append(Self.ios.appending(path: "App/Sources/Model/OwnSites.swift"))
    files.append(
      Self.ios.appending(
        path: "Packages/UngoonCore/Sources/UngoonCore/Rules/SafariOnlySiteRemoval.swift"))
    #expect(files.count >= 20)
    // A path, an `NSError` or the inputs of a sync could carry a site, so none of these may appear at all.
    let calls = [#"\bprint\("#, #"\bdebugPrint\("#, #"\bdump\("#]
    let logging = ["NSLog", "Logger", "os_log", "OSLog", "localizedDescription"]
    let forbidden = calls + logging + ["URLSession", "URLRequest"]
    for file in files {
      let code = Self.code(try String(contentsOf: file, encoding: .utf8))
      for pattern in forbidden {
        #expect(
          code.range(of: pattern, options: .regularExpression) == nil,
          "\(file.lastPathComponent) mentions \(pattern)")
      }
    }
  }

  @Test("\"Test now\" opens Safari on the three fixed addresses only")
  func probeLoadsOnlyTheFixedAddresses() throws {
    let source = try String(
      contentsOf: Self.ios.appending(path: "App/Sources/SafariBlocker/SafariViewProbeClient.swift"),
      encoding: .utf8)
    let code = Self.code(source)
    // One place builds the Safari sheet, from the address it is given …
    #expect(code.components(separatedBy: "SFSafariViewController(").count == 2)
    #expect(code.contains("SFSafariViewController(url: url)"))
    // … which is only ever one of the three constants; the file builds no address itself.
    let calls = code.matches(of: /await load\(([^)]*)\)/).map { String($0.output.1) }
    #expect(
      calls == [
        "SafariBlockerRules.canaryURL", "SafariBlockerRules.controlURL",
        "SafariBlockerRules.fallbackCanaryURL",
      ])
    #expect(!code.contains("URL("))
    #expect(!code.contains("URLComponents"))
    // All are fixed addresses on the reserved example domain, without the app's name (owner decision 3).
    for url in [
      SafariBlockerRules.canaryURL, SafariBlockerRules.controlURL,
      SafariBlockerRules.fallbackCanaryURL,
    ] {
      #expect(url.scheme == "https")
      #expect(url.host() == "example.com")
      #expect(!url.absoluteString.lowercased().contains("ungoon"))
    }
  }

  @Test(
    "Only the device spec has the extension: content-blocker point, final bundle ID, App Group only"
  )
  func specs() throws {
    let simulator = try String(contentsOf: Self.ios.appending(path: "project.yml"), encoding: .utf8)
    #expect(!simulator.contains("Extensions/SafariBlocker"))
    #expect(!simulator.contains("content-blocker"))
    #expect(!simulator.contains("app-extension"))
    let device = try String(
      contentsOf: Self.ios.appending(path: "project.screentime.yml"), encoding: .utf8)
    let start = try #require(device.range(of: "\n  SafariBlocker:\n"))
    let rest = device[start.upperBound...]
    // Up to the next target (a key at two spaces).
    let end = rest.range(of: #"\n  [A-Za-z]+:\n"#, options: .regularExpression)?.lowerBound
    let target = String(rest[..<(end ?? rest.endIndex)])
    #expect(target.contains("com.apple.Safari.content-blocker"))
    #expect(target.contains("PRODUCT_BUNDLE_IDENTIFIER: \(SafariBlockerFiles.extensionIdentifier)"))
    #expect(target.contains("CFBundleDisplayName: Loggout Web Blocker"))
    #expect(target.contains("TARGETED_DEVICE_FAMILY: \"1\""))
    #expect(target.contains("group.ch.phish.ungoon"))
    #expect(!target.contains("family-controls"), "no Family Controls entitlement on this target")
    #expect(device.contains("- target: SafariBlocker"), "embedded in the app")
  }

  // MARK: Bundled lists

  @Test("The app bundle keeps the blocker folder; the lists load whole, without packaging issues")
  func bundledListsLoad() async throws {
    #if os(Linux)
      // scripts/app-typecheck-linux.sh builds no app bundle: the checkout's folder stands in (the bundle itself is
      // checked on the Mac).
      let folder = Self.ios.appending(path: "App/Resources/blocker")
    #else
      let folder = try #require(BundledSafariBlockerLists.folder(in: Bundle(for: AppModel.self)))
    #endif
    let bundle = BundledSafariBlockerLists.read(folder: folder)
    #expect(bundle.info.issueCount == 0)
    #expect(bundle.info.version >= 1)
    #expect(bundle.info.day != nil)
    #expect(!bundle.info.sources.isEmpty)
    let manifest = try SafariBlockerManifest.decode(
      try Data(contentsOf: folder.appending(path: SafariBlockerFiles.manifestFile)))
    #expect(bundle.lists.version == manifest.version)
    for category in SafariBlockerCategory.allCases {
      let count = try #require(bundle.info.counts[category])
      #expect(count > 1_000, "\(category) holds \(count) sites")
      #expect(bundle.lists.domains(for: category).count == count)
    }
    // The checkout's folder is what is in the bundle.
    let checkout = BundledSafariBlockerLists.read(
      folder: Self.ios.appending(path: "App/Resources/blocker"))
    #expect(checkout == bundle)
    // The full rule file stays far below Safari's limits (plan 09 §3).
    let rules = SafariBlockerRules.ruleSet(
      categories: Set(SafariBlockerCategory.allCases), ownSites: [], lists: bundle.lists)
    #expect(rules.ruleCount < 100)
    #expect(rules.data.count < 2_000_000)
  }

  @Test("A missing folder or manifest gives no lists and one issue, never a crash")
  func missingListsAreAnIssue() {
    let nowhere = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    for folder in [nil, nowhere] {
      let bundle = BundledSafariBlockerLists.read(folder: folder)
      #expect(bundle.lists == .empty)
      #expect(bundle.info.version == 0)
      #expect(bundle.info.issueCount == 1)
    }
    #expect(SafariBlockerListInfo.empty.day == nil)
    #expect(SafariBlockerListBundle.sample.info.count(for: [.gambling]) == 3)
  }

  // MARK: Meta file

  @Test("meta.json: missing, then saved and loaded; no place to store it is unreadable")
  func metaFileRoundTrip() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = FileSafariBlockerMetaStore(
      url: folder.appending(path: "blocker").appending(path: SafariBlockerFiles.metaFile))
    #expect(store.load() == .missing)
    let meta = SafariBlockerMeta.initial.expecting(true)
    #expect(store.save(meta), "creates the folder itself")
    #expect(store.load() == .loaded(meta))

    let nowhere = FileSafariBlockerMetaStore(url: nil)
    #expect(nowhere.load() == .unreadable)
    #expect(nowhere.save(meta) == false)
  }
}
