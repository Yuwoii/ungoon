import SwiftUI
import UngoonCore

/// X2 · "Get through the urge · 10 min" (SO-2): countdown, breathing guide, a prompt that changes every 2 min and
/// promises nothing, and a visible "Stop" at any time (no shaming; it still asks X3). The 10-minute length is an
/// assumption (`AppModel.urgeTimerSeconds`). The countdown text updates every second; VoiceOver hears whole minutes
/// only.
struct UrgeGuideView: View {
  let store: GetHelpStore
  /// GetHelpView's phase header focus: the countdown takes VoiceOver focus when X2 appears.
  let headerFocus: AccessibilityFocusState<Bool>.Binding
  /// The countdown follows Dynamic Type (64 pt at the default size).
  @ScaledMetric(relativeTo: .largeTitle) private var clockSize: CGFloat = 64

  var body: some View {
    TimelineView(.periodic(from: .now, by: 1)) { context in
      let now = store.app.now
      let left = store.secondsRemaining(at: now)
      VStack(spacing: 24) {
        Text(verbatim: Fmt.clock(seconds: left))
          .font(.system(size: clockSize, weight: .light, design: .rounded).monospacedDigit())
          .lineLimit(1)
          .minimumScaleFactor(0.5)
          .frame(maxWidth: .infinity)
          .accessibilityLabel(Text(store.accessibilityRemaining(at: now)))
          .accessibilityFocused(headerFocus)
          // X2-Done: "Ten minutes are up." says it; "0 minutes left" would only repeat it.
          .accessibilityHidden(left == 0)
        if left == 0 {
          Text("Ten minutes are up.")
            .font(.title3.bold())
            .multilineTextAlignment(.center)
            .accessibilityAddTraits(.isHeader)
          PrimaryButton(title: String(localized: "Continue"), action: store.finishGuide)
        } else {
          if store.app.sosTimerResumed {
            Text("Welcome back. The timer kept going while you were away.")
              .multilineTextAlignment(.center)
              .foregroundStyle(.secondaryText)
          }
          BreathingGuide(date: context.date)
          Text(store.prompt(at: now))
            .font(.title3)
            .multilineTextAlignment(.center)
          // Its own visible title is its label ("Stop"); the cover's x is "Stop the guide".
          SecondaryButton(title: String(localized: "Stop"), action: store.stop)
        }
        if store.showsLookAtWhy {
          // A quiet link (Step 6, wireframes X2): pushes X4; nothing plays by itself.
          Button(action: store.lookAtWhy) {
            Text("Look at my why")
              .font(.subheadline)
              .frame(minHeight: 44)
          }
          .accessibilityHint(Text("Opens your why. Never uploaded."))
        }
      }
      .frame(maxWidth: .infinity)
      // X2-Done: told once, so someone breathing with their eyes closed hears it (VoiceOver).
      .onChange(of: left == 0) { _, done in
        // The cover's x follows the countdown too (it leaves at 0); it is drawn outside this timeline.
        store.guideClockChanged()
        if done {
          AccessibilityNotification.Announcement(String(localized: "Ten minutes are up.")).post()
        }
      }
    }
    .onAppear {
      store.guideAppeared()
      headerFocus.wrappedValue = true
    }
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("X2-Running") { GetHelpView(store: PreviewData.helpStore(.sosRunning)) }
  #Preview("X2-Resumed") { GetHelpView(store: PreviewData.helpStore(.sosResumed)) }
  #Preview("X2-Done") { GetHelpView(store: PreviewData.helpStore(.sosDone)) }
  #Preview("X2-Running · why filled") {
    GetHelpView(store: PreviewData.helpStore(.whyMedia, phase: .guide))
  }
  #Preview("X2-Running · AX5") {
    GetHelpView(store: PreviewData.helpStore(.sosRunning)).dynamicTypeSize(.accessibility5)
  }
#endif
