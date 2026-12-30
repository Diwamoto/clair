import SwiftUI

// Dark values transcribed verbatim from `tokens.ts`'s `color` map; the
// second value is its `light` scheme (One Light) / checklist §2.1.
// Color carries meaning, never decoration (canvas Tokens `MEANING`): diff and
// debug, an agent's state, the decision sheet's 推奨, tab-group identity, and
// the usage screen's per-card accents (spec: 使用状況). This table is the full
// set the canvas defines; it is not a statement that every value here may be
// used decoratively.
extension DesignTokens {
  public enum Color {
    // SURFACE
    public static let chrome = SwiftUI.Color(hex: "#31363f", light: "#eaeaeb")
    public static let canvas = SwiftUI.Color(hex: "#282c34", light: "#fafafa")
    public static let surface = SwiftUI.Color(hex: "#282c34", light: "#fafafa")
    public static let chromeRaised = SwiftUI.Color(hex: "#1e2227", light: "#dcdcde")
    public static let surfaceHover = SwiftUI.Color(hex: "#2e333c", light: "#f0f0f1")
    public static let surfaceActive = SwiftUI.Color(hex: "#383d47", light: "#e3e3e5")

    // INK — two steps; a disabled control is its ink at 40% (ADR-0047).
    public static let textPrimary = SwiftUI.Color(hex: "#f1f2f6", light: "#1f2126")
    public static let textQuiet = SwiftUI.Color(hex: "#b0b3ba", light: "#595c64")

    // LINE / RULE
    public static let lineNumber = SwiftUI.Color(hex: "#5f636d", light: "#9d9fa6")
    public static let divider = SwiftUI.Color(hex: "#494d56", light: "#d0d1d4")

    // MEANING — diff, debug, agent state (success = working, attention = waiting on you, danger = stopped).
    public static let success = SwiftUI.Color(hex: "#8acb94", light: "#3d8a4a")
    public static let attention = SwiftUI.Color(hex: "#e5c07b", light: "#9a6700")
    public static let danger = SwiftUI.Color(hex: "#f0a0a6", light: "#c8323f")

    // DEBUG accents (current line / call stack).
    public static let debugBlue = SwiftUI.Color(hex: "#5b88f7", light: "#4078f2")
    public static let debugBlueText = SwiftUI.Color(hex: "#8fb0fa", light: "#2f5fd0")

    // PANEL grounds (cards, footers, overlays).
    public static let panel = SwiftUI.Color(hex: "#181b1f", light: "#f0f0f1")
    public static let panelDeep = SwiftUI.Color(hex: "#101214", light: "#e6e6e7")
    public static let overlayGround = SwiftUI.Color(hex: "#0c0e10", light: "#d6d6d8")

    // EDITOR (One Dark).
    public static let code = SwiftUI.Color(hex: "#abb2bf", light: "#383a42")
    public static let codeKeyword = SwiftUI.Color(hex: "#c678dd", light: "#a626a4")
    public static let codeType = SwiftUI.Color(hex: "#e5c07b", light: "#986801")
    public static let codeFunc = SwiftUI.Color(hex: "#61afef", light: "#3a6ee0")
    public static let codeString = SwiftUI.Color(hex: "#98c379", light: "#3d8a3c")
    public static let codeNumber = SwiftUI.Color(hex: "#d19a66", light: "#986801")

    // TRAFFIC LIGHTS.
    public static let close = SwiftUI.Color(hex: "#ff5f57")
    public static let zoom = SwiftUI.Color(hex: "#28c840")
  }

  /// Lines, alpha-only over whatever sits underneath: between things, around a thing, around the thing with the keyboard.
  public enum Line {
    public static let separator = SwiftUI.Color(dark: .white.opacity(0.10), light: .black.opacity(0.10))
    public static let edge = SwiftUI.Color(dark: .white.opacity(0.16), light: .black.opacity(0.16))
    public static let focus = SwiftUI.Color(dark: .white.opacity(0.72), light: .black.opacity(0.72))
  }

  /// Surface washes, alpha-only: a resting or hovered surface, a selected one, a pressed one.
  public enum Wash {
    public static let soft = SwiftUI.Color(dark: .white.opacity(0.08), light: .black.opacity(0.06))
    public static let medium = SwiftUI.Color(dark: .white.opacity(0.12), light: .black.opacity(0.09))
    public static let strong = SwiftUI.Color(dark: .white.opacity(0.16), light: .black.opacity(0.12))
  }

  /// Tab-group identity colors. Reuses the existing accents
  /// rather than introducing new hues; `gray` is the uncolored default and
  /// is `Line.edge` verbatim, not its own swatch.
  public enum GroupColor: String, CaseIterable, Sendable {
    case blue
    case green
    case amber
    case red
    case purple
    case gray

    /// The `#RRGGBB` swatch backing this key, or `nil` for `gray`, which
    /// has no swatch of its own (it passes an already-alpha'd color
    /// through instead). Mirrors `withAlpha`'s `!swatch.startsWith('#')`
    /// guard in `tokens.ts`.
    public var swatchHex: String? {
      switch self {
      case .blue: return "#5b88f7"
      case .green: return "#8acb94"
      case .amber: return "#e5c07b"
      case .red: return "#f0a0a6"
      case .purple: return "#c678dd"
      case .gray: return nil
      }
    }

    /// The group's own color at full opacity.
    public var color: SwiftUI.Color {
      guard let swatchHex else { return DesignTokens.Line.edge }
      return SwiftUI.Color(hex: swatchHex)
    }

    /// Native equivalent of `withAlpha(groupColor, alpha)`: applies `alpha`
    /// to a colored swatch. `gray` already carries its own alpha
    /// (`Line.edge`) and passes through unchanged, exactly as the
    /// mock's early return does for values that aren't a bare hex string.
    public func withAlpha(_ alpha: Double) -> SwiftUI.Color {
      guard let swatchHex else { return color }
      return SwiftUI.Color(hex: swatchHex, alpha: alpha)
    }

    /// A stored group colour: a key (`"blue"`) or a custom `#RRGGBB` from the colour picker.
    public static func resolve(_ raw: String) -> SwiftUI.Color? {
      if let key = GroupColor(rawValue: raw) { return key.color }
      guard raw.wholeMatch(of: /#[0-9a-fA-F]{6}/) != nil else { return nil }
      return SwiftUI.Color(hex: raw)
    }
  }
}
