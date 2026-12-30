import CoreGraphics

/// Desktop corner radius — 3 steps and a capsule (ADR-0047): a control or a row, a card or an overlay, a panel. What sits
/// inside a shape takes the outer radius minus the padding between them.
public enum Radius {
  public static let control: CGFloat = 8
  public static let card: CGFloat = 12
  public static let panel: CGFloat = 16
  /// A pressable control's corner: a capsule (a rounded rectangle clamps to one).
  public static let pill: CGFloat = 999
}

/// Desktop spacing scale (ADR-0047): every gap and padding is one of these. 4 inside a control, 8 between things that
/// belong together, 12 inside a card, 16 a panel's gutter, 24 and up between groups.
public enum Spacing {
  public static let scale: [CGFloat] = [4, 8, 12, 16, 24, 32, 48]
}

/// Row and control heights — the only three a list row or control may take.
public enum RowHeight {
  public static let compact: CGFloat = 24
  public static let control: CGFloat = 32
  public static let large: CGFloat = 48
}

/// Vertical chrome budget shared by every Mac IDE screen: titlebar + status
/// bar = 74px (`chrome` in `tokens.ts` / checklist §2.4). The editor
/// breadcrumb is a documented, intentional exception to this budget
/// (checklist §2.7) and is not modeled here — that is a screen-level
/// concern for `U04`/`U05`, not a token.
public enum ChromeBudget {
  /// Shared module of the two chrome strips: the titlebar's height is one cell,
  /// and the selectable control inside it is one `cellControl` box with the
  /// same 5pt inset (checklist §2.4).
  public static let cell: CGFloat = 48
  public static let cellControl: CGFloat = 38
  public static let titlebar: CGFloat = cell
  public static let statusBar: CGFloat = 26
  /// The panels float `Glass.inset` clear of the bars, so a bar's items centre in the strip between the
  /// window edge and the panels: the bar reaches this much further toward them.
  public static let glassReach: CGFloat = DesignTokens.Glass.inset
}

/// Mobile-only dimensions (checklist §2.6, "Tokens artboard MOBILE 節").
/// Mobile uses its own radius rule (card 10 / button+field 8).
public enum MobileMetrics {
  public static let viewportWidth: CGFloat = 390
  public static let viewportHeight: CGFloat = 844
  /// Space reserved at the top for the real device status bar; the mock
  /// does not paint a fake one and native shouldn't either.
  public static let statusBarInset: CGFloat = 54
  public static let tabBarHeight: CGFloat = 78
  public static let gutter: CGFloat = 16
  public static let touchTarget: CGFloat = 44

  public enum Radius {
    public static let card: CGFloat = 10
    public static let button: CGFloat = 8
    public static let field: CGFloat = 8
  }
}
