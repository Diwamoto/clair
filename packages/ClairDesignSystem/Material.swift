import SwiftUI

/// Liquid Glass (canvas Tokens: MATERIAL — glass): the chrome floats as translucent panels over a neutral
/// black wallpaper. Reading surfaces (editor, terminal) stay opaque `canvas` — text is never drawn over a
/// see-through ground. The SwiftUI materials turn opaque by themselves when the system reduces transparency.
extension DesignTokens {
  /// Glass values transcribed from the canvas Tokens board (2026-11-09; `GLASS の中身` 2026-11-10).
  public enum Glass {
    /// An overlay sheet's ground (palette, context menu, notice, dialog): dark enough to read over anything.
    public static let sheetFill = SwiftUI.Color(hex: "#26272a").opacity(0.78)
    public static let sheetRadius: CGFloat = 18
    /// Somewhere you type: a well cut into the glass, not a button raised out of it.
    public static let wellFill = SwiftUI.Color.black.opacity(0.26)
    public static let wellEdge = SwiftUI.Color.white.opacity(0.09)
    public static let guide = SwiftUI.Color.white.opacity(0.07)
    public static let railWidth: CGFloat = 38
    public static let wallpaperTop = SwiftUI.Color(hex: "#111214")
    public static let wallpaperBottom = SwiftUI.Color(hex: "#18191b")
    public static let wallpaperGlow = SwiftUI.Color(hex: "#2a2b2e")
    public static let panelFill = SwiftUI.Color.white.opacity(0.06)
    public static let cardFill = SwiftUI.Color.white.opacity(0.07)
    public static let cardSelected = SwiftUI.Color.white.opacity(0.14)
    public static let capsuleFill = SwiftUI.Color.white.opacity(0.08)
    public static let capsuleSelected = SwiftUI.Color.white.opacity(0.2)
    public static let edge = SwiftUI.Color.white.opacity(0.14)
    public static let rim = SwiftUI.Color.white.opacity(0.22)
    public static let panelRadius: CGFloat = 18
    public static let cardRadius: CGFloat = 12
    /// Gap between a floating panel and the window edge / its neighbour.
    public static let inset: CGFloat = 10
  }
}

/// The black wallpaper glass panels float over.
public struct GlassWallpaper: View {
  /// Set for a wallpaper laid over part of the window (a screen covering the workbench): it draws the window's own
  /// gradients cut to its frame, so no seam shows where it meets the window's wallpaper (owner, 2026-12-17).
  var window: CGSize?
  public init(window: CGSize? = nil) { self.window = window }
  public var body: some View {
    if let window {
      GeometryReader { g in
        let o = g.frame(in: .global).origin
        gradients.frame(width: window.width, height: window.height).offset(x: -o.x, y: -o.y)
      }
      .clipped()
      // `clipped` cuts only the drawing: the gradients still took the clicks of whatever stands beside this frame (the
      // activity bar on the Mate screen). The frame itself keeps taking them, so none reach the panes underneath.
      .allowsHitTesting(false)
      .background(Color.black.opacity(0.001))
    } else {
      gradients.ignoresSafeArea()
    }
  }
  private var gradients: some View {
    ZStack {
      LinearGradient(colors: [DesignTokens.Glass.wallpaperTop, DesignTokens.Glass.wallpaperBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
      RadialGradient(colors: [DesignTokens.Glass.wallpaperGlow, .clear], center: UnitPoint(x: 0.15, y: 0.1), startRadius: 0, endRadius: 700)
    }
  }
}

/// The one shadow an overlay (palette, menu, popover, notice) casts: black 40%, radius 12, y 6.
public enum Elevation {
  public static let overlayColor = SwiftUI.Color.black.opacity(0.4)
  public static let overlayRadius: CGFloat = 12
  public static let overlayY: CGFloat = 6
}

extension View {
  /// The overlay shadow (`Elevation`). The only shadow chrome casts outside the glass panel's own.
  public func overlayShadow() -> some View {
    shadow(color: Elevation.overlayColor, radius: Elevation.overlayRadius, y: Elevation.overlayY)
  }

  /// A chrome panel: a floating glass panel (blur, white fill, rim) `inset` clear of its neighbours.
  public func glassPanel(radius: CGFloat = DesignTokens.Glass.panelRadius, inset: CGFloat = DesignTokens.Glass.inset) -> some View {
    let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
    // ponytail: SwiftUI material + white wash approximates the canvas' blur(28) saturate(170%);
    // switch to `glassEffect` once the minimum macOS is 26.
    return background(DesignTokens.Glass.panelFill, in: shape)
      .background(.ultraThinMaterial, in: shape)
      .overlay(shape.strokeBorder(DesignTokens.Glass.edge))
      .overlay(alignment: .top) { shape.stroke(DesignTokens.Glass.rim, lineWidth: 1).mask(LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: .center)) }
      .clipShape(shape)
      // Tight and barely dropped: the old r15 y10 smeared a grey band across the status bar (owner, 2026-12-15).
      .shadow(color: .black.opacity(0.22), radius: 8, y: 2)
      .padding(inset)
  }

  /// An overlay's ground and edge: a glass sheet. `palette`: the centred 560pt overlays, which take the larger radius.
  public func sheetSurface(palette: Bool = false) -> some View {
    let shape = RoundedRectangle(cornerRadius: palette ? DesignTokens.Glass.sheetRadius : Radius.overlay, style: .continuous)
    return background(DesignTokens.Glass.sheetFill, in: shape)
      .background(.ultraThinMaterial, in: shape)
      .overlay(shape.strokeBorder(DesignTokens.Glass.edge))
      .overlay(alignment: .top) { shape.stroke(DesignTokens.Glass.rim, lineWidth: 1).mask(LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: .center)) }
  }

  /// A text field's ground: a well cut into the glass. `radius` nil is the `card` step.
  public func fieldWell(radius: CGFloat? = nil) -> some View {
    let shape = RoundedRectangle(cornerRadius: radius ?? Radius.card, style: .continuous)
    return background(DesignTokens.Glass.wellFill, in: shape).overlay(shape.stroke(DesignTokens.Glass.wellEdge))
  }

  /// A pressable control's fill: a capsule, white 20% when `on` and 8% otherwise.
  public func controlFill(on: Bool = true) -> some View {
    background(on ? DesignTokens.Glass.capsuleSelected : DesignTokens.Glass.capsuleFill, in: Capsule())
  }

  /// The reading ground (editor, terminal): opaque `canvas` as a rounded card on the wallpaper, so the text
  /// itself is never see-through. `tiled`: the content is a pane tree whose leaves draw their own
  /// `paneCard()`, so only the inset is applied and the wallpaper shows between the panes.
  @ViewBuilder public func readingPanel(tiled: Bool = false) -> some View {
    if tiled {
      padding([.vertical, .trailing], DesignTokens.Glass.inset)
    } else {
      let shape = RoundedRectangle(cornerRadius: DesignTokens.Glass.panelRadius, style: .continuous)
      background(DesignTokens.Color.canvas).clipShape(shape)
        .overlay(shape.strokeBorder(DesignTokens.Glass.edge))
        .padding([.vertical, .trailing], DesignTokens.Glass.inset)
    }
  }

  /// One pane of a split: its own rounded canvas card, rim-lit while focused.
  public func paneCard(focused: Bool) -> some View {
    let shape = RoundedRectangle(cornerRadius: DesignTokens.Glass.panelRadius, style: .continuous)
    return background(DesignTokens.Color.canvas).clipShape(shape)
      .overlay(shape.strokeBorder(focused ? DesignTokens.Glass.rim : DesignTokens.Glass.edge))
  }

  /// A selected sidebar row's fill (`cardSelected`). Every sidebar panel (explorer, changes, file browser,
  /// TODO) uses this so selection reads the same.
  public func sidebarSelection(_ on: Bool) -> some View {
    background(on ? DesignTokens.Glass.cardSelected : .clear, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
  }
}
