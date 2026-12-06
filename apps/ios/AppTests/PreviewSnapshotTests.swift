// DEBUG / test-only tooling: renders every `#Preview` of the app target to a PNG. Not a product test.
//
// Disabled unless the test runner sees PREVIEW_SNAPSHOTS=1, so a normal `xcodebuild test` skips it.
// xcodebuild forwards environment variables that carry the TEST_RUNNER_ prefix (prefix stripped):
//
//   TEST_RUNNER_PREVIEW_SNAPSHOTS=1        enable the suite
//   TEST_RUNNER_PREVIEW_APPEARANCE=dark    light (default) | dark
//   TEST_RUNNER_PREVIEW_TYPE_SIZE=ax5      default | xs | s | m | l | xl | xxl | xxxl | ax1 … ax5
//   TEST_RUNNER_PREVIEW_CONTRAST=high      normal (default) | high (Increase Contrast)
//   TEST_RUNNER_PREVIEW_FILTER=M1-,T7-     comma-separated preview-name prefixes (default: all)
//   TEST_RUNNER_PREVIEW_SETTLE_MS=700      wait before the capture, per preview
//   TEST_RUNNER_PREVIEW_OUT_DIR=/abs/dir   default <repo>/artifacts/previews
//   TEST_RUNNER_PREVIEW_DUMP=1             also write <out>/preview-shape.txt (reflected Preview)
//
// Output: <out>/<PreviewName><suffix>.png with suffix "" | "~dark" | "~ax5" | "~dark~ax5" (and "~ic"
// after the appearance when Increase Contrast is on, e.g. "~dark~ic"), plus
// <out>/manifest<suffix>.json. The simulator shares the Mac's file system, so files land on the host.
//
// How: the `#Preview` macro emits one struct per preview that conforms to
// `DeveloperToolsSupport.PreviewRegistry`. The conformance records of the app image are walked
// (`__TEXT,__swift5_proto`), `makePreview()` is called, and the view closure is read reflectively
// from the opaque `Preview` value. That layout is private to Xcode: if it changes, the suite fails
// with "no view closure" instead of rendering wrong content.
#if DEBUG
  import DeveloperToolsSupport
  import Foundation
  import MachO
  import SwiftUI
  import Testing
  import UIKit

  @MainActor
  @Suite(.enabled(if: PreviewSnapshotOptions.requested), .serialized)
  struct PreviewSnapshotTests {
    @Test func renderAllPreviews() async throws {
      let options = PreviewSnapshotOptions()
      let previews = PreviewCatalog.all()
      #expect(!previews.isEmpty, "no renderable #Preview found in the app image")
      let selected = previews.filter { options.matches($0.name) }
      #expect(!selected.isEmpty, "PREVIEW_FILTER matched no preview")
      #expect(Set(selected.map(\.name)).count == selected.count, "preview names are not unique")

      try FileManager.default.createDirectory(
        at: options.outputDirectory, withIntermediateDirectories: true)
      if ProcessInfo.processInfo.environment["PREVIEW_DUMP"] == "1" {
        try PreviewCatalog.dumpFirst().write(
          to: options.outputDirectory.appending(path: "preview-shape.txt"), atomically: true,
          encoding: .utf8)
      }
      let renderer = try await PreviewRenderer(options: options)
      defer { renderer.tearDown() }

      var manifest: [[String: String]] = []
      var failures: [String] = []
      for preview in selected {
        do {
          let file = options.outputDirectory.appending(
            path: preview.name + options.suffix + ".png")
          try await renderer.render(preview, to: file)
          let source = "\(preview.fileID):\(preview.line)"
          manifest.append(["name": preview.name, "source": source, "png": file.path])
        } catch {
          failures.append("\(preview.name): \(error)")
        }
      }
      var summary: [String: Any] = ["rendered": manifest, "failed": failures]
      summary["appearance"] = options.appearance == .dark ? "dark" : "light"
      summary["typeSize"] = options.typeSizeName
      summary["contrast"] = options.highContrast ? "high" : "normal"
      summary["discovered"] = "\(previews.count)"
      let data = try JSONSerialization.data(
        withJSONObject: summary, options: [.prettyPrinted, .sortedKeys])
      try data.write(
        to: options.outputDirectory.appending(path: "manifest" + options.suffix + ".json"))
      #expect(failures.isEmpty, "previews that did not render: \(failures)")
    }
  }

  nonisolated struct PreviewSnapshotOptions: Sendable {
    static var requested: Bool { ProcessInfo.processInfo.environment["PREVIEW_SNAPSHOTS"] == "1" }

    private static let sizes: [String: UIContentSizeCategory] = {
      var sizes: [String: UIContentSizeCategory] = ["xs": .extraSmall, "s": .small, "m": .medium]
      sizes["l"] = .large
      sizes["xl"] = .extraLarge
      sizes["xxl"] = .extraExtraLarge
      sizes["xxxl"] = .extraExtraExtraLarge
      sizes["ax1"] = .accessibilityMedium
      sizes["ax2"] = .accessibilityLarge
      sizes["ax3"] = .accessibilityExtraLarge
      sizes["ax4"] = .accessibilityExtraExtraLarge
      sizes["ax5"] = .accessibilityExtraExtraExtraLarge
      return sizes
    }()

    let appearance: UIUserInterfaceStyle
    let typeSizeName: String
    let typeSize: UIContentSizeCategory
    let highContrast: Bool
    let filters: [String]
    let settle: Duration
    let outputDirectory: URL

    init(environment: [String: String] = ProcessInfo.processInfo.environment) {
      appearance = environment["PREVIEW_APPEARANCE"] == "dark" ? .dark : .light
      let size = environment["PREVIEW_TYPE_SIZE"] ?? "default"
      typeSizeName = Self.sizes[size] == nil ? "default" : size
      typeSize = Self.sizes[size] ?? .large
      highContrast = environment["PREVIEW_CONTRAST"] == "high"
      filters = (environment["PREVIEW_FILTER"] ?? "")
        .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        .filter { !$0.isEmpty }
      settle = .milliseconds(Int(environment["PREVIEW_SETTLE_MS"] ?? "") ?? 700)
      if let directory = environment["PREVIEW_OUT_DIR"], !directory.isEmpty {
        outputDirectory = URL(fileURLWithPath: directory, isDirectory: true)
      } else {
        // …/apps/ios/AppTests/PreviewSnapshotTests.swift → repo root
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { root.deleteLastPathComponent() }
        outputDirectory = root.appending(path: "artifacts/previews", directoryHint: .isDirectory)
      }
    }

    var suffix: String {
      (appearance == .dark ? "~dark" : "") + (highContrast ? "~ic" : "")
        + (typeSizeName == "default" ? "" : "~" + typeSizeName)
    }

    func matches(_ name: String) -> Bool {
      filters.isEmpty || filters.contains { name.hasPrefix($0) }
    }
  }

  struct DiscoveredPreview {
    let name: String
    let fileID: String
    let line: Int
    let makeView: @MainActor () -> (any View)?
  }

  enum PreviewSnapshotError: Error {
    case noWindowScene
    case pngEncodingFailed
    case noViewInPreviewBody
  }

  /// Finds the structs generated by `#Preview` in the app's own images, ordered by file and line.
  @MainActor
  enum PreviewCatalog {
    static func all() -> [DiscoveredPreview] {
      registries()
        .sorted { ($0.fileID, $0.line, $0.column) < ($1.fileID, $1.line, $1.column) }
        .compactMap { registry in
          guard let preview = try? registry.makePreview(), let makeView = viewClosure(in: preview)
          else {
            Issue.record("no view closure for the #Preview at \(registry.fileID):\(registry.line)")
            return nil
          }
          let fallback = "\(registry.fileID.replacing("/", with: "_"))_L\(registry.line)"
          return DiscoveredPreview(
            name: displayName(in: preview) ?? fallback, fileID: registry.fileID,
            line: registry.line, makeView: makeView)
        }
    }

    private static func registries() -> [any PreviewRegistry.Type] {
      let appPath = Bundle.main.bundlePath + "/"
      let testBundles = appPath + "PlugIns/"
      var found: [any PreviewRegistry.Type] = []
      for index in 0..<_dyld_image_count() {
        guard let imageName = _dyld_get_image_name(index),
          let header = _dyld_get_image_header(index)
        else { continue }
        let path = String(cString: imageName)
        guard path.hasPrefix(appPath), !path.hasPrefix(testBundles) else { continue }
        found += registries(in: UnsafeRawPointer(header))
      }
      return found
    }

    /// Walks `__swift5_proto`: 32-bit relative pointers to protocol conformance descriptors
    /// (protocol, type reference, witness table, flags). Only non-generic structs whose name marks
    /// them as macro-generated preview registries get their metadata accessor called.
    private static func registries(in header: UnsafeRawPointer) -> [any PreviewRegistry.Type] {
      var size: UInt = 0
      guard
        let section = getsectiondata(
          header.assumingMemoryBound(to: mach_header_64.self), "__TEXT", "__swift5_proto", &size)
      else { return [] }
      let start = UnsafeRawPointer(section)
      var found: [any PreviewRegistry.Type] = []
      for offset in stride(from: 0, to: Int(size), by: MemoryLayout<Int32>.size) {
        let conformance = resolve(start + offset)
        let referenceKind = ((conformance + 12).loadUnaligned(as: UInt32.self) >> 3) & 0x7
        var descriptor = resolve(conformance + 4)
        if referenceKind == 1 {
          guard let indirect = descriptor.loadUnaligned(as: UnsafeRawPointer?.self) else {
            continue
          }
          descriptor = indirect
        } else if referenceKind != 0 {
          continue  // Objective-C class references
        }
        let flags = descriptor.loadUnaligned(as: UInt32.self)
        let isStruct = flags & 0x1F == 17
        let isGeneric = flags & 0x80 != 0
        guard isStruct, !isGeneric else { continue }
        let typeName = String(cString: resolve(descriptor + 8).assumingMemoryBound(to: CChar.self))
        guard typeName.contains("PreviewRegistry"),
          (descriptor + 12).loadUnaligned(as: Int32.self) != 0
        else { continue }
        let accessor = unsafeBitCast(
          resolve(descriptor + 12), to: (@convention(c) (UInt) -> UnsafeRawPointer).self)
        let type = unsafeBitCast(accessor(0), to: Any.Type.self)
        if let registry = type as? any PreviewRegistry.Type { found.append(registry) }
      }
      return found
    }

    /// Target of a 32-bit relative direct pointer stored at `field`.
    private static func resolve(_ field: UnsafeRawPointer) -> UnsafeRawPointer {
      field + Int(field.loadUnaligned(as: Int32.self))
    }

    private static func displayName(in preview: Preview) -> String? {
      firstValue(in: preview, depth: 3) { label, value in
        label == "displayName" ? value as? String : nil
      }
    }

    /// `Preview.dataSource.preview.structure.singlePreview.makeBody` is a `() -> ViewPreviewBody`
    /// closure (a SwiftUI-internal struct that wraps the preview's view). The shape is checked
    /// here; the body itself is only built when the preview is rendered.
    private static func viewClosure(in preview: Preview) -> (@MainActor () -> (any View)?)? {
      guard let bodyType = _typeByName("7SwiftUI15ViewPreviewBodyV"),
        let bodyName = _mangledTypeName(bodyType),
        let makeBody = firstValue(
          in: preview, depth: 6, where: { label, value in label == "makeBody" ? value : nil }),
        _mangledTypeName(type(of: makeBody)) == bodyName + "yScMYcc"
      else { return nil }
      return { view(in: call(makeBody, returning: bodyType)) }
    }

    /// Calls the `@MainActor () -> Body` closure boxed in `closure`; `Body` is only known at run
    /// time. The stored closure is not `@Sendable`, and Swift 6 cannot spell a non-Sendable
    /// `@MainActor` function type, so `as?` never matches: after checking the exact mangled type,
    /// the two-word function value is loaded from the existential's inline buffer instead
    /// (`@Sendable` does not change the calling convention). Callers check the type first.
    private static func call(_ closure: Any, returning bodyType: Any.Type) -> Any {
      func open<Body>(_: Body.Type) -> Any {
        let make = withUnsafeBytes(of: closure) { $0.load(as: (@MainActor () -> Body).self) }
        return make()
      }
      return _openExistential(bodyType, do: open)
    }

    private static func view(in body: Any) -> (any View)? {
      if let view = body as? any View { return view }
      return firstValue(in: body, depth: 3) { _, value in
        if let view = value as? any View { return view }
        if let make = value as? @MainActor () -> any View { return make() }
        return (value as? () -> any View)?()
      }
    }

    private static func firstValue<T>(
      in subject: Any, depth: Int, where match: (String?, Any) -> T?
    ) -> T? {
      guard depth > 0 else { return nil }
      for child in Mirror(reflecting: subject).children {
        if let hit = match(child.label, child.value) { return hit }
        if let hit = firstValue(in: child.value, depth: depth - 1, where: match) { return hit }
      }
      return nil
    }

    /// Debug aid: the reflected shape of the first preview (PREVIEW_DUMP=1).
    static func dumpFirst() -> String {
      guard let preview = try? registries().first?.makePreview() else { return "none" }
      var text = ""
      dump(preview, to: &text, maxDepth: 6)
      let found = firstValue(
        in: preview, depth: 6, where: { label, value in label == "makeBody" ? value : nil })
      if let bodyType = _typeByName("7SwiftUI15ViewPreviewBodyV"), let makeBody = found {
        text += "makeBody: \(type(of: makeBody))\n"
        text += "mangled: \(_mangledTypeName(type(of: makeBody)) ?? "?")\n"
        if _mangledTypeName(type(of: makeBody)) == (_mangledTypeName(bodyType) ?? "") + "yScMYcc" {
          dump(call(makeBody, returning: bodyType), to: &text, maxDepth: 3)
        }
      }
      return text
    }
  }

  /// Hosts one preview at a time in an extra full-screen window of the test host app.
  @MainActor
  final class PreviewRenderer {
    private let options: PreviewSnapshotOptions
    private let window: UIWindow
    private let animationsWereEnabled = UIView.areAnimationsEnabled

    init(options: PreviewSnapshotOptions) async throws {
      self.options = options
      var scene: UIWindowScene?
      for _ in 0..<100 where scene == nil {
        scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        if scene == nil { try await Task.sleep(for: .milliseconds(100)) }
      }
      guard let scene else { throw PreviewSnapshotError.noWindowScene }
      window = UIWindow(windowScene: scene)
      window.windowLevel = .statusBar + 1
      window.overrideUserInterfaceStyle = options.appearance
      window.traitOverrides.preferredContentSizeCategory = options.typeSize
      if options.highContrast { window.traitOverrides.accessibilityContrast = .high }
      UIView.setAnimationsEnabled(false)
    }

    func render(_ preview: DiscoveredPreview, to file: URL) async throws {
      guard let view = preview.makeView() else { throw PreviewSnapshotError.noViewInPreviewBody }
      // A hosting controller outside a SwiftUI scene reports `scenePhase == .background`, which would put the
      // privacy blur (`privateContentShield()`) over every private screen. A preview's own value still wins.
      let host = UIHostingController(rootView: AnyView(view.environment(\.scenePhase, .active)))
      window.rootViewController = host
      window.makeKeyAndVisible()
      window.layoutIfNeeded()
      try await Task.sleep(for: options.settle)

      let format = UIGraphicsImageRendererFormat(for: window.traitCollection)
      let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
        window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
      }
      guard let png = image.pngData() else { throw PreviewSnapshotError.pngEncodingFailed }
      try png.write(to: file, options: .atomic)

      host.presentedViewController?.dismiss(animated: false)
      window.rootViewController = nil
      try await Task.sleep(for: .milliseconds(50))
    }

    func tearDown() {
      window.isHidden = true
      UIView.setAnimationsEnabled(animationsWereEnabled)
    }
  }
#endif
