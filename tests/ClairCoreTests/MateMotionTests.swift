#if os(macOS)
  import AppKit
  import ClairShared
  @testable import ClairWorkspace
  import SwiftUI
  import XCTest

  @testable import ClairAppKit

  /// The Mate list answers the press itself, and a conversation read before is not read again.
  @available(macOS 15.0, *)
  @MainActor
  final class MateMotionTests: XCTestCase {
    @Observable final class Model { var selected: String? = "none"; var ran: [String] = []; var inputs: [CommandInput] = []; var sent: [String: [Mate.Sent]] = [:] }

    /// Clicks reach a window that is not on screen only if it counts as key and takes a first click.
    final class KeyWindow: NSWindow {
      override var isKeyWindow: Bool { true }
      override var canBecomeKey: Bool { true }
    }

    struct Host: View {
      let cards: [TodoBoardCard]
      @Bindable var model: Model
      var body: some View {
        MateScreen(
          cards: cards, archived: [], agent: { _ in nil }, projects: ["p"], colors: [:], roots: [:],
          run: { id, input in model.ran.append(id); model.inputs.append(input); return .failure(CommandError(.denied, "test")) }, confirm: { _ in }, reload: {},
          interrupt: { _ in false }, sent: model.sent, send: { _, _, _ in }, openAgent: { _ in }, openFile: { _ in }, openPreview: { _ in },
          previewing: nil, selected: $model.selected,
          side: .init(agents: [], doing: [:], current: nil, keys: false, focus: { _ in }, beside: { _ in }, close: { _ in }, terminal: { _ in },
                      openChat: { _ in }, ask: {}))
          .equatable()
      }
    }

    private func card(_ name: String, _ state: TodoBoardCard.State) -> TodoBoardCard {
      var t = ClairTodo(path: NSTemporaryDirectory() + "mate-motion/\(name).md", title: name)
      t.mate = true; t.project = "p"
      return TodoBoardCard(todo: t, project: "p", pane: nil, state: state, doneAt: nil, body: "body", artifacts: [])
    }

    private func window(_ cards: [TodoBoardCard], _ model: Model) -> NSWindow {
      // Its own: another test process writing the read threads turned a row unread midway.
      let suite = "clair-tests.\(name.filter(\.isLetter))", defaults = UserDefaults(suiteName: suite)!
      defaults.removePersistentDomain(forName: suite)
      let win = KeyWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 600), styleMask: [.titled], backing: .buffered, defer: false)
      win.isReleasedWhenClosed = false
      win.appearance = NSAppearance(named: .darkAqua)  // the unread dot is white only in dark; CI runs in light
      win.contentView = NSHostingView(rootView: Host(cards: cards, model: model).allowsWindowActivationEvents(true).frame(width: 1000, height: 600).background(Color.black).defaultAppStorage(defaults))
      win.orderBack(nil)
      spin(0.5)
      return win
    }

    private func spin(_ s: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }

    /// `y` from the top of the window.
    private func mouse(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat, _ win: NSWindow) throws {
      win.sendEvent(try XCTUnwrap(NSEvent.mouseEvent(
        with: type, location: NSPoint(x: x, y: 600 - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
        windowNumber: win.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)))
    }

    func testARowIsPickedOnThePress() throws {
      let model = Model(), c = card("a", .idle), win = window([c], model)
      defer { win.close() }
      try mouse(.leftMouseDown, 200, 117, win); spin(0.1)
      XCTAssertEqual(model.selected, c.todo.path, "picked before the button is back up")
      try mouse(.leftMouseUp, 200, 117, win); spin(0.1)
      XCTAssertEqual(model.selected, c.todo.path)
    }

    /// The search runs in the background: its hits take the list's place, and an emptied field brings the list back.
    func testASearchNarrowsTheRequests() throws {
      let model = Model(), cards = (1...2).map { i in
        let c = card(i == 1 ? "first" : "second", .done)
        return TodoBoardCard(todo: c.todo, project: "p", pane: nil, state: .done, doneAt: .now - Double(i) * 60)
      }
      let win = window(cards, model)
      defer { win.close() }
      func top(is c: TodoBoardCard) throws -> Bool {
        for _ in 0..<30 {
          model.selected = nil
          try mouse(.leftMouseDown, 200, 97, win); spin(0.05); try mouse(.leftMouseUp, 200, 97, win); spin(0.05)
          if model.selected == c.todo.path { return true }
        }
        return false
      }
      func field(_ v: NSView) -> NSTextField? { (v as? NSTextField).flatMap { $0.isEditable ? $0 : nil } ?? v.subviews.lazy.compactMap(field).first }
      XCTAssertTrue(try top(is: cards[0]))
      let box = try XCTUnwrap(win.contentView.flatMap(field))
      win.makeFirstResponder(box)
      try XCTUnwrap(box.currentEditor() as? NSTextView).insertText("second", replacementRange: NSRange(location: NSNotFound, length: 0))
      XCTAssertTrue(try top(is: cards[1]), "only the match is left")
      win.makeFirstResponder(box)
      let editor = try XCTUnwrap(box.currentEditor() as? NSTextView)
      editor.selectAll(nil); editor.deleteBackward(nil)
      XCTAssertTrue(try top(is: cards[0]), "the whole list is back")
    }

    /// A stopped request's row carries 再開する: its click runs that and does not open the thread.
    func testAButtonOnARowKeepsItsClick() throws {
      let model = Model(), c = card("b", .failed), win = window([c], model)
      defer { win.close() }
      for x in stride(from: CGFloat(60), through: 140, by: 20) where model.ran.isEmpty {
        for y in stride(from: CGFloat(97), through: 217, by: 8) where model.ran.isEmpty {
          model.selected = "none"
          try mouse(.leftMouseDown, x, y, win); spin(0.03)
          let picked = model.selected
          try mouse(.leftMouseUp, x, y, win); spin(0.03)
          if !model.ran.isEmpty { XCTAssertEqual(picked, "none", "the button's press also picked the row") }
        }
      }
      XCTAssertEqual(model.ran, ["todo.run"])
    }

    /// Opening an unread request marks it read in the screen's own storage: an `==` on `MateScreen` itself once skipped
    /// redraws only that asked for, and the dot stayed.
    func testTheUnreadDotGoesWhenItsRequestIsOpened() throws {
      let before = UserDefaults.standard.string(forKey: "clair.mateRead")
      UserDefaults.standard.removeObject(forKey: "clair.mateRead")
      defer { UserDefaults.standard.set(before, forKey: "clair.mateRead") }
      let model = Model(), win = window([card("c", .done)], model)
      defer { win.close() }
      let host = try XCTUnwrap(win.contentView)
      func dot() throws -> Int {
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        let k = rep.pixelsWide / 1000
        func bright(_ x: Int, _ y: Int) -> Bool { rep.colorAt(x: x * k, y: y * k).map { min($0.redComponent, $0.greenComponent, $0.blueComponent) > 0.85 } ?? false }
        // White like the words, but no letter is 5pt of it both ways.
        return (100..<995).reduce(0) { n, x in
          n + (75..<140).filter { y in (-2...2).allSatisfy { bright(x + $0, y) && bright(x, y + $0) } }.count
        }
      }
      model.selected = nil; spin(0.3)
      XCTAssertGreaterThan(try dot(), 0, "unread until opened")
      model.selected = card("c", .done).todo.path; spin(0.6)
      XCTAssertEqual(try dot(), 0)
    }

    /// A request can be called done or put away whatever it is at (owner, 2026-12-22), from its row's own menu.
    func testARequestIsArchivedFromItsRowAtAnyTime() throws {
      for state in [TodoBoardCard.State.running, .blocked, .unreported, .idle, .done] {
        let model = Model(), win = window([card("m-\(state)", state)], model)
        defer { win.close() }
        let event = try XCTUnwrap(NSEvent.mouseEvent(
          with: .rightMouseDown, location: NSPoint(x: 200, y: 600 - 117), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
          windowNumber: win.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
        let host = try XCTUnwrap(win.contentView), hit = host.hitTest(event.locationInWindow) ?? host
        let menu = try XCTUnwrap(hit.menu(for: event) ?? host.menu(for: event), "\(state)")
        menu.delegate?.menuNeedsUpdate?(menu)
        let titles = menu.items.map(\.title)
        XCTAssertEqual(titles.contains(tr("完了にする")), state != .done, "\(state): \(titles)")
        let i = try XCTUnwrap(titles.firstIndex(of: tr("アーカイブ")), "\(state): \(titles)")
        menu.performActionForItem(at: i); spin(0.1)
        XCTAssertEqual(model.ran, ["todo.update"], "\(state)")
      }
    }

    /// A request is dragged between the list, 「後で見る」 and 過去 (owner, 2026-12-23); a drop where it is does nothing.
    func testARequestIsDraggedToAnotherPlace() throws {
      // Another run may have left 「後で見る」 folded.
      let open = UserDefaults.standard.object(forKey: "clair.mateLaterOpen")
      UserDefaults.standard.set(true, forKey: "clair.mateLaterOpen")
      defer { UserDefaults.standard.set(open, forKey: "clair.mateLaterOpen") }
      func aside(_ name: String) -> TodoBoardCard {
        let c = card(name, .idle)
        return TodoBoardCard(todo: c.todo.with { $0.later = Date.now.formatted(ClairTodo.laterFormat) }, project: "p", pane: nil, state: .idle)
      }
      func drag(_ cards: [TodoBoardCard], from: CGFloat, via: CGFloat? = nil, to: CGFloat, shot: String? = nil, open: Bool = false) throws -> CommandInput? {
        let model = Model(), win = window(cards, model)
        defer { win.close() }
        if open { try mouse(.leftMouseDown, 30, 582, win); spin(0.05); try mouse(.leftMouseUp, 30, 582, win); spin(0.8) }
        try mouse(.leftMouseDown, 200, from, win); spin(0.1)
        if let via { try mouse(.leftMouseDragged, 200, via, win); spin(0.1) }
        for i in 1...5 { try mouse(.leftMouseDragged, 200, from + (to - from) * CGFloat(i) / 5, win); spin(0.05) }
        if let shot, ProcessInfo.processInfo.environment["CLAIR_SNAPSHOT"] != nil {
          let host = try XCTUnwrap(win.contentView), rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
          host.cacheDisplay(in: host.bounds, to: rep)
          try FileManager.default.createDirectory(atPath: "/tmp/cmp", withIntermediateDirectories: true)
          try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: "/tmp/cmp/mate-drag-\(shot).png"))
        }
        try mouse(.leftMouseUp, 200, to, win); spin(0.2)
        XCTAssertLessThanOrEqual(model.ran.count, 1)
        return model.inputs.last
      }
      let a = card("a", .idle), b = aside("b"), path = CommandArg.string(a.todo.path)
      XCTAssertEqual(try drag([a, b], from: 107, to: 182, shot: "later"), ["path": path, "later": .bool(true)])
      XCTAssertEqual(try drag([a, b], from: 182, to: 97, shot: "list"), ["path": .string(b.todo.path), "later": .bool(false)])
      XCTAssertEqual(try drag([a, b], from: 107, to: 582, shot: "past"), ["path": path, "archived": .bool(true)])
      // No 「後で見る」 in sight: the bar over 過去 stands in for it.
      XCTAssertEqual(try drag([a], from: 107, to: 546, shot: "bar"), ["path": path, "later": .bool(true)])
      XCTAssertNil(try drag([a], from: 107, to: 300), "it is in the list already")
      XCTAssertNil(try drag([a, b], from: 107, to: 111), "a press that shakes is no drag")
      XCTAssertNil(try drag([a, b], from: 107, via: 182, to: 107), "taken back to where it was")
      XCTAssertNil(try drag([card("r", .running), b], from: 107, to: 182), "one still working cannot wait")
      // Dated tomorrow, above this Mac's own past chats.
      let put = TodoBoardCard(todo: a.todo.with { $0.archived = true }, project: "p", pane: nil, state: .done, doneAt: .now + 86_400)
      XCTAssertEqual(try drag([put], from: 446, to: 127, shot: "back", open: true), ["path": path, "archived": .bool(false)])
    }

    /// The request the owner writes in goes up to the top, the back of the line, over a moment (owner, 2026-12-24).
    /// With Reduce Motion, which GitHub's macOS runners turn on, it is there at once.
    func testARequestWrittenInMovesToTheBackOfTheLine() throws {
      let moves = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
      let model = Model()
      let cards = (1...4).map { i in
        let c = card("q\(i)", .done)
        return TodoBoardCard(todo: c.todo, project: "p", pane: nil, state: .done, doneAt: .now - Double(i) * 60)
      }
      let win = window(cards, model)
      defer { win.close() }
      func shot(_ name: String) throws -> Data {
        let host = try XCTUnwrap(win.contentView), rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        if ProcessInfo.processInfo.environment["CLAIR_SNAPSHOT"] != nil {
          try FileManager.default.createDirectory(atPath: "/tmp/cmp", withIntermediateDirectories: true)
          try png.write(to: URL(fileURLWithPath: "/tmp/cmp/mate-back-\(name).png"))
        }
        return png
      }
      /// The row under the pointer near the top.
      func top() throws -> String? {
        try mouse(.leftMouseDown, 200, 97, win); spin(0.05); try mouse(.leftMouseUp, 200, 97, win); spin(0.05)
        return model.selected
      }
      XCTAssertEqual(try top(), cards[0].todo.path)
      model.selected = cards[3].todo.path; spin(0.6)
      let before = try shot("0")
      model.sent = [cards[3].todo.path: [.init(text: "続けて", at: .now)]]
      var frames: [Data] = []
      for i in 1...6 { spin(0.07); frames.append(try shot("\(i)")) }
      spin(0.8)
      let after = try shot("9")
      XCTAssertNotEqual(before, after)
      XCTAssertEqual(frames.contains { $0 != before && $0 != after }, moves, "it is seen on its way")
      model.selected = nil
      XCTAssertEqual(try top(), cards[3].todo.path)
      // Written in again there: it sinks and comes up in its place.
      spin(0.6)
      let still = try shot("top0")
      model.sent[cards[3].todo.path]?.append(.init(text: "もう一つ", at: .now)); spin(0.15)
      XCTAssertEqual(try shot("top1") != still, moves)
      var rest = try shot("top2")
      for _ in 0..<40 where rest != still { spin(0.1); rest = try shot("top2") }  // a busy machine takes longer to settle
      XCTAssertEqual(rest, still)
    }

    struct ColumnHost: View {
      let card: TodoBoardCard
      @Bindable var model: Model
      var body: some View {
        MateScreen(
          cards: [card], archived: [], agent: { _ in nil }, projects: ["p"], colors: [:], roots: [:],
          run: { _, _ in .failure(CommandError(.denied, "test")) }, confirm: { _ in }, reload: {},
          interrupt: { _ in false }, sent: model.sent, send: { _, _, _ in }, openAgent: { _ in }, openFile: { _ in }, openPreview: { _ in },
          previewing: nil, selected: $model.selected, poll: 1, pane: .init(focused: true, onFocus: {}))
          .equatable()
      }
    }

    /// A conversation of 60 messages in its column, up to its first messages drawn.
    private func longThread() throws -> (win: NSWindow, height: () -> CGFloat, below: () -> CGFloat, scroll: () -> NSScrollView) {
      let c = card("long", .idle), model = Model(), path = c.todo.path
      model.selected = path
      MateLogs.shared.keep(path, session: "", at: nil, (0..<60).map { i in
        .message(.init(id: "\(i)", role: i % 2 == 0 ? "assistant" : "user", text: String(repeating: "長さの違う発言です。\n\n- 項目\n\n", count: 1 + i * 7 % 11), date: Date(timeIntervalSince1970: Double(i))))
      })
      let win = KeyWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 600), styleMask: [.titled], backing: .buffered, defer: false)
      win.isReleasedWhenClosed = false
      win.contentView = NSHostingView(rootView: ColumnHost(card: c, model: model).frame(width: 700, height: 600))
      win.orderBack(nil)
      func scrolls(_ v: NSView) -> [NSScrollView] { (v as? NSScrollView).map { [$0] } ?? v.subviews.flatMap(scrolls) }
      func thread() -> NSScrollView? { scrolls(win.contentView!).filter { $0.frame.height > 200 }.max { $0.frame.height < $1.frame.height } }
      func height() -> CGFloat { thread()?.documentView?.frame.height ?? 0 }
      for _ in 0..<400 where height() < 100 { spin(0.002) }
      XCTAssertGreaterThan(height(), 100)
      return (win, height, { height() - thread()!.contentView.bounds.maxY }, { thread()! })
    }

    /// The last messages are drawn first and the older ones added above: it stays at its foot meanwhile, and can then be
    /// read up without a jump.
    func testALongConversationOpensAtItsFootAndGrowsAboveIt() throws {
      let (win, height, below, scroll) = try longThread()
      defer { win.close(); MateLogs.shared.logs[card("long", .idle).todo.path] = nil }
      let first = height()
      var last = first, still = 0
      for _ in 0..<200 where still < 10 {
        XCTAssertEqual(below(), 0, accuracy: 1)
        spin(0.05); still = height() == last ? still + 1 : 0; last = height()
      }
      XCTAssertLessThan(first, last / 2, "only the last messages come at once")
      XCTAssertGreaterThanOrEqual(first, scroll().contentView.bounds.height, "and they fill the column")
      let clip = scroll().contentView
      for i in 1...40 {
        clip.scroll(to: NSPoint(x: 0, y: clip.bounds.minY - 100)); scroll().reflectScrolledClipView(clip)
        spin(0.01)
        XCTAssertEqual(below(), CGFloat(i * 100), accuracy: 1)
      }
    }

    /// Scrolled while the older messages still come in, it has them all first: added above a thread being read, they threw
    /// it to its start.
    func testScrollingALongConversationDrawsTheRestFirst() throws {
      let (win, height, below, _) = try longThread()
      defer { win.close(); MateLogs.shared.logs[card("long", .idle).todo.path] = nil }
      let first = height()
      let cg = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: 0, wheel2: 0, wheel3: 0))
      cg.setIntegerValueField(CGEventField(rawValue: 51)!, value: Int64(win.windowNumber))  // the window it is for
      let wheel = try XCTUnwrap(NSEvent(cgEvent: cg))
      XCTAssertIdentical(wheel.window, win)
      NSApp.sendEvent(wheel)
      let all = height()
      XCTAssertGreaterThan(all, first * 2)
      XCTAssertEqual(below(), 0, accuracy: 1)
      spin(0.5)
      XCTAssertEqual(height(), all, accuracy: 1, "nothing is added after it")
    }

    func testAConversationIsReadAgainOnlyWhenItsFileChanged() {
      let logs = MateLogs(), at = Date(timeIntervalSince1970: 1)
      XCTAssertTrue(logs.stale("c", session: "s", at: at))
      logs.keep("c", session: "s", at: at, [])
      XCTAssertFalse(logs.stale("c", session: "s", at: at))
      XCTAssertTrue(logs.stale("c", session: "s", at: at + 1), "written since")
      XCTAssertTrue(logs.stale("c", session: "resumed", at: at), "another session")
      for i in 0..<40 { logs.keep("\(i)", session: "s", at: at, []) }
      XCTAssertLessThanOrEqual(logs.logs.count, 30)
      XCTAssertNotNil(logs.logs["39"])
    }

    func testCompactingEndsWithItsLineInTheTranscript() {
      let logs = MateLogs(), at = Date(timeIntervalSince1970: 1)
      logs.compacting["c"] = at
      logs.settle("c", read: ["続けて"], now: at + 60)
      XCTAssertNotNil(logs.compacting["c"], "another prompt does not end it")
      logs.settle("c", read: ["/compact"], now: at + 60)
      XCTAssertNil(logs.compacting["c"])
      logs.compacting["c"] = at
      logs.settle("c", read: [], now: at + 301)
      XCTAssertNil(logs.compacting["c"], "a Mate that ended does not compact forever")
    }
  }
#endif
