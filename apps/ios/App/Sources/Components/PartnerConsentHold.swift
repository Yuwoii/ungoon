import SwiftUI

/// PA-8: while a sheet, cover, dialog or picker of ours is up, P10 over the whole app waits (`AppModel.openSheets`);
/// it is offered again once the last one has closed. The model comes from `RootView` through the environment, which
/// reaches every sheet; without one (previews) nothing happens.
extension View {
  /// On the root view of a sheet's or cover's content.
  func holdsPartnerConsent() -> some View { modifier(PartnerConsentSheetHold()) }

  /// On the presenter of something without a view of its own (a dialog, an alert, the photo picker).
  func holdsPartnerConsent(while isPresented: Bool) -> some View {
    modifier(PartnerConsentDialogHold(isPresented: isPresented))
  }
}

private struct PartnerConsentSheetHold: ViewModifier {
  @Environment(AppModel.self) private var app: AppModel?
  @State private var id = UUID()

  func body(content: Content) -> some View {
    content
      .onAppear { app?.sheetOpened(id) }
      .onDisappear { app?.sheetClosed(id) }
  }
}

private struct PartnerConsentDialogHold: ViewModifier {
  let isPresented: Bool
  @Environment(AppModel.self) private var app: AppModel?
  @State private var id = UUID()

  func body(content: Content) -> some View {
    content
      .onChange(of: isPresented) { _, isUp in
        if isUp { app?.sheetOpened(id) } else { app?.sheetClosed(id) }
      }
      .onDisappear { app?.sheetClosed(id) }
  }
}
