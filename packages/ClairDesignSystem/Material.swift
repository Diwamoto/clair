import SwiftUI

/// Liquid Glass (canvas Tokens: MATERIAL — glass): the chrome floats as translucent panels over a neutral
/// black wallpaper. Reading surfaces (editor, terminal) stay opaque `canvas` — text is never drawn over a
/// see-through ground. The SwiftUI materials turn opaque by themselves when the system reduces transparency.
extension DesignTokens {
  /// What only glass has; its fills, lines and corners are `Wash`, `Line` and `Radius` (ADR-0047).
  public enum Glass {
    /// An overlay sheet's ground (palette, context menu, notice, dialog): dark enough to read over anything.
    public static let sheetFill = SwiftUI.Color(hex: "#26272a").opacity(0.78)
    /// Somewhere you type: a well cut into the glass, not a button raised out of it.
    public static let wellFill = SwiftUI.Color.black.opacity(0.26)
    public static let wallpaperTop = SwiftUI.Color(hex: "#111214")
    public static let wallpaperBottom = SwiftUI.Color(hex: "#18191b")
    public static let wallpaperGlow = SwiftUI.Color(hex: "#2a2b2e")
    public static let panelFill = SwiftUI.Color.white.opacity(0.08)
    /// The lit top of a panel, and a focused pane's edge.
    public static let rim = SwiftUI.Color.white.opacity(0.22)
    /// Gap between a floating panel and the window edge / its neighbour.
    public static let inset: CGFloat = 8
  }
}

/// The black wallpaper glass panels float over.
public struct GlassWallpaper: View {
  public init() {}
  public var body: some View {
    gradients.ignoresSafeArea()
  }
  private var gradients: some View {
    ZStack {
      LinearGradient(colors: [DesignTokens.Glass.wallpaperTop, DesignTokens.Glass.wallpaperBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
      RadialGradient(colors: [DesignTokens.Glass.wallpaperGlow, .clear], center: UnitPoint(x: 0.15, y: 0.1), startRadius: 0, endRadius: 700)
    }
  }
}

/// The two shadows: a panel sits just above the wallpaper, an overlay well above everything. In CSS terms
/// `0 4 12 black 24%` and `0 16 48 black 48%` (SwiftUI's radius is half a CSS blur).
public enum Elevation {
  public static let panelColor = SwiftUI.Color.black.opacity(0.24)
  public static let panelRadius: CGFloat = 6
  public static let panelY: CGFloat = 4
  public static let overlayColor = SwiftUI.Color.black.opacity(0.48)
  public static let overlayRadius: CGFloat = 24
  public static let overlayY: CGFloat = 16
}

extension View {
  /// The overlay shadow (`Elevation`). The only shadow chrome casts outside the glass panel's own.
  public func overlayShadow() -> some View {
    shadow(color: Elevation.overlayColor, radius: Elevation.overlayRadius, y: Elevation.overlayY)
  }

  /// A chrome panel: a floating glass panel (blur, white fill, rim) `inset` clear of its neighbours.
  public func glassPanel(radius: CGFloat = Radius.panel, inset: CGFloat = DesignTokens.Glass.inset) -> some View {
    let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
    // ponytail: SwiftUI material + white wash approximates the canvas' blur(28) saturate(170%);
    // switch to `glassEffect` once the minimum macOS is 26.
    return background(DesignTokens.Glass.panelFill, in: shape)
      .background(.ultraThinMaterial, in: shape)
      .overlay(shape.strokeBorder(DesignTokens.Line.edge))
      .overlay(alignment: .top) { shape.stroke(DesignTokens.Glass.rim, lineWidth: 1).mask(LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: .center)) }
      .clipShape(shape)
      // Tight and barely dropped: the old r15 y10 smeared a grey band across the status bar (owner, 2026-12-15).
      .shadow(color: Elevation.panelColor, radius: Elevation.panelRadius, y: Elevation.panelY)
      .padding(inset)
  }

  /// An overlay's ground and edge: a glass sheet. `palette`: the centred 560pt overlays, which take the larger radius.
  public func sheetSurface(palette: Bool = false) -> some View {
    let shape = RoundedRectangle(cornerRadius: palette ? Radius.panel : Radius.card, style: .continuous)
    return background(DesignTokens.Glass.sheetFill, in: shape)
      .background(.ultraThinMaterial, in: shape)
      .overlay(shape.strokeBorder(DesignTokens.Line.edge))
      .overlay(alignment: .top) { shape.stroke(DesignTokens.Glass.rim, lineWidth: 1).mask(LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: .center)) }
  }

  /// A text field's ground: a well cut into the glass. `radius` nil is the `card` step.
  public func fieldWell(radius: CGFloat? = nil) -> some View {
    let shape = RoundedRectangle(cornerRadius: radius ?? Radius.card, style: .continuous)
    return background(DesignTokens.Glass.wellFill, in: shape).overlay(shape.stroke(DesignTokens.Line.separator))
  }

  /// A pressable control's fill: a capsule, `Wash.strong` when `on` and `Wash.soft` otherwise.
  public func controlFill(on: Bool = true) -> some View {
    background(on ? DesignTokens.Wash.strong : DesignTokens.Wash.soft, in: Capsule())
  }

  /// The reading ground (editor, terminal): opaque `canvas` as a rounded card on the wallpaper, so the text
  /// itself is never see-through. `tiled`: the content is a pane tree whose leaves draw their own
  /// `paneCard()`, so only the inset is applied and the wallpaper shows between the panes.
  @ViewBuilder public func readingPanel(tiled: Bool = false) -> some View {
    if tiled {
      padding([.vertical, .trailing], DesignTokens.Glass.inset)
    } else {
      let shape = RoundedRectangle(cornerRadius: Radius.panel, style: .continuous)
      background(DesignTokens.Color.canvas).clipShape(shape)
        .overlay(shape.strokeBorder(DesignTokens.Line.edge))
        .padding([.vertical, .trailing], DesignTokens.Glass.inset)
    }
  }

  /// One pane of a split: its own rounded canvas card, rim-lit while focused.
  public func paneCard(focused: Bool) -> some View {
    let shape = RoundedRectangle(cornerRadius: Radius.panel, style: .continuous)
    return background(DesignTokens.Color.canvas).clipShape(shape)
      .overlay(shape.strokeBorder(focused ? DesignTokens.Glass.rim : DesignTokens.Line.edge))
  }

  /// A selected sidebar row's fill (`Wash.medium`). Every sidebar panel (explorer, changes, file browser,
  /// TODO) uses this so selection reads the same.
  public func sidebarSelection(_ on: Bool) -> some View {
    background(on ? DesignTokens.Wash.medium : .clear, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
  }
}
