import Foundation

/// PartnerError → plain words (wireframes §2.1: offline / error patterns; no raw codes).
enum PartnerErrorText {
  static func message(_ error: PartnerError, calendar: Calendar) -> String {
    switch error {
    case .offline:
      String(localized: "You're offline. Partner features need a connection.")
    case .rateLimited(let retryAt):
      String(localized: "Too many tries. Try again at \(Fmt.time(retryAt, calendar)).")
    case .invalidCode:
      String(localized: "That code doesn't work. Ask for a new one.")
    case .ownInvite:
      String(localized: "That's your own invite. Send it to a friend instead.")
    case .alreadyPaired(let name):
      String(localized: "\(name) already has a partner. They can unpair first.")
    case .partnerCap:
      String(localized: "You're already partner for 5 people, the most for now.")
    case .linkExpired:
      String(localized: "That link has expired or was already used.")
    case .requestClosed:
      String(localized: "This was already answered, withdrawn or expired.")
    case .notSignedIn:
      String(localized: "Sign in to pair first.")
    case .alreadyMutual:
      String(localized: "You already look out for each other.")
    case .ownPartnerExists:
      String(localized: "You already have a partner. Unpair first to ask someone else.")
    case .nameNotAllowed:
      String(localized: "That name can't be used. Pick another one.")
    case .server, .notFound, .cancelled:
      String(localized: "That didn't work. Try again in a moment.")
    }
  }
}
