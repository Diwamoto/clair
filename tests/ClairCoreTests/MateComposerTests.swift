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
      model.text = "列の検索を直したい。\n1. ホバーで**カクつく**のを止める。長い項目は次の行に折り返しても、文字の頭が番号の右で揃うようにしておく\n2. `onDrag` は*残す*\n> 前に ~~試した~~ [案](https://a.b)\n```\nswift test\n```"
      spin(0.2)
      XCTAssertGreaterThan(tv.enclosingScrollView!.frame.height, empty * 2, "the box grows with its lines")
      try shot(win, "mate-box-long")

      key("\r", 36, in: win)
      XCTAssertEqual(model.sent.count, 1)
      XCTAssertEqual(tv.string, "", "sending empties the box")
      tv.undoManager?.undo(); spin()  // nothing left to undo into the sent words
      XCTAssertEqual(model.text, "")
      XCTAssertTrue(win.firstResponder === tv)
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
