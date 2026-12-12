import Foundation
import UngoonCore

// Canned P9 / P1-AskedBack states (UR-7, PA-7, build 8) for #Preview and AppTests only: never in Release builds.
#if DEBUG
  extension PreviewData {
    enum RequestsState: Hashable {
      case list, partnerBack, empty, offline
    }

    /// Kim asks to make Gambling less strict (sent 5 min ago).
    static var gamblingChangeRequest: PartnerRequest {
      PartnerRequest(
        id: UUID(uuidString: "0B5C6E7F-2222-4A2A-8C8B-1A2B3C4D5E11") ?? UUID(), requesterName: "Kim",
        slot: .gambling, kind: .weakening(change: .lowerLevel, from: .lockdown, to: .commit),
        sentAt: clockNow - 300, expiresAt: clockNow - 300 + RuleConstants.unlockRequestExpirySeconds)
    }

    /// Sam (my partner) asks me to support him too.
    static var incomingPartnerBack: PartnerBackRequest {
      PartnerBackRequest(
        id: UUID(uuidString: "0B5C6E7F-3333-4A2A-8C8B-1A2B3C4D5E12") ?? UUID(), direction: .incoming,
        displayName: "Sam", createdAt: clockNow - 600, expiresAt: clockNow - 600 + 7 * day)
    }

    /// I (supporting Jo, no partner of my own) asked Jo to be my partner too, today 14:02 minus 2 h.
    static var outgoingPartnerBack: PartnerBackRequest {
      PartnerBackRequest(
        id: UUID(uuidString: "0B5C6E7F-4444-4A2A-8C8B-1A2B3C4D5E13") ?? UUID(), direction: .outgoing,
        displayName: "Jo", createdAt: clockNow - 7200, expiresAt: clockNow - 7200 + 7 * day)
    }

    /// P9 as the protected user Alex (partner Sam), who also supports Jo and Kim.
    static func requestsStore(_ state: RequestsState) -> RequestsStore {
      let model = model(.partnerFor)
      switch state {
      case .list:
        model.debugSeedRequests(incoming: [unlockRequest, gamblingChangeRequest])
      case .partnerBack:
        model.debugSeedRequests(incoming: [unlockRequest], partnerBack: [incomingPartnerBack])
      case .empty:
        model.debugSeedRequests()
      case .offline:
        model.debugSeedRequests(incoming: [unlockRequest], error: .offline)
      }
      return RequestsStore(app: model)
    }

    /// P1-AskedBack: supporter Alex (no partner of his own) after "Ask Jo to be my partner too".
    static func askedBackModel(ended: PartnerBackEnded? = nil) -> AppModel {
      let model = model(.supporter)
      model.debugSeedRequests(
        partnerBack: ended == nil ? [outgoingPartnerBack] : [], ended: ended)
      return model
    }
  }
#endif
