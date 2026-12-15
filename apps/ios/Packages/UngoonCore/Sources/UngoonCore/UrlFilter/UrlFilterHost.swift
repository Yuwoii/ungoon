import Foundation

/// Why a text is not a usable host or key. A reason, never the text (callers may count reasons, D7).
public enum UrlFilterHostRejection: String, Error, Sendable, Hashable, CaseIterable {
  /// Not a domain name: empty, a single label, an IP address, a character outside letters / digits / hyphen, a
  /// label too long, a bad `xn--` label.
  case invalid
  /// Contains `ß`, `ς`, ZWJ or ZWNJ: IDNA 2003 (the pipeline's Python codec) and IDNA 2008 / UTS 46 (Safari) map
  /// them differently. Never guessed: held, like `scripts/safari-blocker/pipeline.py`.
  case idnaAmbiguous
  /// The top-level domain is not in the ICANN part of the Public Suffix List.
  case unknownTld
  /// The whole host is a public suffix (`co.uk`, `github.io`): a key there would block every site under it.
  case publicSuffix
}

/// Host canonicalisation for the URL filter (plan 08 §5 step 3): lowercase, IDNA to Punycode, no trailing dot.
/// The subset of UTS 46 implemented here is deliberately strict: compatibility mapping (NFKC), lowercase, the
/// ideographic full stops as dots; any scalar that is not a letter, a mark or a decimal digit is refused, and so
/// are the four deviation characters. Bidi and CONTEXTJ rules are not implemented, so text that would need them
/// is refused, never passed. Shared vectors with the pipeline: `scripts/url-filter/testdata/host-vectors.tsv`.
public enum UrlFilterHost {
  static let deviations: Set<Unicode.Scalar> = ["\u{00DF}", "\u{03C2}", "\u{200C}", "\u{200D}"]
  static let maxHostLength = 253
  static let maxLabelLength = 63

  /// One host (no scheme, path or port) → its canonical ASCII form.
  public static func canonical(_ input: String) -> Result<String, UrlFilterHostRejection> {
    var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return .failure(.invalid) }
    // Ideographic full stop, fullwidth full stop, halfwidth ideographic full stop (UTS 46 maps them to ".").
    text = String(
      String.UnicodeScalarView(
        text.unicodeScalars.map { ["\u{3002}", "\u{FF0E}", "\u{FF61}"].contains($0) ? "." : $0 }))
    if !text.unicodeScalars.allSatisfy(\.isASCII) {
      text = text.precomposedStringWithCompatibilityMapping
    }
    // Capital sigma lowercases to σ or ς depending on the platform's context rules: refused, never guessed.
    if text.unicodeScalars.contains("\u{03A3}") { return .failure(.idnaAmbiguous) }
    text = text.lowercased()
    if text.unicodeScalars.contains(where: { deviations.contains($0) }) {
      return .failure(.idnaAmbiguous)
    }
    if text.hasSuffix(".") { text.removeLast() }
    guard !text.isEmpty, text.utf8.count <= 1024 else { return .failure(.invalid) }
    let labels = text.split(separator: ".", omittingEmptySubsequences: false)
    guard labels.count >= 2 else { return .failure(.invalid) }
    var ascii: [String] = []
    ascii.reserveCapacity(labels.count)
    for label in labels {
      switch canonicalLabel(String(label)) {
      case .success(let value): ascii.append(value)
      case .failure(let reason): return .failure(reason)
      }
    }
    let host = ascii.joined(separator: ".")
    // An all-digit last label is an IP address.
    guard host.utf8.count <= maxHostLength,
      let tld = ascii.last, tld.contains(where: \.isLetter)
    else { return .failure(.invalid) }
    return .success(host)
  }

  /// One label (already lowercased and compatibility-mapped) → ASCII.
  static func canonicalLabel(_ label: String) -> Result<String, UrlFilterHostRejection> {
    guard !label.isEmpty else { return .failure(.invalid) }
    if label.unicodeScalars.allSatisfy(\.isASCII) {
      guard isLDH(label) else { return .failure(.invalid) }
      if label.hasPrefix("xn--") {
        // An encoded label must decode to text that needed encoding and must encode back to itself.
        guard let decoded = Punycode.decode(String(label.dropFirst(4))),
          !decoded.unicodeScalars.allSatisfy(\.isASCII)
        else { return .failure(.invalid) }
        if decoded.unicodeScalars.contains(where: { deviations.contains($0) }) {
          return .failure(.idnaAmbiguous)
        }
        guard case .success(let again) = canonicalLabel(decoded), again == label else {
          return .failure(.invalid)
        }
      }
      return .success(label)
    }
    let scalars = label.unicodeScalars
    guard let first = scalars.first, !isMark(first) else { return .failure(.invalid) }
    for scalar in scalars where !scalar.isASCII {
      guard isAllowedNonASCII(scalar) else { return .failure(.invalid) }
    }
    guard scalars.filter(\.isASCII).allSatisfy({ isLDHScalar($0) }),
      let encoded = Punycode.encode(label)
    else { return .failure(.invalid) }
    let result = "xn--" + encoded
    guard isLDH(result) else { return .failure(.invalid) }
    return .success(result)
  }

  /// Letters, digits, hyphens; 1…63 bytes; no hyphen at either end.
  static func isLDH(_ label: String) -> Bool {
    let bytes = label.utf8
    guard (1...maxLabelLength).contains(bytes.count), bytes.first != 0x2D, bytes.last != 0x2D else {
      return false
    }
    return label.unicodeScalars.allSatisfy(isLDHScalar)
  }

  static func isLDHScalar(_ scalar: Unicode.Scalar) -> Bool {
    switch scalar.value {
    case 0x61...0x7A, 0x30...0x39, 0x2D: true
    default: false
    }
  }

  static func isMark(_ scalar: Unicode.Scalar) -> Bool {
    switch scalar.properties.generalCategory {
    case .nonspacingMark, .spacingMark, .enclosingMark: true
    default: false
    }
  }

  static func isAllowedNonASCII(_ scalar: Unicode.Scalar) -> Bool {
    switch scalar.properties.generalCategory {
    case .lowercaseLetter, .otherLetter, .modifierLetter, .nonspacingMark, .spacingMark,
      .decimalNumber:
      true
    default: false
    }
  }

  /// The host part of a link or of a typed address (`https://user@Bücher.de:443/x?y` → `bücher.de`, not yet
  /// canonical). nil for an IPv6 literal or when no host is left. Device-only (D7).
  public static func hostPart(of link: String) -> String? {
    var text = link.trimmingCharacters(in: .whitespacesAndNewlines)
    if let scheme = text.range(of: "://") {
      text = String(text[scheme.upperBound...])
    } else if text.hasPrefix("//") {
      text.removeFirst(2)
    }
    if let end = text.firstIndex(where: { "/?#\\".contains($0) }) {
      text = String(text[..<end])
    }
    if let at = text.lastIndex(of: "@") {
      text = String(text[text.index(after: at)...])
    }
    guard !text.contains("["), !text.contains("]") else { return nil }
    if let colon = text.firstIndex(of: ":") {
      text = String(text[..<colon])
    }
    return text.isEmpty ? nil : text
  }
}
