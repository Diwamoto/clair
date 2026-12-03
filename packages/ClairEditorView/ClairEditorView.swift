import ClairEditorCore

#if os(macOS)
  import AppKit
  import CoreText

  /// The macOS native editor viewport (E06 rendering/hit-test/selection,
  /// E07 text input): a custom `NSView` that lays out, via CoreText, only
  /// the document lines currently intersecting its visible rect — never
  /// the whole document, never one subview per line. Meant as an
  /// `NSScrollView` document view; scrolling itself is standard AppKit
  /// clipping, not reimplemented here.
  ///
  /// This view never touches `TextBuffer`/`EditorTransactionManager`
  /// directly (same split E06 established for `onSelectionChange`):
  /// `onCommitEdits` (`ClairEditorView+Editing.swift`) is how typing, IME
  /// commits, clipboard, and drag/drop ask the owner to apply an edit and
  /// reflect the result back via `applyEdits`.
  public final class ClairEditorView: NSView {
    public private(set) var snapshot: TextSnapshot
    // `internal(set)`, not `private(set)`: E07's editing/IME/drag extensions
    // (separate files, same module) update selection locally the same way
    // this file's mouse handling always has.
    public internal(set) var selection: TextSelectionSet {
      didSet { openFoldsAroundSelection() }
    }
    public var highlights: [EditorHighlightSpan] = [] {
      didSet {
        highlightIndex = EditorSpanIndex(highlights, range: \.range)
        renderer.invalidateAll()
        needsDisplay = true
      }
    }
    public var diagnostics: [EditorDiagnosticSpan] = [] {
      didSet {
        diagnosticIndex = EditorSpanIndex(diagnostics, range: \.range)
        needsDisplay = true
      }
    }
    /// ⌘F: every match of the find bar's query, filled behind the text. Cleared on edit (the host re-searches).
    public var findMatches: [TextUTF8Range] = [] {
      didSet {
        findIndex = EditorSpanIndex(findMatches, range: { $0 })
        needsDisplay = true
      }
    }
    public var findMatchColor: NSColor = .findHighlightColor.withAlphaComponent(0.35) { didSet { needsDisplay = true } }
    var findIndex = EditorSpanIndex<TextUTF8Range>([], range: { $0 })
    /// E17: the word under a ⌘-hovering pointer (`onDefinitionHover` reports it) and, once the host has
    /// confirmed a definition for exactly that word, the underlined link that ⌘-click follows.
    public internal(set) var definitionHover: TextUTF8Range?
    public var definitionLink: TextUTF8Range? {
      didSet {
        guard definitionLink != oldValue else { return }
        (definitionLink == nil ? NSCursor.iBeam : NSCursor.pointingHand).set()
        needsDisplay = true
      }
    }
    public var definitionLinkColor: NSColor = .linkColor
    public var onDefinitionHover: ((TextUTF8Range?) -> Void)?
    /// ⌘-click on the link (after the caret moved there) and F12.
    public var onGoToDefinition: (() -> Void)?
    /// The text offset under a pointer moving with no modifier held (nil off text or when it leaves the view),
    /// for the host's hover information. Reported on every move; the host debounces.
    public var onPointerOffset: ((UTF8Offset?) -> Void)?
    var highlightIndex = EditorSpanIndex<EditorHighlightSpan>([], range: \.range)
    var diagnosticIndex = EditorSpanIndex<EditorDiagnosticSpan>([], range: \.range)
    public var tokenColors: [EditorTokenKind: NSColor] = [:] {
      didSet {
        renderer.invalidateAll()
        needsDisplay = true
      }
    }
    /// Appearance (the host maps its design tokens here; defaults are the system colours).
    public var background: NSColor = .textBackgroundColor { didSet { needsDisplay = true } }

    /// E18: cached line layouts carry resolved colours; drop them so the new scheme repaints.
    public override func viewDidChangeEffectiveAppearance() {
      super.viewDidChangeEffectiveAppearance()
      renderer.invalidateAll()
      needsDisplay = true
    }
    public var textColor: NSColor = .textColor {
      didSet { renderer.baseColor = textColor; renderer.invalidateAll(); needsDisplay = true }
    }
    public var selectionColor: NSColor = .selectedTextBackgroundColor { didSet { needsDisplay = true } }
    public var caretColor: NSColor = .textColor { didSet { needsDisplay = true } }
    /// Width of the line-number column; 0 hides it. Text starts after it.
    public var gutterWidth: CGFloat = 0 {
      didSet { renderer.invalidateAll(); needsDisplay = true; window?.invalidateCursorRects(for: self) }
    }
    /// Off keeps the gutter's breakpoint and fold columns and drops only the numbers.
    public var showsLineNumbers = true { didSet { needsDisplay = true } }
    /// 空白文字を表示: also underline the ideographic space (`suspiciousCharacterRanges`).
    public var showsWhitespace = false {
      didSet { renderer.flagsIdeographicSpace = showsWhitespace; renderer.invalidateAll(); needsDisplay = true }
    }
    public var lineNumberColor: NSColor = .secondaryLabelColor { didSet { needsDisplay = true } }
    /// Line number of the caret's line is drawn in this colour instead.
    public var currentLineNumberColor: NSColor = .labelColor { didSet { needsDisplay = true } }
    /// An attribute-only annotation for the selected line; never changes the document revision.
    public var blameAnnotation: (line: Int, text: String)? {
      didSet {
        if blameAnnotation?.line != oldValue?.line || blameAnnotation?.text != oldValue?.text { needsDisplay = true }
      }
    }
    public var blameColor: NSColor = .tertiaryLabelColor { didSet { needsDisplay = true } }
    /// V13: debugger decoration is a viewport overlay, never a document edit.
    public var debugStoppedLine: Int? { didSet { needsDisplay = true } }  // 1-based
    public var debugBreakpoints: Set<Int> = [] { didSet { needsDisplay = true } }  // 1-based
    public var debugLineColor: NSColor = .systemBlue.withAlphaComponent(0.14) { didSet { needsDisplay = true } }
    public var debugBreakpointColor: NSColor = .systemRed { didSet { needsDisplay = true } }
    /// Setting this reserves the gutter's leftmost `breakpointColumnWidth` points for breakpoint dots.
    public var onToggleBreakpoint: ((Int) -> Void)?
    public static let breakpointColumnWidth: CGFloat = 16
    /// 1-based line whose breakpoint slot is under the pointer; drawn as a faint dot.
    var hoveredBreakpointLine: Int? { didSet { if hoveredBreakpointLine != oldValue { needsDisplay = true } } }
    /// Called after a mouse-driven selection change. The owner is
    /// responsible for reconciling this back into its
    /// `EditorTransactionManager`; this view does not own that state.
    public var onSelectionChange: ((TextSelectionSet) -> Void)?
    public var onFocus: (() -> Void)?
    /// Called with one transaction's worth of edits — typing, an IME
    /// commit, cut, paste, or a text drop — for the owner to apply through
    /// its `EditorTransactionManager` (one call is one undo unit) and
    /// reflect back via `applyEdits`. See `ClairEditorView+Editing.swift`.
    public var onCommitEdits: (([TextEdit]) -> Void)?
    /// The host owns the transaction history and reflects Undo/Redo back through `applyEdits`.
    public var onUndo: (() -> Void)?
    public var onRedo: (() -> Void)?
    /// E12: sees every key before text input does (not while an IME
    /// composition is live); returning true swallows it. The completion list
    /// uses this for ↑↓/Return/Tab/Esc.
    public var keyInterceptor: ((NSEvent) -> Bool)?
    /// Copy/cut/paste target. Tests pass a private one so parallel runs never race on (or clobber) the user's clipboard.
    public var pasteboard: NSPasteboard = .general

    // E13 (`ClairEditorView+Rows.swift`).
    /// Wrap long lines to the view width instead of scrolling sideways.
    public var softWrap = false {
      didSet {
        guard softWrap != oldValue else { return }
        recomputeWraps()
        knownContentWidth = 0
        syncFrameSize()
        needsDisplay = true
      }
    }
    /// Foldable syntax ranges from the host's parse (one per header line, sorted); mapped through edits.
    public var foldRanges: [TextUTF8Range] = [] { didSet { needsDisplay = true } }
    /// Currently folded ranges (each one of `foldRanges` at the time it was folded).
    public var folds: [TextUTF8Range] = [] {
      didSet {
        guard folds != oldValue else { return }
        recomputeHidden()
        syncFrameSize()
        needsDisplay = true
        onFoldsChange?(folds)
      }
    }
    /// Called whenever `folds` changes, so a host can restore them on a rebuilt view.
    public var onFoldsChange: (([TextUTF8Range]) -> Void)?
    var rowMap: EditorRowMap
    /// Row starts of wrapped lines drawn at this revision and width, so scrolling never re-walks a long line.
    var wrapCache: (revision: TextRevision?, columns: Int, starts: [Int: [Int]]) = (nil, 0, [:])
    var wrapColumns = 80
    let charAdvance: CGFloat

    let renderer: EditorLineRenderer
    let font: NSFont
    private let blameFont: NSFont
    private let ascent: CGFloat
    /// The fixed per-row height every line occupies (no soft-wrap, one row
    /// per document line). Exposed so a host can scroll a given line into
    /// view.
    public let lineHeight: CGFloat
    var textInset: CGFloat { gutterWidth + 4 }
    /// Vertical centring of a glyph row inside a taller `lineHeight`.
    private let baselineShift: CGFloat
    private var knownContentWidth: CGFloat = 0
    var dragAnchor: UTF8Offset?
    var dragFixedSelections: [TextSelection] = []
    /// The line a line-number click started on; a drag extends by whole lines from it.
    var lineDragAnchor: Int?
    /// Where a ⌥-drag block selection started (`ClairEditorView+MultiCursor.swift`).
    var blockAnchor: NSPoint?
    var verticalCursorGoal: (direction: Int, column: Int, lastTarget: UTF8Offset)?
    /// The live IME composition, if any (`ClairEditorView+TextInput.swift`).
    /// A view-local overlay only — see `EditorComposition`'s doc comment.
    var composition: EditorComposition?

    public init(
      snapshot: TextSnapshot, selection: TextSelectionSet,
      font: NSFont = .monospacedSystemFont(ofSize: 13, weight: .regular), lineHeight: CGFloat? = nil
    ) {
      self.snapshot = snapshot
      self.selection = selection
      self.font = font
      self.blameFont = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
      self.renderer = EditorLineRenderer(font: font)
      self.ascent = font.ascender
      let natural = (font.ascender - font.descender + font.leading).rounded(.up)
      self.lineHeight = max(lineHeight ?? natural, natural)
      self.baselineShift = ((self.lineHeight - natural) / 2).rounded(.down)
      self.rowMap = EditorRowMap(lineCount: snapshot.lineCount)
      let digit = CTLineCreateWithAttributedString(NSAttributedString(string: "0", attributes: [.font: font]))
      self.charAdvance = max(CGFloat(CTLineGetTypographicBounds(digit, nil, nil, nil)), 1)
      super.init(frame: .zero)
      wantsLayer = true
      registerForDraggedTypes([.string])
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) {
      fatalError("ClairEditorView does not support coder-based restoration")
    }

    isolated deinit {
      NotificationCenter.default.removeObserver(self)
    }

    public override var isFlipped: Bool { true }
    public override var acceptsFirstResponder: Bool { true }

    public override func resetCursorRects() {
      // Only the text gets the I-beam; the gutter (breakpoints, numbers, folds) keeps the arrow.
      let (gutter, text) = bounds.divided(atDistance: min(gutterWidth, bounds.width), from: .minXEdge)
      addCursorRect(gutter, cursor: .arrow)
      addCursorRect(text, cursor: .iBeam)
    }

    // MARK: - Content

    /// Replaces the view's entire content (e.g. opening a document, or
    /// undo/redo/external reload). Discards the whole layout cache; use
    /// `applyEdits` for an incremental edit instead.
    public func configure(
      snapshot: TextSnapshot, selection: TextSelectionSet,
      highlights: [EditorHighlightSpan] = [], diagnostics: [EditorDiagnosticSpan] = []
    ) {
      self.snapshot = snapshot
      self.selection = selection
      self.highlights = highlights
      self.diagnostics = diagnostics
      renderer.invalidateAll()
      folds = []
      recomputeWraps()
      knownContentWidth = 0
      syncFrameSize()
      needsDisplay = true
      ensureCaretVisible()
    }

    /// Applies one already-committed `EditorTransactionManager` edit,
    /// relaying out only the lines it touched.
    public func applyEdits(
      _ edits: [TextEdit], oldSnapshot: TextSnapshot, newSnapshot: TextSnapshot,
      selection: TextSelectionSet
    ) {
      renderer.invalidate(edits: edits, in: oldSnapshot)
      let sorted = edits.sorted { $0.range.lowerBound.value < $1.range.lowerBound.value }
      if !diagnostics.isEmpty {
        diagnostics = diagnostics.map { $0.mapped(through: sorted) }
      }
      definitionHover = nil
      definitionLink = nil
      if !findMatches.isEmpty { findMatches = [] }
      self.snapshot = newSnapshot
      updateWraps(sorted, old: oldSnapshot)
      mapFolds(through: sorted, old: oldSnapshot)
      if !folds.isEmpty { recomputeHidden() }
      self.selection = selection
      syncFrameSize()
      needsDisplay = true
      ensureCaretVisible()
    }

    // MARK: - Layout / scrolling

    /// Keep the active insertion point in the clip viewport after navigation
    /// and committed edits. `scrollToVisible` alone can leave an offscreen
    /// caret behind when the document view has just changed size.
    func ensureCaretVisible() {
      guard let scroll = enclosingScrollView, let head = selection.selections.last?.head,
        let caret = caretRect(for: head) else { return }
      let clip = scroll.contentView
      let visible = clip.documentVisibleRect
      guard visible.width > 0, visible.height > 0 else { return }
      var origin = visible.origin
      if caret.minY < visible.minY { origin.y = caret.minY }
      else if caret.maxY > visible.maxY { origin.y = caret.maxY - visible.height }
      if caret.minX < visible.minX { origin.x = max(0, caret.minX - 8) }
      else if caret.maxX > visible.maxX { origin.x = caret.maxX - visible.width + 8 }
      guard origin != visible.origin else { return }
      let proposed = NSRect(origin: origin, size: clip.bounds.size)
      clip.scroll(to: clip.constrainBoundsRect(proposed).origin)
      scroll.reflectScrolledClipView(clip)
    }

    /// Jump scroll: a row already comfortably on screen stays put; otherwise it
    /// lands about a third of the way down so the eye finds it.
    func scrollToThird(row: Int) {
      guard let scroll = enclosingScrollView else { return }
      let clip = scroll.contentView
      let visible = clip.documentVisibleRect
      let top = rowTop(row)
      if top >= visible.minY + lineHeight, top + 2 * lineHeight <= visible.maxY { return }
      let proposed = NSRect(x: 0, y: top - visible.height / 3, width: visible.width, height: visible.height)
      clip.scroll(to: clip.constrainBoundsRect(proposed).origin)
      scroll.reflectScrolledClipView(clip)
    }

    /// Moves the caret to the start of `line` (0-based, clamped), scrolls it into view and takes focus.
    public func reveal(line: Int) {
      let i = min(max(line, 0), snapshot.lineCount - 1)
      guard let l = try? snapshot.line(at: TextLineIndex(i)) else { return }
      selection = TextSelectionSet(cursor: l.contentRange.lowerBound)  // opens a fold around it first
      onSelectionChange?(selection)
      syncFrameSize()
      scrollToThird(row: i)
      window?.makeFirstResponder(self)
      needsDisplay = true
    }

    public override func viewDidMoveToSuperview() {
      super.viewDidMoveToSuperview()
      guard let clipView = enclosingScrollView?.contentView else { return }
      clipView.postsBoundsChangedNotifications = true
      NotificationCenter.default.addObserver(
        self, selector: #selector(handleClipViewBoundsChange),
        name: NSView.boundsDidChangeNotification, object: clipView)
      syncFrameSize()
    }

    /// E15: the first visible document line (0-based) after each scroll, for a follower such as the Markdown preview.
    public var onTopLineChange: ((Int) -> Void)?
    /// Repainted with every change this view repaints for, and on scroll (`EditorScrollView.showsMinimap`).
    weak var minimap: EditorMinimapView?
    public override func setNeedsDisplay(_ invalidRect: NSRect) {
      super.setNeedsDisplay(invalidRect)
      minimap?.needsDisplay = true
    }
    public override var needsDisplay: Bool { didSet { if needsDisplay { minimap?.needsDisplay = true } } }

    @objc private func handleClipViewBoundsChange() {
      syncFrameSize()
      minimap?.needsDisplay = true
      onTopLineChange?(rowMap.line(atRow: Int(visibleRect.minY / lineHeight)).line)
    }

    private func syncFrameSize() {
      let clipWidth = enclosingScrollView?.contentView.bounds.width ?? bounds.width
      if softWrap, currentWrapColumns() != wrapColumns { recomputeWraps() }
      let width = softWrap ? clipWidth : max(knownContentWidth, clipWidth)
      // Scroll past end: the last line can scroll up to the top of the viewport.
      let clipHeight = enclosingScrollView?.contentView.bounds.height ?? 0
      let height = CGFloat(rowMap.rowCount) * lineHeight + max(0, clipHeight - lineHeight)
      let newSize = NSSize(width: width, height: height)
      guard newSize != frame.size else { return }
      setFrameSize(newSize)
    }

    // MARK: - Hit testing

    /// Converts a point in this view's own (flipped) coordinate space to a
    /// document offset, snapping to the nearest character boundary CoreText
    /// reports for that line.
    public func hitTestOffset(at point: NSPoint) -> UTF8Offset? {
      rowHitTest(point)
    }

    // MARK: - Mouse / selection

    /// A mouse-down inside the existing selection defers to a possible text
    /// drag-out instead of immediately collapsing the selection — see
    /// `mouseDragged`/`ClairEditorView+DragDrop.swift`. `nil` once that
    /// gesture is resolved either way.
    private var pendingSelectionDrag: (downPoint: NSPoint, offset: UTF8Offset)?

    public override func mouseDown(with event: NSEvent) {
      verticalCursorGoal = nil
      window?.makeFirstResponder(self)
      // A click anywhere unmarks an in-progress IME composition, matching
      // system text views: the click is the user abandoning the candidate
      // in favor of pointing elsewhere.
      if composition != nil { inputContext?.discardMarkedText() }
      let point = convert(event.locationInWindow, from: nil)
      if let line = breakpointSlot(at: point), let onToggleBreakpoint { onToggleBreakpoint(line); return }
      if handleFoldClick(at: point) { return }
      if let line = gutterLine(at: point) {
        lineDragAnchor = line
        dragFixedSelections = event.modifierFlags.contains(.command) ? selection.selections : []
        updateLineSelection(to: line)
        return
      }
      // E17: ⌘-click on a confirmed definition link jumps; anywhere else ⌘-click still adds a cursor.
      if event.clickCount == 1, isCommandOnly(event.modifierFlags), let link = definitionLink,
        let offset = hitTestOffset(at: point), link.lowerBound.value <= offset.value, offset.value <= link.upperBound.value {
        applySelection(TextSelectionSet(cursor: offset))
        onGoToDefinition?()
        return
      }
      if event.modifierFlags.contains(.option) {
        blockAnchor = point
        updateBlockSelection(to: point)
        return
      }
      guard let offset = hitTestOffset(at: point) else { return }
      if event.clickCount > 1 {
        pendingSelectionDrag = nil
        selectUnit(
          at: offset, wholeLine: event.clickCount > 2,
          adding: event.modifierFlags.contains(.command))
        return
      }

      if !event.modifierFlags.contains(.command),
        selection.selections.contains(where: {
          !$0.isEmpty && $0.range.lowerBound.value <= offset.value
            && offset.value <= $0.range.upperBound.value
        })
      {
        pendingSelectionDrag = (point, offset)
        return
      }
      dragAnchor = offset
      dragFixedSelections = event.modifierFlags.contains(.command) ? selection.selections : []
      updateDragSelection(head: offset)
    }

    public override func mouseDragged(with event: NSEvent) {
      if let pending = pendingSelectionDrag {
        let point = convert(event.locationInWindow, from: nil)
        guard hypot(point.x - pending.downPoint.x, point.y - pending.downPoint.y) > 4 else {
          return
        }
        pendingSelectionDrag = nil
        beginDraggingSelection(with: event)
        return
      }
      guard dragAnchor != nil || lineDragAnchor != nil || blockAnchor != nil else { return }
      lastDragEvent = event
      _ = autoscroll(with: event)
      extendDrag(to: event)
      guard autoscrollTimer == nil else { return }
      // A pointer held still past the viewport edge sends no more drag events:
      // keep scrolling and extending until it moves back or the button goes up.
      let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
        MainActor.assumeIsolated {
          guard let self, let event = self.lastDragEvent, self.autoscroll(with: event) else { return }
          self.extendDrag(to: event)
        }
      }
      RunLoop.main.add(timer, forMode: .common)
      autoscrollTimer = timer
    }

    private var autoscrollTimer: Timer?
    private var lastDragEvent: NSEvent?

    /// Extends the active text, line-number or ⌥-block drag to the pointer.
    private func extendDrag(to event: NSEvent) {
      let point = convert(event.locationInWindow, from: nil)
      if lineDragAnchor != nil {
        updateLineSelection(to: visibleLine(atY: point.y))
      } else if blockAnchor != nil {
        updateBlockSelection(to: point)
      } else if let offset = hitTestOffset(at: point) {
        updateDragSelection(head: offset)
      }
    }

    public override func mouseUp(with event: NSEvent) {
      if let pending = pendingSelectionDrag {
        // Resolved as a plain click (never exceeded the drag threshold):
        // collapse to a caret at the click point, same as a click outside
        // the selection would.
        dragAnchor = pending.offset
        dragFixedSelections = []
        updateDragSelection(head: pending.offset)
        pendingSelectionDrag = nil
      }
      dragAnchor = nil
      blockAnchor = nil
      lineDragAnchor = nil
      autoscrollTimer?.invalidate()
      autoscrollTimer = nil
      lastDragEvent = nil
    }

    private func updateDragSelection(head: UTF8Offset) {
      guard let anchor = dragAnchor else { return }
      let active = TextSelection(anchor: anchor, head: head)
      guard let updated = try? TextSelectionSet(dragFixedSelections + [active]) else { return }
      selection = updated
      needsDisplay = true
      onSelectionChange?(selection)
    }

    public override func becomeFirstResponder() -> Bool {
      needsDisplay = true
      let focused = super.becomeFirstResponder()
      if focused { onFocus?() }
      return focused
    }

    public override func resignFirstResponder() -> Bool {
      needsDisplay = true
      return super.resignFirstResponder()
    }

    // MARK: - Drawing

    /// The line an active composition sits on, or `nil` when there is none
    /// or it can no longer be located (e.g. a concurrent external edit —
    /// falls back to plain rendering rather than crashing).
    private var composingLine: TextLineIndex? {
      guard let composition else { return nil }
      return try? snapshot.position(
        at: composition.replacedRange.lowerBound, columnUnit: UTF8Unit.self
      )
      .line
    }

    public override func draw(_ dirtyRect: NSRect) {
      guard let context = NSGraphicsContext.current?.cgContext else { return }
      context.setFillColor(background.cgColor)
      context.fill(dirtyRect)

      let firstRow = Int((max(dirtyRect.minY, 0) / lineHeight).rounded(.down))
      let lastRow = Int((max(dirtyRect.maxY - 0.001, 0) / lineHeight).rounded(.down))
      let visible = rowMap.lines(inRows: firstRow..<(lastRow + 1))
      guard !visible.isEmpty else { return }

      let composingLine = self.composingLine
      let selectedLine = selection.selections.first.flatMap {
        try? snapshot.position(at: $0.head, columnUnit: UTF8Unit.self, rounding: .down).line.value
      }
      var measuredWidth: CGFloat = 0
      for (index, _) in visible {
        // A composing line's local UTF-16 offsets no longer line up with the
        // committed buffer (the composition text is spliced in over it), so
        // selection/caret overlays — which are computed from committed
        // coordinates — are skipped for exactly that one line while it is
        // composing (`INV-INPUT-009`: the OS candidate window is the only
        // composition cursor shown).
        // ponytail: a composing line is drawn on one row even when soft
        // wrap would break it; it rewraps as soon as the text is committed.
        let segs: [EditorRowSegment]
        if let composition, composingLine?.value == index {
          guard let (textLine, ctLine) = try? renderer.composedLine(at: TextLineIndex(index), in: snapshot, composition: composition)
          else { continue }
          segs = [
            EditorRowSegment(
              textLine: textLine, ctLine: ctLine, top: rowTop(index), start: 0, end: CTLineGetStringRange(ctLine).length,
              shift: 0, isFirst: true, isLast: true)
          ]
        } else {
          segs = segments(index)
        }
        let isComposingLine = composingLine?.value == index
        for seg in segs where seg.top + lineHeight > dirtyRect.minY && seg.top < dirtyRect.maxY {
          if index + 1 == debugStoppedLine {
            context.setFillColor(debugLineColor.cgColor)
            context.fill(CGRect(x: 0, y: seg.top, width: bounds.width, height: lineHeight))
          }
          if !isComposingLine {
            drawFindMatches(seg, context: context)
            drawSelections(seg, context: context)
          }
          drawText(seg, context: context)
          if seg.isFirst, gutterWidth > 0 {
            if showsLineNumbers { drawLineNumber(index, top: seg.top, context: context) }
            let on = debugBreakpoints.contains(index + 1)
            if on || hoveredBreakpointLine == index + 1 {
              context.setFillColor(debugBreakpointColor.withAlphaComponent(on ? 1 : 0.3).cgColor)
              context.fillEllipse(in: CGRect(x: 3, y: seg.top + (lineHeight - 10) / 2, width: 10, height: 10))
            }
            drawFoldMarker(index, top: seg.top, context: context)
          }
          if let link = definitionLink, let local = clip(link, to: seg) {
            context.setFillColor(definitionLinkColor.cgColor)
            context.fill(CGRect(x: textInset + seg.x(local.lowerBound), y: seg.top + lineHeight - 2, width: seg.x(local.upperBound) - seg.x(local.lowerBound), height: 1))
          }
          if !isComposingLine {
            drawDiagnostics(seg, context: context)
            drawCarets(seg, context: context)
          }
          if seg.isLast, selectedLine == index, blameAnnotation?.line == index,
            let annotation = blameAnnotation {
            let endX = textInset + seg.x(seg.end)
            let x = endX + 120
            let label = CTLineCreateWithAttributedString(NSAttributedString(
              string: annotation.text, attributes: [.font: blameFont, .foregroundColor: blameColor]))
            context.saveGState()
            context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
            context.textPosition = CGPoint(x: x, y: seg.top + baselineShift + ascent)
            CTLineDraw(label, context)
            context.restoreGState()
            if !softWrap {
              measuredWidth = max(measuredWidth, x + CGFloat(CTLineGetTypographicBounds(label, nil, nil, nil)) + textInset)
            }
          }
          if seg.isLast, fold(onLine: index) != nil { drawPlaceholder(after: seg, context: context) }
        }
        if !softWrap, let seg = segs.first {
          let width = CGFloat(CTLineGetTypographicBounds(seg.ctLine, nil, nil, nil))
          measuredWidth = max(measuredWidth, width + textInset * 2)
        }
      }
      if measuredWidth > knownContentWidth {
        knownContentWidth = measuredWidth
        syncFrameSize()
      }
    }

    /// `CTLineDraw` assumes a bottom-up text matrix; a flipped `NSView`'s
    /// context already has AppKit's top-down flip baked into its CTM, which
    /// mirrors glyphs unless the text matrix cancels it out locally. Fills
    /// elsewhere in this method need no such adjustment — only text drawing
    /// does.
    private func drawText(_ seg: EditorRowSegment, context: CGContext) {
      context.saveGState()
      // A wrapped piece is the whole line moved left and clipped to its own width.
      if !(seg.isFirst && seg.isLast) { context.clip(to: CGRect(x: textInset, y: seg.top, width: seg.width, height: lineHeight)) }
      context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
      context.textPosition = CGPoint(x: textInset - seg.shift, y: seg.top + baselineShift + ascent)
      CTLineDraw(seg.ctLine, context)
      context.restoreGState()
    }

    /// The 1-based line whose breakpoint slot contains `point`, if any.
    func breakpointSlot(at point: NSPoint) -> Int? {
      guard onToggleBreakpoint != nil, gutterWidth > 0, point.x >= 0, point.x < Self.breakpointColumnWidth,
        point.y >= 0, point.y < CGFloat(rowMap.rowCount) * lineHeight else { return nil }
      let (line, subrow) = rowMap.line(atRow: Int(point.y / lineHeight))
      return subrow == 0 ? line + 1 : nil
    }

    /// Right-aligned 1-based number with room for the fold marker beside it.
    private func drawLineNumber(_ index: Int, top: CGFloat, context: CGContext) {
      let current = selection.selections.first.flatMap { try? snapshot.position(at: $0.head, columnUnit: UTF8Unit.self, rounding: .down).line.value } == index
      let s = NSAttributedString(
        string: String(index + 1), attributes: [.font: font, .foregroundColor: current ? currentLineNumberColor : lineNumberColor])
      let line = CTLineCreateWithAttributedString(s)
      let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
      context.saveGState()
      context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
      context.textPosition = CGPoint(x: gutterWidth - 20 - width, y: top + baselineShift + ascent)
      CTLineDraw(line, context)
      context.restoreGState()
    }

    /// `local` clipped to the piece `seg` shows, or nil when they do not overlap.
    private func clip(_ range: TextUTF8Range, to seg: EditorRowSegment) -> Range<Int>? {
      guard let local = try? localUTF16Range(of: range, clippedTo: seg.textLine, in: snapshot) else { return nil }
      let lower = max(local.lowerBound, seg.start)
      let upper = min(local.upperBound, seg.end)
      return lower < upper ? lower..<upper : nil
    }

    private func drawFindMatches(_ seg: EditorRowSegment, context: CGContext) {
      let line = seg.textLine.contentRange
      let matches = findIndex.overlapping(TextUTF8Range(line.lowerBound, UTF8Offset(line.upperBound.value + 1)))
      guard !matches.isEmpty else { return }
      context.setFillColor(findMatchColor.cgColor)
      for range in matches {
        guard let local = clip(range, to: seg) else { continue }
        context.fill(CGRect(x: textInset + seg.x(local.lowerBound), y: seg.top, width: seg.x(local.upperBound) - seg.x(local.lowerBound), height: lineHeight))
      }
    }

    /// Selects `range` and scrolls it into view without taking focus (the find bar keeps typing).
    public func reveal(_ range: TextUTF8Range) {
      guard let line = try? snapshot.position(at: range.lowerBound, columnUnit: UTF8Unit.self).line else { return }
      select(range)  // opens a fold around it first
      syncFrameSize()
      scrollToThird(row: line.value)
    }

    private func drawSelections(_ seg: EditorRowSegment, context: CGContext) {
      guard selection.selections.contains(where: { !$0.isEmpty }) else { return }
      context.setFillColor(selectionColor.cgColor)
      for range in selection.selections.map(\.range) {
        guard let local = clip(range, to: seg) else { continue }
        let x1 = seg.x(local.lowerBound)
        let x2 = seg.x(local.upperBound)
        context.fill(CGRect(x: textInset + x1, y: seg.top, width: x2 - x1, height: lineHeight))
      }
    }

    private func drawCarets(_ seg: EditorRowSegment, context: CGContext) {
      guard window?.firstResponder === self else { return }
      for cursor in selection.selections where cursor.isEmpty {
        guard
          let position = try? snapshot.position(
            at: cursor.head, columnUnit: UTF16Unit.self, rounding: .down),
          position.line == seg.textLine.index, seg.owns(position.column.value)
        else { continue }
        context.setFillColor(caretColor.cgColor)
        context.fill(CGRect(x: textInset + seg.x(position.column.value), y: seg.top, width: 2.25, height: lineHeight))
      }
    }

    private func drawDiagnostics(_ seg: EditorRowSegment, context: CGContext) {
      for diagnostic in diagnosticIndex.overlapping(seg.textLine.contentRange) {
        guard let local = clip(diagnostic.range, to: seg) else { continue }
        drawSquiggle(
          from: textInset + seg.x(local.lowerBound), to: textInset + seg.x(local.upperBound),
          baseline: seg.top + lineHeight - 2, color: diagnostic.severity.color, context: context)
      }
    }

    private func drawSquiggle(
      from x1: CGFloat, to x2: CGFloat, baseline: CGFloat, color: NSColor, context: CGContext
    ) {
      guard x2 > x1 else { return }
      let amplitude: CGFloat = 1.5
      let period: CGFloat = 4
      context.setStrokeColor(color.cgColor)
      context.setLineWidth(1)
      context.beginPath()
      context.move(to: CGPoint(x: x1, y: baseline))
      var x = x1
      var up = true
      while x < x2 {
        let next = min(x + period, x2)
        context.addLine(to: CGPoint(x: next, y: baseline + (up ? -amplitude : amplitude)))
        up.toggle()
        x = next
      }
      context.strokePath()
    }
  }
#endif
