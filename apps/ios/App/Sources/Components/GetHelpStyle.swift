/// `GetHelpButton` styles (SO-1, wireframes §2.1): the same label and destination everywhere. `prominent` is the Ember
/// pill (M1, M7-Denied, T6); `link` is a row or text link (M1-Supporter, where it is drawn smaller but never hidden;
/// M2; M7; T1). Pure value type, so stores can choose it (Linux-checked).
nonisolated enum GetHelpStyle: Sendable, Hashable {
  case prominent, link
}
