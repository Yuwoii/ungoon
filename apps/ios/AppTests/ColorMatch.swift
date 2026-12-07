import SwiftUI

/// Two colours are the same when they resolve to the same value in light and dark. Hearth tokens are dynamic colours
/// (`Color.brand`), and two instances of one token are not `==` as `Color` values.
func sameColor(_ lhs: Color?, _ rhs: Color?) -> Bool {
  guard let lhs, let rhs else { return lhs == nil && rhs == nil }
  return [ColorScheme.light, .dark].allSatisfy { scheme in
    var environment = EnvironmentValues()
    environment.colorScheme = scheme
    return lhs.resolve(in: environment) == rhs.resolve(in: environment)
  }
}
