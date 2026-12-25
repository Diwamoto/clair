#if os(macOS)
  import AppKit
  import SwiftUI
  import XCTest
  import ClairShared
  @testable import ClairWorkspace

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
      for (name, prep) in [("native", {}), ("vertical", { for f in ["README.md", "AGENTS.md", "THIRD_PARTY_NOTICES.md"] { store.run("tab.open", ["path": .string(f)]) } }), ("vertical-folded", { UserDefaults.standard.set(true, forKey: "clair.tabColumnCollapsed") }), ("vertical-narrow", { UserDefaults.standard.set(false, forKey: "clair.tabColumnCollapsed"); UserDefaults.standard.set(130.0, forKey: "clair.tabColumnWidth") }), ("native-again", { UserDefaults.standard.removeObject(forKey: "clair.tabColumnWidth") }), ("palette", { store.run("palette.commands") }), ("quickopen", { store.run("palette.files") }), ("search", { store.run("palette.search") }),
                           ("split", { store.run("pane.splitRight"); store.run("pane.splitDown") }),
                           ("chat", { store.run("agent.chat", [:], confirmed: true) }),
                           ("debug", { mode = "ladybug" }), ("agents", { mode = "mate" }),
                           ("changes", { mode = "shield" }),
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

    /// Design canvas `Current*` boards: `CLAIR_SNAPSHOT=1 swift test --filter ChromeSnapshotTests/testCanvasCurrentBoards`
    /// renders each shipped screen offscreen to /tmp/cmp/current/<Board>.png, named as the canvas board it replaces.
    /// Run it with `CFFIXED_USER_HOME=$(mktemp -d)` (macOS ignores HOME for the home directory): the board, Agents panel and
    /// quota read `~/.clair` / `~/.claude`, and the canvas must not carry the owner's own TODOs, chats or usage. The test
    /// seeds sample cards there and refuses to run against a real home.
    func testCanvasCurrentBoards() throws {
      try XCTSkipUnless(ProcessInfo.processInfo.environment["CLAIR_SNAPSHOT"] != nil, "opt-in: set CLAIR_SNAPSHOT=1")
      let home = URL.homeDirectory.path
      try XCTSkipUnless(home.hasPrefix("/tmp/") || home.hasPrefix("/private/tmp/") || home.hasPrefix("/private/var/folders/"),
                        "run with CFFIXED_USER_HOME=$(mktemp -d) so no personal data reaches the captures")
      try fixture(home + "/.clair/todo", [
        "readme-en.md": "---\ntitle: README の英訳\npriority: 2\nproject: clair\n---\nREADME.md を英語にして docs/en に置く\n",
        "log-cleanup.md": "---\ntitle: ログ出力の整理\npriority: 2\nproject: api\n---\n",
        "pricing.md": "---\ntitle: 料金比較\npriority: 2\nproject: docs-site\nresult: ok\nnote: 3 社の表を docs/pricing.md に追加\nchecked: 表の数字を各社の料金ページと照合\noutput: docs/pricing.md\npending: なし\npr: https://github.com/o/r/pull/318\nci: passing\ndoneAt: 2026-12-05T09:00:00Z\n---\n",
        "sbx.md": "---\ntitle: sbx の寿命設計\npriority: 2\nproject: clair\nresult: failed\nnote: sbx の CLI が手元に無く検証できない\ndoneAt: 2026-12-05T08:00:00Z\n---\n",
      ])
      let out = "/tmp/cmp/current"
      try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
      setenv("CLAIR_CHANNEL", "dev", 1)
      let base = "/tmp/fx/" + UUID().uuidString
      let swift = "import SwiftUI\n\n/// The workspace surface owns one pane tree per project.\nstruct ProjectWorkspaceView: View {\n  @State private var ratio = 0.6\n\n  var body: some View {\n    HStack(spacing: 0) {\n      Text(\"editor\")\n      Divider()\n      Text(\"terminal\")\n    }\n  }\n}\n"
      let readme = "# clair\n\nA native macOS workspace for parallel coding agents.\n\n## Build\n\n| Command | What it does |\n| --- | --- |\n| `make dev` | build and launch |\n| `make test` | unit tests |\n\n```swift\nlet store = ClairWorkbenchStore()\n```\n"
      try fixture(base + "/clair", ["apps/mac/ProjectWorkspace.swift": swift, "apps/mac/PaneSplit.swift": swift, "apps/mac/ContentView.swift": swift,
                                    "docs/pane-layout.md": "# Pane layout\n", "README.md": readme])
      try fixture(base + "/docs-site", ["index.md": "# docs\n"])
      try fixture(base + "/api", ["main.go": "package main\n\nfunc main() {}\n"])
      // A repo with history, a branch and uncommitted changes, so changes / diff / graph / branches have something to show.
      func git(_ args: String...) throws {
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/git"); p.currentDirectoryURL = URL(fileURLWithPath: base + "/clair")
        p.arguments = ["-c", "user.name=diwamoto", "-c", "user.email=dev@example.invalid", "-c", "commit.gpgsign=false"] + args
        try p.run(); p.waitUntilExit()
      }
      try git("init", "-q", "-b", "main"); try git("add", "."); try git("commit", "-qm", "Initial commit")
      try git("switch", "-qc", "pane-split")
      try fixture(base + "/clair", ["apps/mac/PaneSplit.swift": swift + "\nextension ProjectWorkspaceView {\n  func focusPane() {}\n}\n"])
      try git("commit", "-qam", "Add focusPane keyboard nav"); try git("switch", "-q", "main")
      try git("merge", "-q", "--no-ff", "-m", "Merge pane-split into main", "pane-split")
      try fixture(base + "/clair", ["apps/mac/ProjectWorkspace.swift": swift.replacingOccurrences(of: "0.6", with: "0.62") + "\n// Focus moves by geometry.\n",
                                    "apps/mac/SessionRail.swift": swift])
      try git("add", "apps/mac/ProjectWorkspace.swift")

      let store = ClairWorkbenchStore(persistAt: nil)
      let settle = { RunLoop.current.run(until: Date().addingTimeInterval(1.5)) }
      store.run("settings.choose", ["key": .string("language"), "value": .string("日本語")], confirmed: true)
      let cwdProjects = store.state.projects.map(\.name)
      func shot(_ name: String, _ mode: String = "folder", height: CGFloat = 900, _ prep: () -> Void = {}) throws {
        prep()
        let host = NSHostingView(rootView: ClairAppShell(store: store, sidebarMode: mode).frame(width: 1440, height: height))
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1440, height: height), styleMask: [.titled], backing: .buffered, defer: false)
        win.contentView = host
        win.orderBack(nil)
        RunLoop.current.run(until: Date().addingTimeInterval(2))
        host.layoutSubtreeIfNeeded()
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: "\(out)/\(name).png"))
        store.run("palette.close")
      }
      for n in ["api", "docs-site", "clair"] { store.run("project.open", ["path": .string(base + "/" + n)]); settle() }
      // The store opens the process's cwd as a Project; the boards show only the fixture's.
      for n in cwdProjects { store.run("project.close", ["name": .string(n)], confirmed: true) }
      store.run("project.switch", ["name": .string("clair")]); settle()
      try shot("CurrentHome")
      store.run("tab.open", ["path": .string("apps/mac/ProjectWorkspace.swift")]); settle()
      try shot("CurrentEditor")
      try shot("CurrentFind") { store.run("palette.find") }
      store.buffers.find = nil
      try shot("CurrentPalette") { store.run("palette.commands") }
      try shot("CurrentQuickopen") { store.run("palette.files") }
      try shot("CurrentSearch") { store.run("palette.search") }
      try shot("CurrentSymbols") { store.run("palette.symbols") }
      try shot("CurrentBranches") { store.run("git.branches") }
      try shot("CurrentChanges", "shield")
      try shot("CurrentMate", "mate")
      try shot("CurrentDebug", "ladybug")
      try shot("CurrentFinder", ClairAppShell.browserMode) { store.run("finder.open", ["path": .string(base + "/clair")]) }
      try shot("CurrentHTMLTools", HTMLToolsSidebar.mode)
      try shot("CurrentDiff", "shield") {
        store.run("diff.open", ["path": .string("apps/mac/ProjectWorkspace.swift"), "staged": .bool(true), "untracked": .bool(false)])
      }
      try shot("CurrentMarkdown") { store.run("tab.open", ["path": .string("README.md")]) }
      try shot("CurrentSplit") { store.run("terminal.show") }
      try shot("CurrentGraph") { store.run("git.graph") }
      try shot("CurrentSettingsList") { store.run("settings.open") }
      // 使用状況 (index 2) is the modal in the middle, not an inspector section.
      for (i, section) in WorkbenchState.sections.enumerated() {
        try shot("CurrentSettings\(i)", height: 1500) { store.run("settings.open", ["section": .string(section)]) }
      }
    }

    /// ADR-0046's one sidebar, open, folded and with settings in it: /tmp/cmp/sidebar-<name>.png (canvas RepoTop…).
    /// Run it with `CFFIXED_USER_HOME=$(mktemp -d)` as `testCanvasCurrentBoards`; it seeds the requests there.
    func testSidebarSnapshots() throws {
      try XCTSkipUnless(ProcessInfo.processInfo.environment["CLAIR_SNAPSHOT"] != nil, "opt-in: set CLAIR_SNAPSHOT=1")
      let home = URL.homeDirectory.path
      try XCTSkipUnless(home.hasPrefix("/tmp/") || home.hasPrefix("/private/tmp/") || home.hasPrefix("/private/var/folders/"),
                        "run with CFFIXED_USER_HOME=$(mktemp -d)")
      try FileManager.default.createDirectory(atPath: "/tmp/cmp", withIntermediateDirectories: true)
      setenv("CLAIR_CHANNEL", "dev", 1)
      let iso = ISO8601DateFormatter()
      for (i, (project, title, extra)) in [
        ("clair", "ステータスバーの CPU 表示", ""), ("life", "週次の振り返り", "result: ok\nnote: 日報 7 日分をまとめた\n"),
        ("clair", "RC の署名証明書", "result: failed\nnote: 証明書が期限切れで RC を出せません\n"),
        ("life", "見積もりの返信文", "result: ok\nnote: 下書きを送付\nlater: \(iso.string(from: .now))\n"),
      ].enumerated() {
        try fixture(home + "/.clair/todo", ["card\(i).md": "---\ntitle: \(title)\npriority: 2\nproject: \(project)\nmate: true\n\(extra)doneAt: \(iso.string(from: .now.addingTimeInterval(-3600 * Double(i + 1))))\n---\n"])
      }
      let base = "/tmp/fx/" + UUID().uuidString
      try fixture(base + "/clair", ["Sources/StatusBar.swift": "import SwiftUI\n\nstruct StatusBar: View {\n  var body: some View { Text(1) }\n}\n", "README.md": "# clair\n"])
      let store = ClairWorkbenchStore(persistAt: nil)
      store.run("settings.choose", ["key": .string("language"), "value": .string("日本語")], confirmed: true)
      try fixture(base + "/life", ["kakeibo.md": "# 家計簿\n\n- 9 月\n", "todo.md": "x\n"])
      for name in ["clair", "life"] {
        for args in [["init", "-q", "-b", "main"], ["add", "."], ["-c", "user.name=t", "-c", "user.email=t@t", "-c", "commit.gpgsign=false", "commit", "-qm", "Add files"]] {
          try Process.run(URL(fileURLWithPath: "/usr/bin/git"), arguments: ["-C", base + "/" + name] + args).waitUntilExit()
        }
        store.run("project.open", ["path": .string(base + "/" + name)])
        RunLoop.current.run(until: Date().addingTimeInterval(1.5))
      }
      // The right shows both repositories at once: another one's tabs name it.
      store.run("tab.open", ["path": .string("kakeibo.md")]); store.run("git.graph")
      store.run("project.switch", ["name": .string("clair")])
      RunLoop.current.run(until: Date().addingTimeInterval(1))
      store.run("tab.open", ["path": .string("README.md")]); store.run("tab.open", ["path": .string("Sources/StatusBar.swift")])
      for (mode, shots) in [("mate", [("mate", []), ("mate-folded", ["sidebar.toggle"]), ("settings", ["settings.open"]), ("settings-editor", ["settings.open"])]),
                            ("folder", [("files", ["settings.close"]), ("files-folded", ["sidebar.toggle"]), ("repositories", ["sidebar.toggle", "palette.projects"]), ("branches", ["git.branches"]), ("other", ["palette.close", "tab.previous", "tab.previous", "tab.previous"])])] as [(String, [(String, [String])])] {
        let host = NSHostingView(rootView: ClairAppShell(store: store, sidebarMode: mode).frame(width: 1440, height: 900))
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1440, height: 900), styleMask: [.titled], backing: .buffered, defer: false)
        win.contentView = host
        win.orderBack(nil)
        RunLoop.current.run(until: Date().addingTimeInterval(3))
        for (name, commands) in shots {
          for c in commands { if case .failure(let e) = store.run(c, name == "settings-editor" ? ["section": .string("エディタ")] : [:]) { XCTFail("\(c): \(e.message)") } }
          RunLoop.current.run(until: Date().addingTimeInterval(1.5))
          let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
          host.cacheDisplay(in: host.bounds, to: rep)
          try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: "/tmp/cmp/sidebar-\(name).png"))
        }
        win.orderOut(nil)
      }
    }

    /// A Mate's conversation of several rounds whose card folder has piled up files: /tmp/cmp/mate-<state>.png.
    /// Run it with `CFFIXED_USER_HOME=$(mktemp -d)` as `testCanvasCurrentBoards`; it seeds the card and its transcript there.
    func testMateThreadSnapshot() throws {
      try XCTSkipUnless(ProcessInfo.processInfo.environment["CLAIR_SNAPSHOT"] != nil, "opt-in: set CLAIR_SNAPSHOT=1")
      let home = URL.homeDirectory.path
      try XCTSkipUnless(home.hasPrefix("/tmp/") || home.hasPrefix("/private/tmp/") || home.hasPrefix("/private/var/folders/"),
                        "run with CFFIXED_USER_HOME=$(mktemp -d)")
      try FileManager.default.createDirectory(atPath: "/tmp/cmp", withIntermediateDirectories: true)
      ClairLanguage.current = .japanese
      defer { ClairLanguage.current = .english }
      let start = Date.now.addingTimeInterval(-3 * 3600), iso = ISO8601DateFormatter()
      func at(_ minute: Double) -> Date { start.addingTimeInterval(minute * 60) }
      func line(_ role: String, _ minute: Double, _ content: Any) throws -> String {
        let row: [String: Any] = ["type": role, "sessionId": "snap", "uuid": UUID().uuidString, "timestamp": iso.string(from: at(minute)),
                                  "message": ["role": role, "id": UUID().uuidString, "content": content,
                                              "usage": ["input_tokens": 3, "cache_read_input_tokens": 312_000]] as [String: Any]]
        return String(decoding: try JSONSerialization.data(withJSONObject: row), as: UTF8.self)
      }
      func tool(_ name: String, _ input: [String: String]) -> [[String: Any]] { [["type": "tool_use", "id": UUID().uuidString, "name": name, "input": input]] }
      func say(_ t: String) -> [[String: Any]] { [["type": "text", "text": t]] }
      let body = "Slack のチャンネル構成を整理したい。今の構成を図にして、減らす案を出して"
      let log = try [
        line("user", 0, body),
        line("assistant", 1, tool("Bash", ["command": "./list-channels.sh"])), line("assistant", 3, tool("Write", ["file_path": "/c/research.md"])),
        line("assistant", 12, say("今の構成を図にしました。**42 チャンネル**のうち 17 は 90 日間投稿がありません。\n\n- 通知だけの 9 個は 2 個にまとめられます\n- `proj-*` は 6 個が終了済みです")),
        line("user", 20, "通知は消さずに残したい。その前提で計画の図も"),
        line("assistant", 21, tool("Read", ["file_path": "/c/research.md"])), line("assistant", 30, tool("Write", ["file_path": "/c/whole-plan.drawio"])),
        line("assistant", 41, say("通知を残す前提で描き直しました。42 → 28 チャンネルになります。")),
        line("user", 60, "矢印が重なって読めない"), line("assistant", 62, tool("Edit", ["file_path": "/c/whole-plan5.drawio"])),
        line("assistant", 75, say("結果: 矢印が重ならないように段を分けました\n確認: 書き出した PNG を拡大して目視\n成果物: whole-plan7.png\n未了: なし")),
        line("user", 80, "いいね。移行の手順も書いて"),
        line("assistant", 82, tool("Write", ["file_path": "/c/plan.md"])),
      ]
      try fixture(home, [".claude/projects/snap/snap.jsonl": log.joined(separator: "\n") + "\n"])
      let card = home + "/.clair/todo/slack-channels"
      let files: [(String, Double)] = [
        ("research.md", 5), ("calls.png", 8), ("controller.png", 9), ("list-channels.sh", 2), ("overview.png", 11),
        ("diagram-brief.md", 25), ("diagram.png", 28), ("owner-plan.png", 30), ("owner-plan.drawio", 30), ("slack-channels.yml", 33),
        ("whole-now.png", 34), ("whole-now.drawio", 34), ("whole-plan.drawio", 38), ("whole-plan.png", 38), ("whole-plan2.drawio", 40), ("whole-plan2.png", 40),
        ("whole-plan3.png", 63), ("whole-plan3.drawio", 63), ("whole-plan4.drawio", 65), ("whole-plan4.png", 65), ("whole-plan5.drawio", 68), ("whole-plan5.png", 68),
        ("whole-plan6.png", 70), ("whole-plan6.drawio", 70), ("whole-plan7.drawio", 74), ("whole-plan7.png", 74), ("plan.md", 88),
      ]
      for (name, minute) in files {
        try fixture(card, [name: "x"])
        if name.hasSuffix(".png") {
          let png = NSImage(size: NSSize(width: 720, height: 330), flipped: true) { r in
            NSColor.white.setFill(); r.fill()
            for (x, color) in [(40, NSColor.systemBlue), (290, .systemGreen), (540, .systemOrange)] {
              color.withAlphaComponent(0.35).setFill()
              for y in stride(from: 30, to: 300, by: 75) { NSBezierPath(roundedRect: NSRect(x: x, y: y, width: 140, height: 44), xRadius: 10, yRadius: 10).fill() }
            }
            return true
          }
          try XCTUnwrap(NSBitmapImageRep(data: XCTUnwrap(png.tiffRepresentation))?.representation(using: .png, properties: [:]))
            .write(to: URL(fileURLWithPath: card + "/" + name))
        }
        try FileManager.default.setAttributes([.modificationDate: at(minute), .creationDate: at(minute)], ofItemAtPath: card + "/" + name)
      }
      var todo = ClairTodo(path: card + ".md", title: "Slack のチャンネル構成を整理")
      todo.mate = true; todo.project = "homelab"; todo.session = "snap"; todo.agent = "homelab#1"; todo.branch = "slack-channels"
      let artifacts = TodoBoardCard.artifacts(folder: card, output: nil)
      var done = todo
      done.result = "ok"; done.note = "移行の手順を 3 段階で書きました"; done.checked = "手順を今の構成と突き合わせ"; done.output = "plan.md"
      for (name, t, state) in [("running", todo, TodoBoardCard.State.running), ("done", done, .done)] {
        try t.render(onto: body).write(toFile: t.path, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.creationDate: at(0)], ofItemAtPath: t.path)
        let c = TodoBoardCard(todo: t, project: "homelab", pane: nil, state: state, doneAt: state == .done ? at(90) : nil, body: body, artifacts: artifacts)
        let view = MateScreen(
          cards: [c], archived: [], agent: { _ in nil }, projects: ["homelab"], colors: [:], roots: [:],
          run: { _, _ in .failure(CommandError(.denied, "snapshot")) }, confirm: { _ in }, reload: {}, interrupt: { _ in false },
          sent: [:], send: { _, _, _ in }, openAgent: { _ in }, openFile: { _ in }, openPreview: { _ in }, previewing: nil, selected: .constant(t.path)
        ).frame(width: 1240, height: 1500).background(Color.black).environment(\.colorScheme, .dark)
        let host = NSHostingView(rootView: view)
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1240, height: 1500), styleMask: [.titled], backing: .buffered, defer: false)
        win.appearance = NSAppearance(named: .darkAqua); win.contentView = host; win.orderBack(nil)
        RunLoop.current.run(until: Date().addingTimeInterval(3))
        host.layoutSubtreeIfNeeded()
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: "/tmp/cmp/mate-\(name).png"))
      }
      // ADR-0045: the same conversation in its column beside an editor, in the shell: /tmp/cmp/mate-pane.png.
      let root = "/tmp/fx/" + UUID().uuidString + "/clair"
      try fixture(root, ["Sources/StatusBar.swift": "import SwiftUI\n\nstruct StatusBar: View {\n  var body: some View { Text(1) }\n}\n"])
      let store = ClairWorkbenchStore(persistAt: nil)
      store.run("project.open", ["path": .string(root)])
      try store.run("file.open", ["path": .string(root + "/Sources/StatusBar.swift")]).get()
      try store.run("mate.open", ["path": .string(card + ".md")]).get()
      let layout = store.state.layout
      for (name, width, prep) in [
        ("pane", 1440, {}), ("pane-narrow", 1000, {}),
        ("pane-alone", 1440, { store.run("pane.focus", ["id": .int(store.state.tree.focused)]); store.run("pane.close") }),
        ("pane-file", 1440, { store.state.layout = layout; store.run("mate.preview", ["path": .string(card + "/whole-plan7.png")]) }),
      ] as [(String, CGFloat, () -> Void)] {
        prep()
        let host = NSHostingView(rootView: ClairAppShell(store: store, sidebarMode: "folder").frame(width: width, height: 900))
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: 900), styleMask: [.titled], backing: .buffered, defer: false)
        win.contentView = host; win.orderBack(nil)
        RunLoop.current.run(until: Date().addingTimeInterval(5))
        host.layoutSubtreeIfNeeded()
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: "/tmp/cmp/mate-\(name).png"))
      }
      if #available(macOS 15.0, *) { try sidebarShots(store, home: home, root: root) }
    }

    /// A Mate's question above the reply box (canvas MateQuestion): open, folded by a click on its head, in a short, narrow
    /// column, and a written one asked about: /tmp/cmp/mate-question*.png. Run it as `testMateThreadSnapshot`.
    @available(macOS 15.0, *)
    func testMateQuestionSnapshot() throws {
      try XCTSkipUnless(ProcessInfo.processInfo.environment["CLAIR_SNAPSHOT"] != nil, "opt-in: set CLAIR_SNAPSHOT=1")
      let home = URL.homeDirectory.path
      try XCTSkipUnless(home.hasPrefix("/tmp/") || home.hasPrefix("/private/tmp/") || home.hasPrefix("/private/var/folders/"),
                        "run with CFFIXED_USER_HOME=$(mktemp -d)")
      try FileManager.default.createDirectory(atPath: "/tmp/cmp", withIntermediateDirectories: true)
      ClairLanguage.current = .japanese
      defer { ClairLanguage.current = .english }
      let iso = ISO8601DateFormatter(), start = Date.now.addingTimeInterval(-3600), card = home + "/.clair/todo/columns"
      let say = { (t: String) -> Any in [["type": "text", "text": t]] }
      let ask: Any = [["type": "tool_use", "id": "t1", "name": "Bash", "input": ["command": "clair ask post card=\(card).md questions='{}'"]]]
      let rows: [(String, Any)] = [
        ("user", "列の検索を広げたい"), ("assistant", say("今の列の幅の決め方を調べました。広げ方は 2 通りあります。\n\n- 重ねて広げる\n- 隣を押しのける")),
        ("user", "動きの案も見たい"), ("assistant", ask), ("assistant", say("判断シートで 2 問聞きました。回答を待ちます。")),
        ("user", "[判断シートの回答] 1. アニメーションを付けますか？ → 付ける (記録: \(card)/decisions.md)"), ("assistant", say("残りの 1 問を待ちます。")),
      ]
      let log = try rows.enumerated().map { i, r in
        String(decoding: try JSONSerialization.data(withJSONObject: [
          "type": r.0, "sessionId": "q", "uuid": "q\(i)", "timestamp": iso.string(from: start + Double(i) * 60), "message": ["role": r.0, "id": "m\(i)", "content": r.1] as [String: Any],
        ] as [String: Any]), as: UTF8.self)
      }
      try fixture(home, [
        ".claude/projects/q/q.jsonl": log.joined(separator: "\n") + "\n",
        ".clair/todo/columns/ask.json": #"""
        {"title":"列の検索","background":"列の検索欄は今 120pt 固定で、長い語が切れます。","questions":[
        {"id":"m","kind":"single","status":"answered","prompt":"アニメーションを付けますか？","options":[{"id":"y","label":"付ける"}]},
        {"id":"a","kind":"single","prompt":"検索欄が広がるときに、隣の列を押しのけずに重ねて広げてよいですか？","context":"押しのけると、隣の列の見出しが毎回動くためです。","impact":"決めると、列の幅の計算は今のままで済みます。","recommended":"x","reason":"見出しが動かず、変更も小さい","options":[
        {"id":"x","label":"重ねて広げる","detail":"隣の列の上に影を付けて重ねる"},{"id":"y","label":"押しのけて広げる","detail":"隣の列が右にずれる"},{"id":"z","label":"広げない","detail":"省略記号のまま、ヘルプで全文を出す"}]}]}
        """#,
        ".clair/todo/words/ask.json": #"""
        {"background":"列の検索欄は今 120pt 固定で、長い語が切れます。","questions":[
        {"id":"t","kind":"text","status":"replied","prompt":"検索欄に何も入っていないときの文言は何にしますか？","context":"今は「検索」だけで、何を探せるか分からないためです。","thread":[
        {"owner":true,"text":"ほかの欄はどう書いている？"},{"owner":false,"text":"サイドバーは「依頼・過去を検索」、設定は「設定を検索」です。どちらも探す対象を先に書いています。"}]}]}
        """#,
      ])
      var todo = ClairTodo(path: card + ".md", title: "列の検索の広がり方")
      todo.mate = true; todo.project = "clair"; todo.session = "q"; todo.agent = "clair#1"
      let body = "列の検索を広げたい"
      try todo.render(onto: body).write(toFile: todo.path, atomically: true, encoding: .utf8)
      let c = TodoBoardCard(todo: todo, project: "clair", pane: nil, state: .blocked, doneAt: nil, body: body, artifacts: [], asking: 1)
      // Side by side in one run loop, so the shots share one wait.
      var words = ClairTodo(path: home + "/.clair/todo/words.md", title: "検索欄の文言"); words.mate = true; words.project = "clair"; words.session = "q"
      let text = TodoBoardCard(todo: words, project: "clair", pane: nil, state: .blocked, doneAt: nil, body: body, artifacts: [], asking: 1)
      let shots = [("", c, 530.0, 860.0), ("-folded", c, 530, 860), ("-short", c, 300, 520), ("-text", text, 530, 640)].map { (name, c, w, h) in
        let view = MateScreen(
          cards: [c], archived: [], agent: { _ in nil }, projects: ["clair"], colors: [:], roots: [:],
          run: { _, _ in .failure(CommandError(.denied, "snapshot")) }, confirm: { _ in }, reload: {}, interrupt: { _ in false },
          sent: [:], send: { _, _, _ in }, openAgent: { _ in }, openFile: { _ in }, openPreview: { _ in }, previewing: nil, selected: .constant(c.todo.path)
        ).allowsWindowActivationEvents(true).frame(width: w, height: h).background(Color.black).environment(\.colorScheme, .dark)
        let host = NSHostingView(rootView: view)
        let win = MateMotionTests.KeyWindow(contentRect: NSRect(x: 0, y: 0, width: w, height: h), styleMask: [.titled], backing: .buffered, defer: false)
        win.isReleasedWhenClosed = false
        win.appearance = NSAppearance(named: .darkAqua); win.contentView = host; win.orderBack(nil)
        return (name: name, host: host, win: win)
      }
      defer { shots.forEach { $0.win.close() } }
      func spin(_ s: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }
      func shot(_ host: NSView, _ name: String) throws {
        host.layoutSubtreeIfNeeded()
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: "/tmp/cmp/mate-question\(name).png"))
      }
      spin(3)
      try shot(shots[0].host, ""); try shot(shots[2].host, "-short"); try shot(shots[3].host, "-text")
      for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        shots[1].win.sendEvent(try XCTUnwrap(NSEvent.mouseEvent(
          with: type, location: NSPoint(x: 200, y: 860 - 260), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
          windowNumber: shots[1].win.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)))
        spin(0.1)
      }
      spin(0.6)
      try shot(shots[1].host, "-folded")
    }

    /// ADR-0045 stage 2 (canvas OneMate / OnePast): the one list in the sidebar, then with 過去 pulled up and a past chat
    /// open, then a search: /tmp/cmp/mate-side*.png.
    @available(macOS 15.0, *)
    private func sidebarShots(_ store: ClairWorkbenchStore, home: String, root: String) throws {
      let iso = ISO8601DateFormatter(), day = 86_400.0
      func chat(_ id: String, _ cwd: String, _ days: Double, _ ask: String, _ reply: String) throws {
        let at = Date.now - days * day
        let rows: [[String: Any]] = [("user", ask), ("assistant", reply)].enumerated().map { i, m in
          ["type": m.0, "sessionId": id, "uuid": "\(id)-\(i)", "cwd": cwd, "timestamp": iso.string(from: at + Double(i) * 60), "message": ["role": m.0, "id": "\(id)-\(i)", "content": m.1]]
        }
        let path = home + "/.claude/projects/past/\(id).jsonl"
        try fixture(home, [".claude/projects/past/\(id).jsonl": try rows.map { String(decoding: try JSONSerialization.data(withJSONObject: $0), as: UTF8.self) }.joined(separator: "\n") + "\n"])
        try FileManager.default.setAttributes([.modificationDate: at], ofItemAtPath: path)
      }
      try chat("c1", root, 1, "ペインの幅の計算を直す", "直しました")
      try chat("c2", "/w/work", 1.1, "Terraform の差分を読む", "3 件の変更です")
      try chat("c3", "/w/api", 8, "ページングのクエリを速くする", "**カーソル**に変えました")
      try chat("c4", root, 8.2, "README の英訳", "英訳しました")
      try chat("title", root, 1, Mate.summaryPrompt("x"), "題")
      func card(_ name: String, _ title: String, _ project: String, _ hours: Double, _ set: (inout ClairTodo) -> Void = { _ in }) throws {
        var t = ClairTodo(path: home + "/.clair/todo/\(name).md", title: title)
        t.mate = true; t.project = project; set(&t)
        try t.render(onto: title).write(toFile: t.path, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.modificationDate: Date.now - hours * 3600], ofItemAtPath: t.path)
      }
      let ago = { (h: Double) in iso.string(from: .now - h * 3600) }
      try card("columns", "列の検索の広がり方", "clair", 0.3)
      try fixture(home, [".clair/todo/columns/ask.json": #"{"questions":[{"id":"a","kind":"single","prompt":"広がるときに、隣の列を押しのけますか？","recommended":"x","options":[{"id":"x","label":"重ねて広げる"},{"id":"y","label":"押しのける"}]}]}"#])
      try card("cert", "RC の署名証明書", "clair", 1) { $0.result = "failed"; $0.note = "証明書が期限切れで RC を出せません"; $0.doneAt = ago(1) }
      try card("nippou", "今日の日報", "life", 2) { $0.result = "ok"; $0.note = "作業 6 件"; $0.doneAt = ago(2) }
      try card("quote", "見積もりの返信文", "work", 200) { $0.result = "ok"; $0.note = "下書きを送付、先方の返事待ち"; $0.doneAt = ago(200); $0.later = (Date.now - 5 * 3600).formatted(ClairTodo.laterFormat) }
      try card("apikey", "API キーの申請", "clair", 73) { $0.result = "failed"; $0.doneAt = ago(73); $0.later = (Date.now - 72 * 3600).formatted(ClairTodo.laterFormat) }
      try card("icon", "完了アイコンの色", "clair", 25) { $0.result = "ok"; $0.archived = true; $0.doneAt = ago(25) }
      try card("sheet", "評価シートの下書き", "work", 200) { $0.result = "ok"; $0.archived = true; $0.doneAt = ago(200) }
      // An agent started by hand in another Project; its pane is never mounted, so nothing is launched.
      let api = "/tmp/fx/" + UUID().uuidString + "/api"
      try fixture(api, ["main.go": "package main\n"])
      let here = store.state.project
      store.run("project.open", ["path": .string(api)]); store.run("project.switch", ["name": .string(here)])
      let codex = store.state.tree.addBackground()
      store.state.homes[codex] = WorkbenchState.terminalKey(api, codex)
      store.state.launches[codex] = AgentLaunch(profile: "codex", cwd: api)
      store.state.paneTitles[NotificationLog.paneKey("api", codex)] = "リリースノートの下書き"

      // The panel Clair opens on.
      let host = NSHostingView(rootView: ClairAppShell(store: store).allowsWindowActivationEvents(true).frame(width: 1440, height: 900))
      let win = MateMotionTests.KeyWindow(contentRect: NSRect(x: 0, y: 0, width: 1440, height: 900), styleMask: [.titled], backing: .buffered, defer: false)
      win.contentView = host; win.orderBack(nil)
      func shot(_ name: String) throws {
        RunLoop.current.run(until: Date().addingTimeInterval(4))
        host.layoutSubtreeIfNeeded()
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: "/tmp/cmp/\(name).png"))
      }
      /// `y` from the window's top.
      func click(_ x: CGFloat, _ y: CGFloat) {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
          if let e = NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: 900 - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                        windowNumber: win.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { win.sendEvent(e) }
          RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
      }
      try shot("mate-side")
      // 今日の日報 held over 「後で見る」 (canvas OneDrag), then let go where it was: nothing moves.
      func drag(_ type: NSEvent.EventType, _ y: CGFloat) {
        if let e = NSEvent.mouseEvent(with: type, location: NSPoint(x: 400, y: 900 - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                      windowNumber: win.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { win.sendEvent(e) }
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
      }
      drag(.leftMouseDown, 427); drag(.leftMouseDragged, 480); drag(.leftMouseDragged, 530)
      try shot("mate-side-drag")
      drag(.leftMouseDragged, 427); drag(.leftMouseUp, 427)
      // A request's row turns the conversation to it; the panes, the file in front and the Project stay.
      let panes = store.state.tree.leaves.map(\.id)
      click(420, 427)
      XCTAssertEqual((store.state.mate as NSString?)?.lastPathComponent, "nippou.md")
      XCTAssertEqual(store.state.tree.leaves.map(\.id), panes); XCTAssertEqual(store.state.project, here)
      try shot("mate-side-row")
      // The sidebar's folder icon turns only the sidebar, and its first icon brings the list back.
      click(264, 114)
      try shot("mate-side-folder")
      XCTAssertEqual(store.state.tree.leaves.map(\.id), panes)
      click(264, 78)
      click(330, 846)
      try shot("mate-side-past")
      store.run("history.open", ["id": .string("Claude Code:c3")])
      try shot("mate-side-chat")
      XCTAssertEqual(store.state.project, here, "a past chat of another Project opens here")
      click(420, 34)
      (win.firstResponder as? NSTextView)?.insertText("英訳", replacementRange: NSRange(location: NSNotFound, length: 0))
      try shot("mate-side-search")
    }

    /// ADR-0036: the chat pane alone, wide (it fills the pane), narrow, mid-turn (canvas `ChatWorking` / `ChatComposer`): /tmp/cmp/chat-*.png.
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
      for (name, width, session, place) in [("chat-wide", 900.0, s, nil), ("chat-xwide", 1400.0, s, nil), ("chat-narrow", 420.0, s, nil), ("chat-new", 900.0, fresh, placing)] {
        let view = ClaudeChatView(tabID: "snap", session: session, fontSize: 16, place: "clair · fix/ime-return", placing: place, onStart: {}, onOpenInTerminal: {})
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
