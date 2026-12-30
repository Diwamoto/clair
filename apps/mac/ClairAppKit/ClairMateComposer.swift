#if os(macOS)
  import AppKit
  import ClairDesignSystem
  import ClairShared
  import ClairWorkspace
  import SwiftUI

  private typealias C = DesignTokens.Color
  private typealias L = DesignTokens.Line

  // The words of a request to a Mate. They are Markdown, shown as the thread will show them: the marks stay out of sight
  // (owner, 2026-12-30: WYSIWYG, no format strip; canvas RefineMain). `MarkdownEdit` holds the rules.

  extension MarkdownEdit.Format {
    /// Slack's keys. ⌘B is the sidebar's elsewhere; while writing here it is bold.
    fileprivate static func of(_ e: NSEvent) -> Self? {
      let mods = e.modifierFlags.intersection([.command, .shift, .option, .control])
      let letter = e.charactersIgnoringModifiers?.lowercased()
      switch mods {
      case .command: return letter == "b" ? .bold : letter == "i" ? .italic : nil
      case [.command, .shift, .option]: return letter == "c" ? .codeBlock : nil
      case [.command, .shift]:
        // The number row by key code: with Shift its characters differ between the JIS and US layouts.
        switch e.keyCode {
        case 26: return .ordered
        case 28: return .bullet
        case 25: return .quote
        default: return letter == "x" ? .strike : letter == "u" ? .link : letter == "c" ? .code : nil
        }
      default: return nil
      }
    }
  }

  /// The words themselves. An `NSTextView`, because SwiftUI's fields cannot style what is being typed. Focus and
  /// `onKeyPress` work on it as on a `TextField`; Return is the caller's (`ShiftReturnNewline`).
  struct MateTextView: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    var size: CGFloat = Typography.chat.size
    /// Grows with the words from the first to the last of these, then scrolls.
    let lines: ClosedRange<Int>
    /// Set for a box over a live workbench: while it says so, the keyboard comes back here from whatever is under the box.
    var holds: (() -> Bool)? = nil

    @MainActor final class Coordinator: NSObject, NSTextViewDelegate {
      var text: Binding<String>
      let undo = UndoManager()
      init(_ text: Binding<String>) { self.text = text }
      func undoManager(for view: NSTextView) -> UndoManager? { undo }

      func textDidChange(_ n: Notification) {
        guard let tv = n.object as? Editor else { return }
        // Words still being converted by the IME are not the request's yet, and restyling them would drop their underline.
        if !tv.hasMarkedText() {
          tv.restyle()
          if text.wrappedValue != tv.string { text.wrappedValue = tv.string }
        }
        tv.needsDisplay = true
        tv.enclosingScrollView?.invalidateIntrinsicContentSize()
      }

      func textView(_ view: NSTextView, willChangeSelectionFromCharacterRange old: NSRange, toCharacterRange new: NSRange) -> NSRange {
        guard let tv = view as? Editor, !tv.placing, !tv.hasMarkedText(), new.length == 0 else { return new }
        return NSRange(location: MarkdownEdit.rest(in: tv.string, from: old.location, to: new.location), length: 0)
      }

      func textViewDidChangeSelection(_ n: Notification) {
        guard let tv = n.object as? Editor, !tv.placing, !tv.hasMarkedText() else { return }
        tv.reveal()
      }
    }

    func makeCoordinator() -> Coordinator { Coordinator($text) }

    func makeNSView(context: Context) -> NSScrollView {
      let tv = Editor(size: size)
      tv.delegate = context.coordinator
      tv.holds = holds
      // As tall as the box: a click under the words lands in them too.
      tv.minSize.height = tv.lineHeight * CGFloat(lines.lowerBound)
      let scroll = NSScrollView()
      scroll.drawsBackground = false; scroll.hasVerticalScroller = false; scroll.verticalScrollElasticity = .none
      scroll.documentView = tv
      return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
      guard let tv = scroll.documentView as? Editor else { return }
      context.coordinator.text = $text
      if tv.placeholder != placeholder { tv.placeholder = placeholder; tv.needsDisplay = true }
      tv.setAccessibilityLabel(placeholder)
      guard tv.string != text, !tv.hasMarkedText() else { return }
      tv.string = text
      context.coordinator.undo.removeAllActions()  // they point into the words just replaced
      tv.place(NSRange(location: text.utf16.count, length: 0))
      tv.restyle()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView scroll: NSScrollView, context: Context) -> CGSize? {
      guard let tv = scroll.documentView as? Editor else { return nil }
      let given = proposal.width ?? scroll.frame.width
      let width = given.isFinite ? given : 10_000
      let line = tv.lineHeight
      let height = width > 0 ? tv.height(width: width) : line
      return CGSize(width: width, height: min(max(height, line * CGFloat(lines.lowerBound)), line * CGFloat(lines.upperBound)).rounded(.up))
    }

    final class Editor: NSTextView, @preconcurrency NSLayoutManagerDelegate {
      var placeholder = ""
      private let size: CGFloat
      /// Lays the same words out at a width SwiftUI only asks about, without moving the ones on screen.
      private let ruler = NSLayoutManager()
      private let words = NSTextStorage()
      private var monitor: Any?
      fileprivate var holds: (() -> Bool)?
      private var watch: NSKeyValueObservation?

      private static let bullet = NSAttributedString.Key("clair.mate.bullet")
      private static let hidden = NSAttributedString.Key("clair.mate.hidden")
      /// A quote's bar and the ground of code, drawn under the words.
      private static let block = NSAttributedString.Key("clair.mate.block")
      /// The marks left out as of the last `restyle`.
      private var unseen: [NSRange] = []
      /// The caret goes exactly where it is put: typing and the format keys know which side of a mark they mean.
      fileprivate var placing = false
      private var font14: NSFont { .systemFont(ofSize: size) }
      private var mono: NSFont { .monospacedSystemFont(ofSize: size * 0.9, weight: .regular) }
      private var base: [NSAttributedString.Key: Any] { [.font: font14, .foregroundColor: NSColor(C.textPrimary)] }

      init(size: CGFloat) {
        self.size = size
        // TextKit 1 from the start: the layout manager's delegate draws the bullets and leaves out the marks.
        let layout = NSLayoutManager(), container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true; container.lineFragmentPadding = 0
        layout.addTextContainer(container); words.addLayoutManager(layout)
        super.init(frame: .zero, textContainer: container)
        let probe = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        probe.lineFragmentPadding = 0
        ruler.addTextContainer(probe); words.addLayoutManager(ruler)
        layout.delegate = self; ruler.delegate = self
        isRichText = false; allowsUndo = true; drawsBackground = false
        // Markdown is typed as it is: `--` and quotes stay themselves.
        isAutomaticQuoteSubstitutionEnabled = false; isAutomaticDashSubstitutionEnabled = false; isAutomaticLinkDetectionEnabled = false
        isVerticallyResizable = true; autoresizingMask = [.width]
        maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        textContainerInset = .zero
        font = font14; insertionPointColor = NSColor(C.textPrimary); typingAttributes = base
      }

      @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

      var lineHeight: CGFloat { ruler.defaultLineHeight(for: font14) }

      func height(width: CGFloat) -> CGFloat {
        guard let probe = ruler.textContainers.first else { return 0 }
        if probe.size.width != width { probe.size.width = width }
        ruler.ensureLayout(for: probe)
        return ruler.usedRect(for: probe).height
      }

      // MARK: Editing

      func format(_ f: MarkdownEdit.Format) {
        window?.makeFirstResponder(self)
        guard !hasMarkedText() else { return }
        apply(MarkdownEdit.apply(f, to: string, selection: selectedRange()))
      }

      private func apply(_ e: MarkdownEdit.Edit) {
        // Its own ⌘Z, apart from the words typed around it.
        breakUndoCoalescing()
        if e.range.length > 0 || !e.text.isEmpty { insertText(e.text, replacementRange: e.range) }
        breakUndoCoalescing()
        place(e.selection)
        scrollRangeToVisible(e.selection)
      }

      fileprivate func place(_ r: NSRange) {
        placing = true; setSelectedRange(r); placing = false
        reveal()
      }

      /// Marks come and go with the caret (a link's address, a fence).
      fileprivate func reveal() {
        if MarkdownEdit.hiddenRanges(string, selection: selectedRange()) != unseen {
          restyle(); enclosingScrollView?.invalidateIntrinsicContentSize()
        } else { typeAsHere() }
      }

      override func insertText(_ s: Any, replacementRange r: NSRange) {
        settle(r)
        placing = true; super.insertText(s, replacementRange: r); placing = false
      }
      override func setMarkedText(_ s: Any, selectedRange at: NSRange, replacementRange r: NSRange) {
        settle(r)
        super.setMarkedText(s, selectedRange: at, replacementRange: r)
      }
      /// What is typed over a selection takes the place of its words, not of one of their marks.
      private func settle(_ r: NSRange) {
        guard r.location == NSNotFound, !hasMarkedText(), selectedRange().length > 0 else { return }
        place(MarkdownEdit.settled(in: string, selection: selectedRange()))
      }

      /// Before the words are sent: a bold that ends in a space is none in Markdown.
      private func finish() { if let e = MarkdownEdit.leave(in: string, at: selectedRange()) { apply(e) } }

      private func step(_ forward: Bool) -> Bool {
        let at = selectedRange()
        guard at.length == 0, !hasMarkedText() else { return false }
        if forward, let e = MarkdownEdit.leave(in: string, at: at) { apply(e); return true }
        guard let to = MarkdownEdit.step(in: string, at: at.location, forward: forward) else { return false }
        place(NSRange(location: to, length: 0)); scrollRangeToVisible(selectedRange())
        return true
      }
      override func moveRight(_ sender: Any?) { if !step(true) { super.moveRight(sender) } }
      override func moveForward(_ sender: Any?) { if !step(true) { super.moveForward(sender) } }
      override func moveLeft(_ sender: Any?) { if !step(false) { super.moveLeft(sender) } }
      override func moveBackward(_ sender: Any?) { if !step(false) { super.moveBackward(sender) } }

      private func erase(_ forward: Bool) -> Bool {
        guard !hasMarkedText(), let e = MarkdownEdit.erase(in: string, selection: selectedRange(), forward: forward) else { return false }
        apply(e)
        return true
      }
      override func deleteBackward(_ sender: Any?) { if !erase(false) { super.deleteBackward(sender) } }
      override func deleteForward(_ sender: Any?) { if !erase(true) { super.deleteForward(sender) } }
      /// A word starts past the marks: to AppKit they are punctuation, a stop of their own.
      private func pass(_ forward: Bool) {
        let at = selectedRange()
        if at.length == 0, let r = unseen.first(where: { at.location == (forward ? $0.location : NSMaxRange($0)) }), r.location > 0 || forward {
          placing = true; setSelectedRange(NSRange(location: forward ? NSMaxRange(r) : r.location, length: 0)); placing = false
        }
      }
      override func moveWordLeft(_ sender: Any?) { pass(false); super.moveWordLeft(sender) }
      override func moveWordRight(_ sender: Any?) { pass(true); super.moveWordRight(sender) }
      private func delete(_ r: NSRange) {
        if selectedRange().length == 0 { placing = true; setSelectedRange(r); placing = false }
        if selectedRange().length > 0 { deleteBackward(nil) }
      }
      private func deleteWord(_ forward: Bool) {
        pass(forward)
        let at = selectedRange().location, to = words.nextWord(from: at, forward: forward)
        delete(NSRange(location: min(at, to), length: abs(to - at)))
      }
      override func deleteWordBackward(_ sender: Any?) { if hasMarkedText() { super.deleteWordBackward(sender) } else { deleteWord(false) } }
      override func deleteWordForward(_ sender: Any?) { if hasMarkedText() { super.deleteWordForward(sender) } else { deleteWord(true) } }
      override func deleteToBeginningOfLine(_ sender: Any?) {
        placing = true
        if selectedRange().length == 0 { moveToBeginningOfLineAndModifySelection(sender) }
        placing = false
        delete(selectedRange())
      }

      override func copy(_ sender: Any?) {
        placing = true; setSelectedRange(MarkdownEdit.settled(in: string, selection: selectedRange())); placing = false
        super.copy(sender)
      }
      override func cut(_ sender: Any?) {
        guard selectedRange().length > 0 else { return }
        copy(sender); deleteBackward(sender)
      }

      override func paste(_ sender: Any?) { if !paste(from: .general) { super.paste(sender) } }

      /// Rich text as Markdown, one ⌘Z. false: the plain string goes in as it is, always so in a code block.
      func paste(from pb: NSPasteboard) -> Bool {
        let at = selectedRange(), above = (string as NSString).substring(to: at.location)
        guard !hasMarkedText(), !MarkdownEdit.inFence(above), var text = MarkdownPaste.markdown(pb) else { return false }
        // A heading or a list counts only at the start of a line.
        if !above.isEmpty, !above.hasSuffix("\n"), text.contains(/^(?:#{1,6} |[-*+] |\d+\. |>|```|\|)/) {
          guard text.contains("\n") else { return false }
          text = "\n" + text
        }
        apply(MarkdownEdit.Edit(range: at, text: text, selection: NSRange(location: at.location + text.utf16.count, length: 0)))
        return true
      }

      /// The format keys, taken before the menu sees them (⌘B hides the sidebar) and only while writing here.
      override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
        watch = nil
        guard window != nil else { return }
        if holds != nil {
          watch = window?.observe(\.firstResponder) { [weak self] _, _ in MainActor.assumeIsolated { self?.takeKeyboard() } }
          takeKeyboard()
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
          guard let self, let window = self.window, e.window === window, window.firstResponder === self, !self.hasMarkedText() else { return e }
          if [36, 76].contains(e.keyCode), !e.modifierFlags.contains(.shift) { self.finish() }  // it sends
          guard let f = MarkdownEdit.Format.of(e) else { return e }
          self.format(f)
          return nil
        }
      }

      /// On the next turn: the keyboard can move during a view update.
      private func takeKeyboard() {
        DispatchQueue.main.async { [weak self] in
          guard let self, let window, holds?() == true, window.firstResponder !== self else { return }
          // The view hosting everything has it for one of the box's own buttons (full keyboard access).
          if let host = window.firstResponder as? NSView, isDescendant(of: host) { return }
          window.makeFirstResponder(self)
        }
      }

      /// Shift+Return (`ShiftReturnNewline`): goes on with the list or quote it is in.
      override func insertNewlineIgnoringFieldEditor(_ sender: Any?) {
        if let e = MarkdownEdit.newline(in: string, selection: selectedRange()) { apply(e) } else { super.insertNewlineIgnoringFieldEditor(sender) }
      }
      override func insertLineBreak(_ sender: Any?) { insertNewlineIgnoringFieldEditor(sender) }
      /// Return sends, before it gets here; it never breaks the line.
      override func insertNewline(_ sender: Any?) {}
      override func keyDown(with event: NSEvent) {
        // `ShiftReturnNewline` looks for the key window's editor; this is the same key when the window is not key.
        if [36, 76].contains(event.keyCode), event.modifierFlags.contains(.shift), !hasMarkedText() { return insertNewlineIgnoringFieldEditor(nil) }
        super.keyDown(with: event)
      }

      /// Tab moves a list item in; elsewhere it leaves the box, as in a text field.
      override func insertTab(_ sender: Any?) {
        if let e = MarkdownEdit.indent(in: string, selection: selectedRange(), out: false) { apply(e) } else { window?.selectNextKeyView(self) }
      }
      override func insertBacktab(_ sender: Any?) {
        if let e = MarkdownEdit.indent(in: string, selection: selectedRange(), out: true) { apply(e) } else { window?.selectPreviousKeyView(self) }
      }

      // MARK: Looks

      /// ponytail: restyles the whole request on each keystroke; a page of text takes well under a frame.
      func restyle() {
        let at = selectedRange()
        words.beginEditing()
        words.setAttributes(base, range: NSRange(location: 0, length: words.length))
        for s in MarkdownEdit.spans(string, caret: at.length == 0 ? at.location : nil) { style(s) }
        unseen = MarkdownEdit.hiddenRanges(string, selection: at)
        for r in unseen { words.addAttribute(Self.hidden, value: true, range: r) }
        words.endEditing()
        typeAsHere()
        needsDisplay = true
      }

      /// What the IME converts looks like the words it is typed into.
      private func typeAsHere() {
        let at = selectedRange().location
        var a = base
        if at > 0, at <= words.length, (string as NSString).character(at: at - 1) != 10 { a = words.attributes(at: at - 1, effectiveRange: nil) }
        for k in [Self.hidden, Self.bullet, Self.block] { a[k] = nil }
        typingAttributes = a
      }

      private func indent(_ first: CGFloat, _ rest: CGFloat, _ r: NSRange) {
        let p = NSMutableParagraphStyle()
        p.firstLineHeadIndent = first; p.headIndent = rest
        words.addAttribute(.paragraphStyle, value: p, range: (string as NSString).paragraphRange(for: r))
      }

      private func style(_ span: MarkdownEdit.Span) {
        let r = span.range
        switch span.style {
        case .bold:
          words.enumerateAttribute(.font, in: r) { f, at, _ in
            words.addAttribute(.font, value: NSFontManager.shared.convert(f as? NSFont ?? font14, toHaveTrait: .boldFontMask), range: at)
          }
        // As the thread's (`ChatBlock`).
        case .heading(let level): words.addAttribute(.font, value: NSFont.systemFont(ofSize: size * [1.33, 1.2, 1.07, 1, 1, 1][level - 1], weight: .semibold), range: r)
        // Slanted rather than the italic face: Japanese has none.
        case .italic: words.addAttribute(.obliqueness, value: 0.2, range: r)
        case .strike: words.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: r)
        case .code:
          words.addAttributes([.font: mono, .foregroundColor: NSColor(C.code), Self.block: "chip"], range: r)
        case .codeBlock:
          words.addAttributes([.font: mono, .foregroundColor: NSColor(C.code), Self.block: "code"], range: (string as NSString).paragraphRange(for: r))
          indent(8, 8, r)
        case .link: words.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: r)
        case .quote:
          words.addAttributes([.foregroundColor: NSColor(C.textSecondary), Self.block: "quote"], range: (string as NSString).paragraphRange(for: r))
          indent(12, 12, r)
        case .mark: words.removeAttribute(Self.block, range: r); words.addAttribute(.font, value: font14, range: r)
        case .lead: break
        case .reveal, .fence, .sign: words.addAttribute(.foregroundColor, value: NSColor(C.textMuted), range: r)
        case .bullet: words.addAttributes([.foregroundColor: NSColor(C.textTertiary), Self.bullet: true], range: r)
        case .item(let prefix):
          indent(0, words.attributedSubstring(from: NSRange(location: r.location, length: min(prefix, r.length))).size().width, r)
        }
      }

      /// A list's `-` shows as • and the marks not at all; the text keeps them.
      func layoutManager(
        _ layout: NSLayoutManager, shouldGenerateGlyphs glyphs: UnsafePointer<CGGlyph>, properties: UnsafePointer<NSLayoutManager.GlyphProperty>,
        characterIndexes: UnsafePointer<Int>, font: NSFont, forGlyphRange range: NSRange
      ) -> Int {
        var out = Array(UnsafeBufferPointer(start: glyphs, count: range.length)), props = Array(UnsafeBufferPointer(start: properties, count: range.length))
        var dot: [UniChar] = [0x2022], glyph: [CGGlyph] = [0], changed = false
        for i in 0..<range.length where characterIndexes[i] < words.length {
          let a = words.attributes(at: characterIndexes[i], effectiveRange: nil)
          if a[Self.hidden] != nil { props[i] = .controlCharacter; changed = true }
          else if a[Self.bullet] != nil, CTFontGetGlyphsForCharacters(font, &dot, &glyph, 1) { out[i] = glyph[0]; changed = true }
        }
        guard changed else { return 0 }
        layout.setGlyphs(out, properties: props, characterIndexes: characterIndexes, font: font, forGlyphRange: range)
        return range.length
      }

      /// No wide, but still there: a line of nothing but a mark keeps its place, which a null glyph would lose.
      func layoutManager(_ layout: NSLayoutManager, shouldUse action: NSLayoutManager.ControlCharacterAction, forControlCharacterAt at: Int) -> NSLayoutManager.ControlCharacterAction {
        at < words.length && words.attribute(Self.hidden, at: at, effectiveRange: nil) != nil ? .zeroAdvancement : action
      }

      private func drawBlocks() {
        guard let layout = layoutManager, let container = textContainer else { return }
        words.enumerateAttribute(Self.block, in: NSRange(location: 0, length: words.length)) { kind, r, _ in
          guard let kind = kind as? String else { return }
          if kind == "chip" {
            // As tall as its letters, not as the line.
            let glyphs = layout.glyphRange(forCharacterRange: r, actualCharacterRange: nil)
            layout.enumerateEnclosingRects(forGlyphRange: glyphs, withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0), in: container) { box, _ in
              let at = layout.glyphIndex(for: NSPoint(x: box.midX, y: box.midY), in: container)
              let base = layout.lineFragmentRect(forGlyphAt: at, effectiveRange: nil).minY + layout.location(forGlyphAt: at).y
              NSColor(DesignTokens.Wash.medium).setFill()
              NSBezierPath(roundedRect: NSRect(x: box.minX, y: base - self.mono.ascender, width: box.width, height: self.mono.ascender - self.mono.descender), xRadius: 4, yRadius: 4).fill()
            }
            return
          }
          var box = NSRect.null
          layout.enumerateLineFragments(forGlyphRange: layout.glyphRange(forCharacterRange: r, actualCharacterRange: nil)) { line, _, _, _, _ in box = box.union(line) }
          guard !box.isNull else { return }
          if kind == "quote" {
            NSColor(L.strong).setFill()
            NSBezierPath(roundedRect: NSRect(x: 0, y: box.minY, width: 3, height: box.height), xRadius: 1.5, yRadius: 1.5).fill()
          } else {
            NSColor(DesignTokens.Wash.soft).setFill()
            NSBezierPath(roundedRect: NSRect(x: 0, y: box.minY, width: container.size.width, height: box.height), xRadius: Radius.control, yRadius: Radius.control).fill()
          }
        }
      }

      override func draw(_ dirtyRect: NSRect) {
        drawBlocks()
        super.draw(dirtyRect)
        guard string.isEmpty else { return }
        let p = NSMutableParagraphStyle(); p.lineBreakMode = bounds.height < lineHeight * 2 ? .byTruncatingTail : .byWordWrapping
        (placeholder as NSString).draw(in: bounds, withAttributes: [.font: font14, .foregroundColor: NSColor(C.textMuted), .paragraphStyle: p])
      }
    }
  }
#endif
