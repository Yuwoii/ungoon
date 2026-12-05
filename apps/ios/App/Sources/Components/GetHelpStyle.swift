/// `GetHelpButton` sizes (SO-1): the same label and destination everywhere; `compact` is drawn smaller (M1-Supporter),
/// never hidden.
nonisolated enum GetHelpStyle: Sendable, Hashable {
  case regular, compact
}
