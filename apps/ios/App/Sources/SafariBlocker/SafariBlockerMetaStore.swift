import Foundation
import UngoonCore

/// What reading `blocker/meta.json` found (plan 09 §4). "Nothing stored" and "stored but not readable" are kept
/// apart, as for the device snapshot: the first is a fresh install, the second must not be answered by saving an
/// empty meta over the file (that would forget an open switched-off episode).
nonisolated enum SafariBlockerMetaLoad: Sendable, Equatable {
  /// No file: a fresh install (or delete + reinstall).
  case missing
  case loaded(SafariBlockerMeta)
  /// A file exists but cannot be read right now. The caller keeps its hands off and asks again later.
  case unreadable
}

/// Where `SafariBlockerMeta` lives between runs: the App Group file on the device, memory in the Simulator, in
/// previews and in tests. Device-only: versions, flags and one timestamp, never a site (D7).
protocol SafariBlockerMetaStore {
  func load() -> SafariBlockerMetaLoad
  /// False when nothing was written.
  @discardableResult func save(_ meta: SafariBlockerMeta) -> Bool
}

/// Simulator, previews and tests. `isUnreadable` plays a file that cannot be read.
final class InMemorySafariBlockerMetaStore: SafariBlockerMetaStore {
  private(set) var meta: SafariBlockerMeta?
  private(set) var saveCount = 0
  var isUnreadable = false

  init(meta: SafariBlockerMeta? = nil) { self.meta = meta }

  func load() -> SafariBlockerMetaLoad {
    if isUnreadable { return .unreadable }
    return meta.map(SafariBlockerMetaLoad.loaded) ?? .missing
  }

  @discardableResult
  func save(_ meta: SafariBlockerMeta) -> Bool {
    guard !isUnreadable else { return false }
    self.meta = meta
    saveCount += 1
    return true
  }
}

/// `meta.json` as a file. On the device it sits in the App Group's `blocker/` folder next to the rule file. It is
/// protected only until the first unlock after boot, so the background check-in can read the state on a locked
/// phone (plan 09 §7.3); it holds nothing private.
///
/// A file that is there but does not decode is read as `SafariBlockerMeta.initial` (`SafariBlockerMeta.decode`):
/// that errs on the quiet side (nothing "ever seen on", so no partner alert from a broken file).
struct FileSafariBlockerMetaStore: SafariBlockerMetaStore {
  /// nil = there is no place to store it (no App Group container): every load is `.unreadable`.
  var url: URL?

  func load() -> SafariBlockerMetaLoad {
    guard let url else { return .unreadable }
    do {
      return .loaded(SafariBlockerMeta.decode(try Data(contentsOf: url)))
    } catch {
      return Self.isMissingFile(error) ? .missing : .unreadable
    }
  }

  @discardableResult
  func save(_ meta: SafariBlockerMeta) -> Bool {
    guard let url, let data = try? meta.encoded() else { return false }
    do {
      try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try data.write(
        to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
      return true
    } catch {
      return false
    }
  }

  private static func isMissingFile(_ error: any Error) -> Bool {
    let cocoa = error as NSError
    if cocoa.domain == NSCocoaErrorDomain {
      return cocoa.code == NSFileReadNoSuchFileError || cocoa.code == NSFileNoSuchFileError
    }
    return cocoa.domain == NSPOSIXErrorDomain && cocoa.code == Int(ENOENT)
  }
}

/// The clock and the pause of the reload gate and the Settings throttle (plan 09 §6.1, §9.1). Injected, so tests
/// never wait: the fake moves its own time forward instead of sleeping. Separate from `AppClock` on purpose: these
/// are short technical waits (2 s, 15 s), not rule time, and a test that lets one pass must not move the app's day.
protocol SafariBlockerPacing {
  var now: Date { get }
  func sleep(seconds: TimeInterval) async
}

struct SystemSafariBlockerPacing: SafariBlockerPacing {
  var now: Date { Date() }

  func sleep(seconds: TimeInterval) async {
    guard seconds > 0 else { return }
    try? await Task.sleep(for: .seconds(seconds))
  }
}

/// Previews and tests: `sleep` returns at once and moves `now` forward by the same amount.
final class FakeSafariBlockerPacing: SafariBlockerPacing {
  var now: Date
  /// Every pause that was asked for, in seconds.
  private(set) var sleeps: [TimeInterval] = []

  init(now: Date = FixedClock.reference) { self.now = now }

  func sleep(seconds: TimeInterval) async {
    sleeps.append(seconds)
    now = now.addingTimeInterval(max(0, seconds))
  }

  func advance(by seconds: TimeInterval) { now = now.addingTimeInterval(seconds) }
}
