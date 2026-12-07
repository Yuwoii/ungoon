// Step 7 slice 0: Safari blocker spike debug screen (throw-away, owner testing only, not translated).
import SwiftUI

struct SafariSpikeView: View {
  @State private var store = SafariSpikeStore()
  @Environment(\.scenePhase) private var scenePhase

  var body: some View {
    Form {
      Section {
        LabeledContent {
          Text(verbatim: store.stateText)
        } label: {
          Text(verbatim: "isEnabled")
        }
        Button {
          Task { await store.refreshState(reason: "button") }
        } label: {
          Text(verbatim: "Read state")
        }
        Toggle(isOn: $store.isPolling) {
          Text(verbatim: "Poll every 2 s (logs changes)")
        }
        Button {
          Task { await store.openSetup() }
        } label: {
          Text(verbatim: "Open setup")
        }
      } header: {
        Text(verbatim: "State")
      }
      Section {
        Picker(selection: $store.shape) {
          ForEach(SafariSpikeShape.allCases, id: \.self) {
            Text(verbatim: "Shape \($0.rawValue)").tag($0)
          }
        } label: {
          Text(verbatim: "Shape")
        }
        .pickerStyle(.segmented)
        Picker(selection: $store.size) {
          ForEach(SafariSpikeSize.allCases, id: \.self) { Text(verbatim: $0.label).tag($0) }
        } label: {
          Text(verbatim: "Size")
        }
        .pickerStyle(.segmented)
        Button {
          Task { await store.buildAndReload() }
        } label: {
          Text(verbatim: "Build + reload")
        }
        Button {
          Task { await store.reloadTwentyTimes() }
        } label: {
          Text(verbatim: "Reload 20× (takes about 1 min)")
        }
        Button {
          Task { await store.removeRulesAndReload() }
        } label: {
          Text(verbatim: "Remove rules (canary only)")
        }
      } header: {
        Text(verbatim: "Rules")
      }
      Section {
        Picker(selection: $store.probeMode) {
          ForEach(SafariSpikeProbeMode.allCases, id: \.self) { Text(verbatim: $0.rawValue).tag($0) }
        } label: {
          Text(verbatim: "Probe")
        }
        .pickerStyle(.segmented)
        Button {
          Task { await store.testNow(times: 1) }
        } label: {
          Text(verbatim: "Test now")
        }
        Button {
          Task { await store.testNow(times: 10) }
        } label: {
          Text(verbatim: "Test now ×10")
        }
        Button {
          store.lockedPhoneTest()
        } label: {
          Text(verbatim: "Locked-phone test (tap, then lock for 40 s)")
        }
        Button {
          store.scheduleBackgroundTest()
        } label: {
          Text(verbatim: "Schedule background test")
        }
      } header: {
        Text(verbatim: "Canary and background")
      }
      Section {
        if store.isBusy { ProgressView() }
        ForEach(Array(store.lines.enumerated()), id: \.offset) { _, line in
          Text(verbatim: line).font(.caption.monospaced())
        }
        Button {
          store.copyLog()
        } label: {
          Text(verbatim: "Copy whole log")
        }
        ShareLink(item: store.logURL) {
          Text(verbatim: "Share log file")
        }
        Button(role: .destructive) {
          store.clearLog()
        } label: {
          Text(verbatim: "Clear log")
        }
      } header: {
        Text(verbatim: "Log (newest first)")
      }
    }
    .disabled(store.isBusy)
    .navigationTitle(Text(verbatim: "Safari blocker spike"))
    .task {
      store.logDevice()
      await store.refreshState(reason: "screen opened")
    }
    .task(id: store.isPolling) {
      if store.isPolling { await store.poll() }
    }
    .onChange(of: scenePhase) { _, phase in
      if phase == .active {
        Task { await store.refreshState(reason: "foreground") }
      } else if phase == .background {
        store.note("App went to background")
      }
    }
  }
}
