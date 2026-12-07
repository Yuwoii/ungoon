import SwiftUI
import UngoonCore

/// The FL-01b gate's sheet: O2-PreAlert → O2-Requesting / O2-Fake / O2-Error (`O2AuthorizationView`, reused) →
/// O3-Denied (`O3DeniedContent`, reused, with "Back to Home") → O3-Resume (access turned on in Settings meanwhile;
/// "Continue with {Module}" / "Not now").
/// The host keeps it up until `ScreenTimeAccessGate.requestJustInTime` has returned; a swipe calls
/// `sheetDismissed()` through the host's binding.
struct ScreenTimeAccessGateView: View {
  let gate: ScreenTimeAccessGate
  @Environment(\.scenePhase) private var scenePhase

  var body: some View {
    Group {
      switch gate.phase {
      case .preAlert:
        O2PreAlertView(gate: gate)
      case .authorizing:
        O2AuthorizationView(store: gate.authorization, onBackToHome: gate.backFromError)
      case .denied:
        ScrollView {
          O3DeniedContent(
            onTryAgain: { Task { await gate.tryAgain() } },
            secondaryTitle: String(localized: "Back to Home"),
            onSecondary: gate.backFromDenied
          )
          .padding()
        }
        .hearthGround()
      case .resumed:
        ScrollView {
          // Two buttons by design (the one-button rule is for the pre-alert only): "Not now" is the visible way
          // out, also for VoiceOver users.
          VStack(alignment: .leading, spacing: 16) {
            StatusBanner(kind: .success, title: gate.resumeTitle)
            Text(gate.resumeBody)
            PrimaryButton(title: gate.resumeContinueTitle, action: gate.resumeSetup)
            SecondaryButton(title: String(localized: "Not now"), action: gate.notNow)
          }
          .padding()
        }
        .hearthGround()
      case .idle:
        ProgressView()
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .hearthGround()
      }
    }
    // Never under Apple's own prompt.
    .interactiveDismissDisabled(gate.blocksDismiss)
    // O3-Resume (ON-3): access may have been turned on in Settings while O3-Denied was up.
    .onChange(of: scenePhase) { _, phase in
      if phase == .active { Task { await gate.recheckAccess() } }
    }
  }
}

/// O2-PreAlert (ON-1, ON-2): the honesty text and exactly **one** button, "Continue" (HIG Privacy). No close or
/// cancel control; swiping the sheet down returns to Home with nothing saved (`.cancelled`, 05 User Flows Q13).
struct O2PreAlertView: View {
  let gate: ScreenTimeAccessGate

  var body: some View {
    // Scrolls when the content is taller than the sheet (largest type sizes); centred otherwise.
    FitOrScroll {
      VStack(alignment: .leading, spacing: 16) {
        HeroSymbol(name: "hand.raised")
        Text(gate.preAlertTitle)
          .font(.title2.bold())
          .accessibilityAddTraits(.isHeader)
        Text(gate.preAlertHonesty)
        Text(gate.preAlertNext).foregroundStyle(.secondaryText)
        ForEach(gate.preAlertActions, id: \.self) { title in
          PrimaryButton(title: title) { Task { await gate.continueTapped() } }
        }
      }
      .padding()
    }
    // Fill the sheet before painting: the non-scrolling branch is only as tall as its content, and the sheet's own
    // ground is system white / black, not Oat / #1E1916 (§2.2), so the ground would change mid-flow at O3-Denied.
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .hearthGround()
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  /// A gate that is waiting at `phase` (the request is started and left open; previews only).
  @MainActor
  private func previewGate(_ phase: ScreenTimeAccessGate.Phase) -> ScreenTimeAccessGate {
    let gate = ScreenTimeAccessGate(app: PreviewData.model(.start))
    Task {
      _ = await gate.requestJustInTime(moduleName: "Gambling")
    }
    Task {
      switch phase {
      case .authorizing: await gate.continueTapped()
      case .denied:
        await gate.continueTapped()
        await gate.authorization.fakeAnswer(.deny)
      case .resumed:
        await gate.continueTapped()
        await gate.authorization.fakeAnswer(.deny)
        await gate.app.env.fakeScreenTime?.simulateApprovalInSettings()
        await gate.recheckAccess()
      default: break
      }
    }
    return gate
  }

  #Preview("O2-PreAlert") {
    ScreenTimeAccessGateView(gate: previewGate(.preAlert))
  }

  #Preview("O2-Gate-Fake") {
    ScreenTimeAccessGateView(gate: previewGate(.authorizing))
  }

  #Preview("O3-Denied-Sheet") {
    ScreenTimeAccessGateView(gate: previewGate(.denied))
  }

  #Preview("O3-Resume") {
    ScreenTimeAccessGateView(gate: previewGate(.resumed))
  }
#endif
