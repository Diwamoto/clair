import SwiftUI

/// One entry of the 4-step type scale (`type` in `tokens.ts` / checklist
/// §2.2): a size/weight pair, independent of font family.
public struct TypeSpec: Sendable, Equatable {
  public let size: CGFloat
  public let weight: Font.Weight
  /// The CSS `font-weight` number the checklist gives, kept alongside
  /// `weight` so tests (and any caller that needs the raw spec value) don't
  /// have to reverse-map a `Font.Weight` back to a number.
  public let numericWeight: Int
}

/// Type scale and font families ported from `tokens.ts`'s `type` / `sans` /
/// `mono` and checklist §2.2. Only two font families exist — there is no
/// third "display" family or arbitrary custom font.
public enum Typography {
  // Four sizes, two weights (ADR-0047). 13 is the smallest thing drawn; what needs less emphasis takes `Color.textQuiet`.
  /// A page's or a conversation's own name.
  public static let title = TypeSpec(size: 16, weight: .semibold, numericWeight: 600)
  /// What is read: a conversation's text.
  public static let body = TypeSpec(size: 16, weight: .regular, numericWeight: 400)
  /// What names a thing: rows, buttons, section titles.
  public static let label = TypeSpec(size: 14, weight: .regular, numericWeight: 400)
  public static let labelStrong = TypeSpec(size: 14, weight: .semibold, numericWeight: 600)
  /// What annotates it: times, counts, hints, the status bar.
  public static let detail = TypeSpec(size: 13, weight: .regular, numericWeight: 400)
  public static let detailStrong = TypeSpec(size: 13, weight: .semibold, numericWeight: 600)
  /// A chevron, a small × — a mark beside text, not text.
  public static let glyph: CGFloat = 11
  /// Between the lines of `body` text of `size`: 16 sits on about 28.
  public static func bodyLeading(_ size: CGFloat) -> CGFloat { (size * 0.5).rounded() }

  /// The two font families the canvas defines. The mock's CSS stacks
  /// (`-apple-system, ..., 'SF Pro Text', system-ui, sans-serif` and
  /// `"SF Mono", ui-monospace, "JetBrains Mono", Menlo, monospace`) both
  /// resolve to the platform system font on Apple platforms — SF Pro for
  /// `sans`, SF Mono for `mono` — so the native equivalent is `Font.system`
  /// with `.default` vs. `.monospaced` design, not a bundled custom font.
  public enum FontFamily: Sendable {
    case sans
    case mono
  }

  /// Builds the `Font` for a type-scale entry in a given family.
  public static func font(_ spec: TypeSpec, family: FontFamily = .sans) -> Font {
    .system(size: spec.size, weight: spec.weight, design: family == .sans ? .default : .monospaced)
  }
}
