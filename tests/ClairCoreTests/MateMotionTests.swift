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
    @Observable final class Model { var selected: String? = "none"; var ran: [String] = [] }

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
          run: { id, _ in model.ran.append(id); return .failure(CommandError(.denied, "test")) }, confirm: { _ in }, reload: {},
          interrupt: { _ in false }, sent: [:], send: { _, _, _ in }, openAgent: { _ in }, openFile: { _ in }, openPreview: { _ in },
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
      let win = KeyWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 600), styleMask: [.titled], backing: .buffered, defer: false)
      win.isReleasedWhenClosed = false
      win.contentView = NSHostingView(rootView: Host(cards: cards, model: model).allowsWindowActivationEvents(true).frame(width: 1000, height: 600))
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
      try mouse(.leftMouseDown, 200, 90, win); spin(0.1)
      XCTAssertEqual(model.selected, c.todo.path, "picked before the button is back up")
      try mouse(.leftMouseUp, 200, 90, win); spin(0.1)
      XCTAssertEqual(model.selected, c.todo.path)
    }

    /// A stopped request's row carries 再開する: its click runs that and does not open the thread.
    func testAButtonOnARowKeepsItsClick() throws {
      let model = Model(), c = card("b", .failed), win = window([c], model)
      defer { win.close() }
      for x in stride(from: CGFloat(60), through: 140, by: 20) where model.ran.isEmpty {
        for y in stride(from: CGFloat(70), through: 190, by: 8) where model.ran.isEmpty {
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
      func red() throws -> Int {
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        let k = rep.pixelsWide / 1000
        // Right of the face, whose cheeks are red too.
        return (100..<1000).reduce(0) { n, x in
          n + (48..<100).filter { y in rep.colorAt(x: x * k, y: y * k).map { $0.redComponent > 0.7 && $0.greenComponent < 0.5 } ?? false }.count
        }
      }
      model.selected = nil; spin(0.3)
      XCTAssertGreaterThan(try red(), 0, "unread until opened")
      model.selected = card("c", .done).todo.path; spin(0.6)
      XCTAssertEqual(try red(), 0)
    }

    /// A request can be called done or put away whatever it is at (owner, 2026-12-22), from its row's own menu.
    func testARequestIsArchivedFromItsRowAtAnyTime() throws {
      for state in [TodoBoardCard.State.running, .blocked, .unreported, .idle, .done] {
        let model = Model(), win = window([card("m-\(state)", state)], model)
        defer { win.close() }
        let event = try XCTUnwrap(NSEvent.mouseEvent(
          with: .rightMouseDown, location: NSPoint(x: 200, y: 600 - 90), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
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
  }
#endif
