import AuthenticationServices
import CryptoKit
import Foundation
import Security
import UIKit

/// Build 6 (03 Tech Architecture §8.1, PA-2): native Sign in with Apple for `LivePartnerService`. Mac only (excluded
/// from the Linux type-check). Each attempt makes a fresh nonce: 32 random bytes as hex; Apple gets its SHA-256
/// (hex), Supabase gets the raw value and checks it against the ID token's `nonce` claim, so a replayed token fails.
///
/// Scope is `fullName` only (a prefill for P2; the display name is what the user types there). No email is asked:
/// Ungoon never needs it.
///
/// Runs from P2 (sign-in) and from T2 "Delete account" (a fresh one-time `authorizationCode` for `revoke-apple`,
/// guideline 5.1.1(v)). The code is never logged, stored or kept in a property: it lives only in the returned value.
final class AppleSignInCoordinator: NSObject, AppleIDTokenProviding {
  private var pending: CheckedContinuation<Result<AppleIDCredential, TransportError>, Never>?
  private var rawNonce = ""
  private var controller: ASAuthorizationController?
  /// The window the Apple sheet sits over, found before the request starts and kept until `finish`.
  private var anchor: ASPresentationAnchor?

  func requestCredential() async throws(TransportError) -> AppleIDCredential {
    // No window of a connected scene = nothing to present over: fail before Apple is asked (R2-3: no detached
    // `ASPresentationAnchor()` / `UIWindow.init()` fallback, deprecated in iOS 26).
    guard pending == nil, let window = Self.presentingWindow(), let nonce = Self.makeNonce() else {
      throw .failed
    }
    anchor = window
    rawNonce = nonce
    let request = ASAuthorizationAppleIDProvider().createRequest()
    request.requestedScopes = [.fullName]
    request.nonce = Self.sha256Hex(nonce)
    let result = await withCheckedContinuation { continuation in
      pending = continuation
      let controller = ASAuthorizationController(authorizationRequests: [request])
      controller.delegate = self
      controller.presentationContextProvider = self
      self.controller = controller
      controller.performRequests()
    }
    return try result.get()
  }

  private func finish(_ result: Result<AppleIDCredential, TransportError>) {
    let continuation = pending
    pending = nil
    controller = nil
    anchor = nil
    rawNonce = ""
    continuation?.resume(returning: result)
  }

  /// 32 random bytes as lowercase hex (64 characters); nil if the system RNG fails.
  static func makeNonce() -> String? {
    var bytes = [UInt8](repeating: 0, count: 32)
    guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else {
      return nil
    }
    return bytes.map { String(format: "%02x", $0) }.joined()
  }

  static func sha256Hex(_ text: String) -> String {
    SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
  }
}

extension AppleSignInCoordinator: ASAuthorizationControllerDelegate {
  func authorizationController(
    controller: ASAuthorizationController,
    didCompleteWithAuthorization authorization: ASAuthorization
  ) {
    guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
      let data = credential.identityToken, let idToken = String(data: data, encoding: .utf8)
    else {
      finish(.failure(.failed))
      return
    }
    finish(
      .success(
        AppleIDCredential(
          idToken: idToken, rawNonce: rawNonce, givenName: credential.fullName?.givenName,
          authorizationCode: credential.authorizationCode.flatMap {
            String(data: $0, encoding: .utf8)
          })))
  }

  func authorizationController(
    controller: ASAuthorizationController, didCompleteWithError error: any Error
  ) {
    let code = (error as? ASAuthorizationError)?.code
    finish(.failure(code == .canceled ? .cancelled : .failed))
  }
}

extension AppleSignInCoordinator: ASAuthorizationControllerPresentationContextProviding {
  /// The window `requestCredential` found before it started the request (P2, or T2-DeleteConfirm over Settings, is
  /// on screen while this runs). Never a new, detached window: the sheet must sit over the app.
  func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
    if let anchor { return anchor }
    if let window = Self.presentingWindow() { return window }
    // Unreachable: a request starts only after `presentingWindow()` returned a window, and `anchor` keeps it until
    // `finish`.
    preconditionFailure("Sign in with Apple has no window to present over")
  }

  /// The key window of the foreground-active scene; else any scene's key window; else the first window of a
  /// connected scene (active scenes first). nil when no scene has a window.
  static func presentingWindow() -> UIWindow? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let active = scenes.filter { $0.activationState == .foregroundActive }
    if let key = active.compactMap(\.keyWindow).first { return key }
    if let key = scenes.compactMap(\.keyWindow).first { return key }
    return (active + scenes).lazy.flatMap(\.windows).first
  }
}
