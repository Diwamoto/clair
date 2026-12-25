import Foundation

/// Text made ready to be searched many times: case, width and diacritics are folded away once, then a word is looked for
/// byte by byte. Folding again on every search took seconds over a year of past chats.
struct SearchText: Sendable {
  private let bytes: [UInt8]

  init(_ text: String) {
    bytes = Array(text.folding(options: [.caseInsensitive, .widthInsensitive, .diacriticInsensitive], locale: nil).utf8)
  }

  /// The space-separated words of what was typed.
  static func words(_ query: String) -> [SearchText] { query.split(whereSeparator: \.isWhitespace).map { SearchText(String($0)) } }

  func contains(_ word: SearchText) -> Bool {
    guard !word.bytes.isEmpty else { return true }
    return bytes.withUnsafeBytes { a in
      word.bytes.withUnsafeBytes { b in
        guard let text = a.baseAddress, let sought = b.baseAddress else { return false }
        return memmem(text, a.count, sought, b.count) != nil
      }
    }
  }
}
