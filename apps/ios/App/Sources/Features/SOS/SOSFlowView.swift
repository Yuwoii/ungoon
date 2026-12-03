import SwiftUI
import UngoonCore

/// X1–X3, X5 · SOS (full-screen cover). X4 and X6 are pushed. Works offline (SO-2).
struct SOSFlowView: View {
  @State private var store: SOSStore
  @Environment(\.dismiss) private var dismiss

  init(store: SOSStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          switch store.phase {
          case .hub: hub
          case .timer: X2UrgeTimerView(store: store)
          case .checkOut: checkOut
          case .saved: saved
          case .ping: pingResult
          }
        }
        .padding()
      }
      .toolbar {
        if store.phase != .checkOut {
          ToolbarItem(placement: .cancellationAction) {
            Button {
              if store.phase == .timer {
                store.finishTimer()
              } else {
                close()
              }
            } label: {
              Image(systemName: "xmark").frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityLabel(store.phase == .timer ? Text("End timer") : Text("Close SOS"))
          }
        }
      }
    }
  }

  private func close() {
    store.close()
    dismiss()
  }

  // MARK: X1

  @ViewBuilder private var hub: some View {
    Text("You're here. That's the hard part done.")
      .font(.largeTitle.bold())
      .accessibilityAddTraits(.isHeader)
      .padding(.vertical, 24)
    PrimaryButton(title: String(localized: "Ride it out · 10 minutes"), action: store.startTimer)
    NavigationLink {
      X4WhyView(store: WhyStore(app: store.app))
    } label: {
      Text("Read your why").frame(maxWidth: .infinity, minHeight: 44)
    }
    .buttonStyle(.bordered)
    .controlSize(.large)
    if store.canPing {
      SecondaryButton(title: store.pingTitle, isEnabled: !store.isPinging) {
        Task { await store.ping() }
      }
    } else {
      Button {
        store.addPartner()
        dismiss()
      } label: {
        Text("Add a partner to ping someone").frame(maxWidth: .infinity, minHeight: 44)
      }
    }
    if store.showsHelplines {
      NavigationLink {
        X6HelplinesView()
      } label: {
        Text("Talk to someone (helplines)").frame(maxWidth: .infinity, minHeight: 44)
      }
      .buttonStyle(.bordered)
      .controlSize(.large)
    }
  }

  // MARK: X3

  @ViewBuilder private var checkOut: some View {
    Text("How's the urge now?").font(.title2.bold()).accessibilityAddTraits(.isHeader)
    HStack(spacing: 8) {
      ForEach(Array(SOSStore.ratings), id: \.self) { value in
        Button {
          store.rate(value)
        } label: {
          Text(verbatim: String(value))
            .font(.title2.monospacedDigit())
            .frame(maxWidth: .infinity, minHeight: 56)
        }
        .buttonStyle(.bordered)
        .accessibilityLabel(Text(store.ratingLabel(value)))
      }
    }
    HStack {
      Text("gone")
      Spacer()
      Text("still strong")
    }
    .font(.caption)
    .foregroundStyle(.secondary)
    .accessibilityHidden(true)
    Text("Only you see this.").foregroundStyle(.secondary)
    Button {
      store.rate(nil)
    } label: {
      Text("Skip").frame(maxWidth: .infinity, minHeight: 44)
    }
  }

  // MARK: X3-Saved

  @ViewBuilder private var saved: some View {
    StatusBanner(kind: .success, title: store.savedLine)
    PrimaryButton(title: String(localized: "Back home"), action: close)
    SecondaryButton(title: String(localized: "Ride it out again"), action: store.startTimer)
  }

  // MARK: X5

  @ViewBuilder private var pingResult: some View {
    if case .ping(let result) = store.phase {
      StatusBanner(kind: result == .sent ? .success : .warning, title: store.pingMessage)
    }
    PrimaryButton(title: String(localized: "Ride it out · 10 minutes"), action: store.startTimer)
    SecondaryButton(title: String(localized: "Back to SOS")) { store.phase = .hub }
  }
}

/// X2 · 10-minute urge timer. The countdown text updates every second; VoiceOver hears whole minutes only.
struct X2UrgeTimerView: View {
  let store: SOSStore
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    TimelineView(.periodic(from: .now, by: 1)) { context in
      let now = store.app.now
      let left = store.secondsRemaining(at: now)
      VStack(spacing: 24) {
        Text(verbatim: Fmt.clock(seconds: left))
          .font(.system(size: 64, weight: .light, design: .rounded).monospacedDigit())
          .frame(maxWidth: .infinity)
          .accessibilityLabel(Text(store.accessibilityRemaining(at: now)))
        if left == 0 {
          Text("Ten minutes. You rode it out.").font(.title3.bold())
          PrimaryButton(title: String(localized: "Continue"), action: store.finishTimer)
        } else {
          if store.app.sosTimerResumed {
            Text("Welcome back. The timer kept going while you were away.")
              .foregroundStyle(.secondary)
          }
          breathing(context.date)
          Text(store.prompt(at: now))
            .font(.title3)
            .multilineTextAlignment(.center)
          SecondaryButton(title: String(localized: "End early"), action: store.finishTimer)
        }
      }
      .frame(maxWidth: .infinity)
    }
    .onAppear(perform: store.timerAppeared)
  }

  /// 4 s in, 4 s out. With Reduce Motion the circle becomes text.
  @ViewBuilder private func breathing(_ date: Date) -> some View {
    let breathingIn = Int(date.timeIntervalSinceReferenceDate / 4).isMultiple(of: 2)
    if reduceMotion {
      Text(breathingIn ? String(localized: "In…") : String(localized: "Out…"))
        .font(.title2)
    } else {
      Circle()
        .fill(.tint.opacity(0.25))
        .frame(width: 160, height: 160)
        .scaleEffect(breathingIn ? 1.0 : 0.6)
        .animation(.easeInOut(duration: 4), value: breathingIn)
        .overlay {
          Text(breathingIn ? String(localized: "breathe in") : String(localized: "breathe out"))
        }
        .accessibilityHidden(true)
    }
  }
}

/// X4 · My why.
struct X4WhyView: View {
  @State private var store: WhyStore

  init(store: WhyStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    List {
      switch store.variant {
      case .empty:
        EmptyStateView(
          symbol: "heart.text.square",
          title: String(localized: "No why note yet."),
          message: String(localized: "A few words now help a lot later."),
          actionTitle: String(localized: "Write one"), action: { store.begin(.general) })
      case .view:
        Section {
          if store.app.whyNote.isEmpty {
            Button {
              store.begin(.general)
            } label: {
              Text("Write your why")
            }
          } else {
            Text(verbatim: "“\(store.app.whyNote)”").font(.title3)
          }
        }
        ForEach(store.moduleNotes) { note in
          Section {
            Text(verbatim: "“\(note.text)”")
            Button {
              store.begin(.module(note.slot))
            } label: {
              Text("Edit")
            }
            .accessibilityLabel(Text("Edit the note for \(note.name)"))
          } header: {
            Text(verbatim: note.name)
          }
        }
        if !store.modulesWithoutNote.isEmpty {
          Section {
            ForEach(store.modulesWithoutNote) { module in
              Button {
                store.begin(.module(module.id))
              } label: {
                Text("Add a note for \(ModuleText.name(module))").frame(minHeight: 44)
              }
            }
          } footer: {
            Text("Stays on this phone.")
          }
        }
      case .edit:
        EmptyView()
      }
    }
    .navigationTitle(Text("Your why"))
    .toolbar {
      if store.variant == .view, !store.app.whyNote.isEmpty {
        ToolbarItem(placement: .primaryAction) {
          Button {
            store.begin(.general)
          } label: {
            Text("Edit")
          }
          .accessibilityLabel(Text("Edit your why"))
        }
      }
    }
    .sheet(isPresented: isEditing) { WhyEditor(store: store) }
  }

  private var isEditing: Binding<Bool> {
    Binding(get: { store.editing != nil }, set: { if !$0 { store.cancel() } })
  }
}

/// X4-Edit.
struct WhyEditor: View {
  @Bindable var store: WhyStore

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 8) {
          TextField(text: $store.draft, axis: .vertical) { Text("Your why") }
            .lineLimit(6...14)
            .textFieldStyle(.roundedBorder)
            .accessibilityHint(Text("Never uploaded."))
          Text("\(String(store.count))/\(String(AppModel.whyLimit))")
            .font(.caption.monospacedDigit())
            .foregroundStyle(store.isTooLong ? Color.red : Color.secondary)
            .frame(maxWidth: .infinity, alignment: .trailing)
          if store.isTooLong {
            Text("That's over 1,000 characters.").font(.footnote).foregroundStyle(.red)
          }
          Text("Never uploaded.").font(.footnote).foregroundStyle(.secondary)
        }
        .padding()
      }
      .navigationTitle(Text(store.editTitle))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(action: store.cancel) { Text("Cancel") }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button(action: store.save) { Text("Save") }
            .disabled(store.isTooLong)
        }
      }
    }
  }
}

/// X6 · Gambling helplines (placeholders until verified).
struct X6HelplinesView: View {
  @Environment(\.openURL) private var openURL

  var body: some View {
    List {
      ForEach(Helpline.bundled) { line in
        Section {
          VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: line.name).font(.headline)
            Text(line.note).foregroundStyle(.secondary)
            HStack {
              if let phone = line.phone, let url = URL(string: "tel:\(phone)") {
                Button {
                  openURL(url)
                } label: {
                  Text("Call").frame(minHeight: 44)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel(Text("Call \(line.name)"))
              }
              if let website = line.website {
                Button {
                  openURL(website)
                } label: {
                  Text("Website").frame(minHeight: 44)
                }
                .buttonStyle(.bordered)
              }
            }
            if line.phone == nil && line.website == nil {
              Text("Contact details are added once they are verified.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
          }
        }
      }
      Section {
        Text("Swiss casino self-exclusion (Spielsperre) guide: coming in a later version.")
          .foregroundStyle(.secondary)
      }
    }
    .navigationTitle(Text("Talk to someone"))
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
#Preview("X1-Paired") { SOSFlowView(store: SOSStore(app: PreviewData.model(.protected))) }
#Preview("X1-Solo") { SOSFlowView(store: SOSStore(app: PreviewData.model(.soloSocial))) }
#Preview("X1-Gambling") {
  SOSFlowView(
    store: SOSStore(app: PreviewData.model(.protected), context: SOSContext(fromGambling: true)))
}
#Preview("X2-Running") { SOSFlowView(store: SOSStore(app: PreviewData.model(.sosRunning))) }
#Preview("X2-Resumed") { SOSFlowView(store: SOSStore(app: PreviewData.model(.sosResumed))) }
#Preview("X2-Done") { SOSFlowView(store: SOSStore(app: PreviewData.model(.sosDone))) }
#Preview("X3-Ask") {
  SOSFlowView(store: SOSStore(app: PreviewData.model(.protected), phase: .checkOut))
}
#Preview("X3-Saved") {
  SOSFlowView(store: SOSStore(app: PreviewData.model(.protected), phase: .saved))
}
#Preview("X4-Empty") {
  NavigationStack { X4WhyView(store: WhyStore(app: PreviewData.model(.protected))) }
}
#Preview("X4-View") {
  NavigationStack { X4WhyView(store: WhyStore(app: PreviewData.model(.whyFilled))) }
}
#Preview("X4-Edit") {
  WhyEditor(store: WhyStore(app: PreviewData.model(.whyFilled), editing: .general))
}
#Preview("X5-Sent") {
  SOSFlowView(store: SOSStore(app: PreviewData.model(.protected), phase: .ping(.sent)))
}
#Preview("X5-Queued") {
  SOSFlowView(store: SOSStore(app: PreviewData.model(.protected), phase: .ping(.queued)))
}
#Preview("X5-Throttled") {
  SOSFlowView(
    store: SOSStore(
      app: PreviewData.model(.protected),
      phase: .ping(.throttled(retryAt: FixedClock.reference + 540))))
}
#Preview("X6-Default") { NavigationStack { X6HelplinesView() } }
#endif
