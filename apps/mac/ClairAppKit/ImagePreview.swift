#if os(macOS)
  import AppKit
  import ClairDesignSystem
  import ClairShared
  import SwiftUI

  private typealias C = DesignTokens.Color

  /// A picture in a pane (canvas `ImageZoom`): opens whole, never above its own size. A click zooms in on the point clicked
  /// and a click again goes back, a drag moves the zoomed picture, and the slider sets the size. Pinch and scroll are AppKit's.
  struct ImagePreview: View {
    let image: NSImage
    let label: String
    var onFocus: (() -> Void)? = nil
    @State private var zoom = ImageZoom()

    var body: some View {
      ImageZoomSurface(image: image, label: label, zoom: zoom, onFocus: onFocus)
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(C.canvas)
        .overlay(alignment: .bottomTrailing) { bar.padding(8) }
    }

    private var percent: String { "\(Int((zoom.scale * 100).rounded()))%" }

    private var bar: some View {
      HStack(spacing: 8) {
        // Logarithmic, so doubling the size is the same travel anywhere on the track.
        Slider(value: Binding(get: { log2(zoom.scale) }, set: { zoom.view?.setZoom(exp2($0)) }),
               in: log2(zoom.fit)...log2(ImageZoom.maxScale))
          .controlSize(.small).tint(C.textTertiary).frame(width: 140)
          .help(tr("ズーム")).accessibilityLabel(tr("ズーム")).accessibilityValue(percent)
        Text(percent).font(Typography.font(Typography.chrome)).monospacedDigit().foregroundStyle(C.textSecondary)
          .frame(width: 40, alignment: .trailing).accessibilityHidden(true)
      }
      .padding(.horizontal, 10).frame(height: 38)
      .background(C.chromeRaised, in: RoundedRectangle(cornerRadius: Radius.card))
      .overlay(RoundedRectangle(cornerRadius: Radius.card).strokeBorder(DesignTokens.Line.strong))
    }
  }

  /// What the slider shows of the scroll view's magnification: 1 is the picture's own size.
  @MainActor @Observable final class ImageZoom {
    static let maxScale: CGFloat = 8
    fileprivate(set) var scale: CGFloat = 1
    /// The scale that shows the whole picture; the slider's lower end.
    fileprivate(set) var fit: CGFloat = 1
    @ObservationIgnored fileprivate(set) weak var view: ImageZoomView?
  }

  private struct ImageZoomSurface: NSViewRepresentable {
    let image: NSImage
    let label: String
    let zoom: ImageZoom
    let onFocus: (() -> Void)?

    func makeNSView(context: Context) -> ImageZoomView { ImageZoomView(zoom: zoom) }
    func updateNSView(_ v: ImageZoomView, context: Context) {
      v.show(image, label: label)
      v.onFocus = onFocus
    }
  }

  final class ImageZoomView: NSScrollView {
    /// Space kept around the whole picture.
    static let margin: CGFloat = 16
    var onFocus: (() -> Void)?
    private let zoom: ImageZoom
    private let picture = NSImageView()
    private var press: (at: NSPoint, last: NSPoint, dragged: Bool)?
    private var fitted: Bool { magnification <= zoom.fit * 1.001 }

    init(zoom: ImageZoom) {
      self.zoom = zoom
      super.init(frame: .zero)
      zoom.view = self
      contentView = CenteringClipView()
      drawsBackground = false
      picture.imageScaling = .scaleAxesIndependently
      documentView = picture
      allowsMagnification = true
      maxMagnification = ImageZoom.maxScale
      hasVerticalScroller = true; hasHorizontalScroller = true
      verticalScroller = ClairScroller(); horizontalScroller = ClairScroller()
      scrollerStyle = .overlay; autohidesScrollers = true
    }
    /// AppKit puts the system's style back once on screen; with a mouse that is the one that takes room from the picture.
    override var scrollerStyle: NSScroller.Style {
      get { super.scrollerStyle }
      set { super.scrollerStyle = .overlay }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(_ image: NSImage, label: String) {
      picture.setAccessibilityLabel(label)
      guard picture.image !== image else { return }
      picture.image = image
      picture.setFrameSize(NSSize(width: max(image.size.width, 1), height: max(image.size.height, 1)))
      needsLayout = true
    }

    /// A pane that changes size keeps the whole picture whole, and a zoomed one at its scale.
    override func layout() {
      super.layout()
      guard frame.width > 0, frame.height > 0 else { return }
      let whole = fitted, size = picture.frame.size
      let fit = min(1, max(frame.width - 2 * Self.margin, 1) / size.width, max(frame.height - 2 * Self.margin, 1) / size.height)
      if fit != zoom.fit { zoom.fit = fit }
      minMagnification = fit
      if whole || magnification < fit { magnification = fit }
      sync()
    }

    /// About `point` in the picture, or the middle of what is shown.
    func setZoom(_ scale: CGFloat, at point: NSPoint? = nil) {
      let shown = contentView.bounds
      setMagnification(min(max(scale, zoom.fit), ImageZoom.maxScale), centeredAt: point ?? NSPoint(x: shown.midX, y: shown.midY))
      sync()
    }

    // Every change of magnification or position ends here, a pinch included.
    override func reflectScrolledClipView(_ clip: NSClipView) {
      super.reflectScrolledClipView(clip)
      sync()
    }

    private func sync() {
      guard zoom.scale != magnification else { return }
      zoom.scale = magnification
      window?.invalidateCursorRects(for: self)
    }

    // With nothing to scroll, a sideways swipe belongs to the strip of panes.
    override func scrollWheel(with e: NSEvent) {
      if fitted { nextResponder?.scrollWheel(with: e) } else { super.scrollWheel(with: e) }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
      guard let hit = super.hitTest(point) else { return nil }
      return hit.isDescendant(of: contentView) ? self : hit
    }

    override func resetCursorRects() {
      let cursor: NSCursor = if #available(macOS 15, *) { fitted ? .zoomIn : .zoomOut } else { .pointingHand }
      addCursorRect(convert(picture.bounds, from: picture).intersection(bounds), cursor: cursor)
    }

    override func mouseDown(with e: NSEvent) {
      onFocus?()
      press = (e.locationInWindow, e.locationInWindow, false)
    }

    override func mouseDragged(with e: NSEvent) {
      guard var p = press else { return }
      let now = e.locationInWindow
      if !p.dragged {
        guard hypot(now.x - p.at.x, now.y - p.at.y) >= 3 else { return }
        p.dragged = true
        if !fitted { NSCursor.closedHand.set() }
      }
      if !fitted {
        var to = contentView.bounds
        to.origin.x -= (now.x - p.last.x) / magnification
        to.origin.y -= (now.y - p.last.y) / magnification
        contentView.scroll(to: contentView.constrainBoundsRect(to).origin)
        reflectScrolledClipView(contentView)
      }
      p.last = now
      press = p
    }

    override func mouseUp(with e: NSEvent) {
      guard let p = press else { return }
      press = nil
      if p.dragged { window?.invalidateCursorRects(for: self); return }
      let at = picture.convert(e.locationInWindow, from: nil)
      guard picture.bounds.contains(at) else { return }
      // Its own size, unless the whole picture is already about that large.
      if fitted { setZoom(max(1, zoom.fit * 2), at: at) } else { setZoom(zoom.fit) }
    }
  }

  /// Keeps a picture smaller than the pane in its middle.
  private final class CenteringClipView: NSClipView {
    override func constrainBoundsRect(_ proposed: NSRect) -> NSRect {
      var r = super.constrainBoundsRect(proposed)
      guard let d = documentView?.frame else { return r }
      if r.width > d.width { r.origin.x = d.midX - r.width / 2 }
      if r.height > d.height { r.origin.y = d.midY - r.height / 2 }
      return r
    }
  }
#endif
