#if os(macOS)
  import ClairDesignSystem
  import ClairShared
  import SwiftUI

  /// A status bar item's hover card (canvas `Popover`): a head (icon tile, title, count, trailing chip), the body,
  /// and a foot on wash-faint with the click hint, buttons and a muted note. 360 wide, on the overlay sheet.
  struct FooterCard<Content: View, Actions: View>: View {
    private typealias C = DesignTokens.Color
    var icon = ""
    /// Drawn in the tile in place of `icon` (the branch glyph, a provider mark).
    var mark: AnyView?
    var tint = DesignTokens.Color.textPrimary
    let title: String
    var badge: Int?
    var chip: String?
    var chipDot: Color?
    /// What a click on the item does, after the 「クリック」 key cap.
    var hint: String?
    var meta: String?
    @ViewBuilder var content: () -> Content
    @ViewBuilder var actions: () -> Actions

    var body: some View {
      VStack(alignment: .leading, spacing: 0) {
        HStack(spacing: 8) {
          FooterTile(icon: icon, mark: mark, tint: tint)
          Text(title).font(Typography.font(Typography.labelStrong)).foregroundStyle(C.textPrimary).lineLimit(1)
          if let badge { FooterBadge(count: badge) }
          Spacer(minLength: 8)
          if let chip {
            HStack(spacing: 4) {
              if let chipDot { Circle().fill(chipDot).frame(width: 6, height: 6) }
              Text(chip).lineLimit(1).truncationMode(.middle)
            }
            .foregroundStyle(C.textQuiet).padding(.horizontal, 8).padding(.vertical, 4).controlFill(on: false)
          }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        rule
        VStack(alignment: .leading, spacing: 4) { content() }
          .padding(.horizontal, 8).padding(.top, 8).padding(.bottom, 8)
          .frame(maxWidth: .infinity, alignment: .leading)
        let foot = HStack(spacing: 8) {
          if let hint {
            Text(tr("クリック")).font(Typography.font(Typography.detail)).foregroundStyle(C.textQuiet)
              .padding(.horizontal, 8).padding(.vertical, 4).controlFill(on: false)
            Text(hint)
          }
          actions()
          Spacer(minLength: 8)
          if let meta { Text(meta).foregroundStyle(C.textQuiet).lineLimit(1) }
        }
        if hint != nil || meta != nil || Actions.self != EmptyView.self {
          rule
          foot.padding(.horizontal, 12).padding(.vertical, 8).frame(maxWidth: .infinity).background(DesignTokens.Wash.soft)
        }
      }
      .font(Typography.font(Typography.detail)).monospacedDigit().foregroundStyle(C.textPrimary)
      .frame(width: 360, alignment: .leading)
      .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
      .sheetSurface()
      .overlayShadow()
    }

    private var rule: some View { Rectangle().fill(DesignTokens.Line.separator).frame(height: 1) }
  }

  extension FooterCard where Actions == EmptyView {
    init(icon: String = "", mark: AnyView? = nil, tint: Color = DesignTokens.Color.textPrimary, title: String, badge: Int? = nil,
      chip: String? = nil, chipDot: Color? = nil, hint: String? = nil, meta: String? = nil, @ViewBuilder content: @escaping () -> Content)
    {
      self.init(icon: icon, mark: mark, tint: tint, title: title, badge: badge, chip: chip, chipDot: chipDot, hint: hint, meta: meta,
        content: content, actions: { EmptyView() })
    }
  }

  /// The 24 pt rounded tile an icon sits in (the card's head, an empty state).
  struct FooterTile: View {
    var icon = ""
    var mark: AnyView?
    var tint = DesignTokens.Color.textPrimary
    var body: some View {
      Group {
        if let mark { mark } else { Image(systemName: icon).font(Typography.font(Typography.detail)) }
      }
      .foregroundStyle(tint)
      .frame(width: 24, height: 24)
      .background(DesignTokens.Wash.soft, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
    }
  }

  struct FooterBadge: View {
    let count: Int
    var body: some View {
      Text("\(count)").font(Typography.font(Typography.detail)).foregroundStyle(DesignTokens.Color.textPrimary)
        .padding(.horizontal, 4).frame(minWidth: 16, minHeight: 16).controlFill(on: false)
    }
  }

  /// A body section's label and its count.
  struct FooterSection: View {
    var icon: String?
    let label: String
    var count: Int?
    var body: some View {
      HStack(spacing: 8) {
        if let icon { Image(systemName: icon) }
        Text(label).font(Typography.font(Typography.detailStrong))
        if let count { FooterBadge(count: count) }
      }
      .foregroundStyle(DesignTokens.Color.textQuiet).padding(.horizontal, 8).padding(.top, 8).padding(.bottom, 4)
    }
  }

  /// One body row: a muted mono lead (a hash, a line), the text on one line.
  struct FooterRow<Label: View>: View {
    var lead: String?
    @ViewBuilder var text: () -> Label
    var body: some View {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        if let lead { Text(lead).font(Typography.font(Typography.detail, family: .mono)).foregroundStyle(DesignTokens.Color.textQuiet) }
        text().lineLimit(1).truncationMode(.tail).frame(maxWidth: .infinity, alignment: .leading)
      }
      .padding(.horizontal, 8).padding(.vertical, 4)
    }
  }

  /// A one-line state in place of a list of zeros: a tile, a strong line and a quieter one.
  struct FooterState: View {
    let icon: String
    var tint = DesignTokens.Color.textPrimary
    let title: String
    var detail: String?
    var body: some View {
      HStack(spacing: 8) {
        FooterTile(icon: icon, tint: tint)
        VStack(alignment: .leading, spacing: 4) {
          Text(title).font(Typography.font(Typography.detailStrong)).foregroundStyle(DesignTokens.Color.textPrimary)
          if let detail { Text(detail).foregroundStyle(DesignTokens.Color.textQuiet).fixedSize(horizontal: false, vertical: true) }
        }
      }
      .padding(.horizontal, 8).padding(.vertical, 8)
    }
  }

  /// Small figures side by side, each on a capsule-fill tile: the number over its label.
  struct FooterTiles: View {
    let items: [(label: String, value: String)]
    var body: some View {
      HStack(spacing: 8) {
        ForEach(items, id: \.label) { item in
          VStack(alignment: .leading, spacing: 4) {
            Text(item.value).font(Typography.font(Typography.labelStrong)).foregroundStyle(DesignTokens.Color.textPrimary)
            Text(item.label).font(Typography.font(Typography.detail)).foregroundStyle(DesignTokens.Color.textQuiet)
          }
          .padding(.horizontal, 8).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
          .background(DesignTokens.Wash.soft, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
      }
      .padding(.horizontal, 8).padding(.vertical, 4)
    }
  }

  /// A capsule button for the card's foot: `primary` is white 20 %, the other is quiet text.
  struct FooterButton: View {
    let title: String
    var primary = false
    let action: () -> Void
    var body: some View {
      Button(action: action) {
        Text(title).font(Typography.font(primary ? Typography.detailStrong : Typography.detail))
          .foregroundStyle(DesignTokens.Color.textPrimary)
          .padding(.horizontal, 8).frame(height: RowHeight.compact)
          .background(primary ? DesignTokens.Wash.medium : .clear, in: Capsule())
      }
      .buttonStyle(HoverWashStyle(radius: Radius.pill))
    }
  }
#endif
