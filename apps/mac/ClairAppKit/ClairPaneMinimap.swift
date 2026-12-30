#if os(macOS)
  import AppKit
  import ClairShared
  import ClairDesignSystem
  import ClairWorkspace
  import SwiftUI

  // The pane area's sideways navigator (canvas 「ペインの横移動(ミニマップ)」, design system `PaneMinimap`, owner 2026-12-07).
  // When the panes do not fit, the area scrolls sideways with its scroller hidden; this map takes the scroller's place.

  /// The pane area's NSScrollView as the minimap needs it: where it is scrolled to, how wide it is, and a way to move it.
  @MainActor @Observable final class PaneAreaScroll {
    fileprivate weak var view: NSScrollView?
    private(set) var x: CGFloat = 0
    private(set) var content: CGFloat = 0
    private(set) var viewport: CGFloat = 0
    var overflows: Bool { content > viewport + 1 }

    fileprivate func sync() {
      guard let sv = view else { return }
      let b = sv.contentView.bounds, w = sv.documentView?.frame.width ?? 0
      if x != b.minX { x = b.minX }
      if viewport != b.width { viewport = b.width }
      if content != w { content = w }
    }

    func scroll(to newX: CGFloat) {
      guard let sv = view else { return }
      let clip = sv.contentView
      clip.scroll(to: NSPoint(x: min(max(0, newX), max(0, content - viewport)), y: clip.bounds.minY))
      sv.reflectScrolledClipView(clip)
    }

    /// Scrolls just far enough to have the pane at `frame` (shares of the content, `PaneTree.frames`) in sight.
    func reveal(_ frame: CGRect) {
      let left = frame.minX * content, right = frame.maxX * content
      if left < x { scroll(to: left) } else if right > x + viewport { scroll(to: min(left, right - viewport)) }
    }
  }

  /// Sits in the scrolled content's background, finds the enclosing NSScrollView and mirrors it into `scroll`.
  struct PaneAreaScrollProbe: NSViewRepresentable {
    let scroll: PaneAreaScroll
    final class Probe: NSView {
      var scroll: PaneAreaScroll?
      private var tokens: [NSObjectProtocol] = []
      override func hitTest(_ point: NSPoint) -> NSView? { nil }
      // The probe is as wide as the content, so the content's width changes arrive here.
      override func setFrameSize(_ newSize: NSSize) { super.setFrameSize(newSize); scroll?.sync() }
      override func viewDidMoveToWindow() {
        tokens.forEach(NotificationCenter.default.removeObserver); tokens = []
        guard window != nil, let sv = enclosingScrollView, let scroll else { return }
        scroll.view = sv
        let clip = sv.contentView
        clip.postsBoundsChangedNotifications = true
        clip.postsFrameChangedNotifications = true
        for name in [NSView.boundsDidChangeNotification, NSView.frameDidChangeNotification] {
          tokens.append(NotificationCenter.default.addObserver(forName: name, object: clip, queue: .main) { [weak scroll] _ in
            MainActor.assumeIsolated { scroll?.sync() }
          })
        }
        scroll.sync()
      }
    }
    func makeNSView(context: Context) -> Probe { let p = Probe(); p.scroll = scroll; return p }
    func updateNSView(_ nsView: Probe, context: Context) {}
  }

  /// Overlaid at the pane area's top-right. Hidden off the window edge; the pointer at that edge slides its tab in, a click
  /// opens the map, and once scrolling stops it slides back out.
  struct PaneMinimap: View {
    let scroll: PaneAreaScroll
    let node: PaneTree.Node
    let focused: Int
    @State private var hot = false
    @State private var open = false
    @State private var hide: Task<Void, Never>?
    @State private var close: Task<Void, Never>?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let mapWidth: CGFloat = 220
    private let edge = DesignTokens.Glass.inset  // the gap between the pane area and the window edge

    var body: some View {
      if scroll.overflows {
        ZStack(alignment: .topTrailing) {
          // The hot edge: the window-edge gap beside the area's top-right corner, so it never covers a pane.
          Color.clear.contentShape(Rectangle()).frame(width: edge, height: 44).offset(x: edge).onHover(perform: hover)
          if open {
            sheet.transition(.move(edge: .trailing).combined(with: .opacity))
          } else if hot {
            tab.offset(x: edge).transition(.move(edge: .trailing).combined(with: .opacity))
          }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: Motion.screenDuration), value: hot)
        .animation(reduceMotion ? nil : .easeOut(duration: Motion.screenDuration), value: open)
      }
    }

    private var tab: some View {
      let shape = UnevenRoundedRectangle(topLeadingRadius: 16, bottomLeadingRadius: 16, style: .continuous)
      return Button {
        open = true; hot = false
        closeLater(.milliseconds(1500))  // opened and never visited: do not stay out
      } label: {
        Image(systemName: "rectangle.split.3x1").font(.system(size: 13)).foregroundStyle(DesignTokens.Color.textQuiet)
          .frame(width: 30, height: RowHeight.control).contentShape(shape)
      }
      .buttonStyle(.plain)
      .background(DesignTokens.Glass.sheetFill, in: shape).background(.ultraThinMaterial, in: shape)
      .overlay(shape.strokeBorder(DesignTokens.Line.edge))
      .onHover(perform: hover)
      .help(tr("ペインの全体を見る")).accessibilityLabel(tr("ペインの全体を見る"))
    }

    private var sheet: some View {
      let w = Self.mapWidth, h = (w * scroll.viewportHeightRatio).rounded()
      let content = max(scroll.content, 1)
      return ZStack(alignment: .topLeading) {
        ForEach(PaneTree.frames(node), id: \.id) { p in
          let r = CGRect(x: p.frame.minX * w, y: p.frame.minY * h, width: p.frame.width * w, height: p.frame.height * h).insetBy(dx: 2, dy: 2)
          RoundedRectangle(cornerRadius: Radius.control, style: .continuous).fill(DesignTokens.Color.canvas)
            .overlay(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).strokeBorder(p.id == focused ? DesignTokens.Glass.rim : DesignTokens.Line.edge))
            .overlay(Image(systemName: Self.icon(p.kind)).font(.system(size: 13))
              .foregroundStyle(p.id == focused ? DesignTokens.Color.textPrimary : DesignTokens.Color.textQuiet))
            .frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY)
        }
        RoundedRectangle(cornerRadius: Radius.control, style: .continuous).fill(DesignTokens.Wash.soft)
          .overlay(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).strokeBorder(DesignTokens.Color.textQuiet, lineWidth: 1.5))
          .frame(width: scroll.viewport / content * w, height: h + 6).offset(x: scroll.x / content * w, y: -3)
      }
      .frame(width: w, height: h, alignment: .topLeading)
      .overlay(MapInput(onPoint: { f in scroll.scroll(to: f * scroll.content - scroll.viewport / 2) },
                        onWheel: { d in scroll.scroll(to: scroll.x - d) },
                        onEnd: { closeLater(.milliseconds(500)) }))
      .padding(12)
      .sheetSurface()
      .overlayShadow()
      .onHover { inside in if inside { close?.cancel() } else { closeLater(.milliseconds(300)) } }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(tr("ペインの全体"))
    }

    private func hover(_ inside: Bool) {
      hide?.cancel()
      if inside { hot = true; return }
      hide = Task { try? await Task.sleep(for: .milliseconds(250)); if !Task.isCancelled { hot = false } }
    }

    private func closeLater(_ delay: Duration) {
      close?.cancel()
      close = Task { try? await Task.sleep(for: delay); if !Task.isCancelled { open = false } }
    }

    private static func icon(_ kind: PaneKind) -> String {
      switch kind {
      case .editor: "doc.text"
      case .terminal: "terminal"
      case .preview: "doc.richtext"
      case .graph: "point.3.connected.trianglepath.dotted"
      case .chat: "bubble.left.and.bubble.right"
      }
    }
  }

  extension PaneAreaScroll {
    /// Map height per map width: the area's height over the content's width.
    var viewportHeightRatio: CGFloat {
      guard let sv = view, content > 0 else { return 0.5 }
      return min(max(sv.contentView.bounds.height / content, 0.3), 0.9)
    }
  }

  /// The map's input, in AppKit: a click or drag centres the visible frame on the pointer; any wheel or swipe (either axis,
  /// since the map only moves sideways) scrolls the area. `onEnd` fires when a drag or a scroll gesture's momentum ends.
  private struct MapInput: NSViewRepresentable {
    let onPoint: (CGFloat) -> Void
    let onWheel: (CGFloat) -> Void
    let onEnd: () -> Void
    final class Input: NSView {
      var onPoint: (CGFloat) -> Void = { _ in }
      var onWheel: (CGFloat) -> Void = { _ in }
      var onEnd: () -> Void = {}
      private func point(_ e: NSEvent) { onPoint(min(max(0, convert(e.locationInWindow, from: nil).x / max(bounds.width, 1)), 1)) }
      override func mouseDown(with e: NSEvent) { point(e) }
      override func mouseDragged(with e: NSEvent) { point(e) }
      override func mouseUp(with e: NSEvent) { onEnd() }
      override func scrollWheel(with e: NSEvent) {
        let d = abs(e.scrollingDeltaX) >= abs(e.scrollingDeltaY) ? e.scrollingDeltaX : e.scrollingDeltaY
        onWheel(e.hasPreciseScrollingDeltas ? d : d * 10)
        // Re-armed by every event, so it fires once the fingers lift and the momentum runs out.
        onEnd()
      }
    }
    func makeNSView(context: Context) -> Input { Input() }
    func updateNSView(_ v: Input, context: Context) { v.onPoint = onPoint; v.onWheel = onWheel; v.onEnd = onEnd }
  }
#endif
