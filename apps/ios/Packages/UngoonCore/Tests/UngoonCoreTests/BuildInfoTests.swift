import Testing

@testable import UngoonCore

@Test func productNameIsWorkingName() {
  #expect(BuildInfo.product == "Loggout")
}

@Test func phaseOneWithFinalBundleIDPrefix() {
  #expect(BuildInfo.phase == 1)
  #expect(BuildInfo.bundleIDPrefix == "ch.phish.ungoon")
}
