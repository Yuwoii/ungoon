import Foundation
import Observation
import UngoonCore

/// O2 Screen Time request (ON-2, NFR-6). Real builds call Apple's `.individual` prompt through the adapter;
/// builds without `UNGOON_FAMILY_CONTROLS` show O2-Fake so the tester decides what "Apple" answers.
@Observable
final class AuthorizationStore {
  enum Failure: Equatable {
    case restricted, network, unknown
  }

  enum Phase: Equatable {
    case idle
    case requesting
    case fake
    case error(Failure)
    case denied
    case approved
  }

  /// O2-Fake buttons.
  enum FakeAnswer {
    case approve, deny, restricted, network
  }

  let app: AppModel
  var phase: Phase {
    didSet {
      guard phase != oldValue else { return }
      switch phase {
      case .approved: onSettled?(.approved)
      case .denied: onSettled?(.denied)
      default: break
      }
    }
  }
  /// Called once per answer when the request settles: `.approved`, or `.denied` for every "not approved" result
  /// (`.denied`, a status still `.notDetermined` after the prompt, or a cancelled sheet). Errors do not settle:
  /// O2-Error stays until "Try again" or the host's way back. Used by `ScreenTimeAccessGate` (FL-01b).
  @ObservationIgnored var onSettled: ((ScreenTimeAuthorization) -> Void)?

  init(app: AppModel, phase: Phase = .idle) {
    self.app = app
    self.phase = phase
  }

  var variantID: String {
    switch phase {
    case .idle, .requesting: "O2-Requesting"
    case .fake: "O2-Fake"
    case .error: "O2-Error"
    case .denied: "O3-Denied"
    case .approved: "approved"
    }
  }

  var isFakeBuild: Bool { app.env.fakeScreenTime != nil }

  func start() async {
    if isFakeBuild {
      phase = .fake
    } else {
      await request()
    }
  }

  func request() async {
    phase = .requesting
    do {
      let status = try await app.requestAuthorization()
      phase = status == .approved ? .approved : .denied
    } catch {
      phase = Self.phase(for: error)
    }
  }

  /// ScreenTimeError → O2/O3. Cancelling Apple's sheet is a denial (O3), not an error.
  static func phase(for error: ScreenTimeError) -> Phase {
    switch error {
    case .userCancelled: .denied
    case .notAuthorized: .error(.restricted)
    default: .error(.unknown)
    }
  }

  func fakeAnswer(_ answer: FakeAnswer) async {
    guard let fake = app.env.fakeScreenTime else { return }
    switch answer {
    case .approve:
      await fake.setAuthorizationResponse(.approved)
      await request()
    case .deny:
      await fake.setAuthorizationResponse(.denied)
      await request()
    case .restricted:
      phase = .error(.restricted)
    case .network:
      phase = .error(.network)
    }
  }

  var errorText: String {
    guard case .error(let failure) = phase else { return "" }
    switch failure {
    case .restricted:
      return String(
        localized:
          """
          Screen Time is restricted on this iPhone, so Apple wouldn't ask. Check Settings › \
          Screen Time, then try again.
          """
      )
    case .network:
      return String(localized: "Apple couldn't be reached. Check your connection.")
    case .unknown:
      return String(localized: "Something went wrong on Apple's side.")
    }
  }
}
