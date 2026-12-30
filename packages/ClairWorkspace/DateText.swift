import Foundation

/// The date formats Clair reads and writes, whatever the user's region.
public enum DateText {
  // Set up once and only read afterwards, which Foundation's formatters allow from any thread.
  nonisolated(unsafe) private static let plain = ISO8601DateFormatter()
  nonisolated(unsafe) private static let fractional = {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return f
  }()

  /// `2026-12-31T02:00:00Z`.
  public static func iso(_ date: Date) -> String { plain.string(from: date) }

  /// With or without fractional seconds: agents and their APIs write both.
  public static func date(iso text: String) -> Date? { fractional.date(from: text) ?? plain.date(from: text) }

  /// A formatter for a fixed `format` (`yyyy-MM-dd`) in local time.
  static func fixed(_ format: String) -> DateFormatter {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = format
    return f
  }
}
