#if os(macOS)
  import AppKit
  import ClairDesignSystem
  import ClairShared
  import ClairWorkspace
  import SwiftUI

  private typealias C = DesignTokens.Color
  private typealias L = DesignTokens.Line

  // The words of a request to a Mate (owner, 2026-12-22: formatting like Slack's; canvas OneMate / MateWrite). They are
  // Markdown, shown as they will look while they are typed; `MarkdownEdit` holds the rules.

  /// Lets the format strip reach the text it formats.
  @MainActor final class MateEditor {
    fileprivate weak var view: MateTextView.Editor?
  }

  extension MarkdownEdit.Format {
    /// Slack's keys. ⌘B is the sidebar's elsewhere; while writing here it is bold.
    fileprivate var keys: String {
      switch self {
      case .bold: "⌘B"
      case .italic: "⌘I"
      case .strike: "⌘⇧X"
      case .link: "⌘⇧U"
      case .ordered: "⌘⇧7"
      case .bullet: "⌘⇧8"
      case .quote: "⌘⇧9"
      case .code: "⌘⇧C"
      case .codeBlock: "⌥⌘⇧C"
      }
    }

    fileprivate var label: String {
      switch self {
      case .bold: tr("太字")
      case .italic: tr("斜体")
      case .strike: tr("取り消し線")
      case .link: tr("リンク")
      case .ordered: tr("番号付きリスト")
      case .bullet: tr("箇条書き")
      case .quote: tr("引用")
      case .code: tr("コード")
      case .codeBlock: tr("コードブロック")
      }
    }

    fileprivate var icon: String {
      switch self {
      case .bold: "bold"
      case .italic: "italic"
      case .strike: "strikethrough"
      case .link: "link"
      case .ordered: "list.number"
      case .bullet: "list.bullet"
      case .quote: "text.quote"
      case .code: "chevron.left.forwardslash.chevron.right"
      case .codeBlock: "curlybraces"
      }
    }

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

  /// The strip over the words: B I S | link | lists and quote | code.
  struct MateFormatBar: View {
    let editor: MateEditor

    private static let groups: [[MarkdownEdit.Format]] = [[.bold, .italic, .strike], [.link], [.ordered, .bullet, .quote], [.code, .codeBlock]]

    var body: some View {
      HStack(spacing: 2) {
        ForEach(Self.groups.indices, id: \.self) { g in
          if g > 0 { Rectangle().fill(L.hairline).frame(width: 1, height: 16).padding(.horizontal, 4) }
          ForEach(Self.groups[g], id: \.self) { f in
            Button { editor.view?.format(f) } label: {
              Image(systemName: f.icon).font(.system(size: 14, weight: .medium)).frame(width: 32, height: 28)
            }.buttonStyle(HoverWashStyle(radius: 6)).help(f.label + " " + f.keys).accessibilityLabel(f.label)
          }
        }
        Spacer(minLength: 0)
      }
      .foregroundStyle(C.textTertiary).padding(.horizontal, 10).frame(height: 40)
      .overlay(alignment: .bottom) { Rectangle().fill(L.hairline).frame(height: 1) }
      .accessibilityElement(children: .contain).accessibilityLabel(tr("書式"))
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
    let editor: MateEditor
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
      editor.view = tv
      if tv.placeholder != placeholder { tv.placeholder = placeholder; tv.needsDisplay = true }
      tv.setAccessibilityLabel(placeholder)
      guard tv.string != text, !tv.hasMarkedText() else { return }
      tv.string = text
      context.coordinator.undo.removeAllActions()  // they point into the words just replaced
      tv.restyle()
      tv.setSelectedRange(NSRange(location: text.utf16.count, length: 0))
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
      private var font14: NSFont { .systemFont(ofSize: size) }
      private var base: [NSAttributedString.Key: Any] { [.font: font14, .foregroundColor: NSColor(C.textPrimary)] }

      init(size: CGFloat) {
        self.size = size
        // TextKit 1 from the start: the bullets are drawn by the layout manager's delegate.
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
        setSelectedRange(e.selection)
        scrollRangeToVisible(e.selection)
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
          guard let self, let window = self.window, e.window === window, window.firstResponder === self, !self.hasMarkedText(),
            let f = MarkdownEdit.Format.of(e) else { return e }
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
        words.beginEditing()
        words.setAttributes(base, range: NSRange(location: 0, length: words.length))
        for s in MarkdownEdit.spans(string) { style(s) }
        words.endEditing()
        typingAttributes = base
      }

      private func style(_ span: MarkdownEdit.Span) {
        let r = span.range
        switch span.style {
        case .bold:
          words.enumerateAttribute(.font, in: r) { f, at, _ in
            words.addAttribute(.font, value: NSFontManager.shared.convert(f as? NSFont ?? font14, toHaveTrait: .boldFontMask), range: at)
          }
        // Slanted rather than the italic face: Japanese has none.
        case .italic: words.addAttribute(.obliqueness, value: 0.2, range: r)
        case .strike: words.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: r)
        case .code, .codeBlock:
          words.addAttributes([.font: NSFont.monospacedSystemFont(ofSize: size * 0.9, weight: .regular), .foregroundColor: NSColor(C.code)], range: r)
        case .link: words.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: r)
        case .quote: words.addAttribute(.foregroundColor, value: NSColor(C.textSecondary), range: r)
        case .mark: words.addAttribute(.foregroundColor, value: NSColor(C.textMuted), range: r)
        case .bullet: words.addAttributes([.foregroundColor: NSColor(C.textTertiary), Self.bullet: true], range: r)
        case .item(let prefix):
          let p = NSMutableParagraphStyle()
          p.headIndent = words.attributedSubstring(from: NSRange(location: r.location, length: min(prefix, r.length))).size().width
          words.addAttribute(.paragraphStyle, value: p, range: (string as NSString).paragraphRange(for: r))
        }
      }

      /// A list's `-` shows as •; the text keeps the `-`.
      func layoutManager(
        _ layout: NSLayoutManager, shouldGenerateGlyphs glyphs: UnsafePointer<CGGlyph>, properties: UnsafePointer<NSLayoutManager.GlyphProperty>,
        characterIndexes: UnsafePointer<Int>, font: NSFont, forGlyphRange range: NSRange
      ) -> Int {
        let marked = (0..<range.length).filter { characterIndexes[$0] < words.length && words.attribute(Self.bullet, at: characterIndexes[$0], effectiveRange: nil) != nil }
        var dot: [UniChar] = [0x2022], glyph: [CGGlyph] = [0]
        guard !marked.isEmpty, CTFontGetGlyphsForCharacters(font, &dot, &glyph, 1) else { return 0 }
        var out = Array(UnsafeBufferPointer(start: glyphs, count: range.length))
        for i in marked { out[i] = glyph[0] }
        layout.setGlyphs(out, properties: properties, characterIndexes: characterIndexes, font: font, forGlyphRange: range)
        return range.length
      }

      override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard string.isEmpty else { return }
        let p = NSMutableParagraphStyle(); p.lineBreakMode = bounds.height < lineHeight * 2 ? .byTruncatingTail : .byWordWrapping
        (placeholder as NSString).draw(in: bounds, withAttributes: [.font: font14, .foregroundColor: NSColor(C.textMuted), .paragraphStyle: p])
      }
    }
  }
#endif
