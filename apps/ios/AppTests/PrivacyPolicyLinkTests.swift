import Foundation
import Testing

@testable import Ungoon

/// R2-3: the T7 "Privacy policy" row reads one Info.plist value (`UngoonPrivacyPolicyURL`, from the build setting
/// `UNGOON_PRIVACY_POLICY_URL`). Empty today, so there is no row and never placeholder text; R2-12 sets the value.
@Suite struct PrivacyPolicyLinkTests {
  private func link(_ value: Any) -> URL? {
    PrivacyPolicyLink.url(info: [PrivacyPolicyLink.infoKey: value])
  }

  @Test func emptyMissingOrUnexpandedMeansNoRow() {
    #expect(PrivacyPolicyLink.url(info: nil) == nil)
    #expect(PrivacyPolicyLink.url(info: [:]) == nil)
    #expect(link("") == nil)
    #expect(link("  ") == nil)
    #expect(link("$(UNGOON_PRIVACY_POLICY_URL)") == nil)
    #expect(link(42) == nil)
  }

  @Test func onlyAbsoluteHTTPSCounts() {
    #expect(link("http://example.org/privacy") == nil)
    #expect(link("privacy.html") == nil)
    #expect(link("https:///privacy") == nil)
    let found = link(" https://example.org/privacy\n")
    #expect(found?.absoluteString == "https://example.org/privacy")
  }
}
