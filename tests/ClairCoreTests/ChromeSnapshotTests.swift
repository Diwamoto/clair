#if os(macOS)
  import AppKit
  import SwiftUI
  import XCTest
  import ClairWorkspace

  @testable import ClairAppKit

  /// U04 mock comparison aid: `CLAIR_SNAPSHOT=1 swift test --filter ChromeSnapshotTests` renders the shell offscreen to /tmp/cmp/native.png
  /// (a reference screenshot goes beside it as mock.png). Skipped otherwise; it asserts nothing.
  @MainActor final class ChromeSnapshotTests: XCTestCase {
    func fixture(_ root: String, _ files: [String: String]) throws {
      for (p, c) in files {
        let u = URL(fileURLWithPath: root + "/" + p)
        try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try c.write(to: u, atomically: true, encoding: .utf8)
      }
    }

    func testSnapshot() throws {
      try XCTSkipUnless(ProcessInfo.processInfo.environment["CLAIR_SNAPSHOT"] != nil, "opt-in: set CLAIR_SNAPSHOT=1")
      try FileManager.default.createDirectory(atPath: "/tmp/cmp", withIntermediateDirectories: true)
      setenv("CLAIR_CHANNEL", "dev", 1)
      let base = "/tmp/fx/" + UUID().uuidString
      let src = "import SwiftUI\n\n/// The workspace surface owns one pane tree per project.\nstruct ProjectWorkspaceView: View {\n  var body: some View {\n    Text(1)\n  }\n}\n"
      try fixture(base + "/clair", [
        "apple/ClairApp/ContentView.swift": src, "apple/ClairApp/ProjectWorkspace.swift": src, "apple/ClairApp/PaneSplit.swift": src,
        "apple/ClairApp/WorkspaceChrome.swift": src, "apple/ClairApp/SessionRail.swift": src, "crates/a.rs": "fn main(){}", "docs/pane-layout.md": "# x",
      ])
      try fixture(base + "/ccedit", ["project_layout.rs": "fn main(){}"])
      try fixture(base + "/clair-release", ["a.md": "x"])
      let store = ClairWorkbenchStore(persistAt: nil)
      for n in ["ccedit", "clair-release", "clair"] { store.run("project.open", ["path": .string(base + "/" + n)]) }
      // project.open puts new Projects last; re-open order is fine for chrome comparison.
      store.run("project.switch", ["name": .string("ccedit")]); store.run("tab.open", ["path": .string("project_layout.rs")])
      store.run("project.switch", ["name": .string("clair")])
      store.run("tab.open", ["path": .string("apple/ClairApp/ProjectWorkspace.swift")])
      store.edited("apple/ClairApp/ProjectWorkspace.swift")
      var mode = "folder"
      let vertical = { (on: Bool) in store.run("settings.choose", ["key": .string("tabLayout"), "value": .string(on ? "縦" : "横")], confirmed: true) }
      for (name, prep) in [("native", {}), ("vertical", { vertical(true); for f in ["README.md", "AGENTS.md", "THIRD_PARTY_NOTICES.md"] { store.run("tab.open", ["path": .string(f)]) } }), ("vertical-folded", { UserDefaults.standard.set(true, forKey: "clair.tabColumnCollapsed") }), ("vertical-narrow", { UserDefaults.standard.set(false, forKey: "clair.tabColumnCollapsed"); UserDefaults.standard.set(130.0, forKey: "clair.tabColumnWidth") }), ("native-again", { vertical(false); UserDefaults.standard.removeObject(forKey: "clair.tabColumnWidth") }), ("palette", { store.run("palette.commands") }), ("quickopen", { store.run("palette.files") }), ("search", { store.run("palette.search") }),
                           ("split", { store.run("pane.splitRight"); store.run("pane.splitDown") }),
                           ("chat", { store.run("agent.chat", [:], confirmed: true) }),
                           ("debug", { mode = "ladybug" }), ("agents", { mode = "terminal" }),
                           ("changes", { mode = "shield" }), ("concierge", { mode = "concierge" }),
                           ("settings", { mode = "folder"; store.run("settings.open") })] as [(String, () -> Void)] {
        prep()
        let host = NSHostingView(rootView: ClairAppShell(store: store, sidebarMode: mode).frame(width: 1440, height: 900))
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1440, height: 900), styleMask: [.titled], backing: .buffered, defer: false)
        win.contentView = host
        win.orderBack(nil)
        RunLoop.current.run(until: Date().addingTimeInterval(2))
        host.layoutSubtreeIfNeeded()
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: "/tmp/cmp/\(name).png"))
        store.run("palette.close")
      }
      for chat in store.chats.sessions.keys { store.chats.close(chat) }  // the `chat` case started a real `claude`
    }

    /// ADR-0036: the chat pane alone, wide and narrow, mid-turn (canvas `ChatWorking` / `ChatComposer`): /tmp/cmp/chat-*.png.
    func testChatSnapshot() throws {
      try XCTSkipUnless(ProcessInfo.processInfo.environment["CLAIR_SNAPSHOT"] != nil, "opt-in: set CLAIR_SNAPSHOT=1")
      try FileManager.default.createDirectory(atPath: "/tmp/cmp", withIntermediateDirectories: true)
      let s = ClaudeChatSession(id: "snap", cwd: "/tmp", settings: .init(mode: .auto, model: "opus", effort: .high))
      s.alive = true
      for line in [
        #"{"type":"system","subtype":"init","session_id":"snap","model":"claude-opus-5-5","permissionMode":"auto"}"#,
        #"{"type":"assistant","message":{"content":[{"type":"text","text":"原因は `keyDown` が変換中の文字を確かめずに送信していたことでした。判定を `ChatReturnKey.action` に一本化して、テストで確かめます。"},{"type":"tool_use","id":"a","name":"Grep","input":{"pattern":"insertNewline"}},{"type":"tool_use","id":"b","name":"Read","input":{"file_path":"/p/ClairClaudeChatView.swift"}},{"type":"tool_use","id":"c","name":"Edit","input":{"file_path":"/p/ClairClaudeChatView.swift","old_string":"a","new_string":"b"}}]}}"#,
        #"{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"a","content":"3 matches"}]}}"#,
        #"{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"b","content":"ok"}]}}"#,
        #"{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"c","content":"ok"}]}}"#,
        #"{"type":"control_response","response":{"subtype":"success","request_id":"r","response":{"totalTokens":92000,"rawMaxTokens":200000,"percentage":46,"categories":[{"name":"Messages","tokens":62000,"kind":"used"},{"name":"System tools","tokens":21000,"kind":"used"},{"name":"Memory files","tokens":9000,"kind":"used"}]}}}"#,
      ] { s.transcript.apply(ClaudeChat.decode(line)) }
      s.transcript.sent("チャットの入力欄で、日本語の変換中に Return を押すと送信されてしまう。直して、テストも足して")
      s.transcript.apply(ClaudeChat.decode(#"{"type":"assistant","message":{"content":[{"type":"tool_use","id":"d","name":"Bash","input":{"command":"swift test --filter ClaudeChatTests"}}]}}"#))
      s.queued = ("通ったらコミットまでして", [])  // 「終わったら送る」
      // A new chat before its first send, set to open in a new worktree (canvas `ChatWhere`).
      let fresh = ClaudeChatSession(id: "fresh", cwd: "/tmp")
      fresh.draft = "この画面だと入力欄が下に潜る。直して"; fresh.newBranch = "chat/composer-overlap"
      let clair = WorkbenchProject(name: "clair", path: "/Users/me/Projects/clair")
      let placing = ChatPlace(projects: [clair], current: clair, base: clair, worktrees: [], isRepo: true, move: { _ in }, sendInWorktree: { _ in }, chooseFolder: {})
      for (name, width, session, place) in [("chat-wide", 900.0, s, nil), ("chat-narrow", 420.0, s, nil), ("chat-new", 900.0, fresh, placing)] {
        let view = ClaudeChatView(tabID: "snap", session: session, fontSize: 15, place: "clair · fix/ime-return", placing: place, onStart: {}, onOpenInTerminal: {})
          .frame(width: width, height: 760).environment(\.colorScheme, .dark)
        let host = NSHostingView(rootView: view)
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: 760), styleMask: [.titled], backing: .buffered, defer: false)
        win.appearance = NSAppearance(named: .darkAqua); win.contentView = host; win.orderBack(nil)
        RunLoop.current.run(until: Date().addingTimeInterval(1.5))
        host.layoutSubtreeIfNeeded()
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: "/tmp/cmp/\(name).png"))
      }
    }
  }
#endif
