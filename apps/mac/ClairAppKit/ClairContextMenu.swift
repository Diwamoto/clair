#if os(macOS)
  import ClairShared
  import AppKit
  import ClairDesignSystem
  import SwiftUI

  private typealias C = DesignTokens.Color
  private typealias L = DesignTokens.Line

  // Clair's own context menu, ported from the Workbench (`contextMenu.tsx`, ContextMenu
  // artboard): the CONTROLS card says "nativeを混ぜない", so no NSMenu. Overlay material
  // without a scrim, 26pt rows inside 4pt padding, hover = surfaceActive, destructive last
  // in semibold (never red), opens in 90ms from the corner nearest the pointer.
  // ponytail: keyboard nav covers the top panel only, and the right-clicked row wears no ring.

  struct ClairMenuItem {
    var label: String
    var shortcut: String? = nil
    var disabled = false
    var destructive = false
    var submenu: [ClairMenuEntry]? = nil
    var run: () -> Void = {}
  }

  enum ClairMenuEntry {
    case item(ClairMenuItem)
    case separator
    /// Mock `swatches` row: the tab-group colour picked in place — a key or a custom `#RRGGBB`.
    case swatches(String, (String) -> Void)

    static func item(
      _ label: String, shortcut: String? = nil, disabled: Bool = false, destructive: Bool = false,
      submenu: [ClairMenuEntry]? = nil, run: @escaping () -> Void = {}
    ) -> ClairMenuEntry {
      .item(ClairMenuItem(label: label, shortcut: shortcut, disabled: disabled, destructive: destructive, submenu: submenu, run: run))
    }

    fileprivate var selectable: Bool { if case .item(let i) = self { !i.disabled } else { false } }
  }

  /// A menu that acts on one object shows its name (and path) on top.
  struct ClairMenuSpec {
    var title: String? = nil
    var sub: String? = nil
    var entries: [ClairMenuEntry]
  }

  /// Name prompt (with `initial`) or a plain confirmation (without).
  struct ClairDialog {
    var title: String
    var message: String? = nil
    var initial: String? = nil
    var confirm: String = "OK"
    var destructive = false
    var onConfirm: (String) -> Void
  }

  @MainActor @Observable final class ClairMenuController {
    fileprivate struct Open { let id = UUID(); let spec: ClairMenuSpec; let at: CGPoint }
    fileprivate var menu: Open?
    fileprivate var dialog: ClairDialog?

    func open(_ spec: ClairMenuSpec, at point: CGPoint) { menu = Open(spec: spec, at: point) }
    func ask(_ dialog: ClairDialog) { menu = nil; self.dialog = dialog }
    fileprivate func close() { menu = nil }
  }

  extension View {
    /// Right-click (or control-click) opens a Clair menu built at click time.
    func clairContextMenu(_ controller: ClairMenuController, _ build: @escaping () -> ClairMenuSpec) -> some View {
      overlay(RightClickCatcher { controller.open(build(), at: $0) })
    }

    /// The same, with the window root's controller from the environment, for views it is not handed down to. nil: no menu.
    func clairContextMenu(_ spec: ClairMenuSpec?) -> some View { modifier(EnvironmentMenu(spec: spec)) }

    /// Hosts the open menu and dialog above this view; attach once at the window root.
    func clairMenuHost(_ controller: ClairMenuController) -> some View {
      overlay {
        if let open = controller.menu {
          MenuLayer(open: open, close: controller.close).id(open.id)
        } else if let dialog = controller.dialog {
          DialogLayer(dialog: dialog) { controller.dialog = nil }
        }
      }
    }
  }

  private struct EnvironmentMenu: ViewModifier {
    let spec: ClairMenuSpec?
    @Environment(ClairMenuController.self) private var controller: ClairMenuController?
    @ViewBuilder func body(content: Content) -> some View {
      if let controller, let spec { content.clairContextMenu(controller) { spec } } else { content }
    }
  }

  extension ClairMenuSpec {
    /// A terminal's menu: its key (`root#pane`), the address `agent.output` / `agent.send` take, to hand to an agent.
    static func terminal(_ title: String, key: String) -> ClairMenuSpec {
      ClairMenuSpec(title: title, sub: key, entries: [
        .item(tr("キーをコピー")) { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(key, forType: .string) },
      ])
    }
  }

  /// Transparent to everything except the right mouse button, so rows keep their left-click and hover.
  private struct RightClickCatcher: NSViewRepresentable {
    let action: (CGPoint) -> Void
    func makeNSView(context: Context) -> CatcherView { CatcherView() }
    func updateNSView(_ view: CatcherView, context: Context) { view.action = action }

    final class CatcherView: NSView {
      var action: ((CGPoint) -> Void)?
      override func hitTest(_ point: NSPoint) -> NSView? {
        guard let e = NSApp.currentEvent,
          e.type == .rightMouseDown || (e.type == .leftMouseDown && e.modifierFlags.contains(.control))
        else { return nil }
        return super.hitTest(point)
      }
      override func rightMouseDown(with event: NSEvent) { report(event) }
      override func mouseDown(with event: NSEvent) { report(event) }
      /// Window content coordinates, top-left origin — SwiftUI's `.global` space.
      private func report(_ event: NSEvent) {
        guard let content = window?.contentView else { return }
        var p = content.convert(event.locationInWindow, from: nil)
        if !content.isFlipped { p.y = content.bounds.height - p.y }
        action?(p)
      }
    }
  }

  private let pad: CGFloat = 4
  private let margin: CGFloat = 8

  /// The submenu a root row opened, with that row's frame in `.global` space.
  private struct SubOpen: Equatable {
    let index: Int
    let row: CGRect
  }

  private struct MenuLayer: View {
    let open: ClairMenuController.Open
    let close: () -> Void
    @State private var size: CGSize?
    @State private var shown = false
    @FocusState private var focused: Bool
    @State private var active: Int?
    @State private var sub: SubOpen?
    @State private var subSize: CGSize?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
      GeometryReader { geo in
        let origin = geo.frame(in: .global).origin
        let x = open.at.x - origin.x, y = open.at.y - origin.y
        let w = size?.width ?? 0, h = size?.height ?? 0
        let flipX = x + w > geo.size.width - margin, flipY = y + h > geo.size.height - margin
        let left = min(max(flipX ? x - w : x, margin), geo.size.width - w - margin)
        let top = min(max(flipY ? y - h : y, margin), geo.size.height - h - margin)
        ZStack(alignment: .topLeading) {
          // Catches the dismissing click so it never lands underneath; a right-click also just closes.
          Color.clear.contentShape(Rectangle()).onTapGesture(perform: close)
            .overlay(RightClickCatcher { _ in close() })
          MenuPanel(spec: open.spec, active: $active, sub: $sub, close: close)
            .fixedSize()
            .onGeometryChange(for: CGSize.self, of: { $0.size }) { size = $0 }
            .scaleEffect(shown || reduceMotion ? 1 : Motion.overlayOpenScale, anchor: UnitPoint(x: flipX ? 1 : 0, y: flipY ? 1 : 0))
            .opacity(size == nil ? 0 : shown || reduceMotion ? 1 : 0)
            .offset(x: left, y: top)
            .focusable().focusEffectDisabled().focused($focused)
            .onKeyPress(phases: .down) { key in handle(key) }
          // Drawn above the whole root panel (not as a row overlay, which later rows painted over).
          // Like the mock's placeSub: shares the panel's right edge, flips left when there is no room,
          // and lines its first row up with the row that opened it.
          if let s = sub, case .item(let it) = open.spec.entries[s.index], let entries = it.submenu {
            let sw = subSize?.width ?? 0, sh = subSize?.height ?? 0
            let right = left + w - 1
            let subLeft = right + sw > geo.size.width - margin ? left - sw + 1 : right
            let subTop = min(max(s.row.minY - origin.y - pad - 1, margin), geo.size.height - sh - margin)
            SubPanel(entries: entries, close: close)
              .onGeometryChange(for: CGSize.self, of: { $0.size }) { subSize = $0 }
              .opacity(subSize == nil ? 0 : 1)
              .offset(x: subLeft, y: subTop)
              .id(s.index)
          }
        }
      }
      .onAppear {
        focused = true
        withAnimation(.timingCurve(0.2, 0, 0, 1, duration: 0.09)) { shown = true }
      }
      .onDisappear { NSApp.keyWindow?.makeFirstResponder(nil) }
    }

    private func handle(_ key: KeyPress) -> KeyPress.Result {
      let entries = open.spec.entries
      switch key.key {
      case .downArrow, .upArrow:
        let dir = key.key == .downArrow ? 1 : -1, n = entries.count
        var i = active ?? (dir > 0 ? -1 : n)
        for _ in 0..<n {
          i = (i + dir + n) % n
          if entries[i].selectable { active = i; break }
        }
      case .return, .space:
        if let i = active, case .item(let it) = entries[i], !it.disabled, it.submenu == nil { close(); it.run() }
      case .escape: close()
      default: close()
      }
      return .handled
    }
  }

  private struct MenuPanel: View {
    let spec: ClairMenuSpec
    @Binding var active: Int?
    @Binding var sub: SubOpen?
    let close: () -> Void
    @State private var rows: [Int: CGRect] = [:]

    var body: some View {
      VStack(alignment: .leading, spacing: 0) {
        if let title = spec.title {
          VStack(alignment: .leading, spacing: 2) {
            Text(title).font(Typography.font(Typography.chromeStrong)).foregroundStyle(C.textPrimary)
            if let s = spec.sub {
              Text(s).font(Typography.font(Typography.chrome)).truncationMode(.head).foregroundStyle(C.textMuted)
            }
          }
          .lineLimit(1).padding(.horizontal, 8).padding(.vertical, 4)
          rule
        }
        ForEach(Array(spec.entries.enumerated()), id: \.offset) { i, entry in
          switch entry {
          case .separator: rule
          case .item(let it): row(i, it)
          case .swatches(let value, let pick): swatchRow(value, pick)
          }
        }
      }
      .padding(pad)
      .frame(minWidth: 220, maxWidth: 320, alignment: .leading)
      .sheetSurface()
      .overlayShadow()
      .onHover { if !$0, sub == nil { active = nil } }
    }

    private var rule: some View { Rectangle().fill(L.hairline).frame(height: 1).padding(.horizontal, 8).padding(.vertical, 4) }

    private func swatchRow(_ value: String, _ pick: @escaping (String) -> Void) -> some View {
      HSBPicker(initial: DesignTokens.GroupColor.resolve(value) ?? .gray, pick: pick)
        .padding(6)
        .onHover { if $0 { active = nil; sub = nil } }
    }

    private func row(_ i: Int, _ it: ClairMenuItem) -> some View {
      let on = active == i && !it.disabled
      let quiet = it.disabled ? C.textMuted : on ? C.textSecondary : C.textMuted
      return HStack(spacing: 8) {
        Text(it.label).font(Typography.font(it.destructive ? Typography.chromeStrong : Typography.chrome))
          .foregroundStyle(it.disabled ? C.textMuted : on || it.destructive ? C.textPrimary : C.textSecondary)
          .lineLimit(1)
        Spacer(minLength: 0)
        if let s = it.shortcut { Text(s).font(Typography.font(Typography.chrome).monospacedDigit()).foregroundStyle(quiet).padding(.leading, 12) }
        if it.submenu != nil {
          Image(systemName: "chevron.right").font(.system(size: Typography.chromeSize(9), weight: .semibold)).foregroundStyle(quiet).padding(.leading, 12)
        }
      }
      .padding(.horizontal, 8).frame(height: RowHeight.default)
      .background(on ? C.surfaceActive : .clear, in: RoundedRectangle(cornerRadius: Radius.card))
      .contentShape(Rectangle())
      .onTapGesture {
        guard !it.disabled, it.submenu == nil else { return }
        close(); it.run()
      }
      .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { rows[i] = $0 }
      .onHover { inside in
        guard inside else { return }
        active = it.disabled ? nil : i
        sub = it.submenu == nil || it.disabled ? nil : rows[i].map { SubOpen(index: i, row: $0) }
      }
    }
  }

  private struct SubPanel: View {
    let entries: [ClairMenuEntry]
    let close: () -> Void
    @State private var active: Int?
    var body: some View { MenuPanel(spec: ClairMenuSpec(entries: entries), active: $active, sub: .constant(nil), close: close).fixedSize() }
  }

  /// Same overlay material as the menu, centred, over a light scrim.
  private struct DialogLayer: View {
    let dialog: ClairDialog
    let dismiss: () -> Void
    @State private var text = ""
    @FocusState private var fieldFocused: Bool

    var body: some View {
      ZStack {
        Color.black.opacity(0.32).contentShape(Rectangle()).onTapGesture(perform: dismiss)
        VStack(alignment: .leading, spacing: 12) {
          Text(dialog.title).font(Typography.font(Typography.title)).foregroundStyle(C.textPrimary)
          if let m = dialog.message { Text(m).font(Typography.font(Typography.chrome)).foregroundStyle(C.textSecondary) }
          if dialog.initial != nil {
            TextField("", text: $text).textFieldStyle(.plain).font(Typography.font(Typography.chrome))
              .foregroundStyle(C.textPrimary)
              .padding(.horizontal, 8).frame(height: RowHeight.default)
              .background(C.chrome, in: RoundedRectangle(cornerRadius: Radius.control))
              .overlay(RoundedRectangle(cornerRadius: Radius.control).stroke(fieldFocused ? L.ring : L.hairline))
              .focused($fieldFocused)
              .onSubmit(confirm)
          }
          HStack(spacing: 8) {
            Spacer(minLength: 0)
            Button(action: dismiss) {
              Text(tr("キャンセル")).font(Typography.font(Typography.chrome)).foregroundStyle(C.textSecondary).padding(.horizontal, 12).frame(height: RowHeight.default)
            }.buttonStyle(.hoverWash).keyboardShortcut(.cancelAction)
            Button(action: confirm) {
              Text(dialog.confirm).font(Typography.font(Typography.chromeStrong)).foregroundStyle(C.textPrimary)
                .padding(.horizontal, 12).frame(height: RowHeight.default)
                .controlFill()
            }.buttonStyle(.hoverWash).keyboardShortcut(dialog.initial == nil ? .defaultAction : nil)
          }
        }
        .padding(16).frame(width: 360)
        .sheetSurface()
        .overlayShadow()
      }
      .onAppear {
        text = dialog.initial ?? ""
        fieldFocused = dialog.initial != nil
      }
    }

    private func confirm() {
      let value = text
      dismiss()
      dialog.onConfirm(value)
    }
  }
  /// In-menu colour picker: a saturation/brightness square over a hue strip. Writes once per drag, on release.
  private struct HSBPicker: View {
    let pick: (String) -> Void
    @State private var h: Double
    @State private var s: Double
    @State private var b: Double
    @State private var open = false

    init(initial: Color, pick: @escaping (String) -> Void) {
      self.pick = pick
      let c = NSColor(initial).usingColorSpace(.sRGB) ?? .gray
      _h = State(initialValue: c.hueComponent); _s = State(initialValue: c.saturationComponent); _b = State(initialValue: c.brightnessComponent)
    }

    var body: some View {
      VStack(alignment: .leading, spacing: 8) {
        // Collapsed by default: the picker opens only when asked for.
        Button { open.toggle() } label: {
          HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: Radius.control).fill(Color(hue: h, saturation: s, brightness: b)).frame(width: 18, height: 12)
            Text(tr("色を変更")).font(Typography.font(Typography.chrome)).foregroundStyle(C.textSecondary)
            Spacer(minLength: 0)
            Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: Typography.chromeSize(9), weight: .semibold)).foregroundStyle(C.textMuted)
          }
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(open ? tr("カラーピッカーを閉じる") : tr("カラーピッカーを開く"))
        if open { picker }
      }
      .frame(width: 208)
    }

    private var picker: some View {
      VStack(spacing: 8) {
        GeometryReader { g in
          ZStack {
            Color(hue: h, saturation: 1, brightness: 1)
            LinearGradient(colors: [.white, .white.opacity(0)], startPoint: .leading, endPoint: .trailing)
            LinearGradient(colors: [.black.opacity(0), .black], startPoint: .top, endPoint: .bottom)
            Circle().stroke(.white, lineWidth: 2).frame(width: 12, height: 12)
              .position(x: s * g.size.width, y: (1 - b) * g.size.height)
          }
          .clipShape(RoundedRectangle(cornerRadius: Radius.control))
          .gesture(DragGesture(minimumDistance: 0)
            .onChanged { s = clamp($0.location.x / g.size.width); b = 1 - clamp($0.location.y / g.size.height) }
            .onEnded { _ in commit() })
        }
        .frame(height: 120)
        .accessibilityLabel(tr("彩度と明るさ"))
        GeometryReader { g in
          LinearGradient(colors: stride(from: 0.0, through: 1, by: 1.0 / 6).map { Color(hue: $0, saturation: 1, brightness: 1) },
                         startPoint: .leading, endPoint: .trailing)
            .clipShape(Capsule())
            .overlay(Circle().stroke(.white, lineWidth: 2).frame(width: 12, height: 12).position(x: h * g.size.width, y: g.size.height / 2))
            .gesture(DragGesture(minimumDistance: 0)
              .onChanged { h = clamp($0.location.x / g.size.width) }
              .onEnded { _ in commit() })
        }
        .frame(height: 12)
        .accessibilityLabel(tr("色相"))
      }
    }

    private func clamp(_ v: Double) -> Double { min(1, max(0, v)) }

    private func commit() {
      let c = NSColor(hue: h, saturation: s, brightness: b, alpha: 1).usingColorSpace(.sRGB)!
      pick(String(format: "#%02x%02x%02x", Int((c.redComponent * 255).rounded()), Int((c.greenComponent * 255).rounded()), Int((c.blueComponent * 255).rounded())))
    }
  }
#endif
