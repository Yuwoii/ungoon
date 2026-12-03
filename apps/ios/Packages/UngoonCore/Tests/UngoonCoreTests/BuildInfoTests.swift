import Testing

@testable import UngoonCore

@Test func productNameIsWorkingName() {
  #expect(BuildInfo.product == "Ungoon")
}

@Test func phaseZeroUntilAppleAccountExists() {
  #expect(BuildInfo.phase == 0)
  #expect(BuildInfo.provisionalBundleIDPrefix == "ch.phish.ungoon")
}
