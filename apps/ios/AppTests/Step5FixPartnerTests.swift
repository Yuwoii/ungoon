import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Round 1 Step 5 fix round, Partner cluster: the store logic behind the P2-EmailSent and P7-SOS fixes.
@MainActor
@Suite("Step 5 fixes · Partner (P2-EmailSent, P7-SOS)")
struct Step5FixPartnerTests {
  private static let wordJoiner: Unicode.Scalar = "\u{2060}"
  private static let zeroWidthSpace: Unicode.Scalar = "\u{200B}"

  @Test("P2-EmailSent: the shown address breaks only after @ or a dot, nothing else changes")
  func unhyphenatedEmail() {
    let address = "you@example.com"
    let shown = SignInStore.unhyphenatedEmail(address)

    let plain = String(
      String.UnicodeScalarView(
        shown.unicodeScalars.filter { $0 != Self.wordJoiner && $0 != Self.zeroWidthSpace }))
    #expect(plain == address)
    // A break opportunity after "@" and after the one dot, nowhere else.
    #expect(shown.unicodeScalars.filter { $0 == Self.zeroWidthSpace }.count == 2)
    #expect(shown.contains("@\u{200B}e"))
    #expect(shown.contains(".\u{200B}c"))
    // Every other pair of neighbours is glued by a word joiner, so no hyphen can be added between them.
    #expect(shown.unicodeScalars.filter { $0 == Self.wordJoiner }.count == address.count - 1 - 2)
    #expect(!shown.hasSuffix("\u{2060}") && !shown.hasSuffix("\u{200B}"))
  }

  @Test("P2-EmailSent: an empty or one-character address stays as it is")
  func unhyphenatedEmailEdges() {
    #expect(SignInStore.unhyphenatedEmail("").isEmpty)
    #expect(SignInStore.unhyphenatedEmail("a") == "a")
  }

  @Test("P7-SOS: only a hard moment offers Message as the primary button")
  func sosMessageIsPrimary() {
    let model = PreviewData.model(.partnerFor)
    let store = AlertsStore(app: model, friend: PreviewData.friendJo)
    func alert(_ kind: PartnerAlertKind) -> PartnerAlert {
      PartnerAlert(id: UUID(), friendName: "Jo", kind: kind, at: model.now)
    }

    let sos = alert(.sos)
    #expect(store.messageIsPrimary(sos))
    #expect(store.offersMessage(sos))
    var others: [PartnerAlertKind] = [.revoked, .silent(hours: 36), .backOnline]
    others += [.restored, .unpaired]
    others.append(.weakened(slot: .gambling, from: .lockdown, to: .commit))
    for kind in others {
      #expect(!store.messageIsPrimary(alert(kind)))
    }
  }
}
