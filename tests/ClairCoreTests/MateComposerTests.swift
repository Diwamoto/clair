#if os(macOS)
  import AppKit
  import SwiftUI
  import XCTest

  @testable import ClairAppKit
  @testable import ClairWorkspace

  /// The box a request to a Mate is written in, driven by real key events in an off-screen window.
  /// With CLAIR_SNAPSHOT=1 it also draws the box and the ⌘⇧I bar: /tmp/cmp/mate-box*.png, /tmp/cmp/mate-ask.png.
  @MainActor final class MateComposerTests: XCTestCase {
    @MainActor private final class Model: ObservableObject {
      @Published var text = ""
      @Published var images: [ClaudeChat.Image] = []
      @Published var focusNow = 0
      var sent: [String] = []
    }

    private struct Host: View {
      @ObservedObject var model: Model
      @FocusState var focus: Bool
      var body: some View {
        VStack {
          Spacer()
          MateBox(placeholder: "Sage に返信", text: $model.text, images: $model.images, focus: $focus, canSend: !model.text.isEmpty,
                  send: { model.sent.append(model.text); model.text = "" }) { EmptyView() }
        }.background(Color.black).onChange(of: model.focusNow) { focus = true }
      }
    }

    private func window(_ view: some View, _ size: NSSize) -> NSWindow {
      let win = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false)
      win.isReleasedWhenClosed = false
      win.appearance = NSAppearance(named: .darkAqua); win.contentView = NSHostingView(rootView: view.environment(\.colorScheme, .dark)); win.orderBack(nil)
      spin(0.3)
      return win
    }

    private func spin(_ t: Double = 0.1) { RunLoop.current.run(until: Date().addingTimeInterval(t)) }

    private func key(_ chars: String, _ code: UInt16, _ mods: NSEvent.ModifierFlags = [], in win: NSWindow) {
      guard let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: mods, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: win.windowNumber,
                                     context: nil, characters: chars, charactersIgnoringModifiers: chars, isARepeat: false, keyCode: code) else { return XCTFail() }
      // ⌘ keys through the app, where the menu would take them too (`testFormatKeysComeBeforeTheMenu`).
      if mods.contains(.command) { NSApplication.shared.sendEvent(e) } else { win.sendEvent(e) }
      spin()
    }

    private func shot(_ win: NSWindow, _ name: String) throws {
      guard ProcessInfo.processInfo.environment["CLAIR_SNAPSHOT"] != nil, let v = win.contentView else { return }
      try FileManager.default.createDirectory(atPath: "/tmp/cmp", withIntermediateDirectories: true)
      spin(0.4)
      let rep = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(v.bounds.width) * 2, pixelsHigh: Int(v.bounds.height) * 2, bitsPerSample: 8,
                                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
      rep.size = v.bounds.size
      v.cacheDisplay(in: v.bounds, to: rep)
      try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: "/tmp/cmp/\(name).png"))
    }

    func testWritingWithFormatting() throws {
      let model = Model(), win = window(Host(model: model), NSSize(width: 720, height: 300))
      defer { win.close() }
      try shot(win, "mate-box-empty")
      model.focusNow += 1; spin(0.3)
      let tv = try XCTUnwrap(win.firstResponder as? MateTextView.Editor, "focus reaches the words")
      func type(_ s: String) { tv.insertText(s, replacementRange: NSRange(location: NSNotFound, length: 0)); spin() }

      type("ここが")
      key("b", 11, .command, in: win)
      type("カクつく")
      key("b", 11, .command, in: win)
      type("。直して")
      XCTAssertEqual(model.text, "ここが**カクつく**。直して")
      let font = try XCTUnwrap(tv.textStorage?.attribute(.font, at: 6, effectiveRange: nil) as? NSFont)
      XCTAssertTrue(NSFontManager.shared.traits(of: font).contains(.boldFontMask), "bold shows while typing")

      let empty = tv.enclosingScrollView!.frame.height
      XCTAssertGreaterThanOrEqual(empty, tv.lineHeight * 3, "three lines tall from the start")
      // A click under the one line written puts the cursor back in the words.
      win.makeFirstResponder(nil)
      let low = tv.enclosingScrollView!.convert(NSPoint(x: 40, y: tv.enclosingScrollView!.isFlipped ? empty - 4 : 4), to: nil)
      XCTAssertTrue(win.contentView!.hitTest(low) === tv, "the blank lines are the words' too")
      win.makeFirstResponder(tv)
      key("\r", 36, .shift, in: win)
      key("8", 28, [.command, .shift], in: win)
      type("幅")
      key("\r", 36, .shift, in: win)
      type("色")
      XCTAssertEqual(model.text, "ここが**カクつく**。直して\n- 幅\n- 色")
      key("\t", 48, in: win)
      XCTAssertEqual(model.text, "ここが**カクつく**。直して\n- 幅\n  - 色")

      // Words the IME is converting stay out of the request, and keep their underline.
      tv.setMarkedText("へんかん", selectedRange: NSRange(location: 4, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0)); spin()
      XCTAssertTrue(tv.hasMarkedText())
      XCTAssertFalse(model.text.contains("へんかん"))
      type("変換")
      XCTAssertTrue(model.text.hasSuffix("  - 色変換"))
      tv.undoManager?.undo(); spin()
      XCTAssertFalse(model.text.hasSuffix("変換"))
      XCTAssertTrue(model.text.hasPrefix("ここが**カクつく**。直して\n- 幅"), "⌘Z takes back the last words, not the list: \(model.text)")
      type(" `onDrag` と *斜体* ~~消す~~ [仕様](https://a.b)")
      try shot(win, "mate-box")
      XCTAssertEqual(tv.enclosingScrollView!.frame.height, empty, accuracy: tv.lineHeight / 2, "three lines fit; Japanese ones are a little taller")
      model.text = "## 見出し\n列の検索を直したい。\n1. ホバーで**カクつく**のを止める。長い項目は次の行に折り返しても、文字の頭が番号の右で揃うようにしておく\n2. `onDrag` は*残す*\n> 前に ~~試した~~ [案](https://a.b)\n```\nswift test\n```"
      spin(0.2)
      XCTAssertGreaterThan(tv.enclosingScrollView!.frame.height, empty * 2, "the box grows with its lines")
      try shot(win, "mate-box-long")
      model.text += "\n終わり\n> "; spin(0.2)
      try shot(win, "mate-box-end")

      key("\r", 36, in: win)
      XCTAssertEqual(model.sent.count, 1)
      XCTAssertEqual(tv.string, "", "sending empties the box")
      tv.undoManager?.undo(); spin()  // nothing left to undo into the sent words
      XCTAssertEqual(model.text, "")
      XCTAssertTrue(win.firstResponder === tv)
    }

    /// The marks take no room, and the keys pass over them.
    func testMarksStayOutOfSight() throws {
      let model = Model(), win = window(Host(model: model), NSSize(width: 720, height: 300))
      defer { win.close() }
      model.focusNow += 1; spin(0.3)
      let tv = try XCTUnwrap(win.firstResponder as? MateTextView.Editor)
      func type(_ s: String) { for c in s { tv.insertText(String(c), replacementRange: NSRange(location: NSNotFound, length: 0)) }; spin() }
      func width() -> CGFloat { tv.layoutManager!.ensureLayout(for: tv.textContainer!); return tv.layoutManager!.usedRect(for: tv.textContainer!).width }
      func right() { key("\u{F703}", 124, [.function, .numericPad], in: win) }
      func left() { key("\u{F702}", 123, [.function, .numericPad], in: win) }
      func delete(_ mods: NSEvent.ModifierFlags = []) { key("\u{7f}", 51, mods, in: win) }

      type("ab"); let plain = width()
      model.text = "~~ab~~"; spin()
      XCTAssertEqual(width(), plain, accuracy: 0.5, "the marks take no room")
      model.text = ""; spin()

      key("b", 11, .command, in: win); type("a b "); right(); type("c")
      XCTAssertEqual(model.text, "**a b** c", "→ leaves the bold, the space after it")
      left(); left(); left()  // over c, over the space, into the bold
      type("!")
      XCTAssertEqual(model.text, "**a b!** c")
      delete(); delete()
      XCTAssertEqual(model.text, "**a** c".replacingOccurrences(of: "a", with: "a "), "Delete takes the words")
      delete(); delete()
      XCTAssertEqual(model.text, "**** c"); delete()
      XCTAssertEqual(model.text, " c", "and the marks once nothing is between them")
      tv.undoManager?.undo(); spin()
      XCTAssertEqual(model.text, "**** c")

      model.text = "x **foo bar**"; spin()
      delete(.option)
      XCTAssertEqual(model.text, "x **foo **")
      tv.setMarkedText("か", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0)); spin()
      type("課")
      XCTAssertEqual(model.text, "x **foo 課**", "the IME writes into the bold too")
      model.text = "一\nx **foo**"; spin()
      tv.deleteToBeginningOfLine(nil); spin()
      XCTAssertEqual(model.text, "一\n", "⌘⌫ takes the line, marks and all")
      model.text = "x **foo**"; spin()
      tv.setSelectedRange(NSRange(location: 2, length: 7)); type("y")
      XCTAssertEqual(model.text, "x **y**")
      key("a", 0, .command, in: win); tv.selectAll(nil); delete()
      XCTAssertEqual(model.text, "")

      // Return sends what was seen.
      key("b", 11, .command, in: win); type("a "); key("\r", 36, .command, in: win)
      XCTAssertEqual(model.text, "**a** ")
      model.text = ""; spin()

      // ⌘⇧U puts the caret where the address goes; the link closes up once the caret is out of it.
      type("仕様"); tv.selectAll(nil); key("u", 32, [.command, .shift], in: win); type("https://a.b")
      XCTAssertEqual(model.text, "[仕様](https://a.b)")
      let open = width(); right()
      XCTAssertLessThan(width(), open / 2)
      type("を見て")
      XCTAssertEqual(model.text, "[仕様](https://a.b)を見て")
    }

    /// A copy from a drawn page keeps its marks; code and Markdown source go in untouched. Never the user's own clipboard.
    func testPasteKeepsMarkdown() throws {
      @MainActor final class Undo: NSObject, NSTextViewDelegate { let manager = UndoManager(); func undoManager(for view: NSTextView) -> UndoManager? { manager } }
      func paste(html: String? = nil, rtf: Data? = nil, _ plain: String?, into draft: String = "") throws -> (took: Bool, text: String, undone: String) {
        let pb = NSPasteboard(name: .init("clair-test-\(UUID())")); defer { pb.releaseGlobally() }
        pb.clearContents()
        if let html { pb.setString(html, forType: .html) }
        if let rtf { pb.setData(rtf, forType: .rtf) }
        if let plain { pb.setString(plain, forType: .string) }
        let undo = Undo(), tv = MateTextView.Editor(size: 14)
        tv.delegate = undo
        tv.string = draft; tv.setSelectedRange(NSRange(location: draft.utf16.count, length: 0))
        let took = tv.paste(from: pb), text = tv.string
        undo.manager.undo()
        return (took, text, tv.string)
      }

      let page = """
        <meta charset='utf-8'><h2 style="color: red">見出<strong>し</strong></h2><p>これは<strong>太字 </strong>と<em>斜体</em>、<del>消す</del>、<code>x &lt; y</code>、<a href="https://a.b/c_(d)">仕様</a>。<br>次の行</p>\
        <ul><li>一<ul><li>子</li></ul></li><li><p>二</p></li></ul><ol start="3"><li>三</li><li>四</li></ol><blockquote><p>引用</p><p>続き</p></blockquote>\
        <pre><code class="language-sh">if x\n  ls -la\n\nfi\n</code></pre><table><thead><tr><th>A</th><th>B</th></tr></thead><tbody><tr><td>1</td><td>a|b</td></tr></tbody></table>\
        <ul><li><input type="checkbox" checked> 済み</li></ul><div>x</div><div><br></div><div>y</div>
        """
      let plain = "見出し\nこれは太字 と斜体、消す、x < y、仕様。\n次の行\n\n一\n子\n二\n三\n四\n引用\n\n続き\n\nif x\n  ls -la\n\nfi\nA\tB\n1\ta|b\n済み\nx\n\ny"
      let made = """
        ## 見出し

        これは**太字** と*斜体*、~~消す~~、`x < y`、[仕様](https://a.b/c_%28d%29)。
        次の行

        - 一
          - 子
        - 二

        3. 三
        4. 四

        > 引用
        >
        > 続き

        ```sh
        if x
          ls -la

        fi
        ```

        | A | B |
        | --- | --- |
        | 1 | a\\|b |

        - [x] 済み

        x

        y
        """
      var r = try paste(html: page, plain)
      XCTAssertEqual(r.text, made); XCTAssertEqual(r.undone, "", "one ⌘Z takes the paste back")
      r = try paste(html: "<ul><li>一</li><ul><li>子</li></ul><li>二</li></ul>", "一\n子\n二", into: "次を直して")
      XCTAssertEqual(r.text, "次を直して\n- 一\n  - 子\n- 二", "a list starts its own line")
      XCTAssertEqual(r.undone, "次を直して")
      r = try paste(html: "<b style='font-weight:normal'><p>あ<a href='https://a.b'>い</a></p><p>う</p></b>", "あい\nう")
      XCTAssertEqual(r.text, "あ[い](https://a.b)\n\nう", "Google Docs' wrapper is not bold")
      r = try paste(html: "<em style='font-weight: 400'>斜体</em><del style='font-weight: 400'>消す</del>", "斜体消す")
      XCTAssertEqual(r.text, "*斜体*~~消す~~", "the browser writes the weight on any tag")

      // A Mate's reply, copied from Clair: RTF without HTML.
      func rich(_ parts: [(String, NSFont, String?)]) throws -> Data {
        let s = NSMutableAttributedString()
        for (t, f, l) in parts { s.append(NSAttributedString(string: t, attributes: l.map { [.font: f, .link: URL(string: $0)!] } ?? [.font: f])) }
        return try XCTUnwrap(s.rtf(from: NSRange(location: 0, length: s.length)))
      }
      let body = NSFont.systemFont(ofSize: 13), bold = NSFont.boldSystemFont(ofSize: 13), mono = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
      r = try paste(rtf: rich([("これは", body, nil), ("太字", bold, nil), ("と", body, nil), ("code", mono, nil), ("と", body, nil), ("link", body, "https://a.b")]), "これは太字とcodeとlink")
      XCTAssertEqual(r.text, "これは**太字**と`code`と[link](https://a.b)")

      // Left to the plain string.
      let deep = String(repeating: "<div>", count: 60_000) + "<b>x</b>"
      let source = "# 見出し\n- **太字**"
      for (name, html, rtf, plain, draft) in [
        ("Markdown source", nil, nil, source, ""),
        ("an editor's colored lines", "<div style=\"font-family: Menlo; white-space: pre;\"><div><span style='color:red'># 見出し</span></div><div><a href='https://a.b'>x</a></div></div>", nil, "# 見出し\nx", ""),
        ("spans only", "<div><span>let</span> x</div>", nil, "let x", ""),
        ("one block of code", "<pre><code># a\n- b</code></pre>", nil, "# a\n- b", ""),
        ("cells", "<table><tr><td><b>1</b></td><td>2</td></tr></table>", nil, "1\t2", ""),
        ("lines HTML would run together", "<div style='white-space: pre-wrap'>a\nb <b>c</b></div>", nil, "a\nb c", ""),
        ("words missing from the HTML", "<p><b>a</b></p>", nil, "a b", ""),
        ("too deep to read", deep, nil, "x", ""),
        ("inside a code block", "<p><b>a</b></p>", nil, "a", "```\n"),
        ("a heading's words inside a line", "<h2>a</h2>", nil, "a", "これは"),
        ("a heading, bold through and through", nil, try rich([("見出し", bold, nil)]), "見出し", ""),
        ("code with a comment in another font", nil, try rich([("let a\nlet b ", mono, nil), ("// note", bold, nil)]), "let a\nlet b // note", ""),
        ("code in a font this Mac lacks", nil, Data("{\\rtf1\\ansi{\\fonttbl\\f0\\fnil NoSuchMono-Regular;\\f1\\fnil NoSuchMono-Bold;}\\f1\\b let\\f0\\b0  x}".utf8), "let x", ""),
      ] as [(String, String?, Data?, String, String)] {
        let r = try paste(html: html, rtf: rtf, plain, into: draft)
        XCTAssertFalse(r.took, name); XCTAssertEqual(r.text, draft, name)
      }
    }

    /// ⌘B is the sidebar's in the menu: bold while writing, the sidebar's again once the cursor is elsewhere.
    func testFormatKeysComeBeforeTheMenu() throws {
      final class Target: NSObject { var count = 0; @objc func side() { count += 1 } }
      let target = Target(), app = NSApplication.shared, old = app.mainMenu
      let menu = NSMenu(), top = NSMenuItem(), sub = NSMenu(title: "View"), item = NSMenuItem(title: "Sidebar", action: #selector(Target.side), keyEquivalent: "b")
      item.target = target; sub.addItem(item); top.submenu = sub; menu.addItem(top); app.mainMenu = menu
      defer { app.mainMenu = old }
      let model = Model(), win = window(Host(model: model), NSSize(width: 640, height: 200))
      defer { win.close() }
      model.focusNow += 1; spin(0.3)
      key("b", 11, .command, in: win)
      XCTAssertEqual(model.text, "****"); XCTAssertEqual(target.count, 0)
      win.makeFirstResponder(nil)
      key("b", 11, .command, in: win)
      XCTAssertEqual(model.text, "****"); XCTAssertEqual(target.count, 1)
    }

    func testAskBar() throws {
      func forget() { for k in ["clair.mateDraft", "clair.mateDraftTo"] { UserDefaults.standard.removeObject(forKey: k) } }
      forget(); defer { forget() }
      var sent: [String] = [], closed = 0, works = false
      let bar = MateAskBar(projects: ["clair", "life"] + (1...12).map { "repo-\($0)" }, open: "clair", colors: [:], roots: [:], cards: [], selection: nil, file: nil, preset: nil,
                           send: { p, body, _, _, _ in sent.append(p + ": " + body); return works }, openCard: { _ in }, close: { closed += 1 })
      let win = window(bar.background(Color(white: 0.15)).frame(width: 680, height: 520), NSSize(width: 680, height: 520))
      defer { win.close() }
      let tv = try XCTUnwrap(win.firstResponder as? MateTextView.Editor)
      func type(_ s: String) { tv.insertText(s, replacementRange: NSRange(location: NSNotFound, length: 0)); spin() }
      type("@")
      key("\u{F700}", 126, in: win)  // ↑ wraps to the last, past the ten rows in sight
      try shot(win, "mate-ask-many")
      type("li")
      key("\r", 36, in: win)
      XCTAssertEqual(tv.string, "", "@ and Return pick the Mate")
      XCTAssertTrue(win.firstResponder === tv)
      key("8", 28, [.command, .shift], in: win)
      type("予定を見る")
      key("\r", 36, .shift, in: win)
      type("返事を書く")
      try shot(win, "mate-ask")
      key("\r", 36, in: win)
      XCTAssertEqual(sent, ["life: - 予定を見る\n- 返事を書く"])
      XCTAssertEqual(UserDefaults.standard.string(forKey: "clair.mateDraft"), "- 予定を見る\n- 返事を書く", "a request that could not be made stays")
      XCTAssertEqual(UserDefaults.standard.string(forKey: "clair.mateDraftTo"), "life")
      works = true
      key("\r", 36, in: win)
      XCTAssertEqual(sent.count, 2); XCTAssertEqual(UserDefaults.standard.string(forKey: "clair.mateDraft"), "")
      // A Mate's name without `@` picks it too (owner, 2026-12-24); any other first word stays in the request.
      // Here, not in its own test: parallel test processes share the draft in UserDefaults.
      key("\u{7f}", 51, in: win)  // lets the Mate go
      type("予定を見る")
      key("\r", 36, in: win)
      XCTAssertEqual(tv.string, "予定を見る"); XCTAssertEqual(sent.count, 2)
      tv.selectAll(nil); type("li")
      try shot(win, "mate-ask-pick")
      type("fe 予定を見る")
      key("\r", 36, in: win)
      XCTAssertEqual(tv.string, "予定を見る", "only the name goes")
      key("\r", 36, in: win)
      XCTAssertEqual(sent.last, "life: 予定を見る"); XCTAssertEqual(sent.count, 3)
      key("\u{1b}", 53, in: win)
      XCTAssertEqual(closed, 1)
    }
  }
#endif
