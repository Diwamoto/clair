#if os(macOS)
  import ClairDesignSystem
  import ClairShared
  import SwiftUI

  private typealias C = DesignTokens.Color
  private typealias L = DesignTokens.Line

  /// Settings inspector building blocks (canvas 「設定 — インスペクター」, 2026-12-05): a micro heading over a rounded
  /// box of rows, each row a title (+ note) and one control.
  struct SettingsCard<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
      VStack(alignment: .leading, spacing: 6) {
        Text(title).font(SidebarStyle.heading).tracking(SidebarStyle.headingTracking).foregroundStyle(SidebarStyle.headingInk)
          .padding(.horizontal, 4)
        VStack(spacing: 0) { content }
          .padding(.horizontal, 12)
          .background(DesignTokens.Glass.cardFill, in: RoundedRectangle(cornerRadius: DesignTokens.Glass.cardRadius, style: .continuous))
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  struct SettingsRow<Control: View>: View {
    let title: String
    var note: String?
    /// What this row changes on screen (`SettingsInspect`); the workbench outlines it while the row is pointed at.
    var inspect: SettingsInspect?
    @ViewBuilder var control: Control
    @Environment(\.settingsInspectHover) private var hover
    var body: some View {
      let label = VStack(alignment: .leading, spacing: 1) {
        Text(title).font(Typography.font(Typography.sidebar)).foregroundStyle(C.textPrimary).fixedSize(horizontal: false, vertical: true)
        if let note { Text(note).font(Typography.font(Typography.chrome)).foregroundStyle(C.textMuted).fixedSize(horizontal: false, vertical: true) }
      }
      // A control too wide to leave the label 150 pt (a three-option segmented) goes under the label; side by side it
      // squeezed the label to one character per line and the row ran off the card.
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 10) {
          label.frame(minWidth: 150, idealWidth: 150, maxWidth: .infinity, alignment: .leading)
          control
        }
        VStack(alignment: .leading, spacing: 6) {
          label.frame(maxWidth: .infinity, alignment: .leading)
          control
        }
      }
      .frame(minHeight: 36).padding(.vertical, 6)
      .overlay(alignment: .top) { Rectangle().fill(DesignTokens.Glass.guide).frame(height: 1) }
      .contentShape(Rectangle())
      .onHover { inside in if let inspect { hover(inside ? inspect : nil) } }
    }
  }

  /// A text setting applied on Return or when the field loses focus, not per keystroke (each apply rescans the Project).
  struct CommitTextField: View {
    let title: String
    let value: String
    let commit: (String) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool
    var body: some View {
      TextField(title, text: $text).textFieldStyle(.plain).labelsHidden().focused($focused)
        .onAppear { text = value }
        .onChange(of: value) { _, v in text = v }
        .onSubmit(apply)
        .onChange(of: focused) { _, f in if !f { apply() } }
    }
    private func apply() { if text != value { commit(text) } }
  }

  /// Over the workbench while settings is open, so it reads as a mode and not as a stray panel: a glass capsule that
  /// drops in from the top with its gear turning once (reduce motion: still).
  struct SettingsModeBadge: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var turned = false
    var body: some View {
      HStack(spacing: 8) {
        Image(systemName: "gearshape.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(DesignTokens.GroupColor.blue.color)
          .rotationEffect(.degrees(turned ? 180 : 0))
        Text(tr("設定中")).font(Typography.font(Typography.chromeStrong)).foregroundStyle(C.textPrimary)
        Text(tr("変更はすぐ作業画面に反映されます")).font(Typography.font(Typography.chrome)).foregroundStyle(C.textMuted)
        Text(tr("Esc で閉じる")).font(Typography.font(Typography.chrome)).foregroundStyle(C.textTertiary)
          .padding(.horizontal, 6).frame(height: 18).background(DesignTokens.Glass.capsuleFill, in: Capsule())
      }
      .lineLimit(1)
      .padding(.horizontal, 14).frame(height: 34)
      .background(DesignTokens.Glass.sheetFill, in: Capsule())
      .background(.ultraThinMaterial, in: Capsule())
      .overlay(Capsule().strokeBorder(DesignTokens.Glass.edge))
      .overlayShadow()
      .allowsHitTesting(false)
      .onAppear { if !reduceMotion { withAnimation(.easeInOut(duration: 0.6).delay(Motion.overlayDuration)) { turned = true } } }
    }
  }

  /// The part of the workbench a settings row changes, outlined in the group blue while the row is pointed at.
  enum SettingsInspect: String { case editor, terminal, panes }

  private struct SettingsInspectHoverKey: EnvironmentKey { static let defaultValue: @MainActor @Sendable (SettingsInspect?) -> Void = { _ in } }
  private struct SettingsInspectKey: EnvironmentKey { static let defaultValue: SettingsInspect? = nil }
  extension EnvironmentValues {
    /// Set by the inspector: a row reports what it changes as the pointer enters and leaves it.
    var settingsInspectHover: @MainActor @Sendable (SettingsInspect?) -> Void {
      get { self[SettingsInspectHoverKey.self] } set { self[SettingsInspectHoverKey.self] = newValue }
    }
    /// Read by the workbench's panes: the target currently outlined.
    var settingsInspect: SettingsInspect? {
      get { self[SettingsInspectKey.self] } set { self[SettingsInspectKey.self] = newValue }
    }
  }

  /// A pane's outline while a settings row that changes it is pointed at: 2pt group blue, 2pt outside the card.
  struct SettingsInspectOutline: View {
    let kind: SettingsInspect
    @Environment(\.settingsInspect) private var target
    var body: some View {
      if target == kind || target == .panes {
        RoundedRectangle(cornerRadius: DesignTokens.Glass.panelRadius + 2, style: .continuous)
          .strokeBorder(DesignTokens.GroupColor.blue.color, lineWidth: 2).padding(-2).allowsHitTesting(false)
      }
    }
  }

  /// A settings section's square glyph (System Settings grammar). Colour lives only inside the inspector, and only
  /// the GROUP COLORS (canvas Tokens, 2026-12-05).
  struct SettingsSectionIcon: View {
    let section: String
    var size: CGFloat = 24
    static let glyphs: [String: (symbol: String, color: DesignTokens.GroupColor?)] = [
      "一般": ("gearshape", nil), "エディタ": ("chevron.left.forwardslash.chevron.right", .blue), "ターミナル": ("terminal", nil),
      "AIプロバイダー": ("sparkles", .purple), "通知": ("bell", .red), "モバイル": ("iphone", .blue),
      "使用状況": ("chart.bar", .green), "アップデート": ("arrow.down.circle", .amber), "スケジュール": ("clock", nil),
    ]
    var body: some View {
      let g = Self.glyphs[section] ?? ("gearshape", nil)
      let light = g.color == .green || g.color == .amber
      RoundedRectangle(cornerRadius: size / 4, style: .continuous).fill(g.color?.color ?? C.surfaceActive)
        .frame(width: size, height: size)
        .overlay(Image(systemName: g.symbol).font(.system(size: size * 0.5, weight: .semibold)).foregroundStyle(light ? C.panelDeep : .white))
        .accessibilityHidden(true)
    }
  }

  /// A closed set of more than two values; selection is lightness only (a capsule thumb), no new hue.
  struct SettingsSegmented: View {
    let options: [String]
    let value: String
    let onChange: (String) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var thumb
    var body: some View {
      HStack(spacing: 0) {
        ForEach(options, id: \.self) { o in
          let on = o == value
          Button { onChange(o) } label: {
            Text(tr(o)).font(Typography.font(on ? Typography.sidebarStrong : Typography.sidebar))
              .foregroundStyle(on ? C.textPrimary : C.textSecondary)
              .padding(.horizontal, 12).frame(height: RowHeight.default)
              // A capsule thumb that glides between options inside a capsule track.
              .background {
                if on { Capsule().fill(DesignTokens.Glass.capsuleSelected).matchedGeometryEffect(id: "thumb", in: thumb) }
              }
          }.buttonStyle(HoverWashStyle(radius: Radius.pill))
        }
      }
      .padding(4)
      .background(DesignTokens.Glass.capsuleFill)
      .clipShape(Capsule())
      .animation(reduceMotion ? nil : .easeOut(duration: Motion.screenDuration), value: value)
    }
  }

  struct SettingsSwitch: View {
    let on: Bool
    let onChange: (Bool) -> Void
    var body: some View {
      Button { onChange(!on) } label: {
        Capsule().fill(on ? DesignTokens.GroupColor.blue.color : DesignTokens.Glass.capsuleSelected).frame(width: 32, height: 19)
          .overlay(alignment: on ? .trailing : .leading) {
            Circle().fill(Color.white).frame(width: 15, height: 15).padding(2).shadow(color: .black.opacity(0.4), radius: 1, y: 1)
          }
          .animation(.easeOut(duration: 0.12), value: on)
      }
      .buttonStyle(.plain).accessibilityAddTraits(.isButton).accessibilityValue(on ? tr("オン") : tr("オフ"))
    }
  }

  /// Read-only value box (the mock's `FieldValue`).
  struct SettingsField: View {
    let text: String
    var body: some View {
      Text(text).font(Typography.font(Typography.sidebar)).foregroundStyle(C.textSecondary).lineLimit(1)
        .padding(.horizontal, 8).frame(minHeight: RowHeight.control)
        .background(C.chrome, in: RoundedRectangle(cornerRadius: Radius.control))
        .overlay(RoundedRectangle(cornerRadius: Radius.control).stroke(L.hairline))
    }
  }
#endif
