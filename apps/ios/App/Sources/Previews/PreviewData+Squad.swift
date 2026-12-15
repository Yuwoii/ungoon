import Foundation
import UngoonCore

// Canned K1–K6 squad states (vault 06 Wireframes §7a) for #Preview and AppTests only: never in Release builds.
// The squad data is the fake squad backend's shape (`SquadOverview`), seeded straight into a `SquadStore`.
#if DEBUG
  extension PreviewData {
    enum SquadState: Hashable {
      case loading, none, removed, forming, active, activeAnswered, weekComplete, offline, error
    }

    static let squadMe = UUID(uuidString: "5D0F7A52-8A3E-4F0E-B7A4-2A9C3E1D6B11") ?? UUID()
    static let squadJo = UUID(uuidString: "5D0F7A52-8A3E-4F0E-B7A4-2A9C3E1D6B12") ?? UUID()
    static let squadKim = UUID(uuidString: "5D0F7A52-8A3E-4F0E-B7A4-2A9C3E1D6B13") ?? UUID()
    static let squadSam = UUID(uuidString: "5D0F7A52-8A3E-4F0E-B7A4-2A9C3E1D6B14") ?? UUID()

    /// The Monday of the previews' current week.
    static var squadWeek: LocalDay { SquadWeek.start(containing: clockNow, in: .current) }

    /// P1 / T1 with the squad entry "Alex's squad · 4 people".
    static func squadMemberModel() -> AppModel {
      let model = PreviewData.model(.partnerFor)
      model.setSquadMembership(true)
      model.setSquadSummary(SquadSummary(activeSquad(answered: false)))
      return model
    }

    /// K1-Forming: Alex (owner, me) and Sam.
    static var formingSquad: SquadOverview {
      SquadOverview(
        phase: .forming, role: .owner, memberCount: 2, streakWeeks: nil, bestStreakWeeks: nil,
        nextOwnerID: squadSam,
        members: [
          SquadMemberSummary(
            id: squadMe, displayName: "Alex", role: .owner, isMe: true, checkedIn: nil, mood: nil,
            overallStreak: nil, needsEncouragement: false),
          SquadMemberSummary(
            id: squadSam, displayName: "Sam", role: .member, isMe: false, checkedIn: nil, mood: nil,
            overallStreak: nil, needsEncouragement: false),
        ])
    }

    /// K1-Active as drawn: Alex (owner, me), Jo (Good), Kim (not yet, no streak), Sam (Rough, shared). Moods and the
    /// encouragement line only once I answered (`answered`).
    static func activeSquad(answered: Bool, everyone: Bool = false) -> SquadOverview {
      SquadOverview(
        phase: .active, role: .owner, memberCount: 4, streakWeeks: everyone ? 4 : 3, bestStreakWeeks: 4,
        lastCompleteWeek: everyone ? squadWeek : nil, nextOwnerID: squadJo,
        members: [
          SquadMemberSummary(
            id: squadMe, displayName: "Alex", role: .owner, isMe: true, checkedIn: answered || everyone,
            mood: nil, overallStreak: 12, needsEncouragement: false),
          SquadMemberSummary(
            id: squadJo, displayName: "Jo", role: .member, isMe: false, checkedIn: true,
            mood: answered ? .good : nil, overallStreak: 30, needsEncouragement: false),
          SquadMemberSummary(
            id: squadKim, displayName: "Kim", role: .member, isMe: false, checkedIn: everyone,
            mood: nil, overallStreak: nil, needsEncouragement: false),
          SquadMemberSummary(
            id: squadSam, displayName: "Sam", role: .member, isMe: false, checkedIn: true,
            mood: answered ? .rough : nil, overallStreak: 5, needsEncouragement: answered),
        ])
    }

    static func squadStore(_ state: SquadState) -> SquadStore {
      let model = PreviewData.model(.soloSocial)
      model.setAccount(alex)
      switch state {
      case .loading: return SquadStore(app: model, phase: .loading)
      case .none: return SquadStore(app: model, phase: .none)
      case .removed: return SquadStore(app: model, phase: .removed)
      case .forming: return SquadStore(app: model, phase: .forming(formingSquad))
      case .active:
        return SquadStore(
          app: model, phase: .active(activeSquad(answered: false)),
          sharing: SquadSharing(shareStreak: true, shareAnswer: false))
      case .activeAnswered:
        return SquadStore(
          app: model, phase: .active(activeSquad(answered: true)),
          sharing: SquadSharing(shareStreak: true, shareAnswer: true), answer: .good)
      case .weekComplete:
        return SquadStore(
          app: model, phase: .active(activeSquad(answered: true, everyone: true)), answer: .good)
      case .offline:
        return SquadStore(
          app: model, phase: .active(activeSquad(answered: true)), answer: .good, lastError: .offline)
      case .error: return SquadStore(app: model, phase: .failed(.server))
      }
    }

    static var squadInvite: SquadInvite {
      SquadInvite(code: "K7P2XQ9M", expiresAt: clockNow + 24 * 3600)
    }
  }
#endif
