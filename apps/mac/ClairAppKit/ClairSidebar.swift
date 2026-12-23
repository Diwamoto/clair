#if os(macOS)
import SwiftUI
import ClairDesignSystem

/// The sidebar's one design system: every panel (explorer, changes, file browser, sessions, HTML tools, debug)
/// opens with a `SidebarPanelHead` and builds its rows, headings and empty states from these, so geometry and type match.
/// Geometry: an 8pt inset, a rounded 26pt row with 8pt inner padding (text starts at 16pt), 12pt per level.
enum SidebarStyle {
  static let rowHeight: CGFloat = RowHeight.default
  static let inset: CGFloat = 8
  static let indent: CGFloat = 12
  /// Where a row's text (and every heading) starts: inset + inner padding.
  static let lead: CGFloat = 16
  // Computed through `Typography.font`, so the 11pt step reads 12 (Liquid Glass) like the rest of the chrome.
  static var title: Font { Typography.font(Typography.sidebar) }
  static var titleStrong: Font { Typography.font(Typography.sidebarStrong) }
  static var detail: Font { Typography.font(Typography.chrome) }
  /// A section heading: the micro step (10 under glass), semibold and tracked, in secondary ink, so it reads
  /// apart from both the glass and the muted notes under it (2026-12-05 owner, pattern A).
  static var heading: Font { .system(size: Typography.chromeSize(Typography.micro.size), weight: .semibold) }
  static let headingTracking: CGFloat = 0.6
  static var headingInk: Color { DesignTokens.Color.textSecondary }
}

/// A row: inset, rounded, hover wash, selection. `trailing` sits over the row (not inside the
/// Button label, where the row's click would swallow it) and gets the hover state; hover lives here, so
/// pointer motion re-renders one row, not the list.
struct SidebarRow<Content: View, Trailing: View>: View {
  let depth: Int
  let selected: Bool
  let height: CGFloat?
  /// False: no guide under the level-0 chevron. The explorer starts its rows at depth 1 for the indent, with no root row.
  let rootGuide: Bool
  let action: () -> Void
  let content: () -> Content
  let trailing: (_ hovered: Bool) -> Trailing
  @State private var hovered = false

  init(depth: Int = 0, selected: Bool = false, height: CGFloat? = SidebarStyle.rowHeight, rootGuide: Bool = true, action: @escaping () -> Void,
              @ViewBuilder content: @escaping () -> Content, @ViewBuilder trailing: @escaping (_ hovered: Bool) -> Trailing = { _ in EmptyView() }) {
    self.depth = depth; self.selected = selected; self.height = height; self.rootGuide = rootGuide; self.action = action; self.content = content; self.trailing = trailing
  }

  var body: some View {
    ZStack(alignment: .trailing) {
      Button(action: action) {
        HStack(spacing: 8, content: content)
          .font(SidebarStyle.title)
          .padding(.leading, SidebarStyle.lead - SidebarStyle.inset + CGFloat(depth) * SidebarStyle.indent)
          .padding(.trailing, SidebarStyle.lead - SidebarStyle.inset)
          .padding(.vertical, height == nil ? 6 : 0)
          .frame(height: height)
          .frame(maxWidth: .infinity, alignment: .leading)
          .sidebarSelection(selected)
          .contentShape(Rectangle())
      }.buttonStyle(.hoverWash)
      HStack(spacing: 8) { trailing(hovered) }.padding(.trailing, SidebarStyle.lead - SidebarStyle.inset)
    }
    .padding(.horizontal, SidebarStyle.inset)
    // One hairline guide per level, under each ancestor's chevron (canvas Tokens `GLASS の中身`).
    .background(alignment: .leading) {
      if depth > 0 {
        HStack(spacing: SidebarStyle.indent - 1) {
          ForEach(0..<depth, id: \.self) { i in Rectangle().fill(DesignTokens.Glass.guide).frame(width: 1).opacity(i == 0 && !rootGuide ? 0 : 1) }
        }.padding(.leading, SidebarStyle.lead + 5)
      }
    }
    .onHover { hovered = $0 }
  }
}

/// The disclosure chevron every collapsible row and heading uses.
struct SidebarChevron: View {
  let open: Bool
  init(open: Bool) { self.open = open }
  var body: some View {
    Image(systemName: "chevron.right").font(.system(size: Typography.chromeSize(9), weight: .semibold)).foregroundStyle(DesignTokens.Color.textTertiary)
      .rotationEffect(.degrees(open ? 90 : 0)).frame(width: 10)
  }
}

/// A panel's head: the status bar card's head band (`FooterCard`) at the top of the panel — an icon tile, the panel's
/// title, a count badge and a trailing slot (a chip, a button) — over a faint hairline. The tile's centre sits on the
/// rows' icon column. With `action`, the whole head is a button (the explorer folds its tree).
struct SidebarPanelHead<Trailing: View>: View {
  var icon = ""
  var mark: AnyView?
  let title: String
  var badge: Int?
  var action: (() -> Void)?
  @ViewBuilder var trailing: () -> Trailing

  var body: some View {
    let head = HStack(spacing: 8) {
      FooterTile(icon: icon, mark: mark)
      Text(title).font(Typography.font(Typography.title)).foregroundStyle(DesignTokens.Color.textPrimary).lineLimit(1).truncationMode(.middle)
      if let badge, badge > 0 { FooterBadge(count: badge) }
      Spacer(minLength: 8)
      HStack(spacing: 6) { trailing() }.font(SidebarStyle.detail).foregroundStyle(DesignTokens.Color.textTertiary)
    }
    .padding(.horizontal, SidebarStyle.lead - 4).padding(.vertical, 10).contentShape(Rectangle())
    VStack(spacing: 0) {
      if let action { Button(action: action) { head }.buttonStyle(.plain) } else { head }
      Rectangle().fill(DesignTokens.Line.hairlineFaint).frame(height: 1)
    }
    .padding(.bottom, 4)
    .accessibilityElement(children: .contain).accessibilityAddTraits(.isHeader)
  }
}

extension SidebarPanelHead where Trailing == EmptyView {
  init(icon: String = "", mark: AnyView? = nil, title: String, badge: Int? = nil, action: (() -> Void)? = nil) {
    self.init(icon: icon, mark: mark, title: title, badge: badge, action: action, trailing: { EmptyView() })
  }
}

/// The head's quiet capsule (a branch, a folder count): the status bar card's chip.
struct SidebarChip: View {
  let text: String
  init(_ text: String) { self.text = text }
  var body: some View {
    Text(text).font(SidebarStyle.detail).foregroundStyle(DesignTokens.Color.textTertiary).lineLimit(1).truncationMode(.middle)
      .padding(.horizontal, 8).padding(.vertical, 2).controlFill(on: false)
  }
}

/// An empty section or panel: the status bar card's state line (a tile, a strong line, a quieter one) on a faint
/// card, in place of a bare muted sentence.
struct SidebarState: View {
  let icon: String
  var tint = DesignTokens.Color.textPrimary
  let title: String
  var detail: String?
  var body: some View {
    let shape = RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
    FooterState(icon: icon, tint: tint, title: title, detail: detail)
      .font(SidebarStyle.detail)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(DesignTokens.Wash.faint, in: shape)
      .overlay(shape.strokeBorder(DesignTokens.Line.hairlineFaint))
      .padding(.horizontal, SidebarStyle.inset).padding(.vertical, 4)
  }
}

/// A section heading at the row text's x (`SidebarStyle.heading`), with its count as a badge. With `open`, it folds
/// its section and is as large as a row's title: at 10 the Mate list's could not be read (2026-12-23 owner).
struct SidebarHeading<Accessory: View>: View {
  let title: String
  let count: Int?
  let open: Binding<Bool>?
  let accessory: Accessory
  init(_ title: String, count: Int? = nil, open: Binding<Bool>? = nil, @ViewBuilder accessory: () -> Accessory = { EmptyView() }) {
    self.title = title; self.count = count; self.open = open; self.accessory = accessory()
  }
  var body: some View {
    let label = HStack(spacing: 4) {
      if let open { SidebarChevron(open: open.wrappedValue) }
      Text(title).font(open == nil ? SidebarStyle.heading : SidebarStyle.titleStrong).tracking(open == nil ? SidebarStyle.headingTracking : 0).foregroundStyle(SidebarStyle.headingInk).lineLimit(1)
      if let count, count > 0 { FooterBadge(count: count).padding(.leading, 2) }
      Spacer(minLength: 0)
    }.contentShape(Rectangle())
    return HStack(spacing: 6) {
      // Only a folding heading is a button: a disabled one would dim the title to near the glass.
      if let open { Button { open.wrappedValue.toggle() } label: { label }.buttonStyle(.plain) } else { label }
      accessory.font(SidebarStyle.detail).foregroundStyle(DesignTokens.Color.textMuted)
    }
    .padding(.leading, open == nil ? SidebarStyle.lead : SidebarStyle.lead - 14).padding(.trailing, SidebarStyle.lead)
    .padding(.top, 14).padding(.bottom, 4)
    .accessibilityAddTraits(.isHeader)
  }
}

extension View {
  /// A sidebar text field or picker: one ground and one inset for every panel (commit message, chat search, debug).
  func sidebarField() -> some View {
    fieldWell(radius: Radius.control).padding(.horizontal, SidebarStyle.inset)
  }

  /// The panel's foot: the status bar card's foot band (a faint hairline over wash-faint) under the scrolling list.
  func sidebarFoot() -> some View {
    padding(.horizontal, 12).padding(.vertical, 10).frame(maxWidth: .infinity)
      .background(DesignTokens.Wash.faint)
      .overlay(alignment: .top) { Rectangle().fill(DesignTokens.Line.hairlineFaint).frame(height: 1) }
  }
}

/// Loading or passing text inside a section; an empty section is a `SidebarState`.
struct SidebarNote: View {
  let text: String
  init(_ text: String) { self.text = text }
  var body: some View {
    Text(text).font(SidebarStyle.detail).foregroundStyle(DesignTokens.Color.textMuted).lineSpacing(2)
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, SidebarStyle.lead).padding(.vertical, 6)
  }
}
#endif
