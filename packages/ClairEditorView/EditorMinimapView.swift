import ClairEditorCore
import CoreGraphics

/// One minimap bar: a run of non-blank characters, in columns, with the token kind it is painted in (nil = plain text).
struct MinimapBar: Equatable {
  let start: Int
  let end: Int
  let kind: EditorTokenKind?
}

enum EditorMinimap {
  /// Columns a row is drawn to; longer rows are cut there. A tab advances to the next multiple of 4.
  static let columns = 64

  /// Splits one row of text into bars at blanks and wherever the token kind changes.
  /// `kind` maps a UTF-8 offset within `text` to the kind covering it.
  static func bars(_ text: Substring, kind: (Int) -> EditorTokenKind?) -> [MinimapBar] {
    var bars: [MinimapBar] = []
    var column = 0
    var offset = 0
    for ch in text {
      guard column < columns else { break }
      let width = ch == "\t" ? 4 - column % 4 : 1
      if !ch.isWhitespace {
        let k = kind(offset)
        if let last = bars.last, last.end == column, last.kind == k {
          bars[bars.count - 1] = MinimapBar(start: last.start, end: column + 1, kind: k)
        } else {
          bars.append(MinimapBar(start: column, end: column + 1, kind: k))
        }
      }
      column += width
      offset += ch.utf8.count
    }
    return bars
  }

  /// The first row the minimap shows. When the document has more rows than fit, the window slides with the scroll
  /// position so both ends of the document are reachable (VS Code's minimap does the same).
  static func firstRow(topRow: CGFloat, maxTopRow: CGFloat, totalRows: Int, capacity: Int) -> CGFloat {
    guard totalRows > capacity, maxTopRow > 0 else { return 0 }
    return min(max(topRow, 0), maxTopRow) / maxTopRow * CGFloat(totalRows - capacity)
  }
}

#if os(macOS)
  import AppKit

  /// Settings › エディタ «ミニマップを表示»: a column at the editor's right edge that draws each row as 1 pt-per-column
  /// bars in its token colour, with the viewport as a slider. A click brings the slider under the pointer; dragging scrolls.
  /// Only the rows that fit in the column are read and drawn (`INV-PERF-001`); a row reads at most
  /// `columns` characters, so a 10 MiB single line costs the same as a short one (`INV-PERF-003`).
  public final class EditorMinimapView: NSView {
    public static let width: CGFloat = 76
    static let rowHeight: CGFloat = 2
    static let inset: CGFloat = 6
    weak var editor: ClairEditorView?
    private var grab: CGFloat?
    private var hovering = false { didSet { if hovering != oldValue { needsDisplay = true } } }

    public override var isFlipped: Bool { true }

    init(editor: ClairEditorView) {
      self.editor = editor
      super.init(frame: .zero)
      addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }
    required init?(coder: NSCoder) { nil }

    // Viewport geometry in rows of the editor.
    private struct Frame { let total: Int; let top: CGFloat; let visible: CGFloat; let maxTop: CGFloat; let first: CGFloat }
    private var geometry: Frame? {
      guard let editor, let clip = editor.enclosingScrollView?.contentView else { return nil }
      let lh = editor.lineHeight
      let total = editor.rowMap.rowCount
      let maxTop = max((editor.frame.height - clip.bounds.height) / lh, 0)
      let top = clip.bounds.minY / lh
      let capacity = Int(bounds.height / Self.rowHeight)
      return Frame(
        total: total, top: top, visible: clip.bounds.height / lh, maxTop: maxTop,
        first: EditorMinimap.firstRow(topRow: top, maxTopRow: maxTop, totalRows: total, capacity: capacity))
    }

    public override func draw(_ dirtyRect: NSRect) {
      guard let editor, let g = geometry, let context = NSGraphicsContext.current?.cgContext else { return }
      // `dirtyRect` is not always clipped to this view (offscreen `cacheDisplay` hands the host's), so clip here.
      context.clip(to: bounds)
      context.setFillColor(editor.background.cgColor)
      context.fill(bounds)
      let rh = Self.rowHeight
      let firstRow = Int(g.first.rounded(.down))
      let shift = (g.first - CGFloat(firstRow)) * rh
      let rows = Int(bounds.height / rh) + 1
      context.saveGState()
      context.setAlpha(0.55)
      var lastColor: (EditorTokenKind?, CGColor)?
      for i in 0..<rows {
        let row = firstRow + i
        guard row < g.total else { break }
        let (line, sub) = editor.rowMap.line(atRow: row)
        // ponytail: a soft-wrapped line's continuation rows stay blank; draw them from rowStarts if it ever matters.
        guard sub == 0, let textLine = try? editor.snapshot.line(at: TextLineIndex(line)),
          let (text, base) = prefix(of: textLine.contentRange, in: editor.snapshot)
        else { continue }
        let spans = editor.highlightIndex.overlapping(TextUTF8Range(UTF8Offset(base), UTF8Offset(base + text.utf8.count)))
        let bars = EditorMinimap.bars(Substring(text)) { local in
          let at = base + local
          return spans.last { $0.range.lowerBound.value <= at && at < $0.range.upperBound.value }?.kind
        }
        let y = CGFloat(i) * rh - shift
        for bar in bars {
          if lastColor == nil || lastColor!.0 != bar.kind {
            let color = bar.kind.map { editor.tokenColors[$0] ?? $0.defaultColor } ?? editor.textColor
            lastColor = (bar.kind, color.cgColor)
          }
          context.setFillColor(lastColor!.1)
          context.fill(CGRect(x: Self.inset + CGFloat(bar.start), y: y, width: CGFloat(bar.end - bar.start), height: rh * 0.7))
        }
      }
      context.restoreGState()
      // The caret's row.
      if let head = editor.selection.selections.first?.head,
        let line = try? editor.snapshot.position(at: head, columnUnit: UTF8Unit.self, rounding: .down).line.value
      {
        let y = (CGFloat(editor.rowMap.row(of: line)) - g.first) * rh
        context.setFillColor(NSColor.white.withAlphaComponent(0.4).cgColor)
        context.fill(CGRect(x: Self.inset, y: y, width: CGFloat(EditorMinimap.columns), height: rh))
      }
      // The viewport slider (Liquid Glass: white 6%, 10% while pointed at or dragged).
      context.setFillColor(NSColor.white.withAlphaComponent(hovering || grab != nil ? 0.10 : 0.06).cgColor)
      context.fill(sliderRect(g))
    }

    /// The first `columns`×4 bytes of a line — never the whole of a long line. Backs off to a UTF-8 boundary.
    private func prefix(of range: TextUTF8Range, in snapshot: TextSnapshot) -> (String, Int)? {
      let lower = range.lowerBound.value
      var upper = min(range.upperBound.value, lower + EditorMinimap.columns * 4)
      while upper > lower {
        if let text = try? snapshot.text(in: TextUTF8Range(UTF8Offset(lower), UTF8Offset(upper))) { return (text, lower) }
        upper -= 1
      }
      return upper == lower ? ("", lower) : nil
    }

    private func sliderRect(_ g: Frame) -> CGRect {
      CGRect(x: 0, y: (g.top - g.first) * Self.rowHeight, width: bounds.width, height: g.visible * Self.rowHeight)
    }

    /// Slider top in points per row of scroll: the slider moves `k` points for each row the editor scrolls.
    private func pointsPerRow(_ g: Frame) -> CGFloat {
      let capacity = bounds.height / Self.rowHeight
      guard CGFloat(g.total) > capacity, g.maxTop > 0 else { return Self.rowHeight }
      return max(Self.rowHeight * (1 - (CGFloat(g.total) - capacity) / g.maxTop), 0.01)
    }

    private func scroll(toTopRow top: CGFloat) {
      guard let editor, let scroll = editor.enclosingScrollView, let g = geometry else { return }
      let clip = scroll.contentView
      let y = min(max(top, 0), g.maxTop) * editor.lineHeight
      clip.scroll(to: NSPoint(x: clip.bounds.minX, y: y))
      scroll.reflectScrolledClipView(clip)
    }

    public override func mouseDown(with event: NSEvent) {
      guard let g = geometry else { return }
      let p = convert(event.locationInWindow, from: nil)
      let slider = sliderRect(g)
      if slider.contains(p) {
        grab = p.y - slider.minY
      } else {
        // Bring the slider's middle under the pointer (the clicked row, when the whole file fits), then drag from there.
        grab = slider.height / 2
        scroll(toTopRow: (p.y - slider.height / 2) / pointsPerRow(g))
      }
      needsDisplay = true
    }

    public override func mouseDragged(with event: NSEvent) {
      guard let grab, let g = geometry else { return }
      let p = convert(event.locationInWindow, from: nil)
      scroll(toTopRow: (p.y - grab) / pointsPerRow(g))
    }

    public override func mouseUp(with event: NSEvent) {
      grab = nil
      needsDisplay = true
    }

    public override func mouseEntered(with event: NSEvent) { hovering = true }
    public override func mouseExited(with event: NSEvent) { hovering = false }
    // The editor's I-beam stops at the minimap.
    public override func resetCursorRects() { addCursorRect(bounds, cursor: .arrow) }
  }

  /// The editor's scroll view with an optional minimap beside it at the right edge, outside the scrolled content
  /// (so soft wrap and the overlay scroller see the narrower width).
  public final class EditorMinimapHost: NSView {
    public let scroll: NSScrollView
    public private(set) var minimap: EditorMinimapView?

    public init(scroll: NSScrollView) {
      self.scroll = scroll
      super.init(frame: .zero)
      addSubview(scroll)
    }
    required init?(coder: NSCoder) { nil }

    /// Adds or removes the minimap for the scroll view's document, which must be a `ClairEditorView`.
    public var showsMinimap = false {
      didSet {
        guard showsMinimap != oldValue else { return }
        let editor = scroll.documentView as? ClairEditorView
        if showsMinimap, let editor {
          let m = EditorMinimapView(editor: editor)
          addSubview(m)
          minimap = m
          editor.minimap = m
        } else {
          minimap?.removeFromSuperview()
          minimap = nil
          editor?.minimap = nil
        }
        // The minimap's slider is the vertical scroller; the horizontal one stays.
        scroll.hasVerticalScroller = minimap == nil
        place()
      }
    }

    private func place() {
      let w = minimap == nil ? 0 : min(EditorMinimapView.width, bounds.width)
      scroll.frame = NSRect(x: 0, y: 0, width: bounds.width - w, height: bounds.height)
      minimap?.frame = NSRect(x: bounds.width - w, y: 0, width: w, height: bounds.height)
    }
    public override func resizeSubviews(withOldSize oldSize: NSSize) { place() }
    public override func layout() {
      super.layout()
      place()
    }
  }
#endif
