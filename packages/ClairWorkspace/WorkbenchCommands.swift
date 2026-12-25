import ClairShared
import Foundation

// V01: ADR-0007 typed Command Registry. Every Mac workbench operation is a
// command here; palette, menu and shortcuts are projections of `commands`,
// and a test/CLI caller runs the exact same `execute`. State owner is the GUI
// process (ADR-0007 "State owner" addendum); this file is UI-free so the same
// registry can later be served over IPC (V02) and MCP (V03).
// Invariants/test matrix: docs/plans/clair-v01-command-registry.md.

public struct WorkbenchFile: Sendable, Codable, Equatable {
  public let path: String
  public let status: String?
  public init(path: String, status: String?) { self.path = path; self.status = status }
}

/// Transient editor context exposed to agents. Text is present only for an explicit selection.
public struct EditorContext: Sendable, Codable, Equatable {
  public let path: String
  public let startLine: Int
  public let startColumn: Int
  public let endLine: Int
  public let endColumn: Int
  public let selectedText: String?

  public init(path: String, startLine: Int, startColumn: Int, endLine: Int, endColumn: Int, selectedText: String?) {
    self.path = path; self.startLine = startLine; self.startColumn = startColumn
    self.endLine = endLine; self.endColumn = endColumn; self.selectedText = selectedText
  }
}

public struct WorkbenchState: Sendable, Codable, Equatable {
  public enum Palette: String, Sendable, Codable { case commands, files, search, symbols, references, branches, compare, recent, languages, projects }

  public static let sections = ["一般", "AIプロバイダー", "使用状況", "エディタ", "ターミナル", "通知", "モバイル", "アップデート", "スケジュール"]
  /// The section drawn as a modal in the middle of the window, not in the inspector.
  public static let usageSection = "使用状況"
  public static let toggleKeys = ["restoreLayout", "confirmClose", "hideQuota", "preventSleepOnBattery", "formatOnSave", "showWhitespace", "softWrap", "terminalApprovals", "lineNumbers", "minimap", "terminalCursorBlink", "notifyEnabled", "notifyOnBell", "notifyOnExit", "notifyWhenActive", "notifySound", "autoEqualize", "focusExpand"]
    + AgentProfile.all.map { agentKey($0.id) } + autoApproveCommands.keys.sorted().map(autoApproveKey)
  /// ADR-0027: commands the owner may let an agent in a Clair terminal run without the approval card. Off by default.
  public static let autoApproveCommands = [
    "agent.launch": "エージェントの起動", "agent.send": "エージェントへの入力", "pane.close": "ペインを閉じる",
    "pane.move": "ペインの移動", "pane.swap": "ペインの入れ替え", "tab.close": "タブを閉じる", "diff.close": "差分タブを閉じる",
    "notice.markRead": "通知の既読", "todo.update": "TODO の更新",
    "file.preview": "HTML のプレビュー", "tool.add": "HTML ツールの追加", "tool.open": "HTML ツールを開く",
  ]
  /// ADR-0027 addendum: on until the owner turns them off.
  static let autoApproveDefaults = ["todo.update"]
  public static func autoApproveKey(_ id: String) -> String { "autoApprove.\(id)" }
  /// True when `id` may skip the card: the owner turned it on, the caller is a Clair terminal, and the runtime risk
  /// is no higher than the command's fixed risk (a dirty `tab.close` is destructive and still asks).
  public func autoApproves(_ id: String, risk: CommandRisk, caller: String?, registry: CommandRegistry = .workbench) -> Bool {
    guard caller != nil, toggles[Self.autoApproveKey(id)] == true, Self.autoApproveCommands[id] != nil,
      let fixed = registry.commands.first(where: { $0.id == id })?.risk
    else { return false }
    return risk <= fixed
  }

  /// Per-agent "使う" switch: off hides the agent from launch menus and the status bar's usage meter.
  public static func agentKey(_ id: String) -> String { "agent.\(id)" }
  /// Closed-set settings (the mock's segmented controls). The first option is the default.
  /// Palette titles of `toggleKeys` / `choiceOptions`, matching the settings rows, so every setting is reachable from ⌘K.
  public static let settingTitles = [
    "restoreLayout": "前回のレイアウトを復元", "confirmClose": "閉じる前に確認", "hideQuota": "ステータスバーの利用枠を隠す",
    "preventSleepOnBattery": "バッテリー駆動中もエージェント実行中はスリープさせない", "formatOnSave": "保存時に整形",
    "showWhitespace": "空白文字を表示", "softWrap": "行の折り返し", "terminalApprovals": "コマンド実行前に確認",
    "defaultAgent": "既定のAgent", "approvalPolicy": "承認ポリシー", "tabWidth": "タブ幅", "defaultShell": "デフォルトシェル",
    "scrollbackLines": "スクロールバック",
    "lineNumbers": "行番号を表示", "minimap": "ミニマップを表示", "terminalCursorBlink": "ターミナルのカーソルを点滅", "editorFontSize": "エディタの文字サイズ",
    "terminalFontSize": "ターミナルの文字サイズ", "terminalCursorStyle": "ターミナルのカーソルの形",
    "notifyEnabled": "通知を有効にする", "notifyOnBell": "入力待ち・通知要求で通知", "notifyOnExit": "終了で通知",
    "notifyWhenActive": "Clair が前面のときも通知", "notifySound": "通知のサウンド", "language": "言語",
    "autoEqualize": "ペインを均等に再配置", "focusExpand": "フォーカスしたペインを拡大", "focusExpandRatio": "拡大したペインの割合",
    "board.doneDays": "Done に出す日数", "previewFontSize": "Markdown プレビューの文字サイズ",
    "filesExclude": "除外するファイル",
  ].merging(AgentProfile.all.map { (agentKey($0.id), "\($0.title) を使う") }) { a, _ in a }
    .merging(autoApproveCommands.map { (autoApproveKey($0.key), "承認なしで許可: \($0.value)") }) { a, _ in a }
  // agent registry: `defaultAgent` reads its choices from the `AgentProfile` registry instead of
  // a literal list, so switching to a newly registered agent needs no change here.
  public static let choiceOptions: [String: [String]] = [
    "defaultAgent": AgentProfile.all.map(\.id),
    "approvalPolicy": ["毎回確認", "セッション中は許可", "自動承認"],
    "tabWidth": ["2", "4", "8"],
    "defaultShell": ["/bin/zsh", "/bin/bash"],
    // Any line count in `scrollbackRange`; these are the palette's presets. Renamed from `scrollback`, which never
    // reached Ghostty, so its stored "1000" does not now cut everyone's history.
    "scrollbackLines": ["10000", "1000", "5000", "100000"],
    "editorFontSize": ["11", "12", "13", "14", "16", "18"],
    "terminalFontSize": ["11", "12", "13", "14", "16", "18"],
    "terminalCursorStyle": ["ブロック", "バー", "下線"],
    "language": ClairLanguage.allCases.map(\.rawValue),  // English is the default
    "focusExpandRatio": ["50", "60", "70", "80", "90"],
    "board.doneDays": ["7", "14", "30", "3"],
    "previewFontSize": ["11", "12", "13", "14", "16", "18"],
    "filesExclude": [WorkbenchFiles.defaultExclude],  // any glob list (`isValidChoice`); the preset is the default
  ]
  /// Font family per surface (`editor`, `terminal`); "" is the system monospaced font.
  public static let fontKeys = ["editor", "terminal"]
  /// A family name the settings can store: short, no control characters (the terminal's goes into a Ghostty config line).
  public static func isValidFontFamily(_ name: String) -> Bool {
    name.count <= 100 && !name.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
  }

  // Sample tree only until a Project is opened (`project.open` replaces it with the real file system).
  public var files = [
    WorkbenchFile(path: "apple/ClairApp/ContentView.swift", status: "M"),
    WorkbenchFile(path: "apple/ClairApp/ProjectWorkspace.swift", status: "M"),
    WorkbenchFile(path: "apple/ClairApp/PaneSplit.swift", status: "A"),
    WorkbenchFile(path: "apple/ClairApp/SessionRail.swift", status: "A"),
    WorkbenchFile(path: "docs/architecture/pane-layout.md", status: nil),
  ]
  public var projects: [WorkbenchProject] = []
  public var project = ""
  /// The Project of the terminal whose call runs now, when it is not the one chosen on the left: commands without a
  /// target of their own work there, and the choice on the left stays. Set by the GUI around that one command.
  public var acting: String?
  /// The folders opened in the file tree of each Project not chosen on the left now; the chosen one's are `expanded`.
  public var explorers: [String: Set<String>] = [:]
  /// The file an older Clair wrote, as `restore` read it: `save` keeps it under this name before it writes over it.
  var migrated: OlderFile?
  struct OlderFile: Sendable, Codable, Equatable { let name: String, data: Data }
  /// Terminal or chat pane id → its key, `root#n` with the id it was opened as: the folder it works in, and the name its
  /// shell and card know it by. A pane opened a moment ago has none until `settlePanes`: it is in the folder on the left.
  public internal(set) var homes: [Int: String] = [:]
  /// Last scanned tree per Project; not persisted, only makes switching back instant.
  var filesCache: [String: [WorkbenchFile]] = [:]
  public var tree = PaneTree(single: .editor)
  /// `autoEqualize` setting: after a split or close, every pane on an axis gets the same share.
  /// The agents the user marked as used, in registry order.
  public var usedAgents: [AgentProfile] { AgentProfile.all.filter { toggles[WorkbenchState.agentKey($0.id)] != false } }

  mutating func autoEqualize() { if toggles["autoEqualize"] == true { tree.equalize() } }
  /// A new HTML preview pane: stacked onto the Project's open preview pane when it has one (2026-12-07 owner request),
  /// else split to the right of `target`. Returns its id; the caller binds `previews` and focus.
  mutating func addHTMLPreviewPane(beside target: Int) -> Int {
    let open = tree.leaves.first { $0.kind == .preview }?.id
    let id = tree.split(target, .horizontal, kind: .preview)
    if let open { tree.stackLeaf(id, onto: open) }
    if tree.stack(of: id) == nil { autoEqualize() }
    return id
  }
  /// Every editor showing `active` keeps it from now on: a new editor pane is about to become the current one.
  mutating func pinEditors() {
    guard let active else { return }
    for e in tree.leaves where e.kind == .editor && editorFiles[e.id] == nil { editorFiles[e.id] = active }
  }
  /// ADR-0045: `card`'s conversation takes the Mate column and the keyboard; the panes and the Project shown stay.
  mutating func openMate(_ card: String) {
    settingsOpen = false; palette = nil
    if tree.maximized != nil { tree.toggleMaximize() }
    // Not for the card already shown: a click in its conversation opens it again, and the panes must not move then.
    if mate != card {
      rememberMateView()
      if !panesClosed { for tab in mateViews[card] ?? [] { selectTab(tab) } }  // one closed since stays closed
      mateArrival = paneView
    }
    mate = card; mateKeyboard = true
  }
  /// The tab each frame shows, the focused one last: selecting them in this order brings the same view back. A diff comes
  /// after the other editors, whose selection would put it away.
  var paneView: [WorkbenchTab] {
    let shown = tree.shown, diff = diffPane
    return panesClosed ? [] : (shown.filter { $0 != diff } + shown.filter { $0 == diff } + [tree.focused]).compactMap(tab(in:))
  }
  /// Keeps what the panes show for the conversation about to go, unless they are as it found them: passing through a
  /// conversation ties nothing to it.
  mutating func rememberMateView() {
    let view = paneView
    if let mate, view != mateArrival { mateViews[mate] = view }
  }
  /// The next / previous pane takes the keyboard; the conversation stands before the first one.
  mutating func focusNeighbor(_ step: Int) {
    let shown = tree.shown
    if mateFocused {
      mateKeyboard = false
      if let pane = step > 0 ? shown.first : shown.last { tree.focus(pane) }
    } else if showsMate, tree.focused == (step > 0 ? shown.last : shown.first) {
      mateKeyboard = true
    } else if step > 0 { tree.focusNext() } else { tree.focusPrevious() }
  }
  /// Closes file tab `p` with every editor pane showing it (its pane, like a terminal's); the last editor stays and
  /// shows the next tab, or the home screen.
  mutating func closeFileTab(_ p: String) {
    let idx = tabs.firstIndex(of: p)!
    tabs.remove(at: idx); dirty.remove(p); recordClosed(.file(p))
    let editors = tree.leaves.filter { $0.kind == .editor }.map(\.id)
    let showing = editors.filter { (editorFiles[$0] ?? active) == p }
    for pane in showing.count == editors.count ? Array(showing.dropFirst()) : showing { tree.close(pane) }
    autoEqualize()
    if active == p { active = tabs.isEmpty ? nil : tabs[max(idx - 1, 0)] }
    if active == nil { dropEmptyEditors() }  // no home screen beside other panes
    untitled.remove(p)  // a closed ⌘N buffer is discarded
  }
  /// The file tab an editor pane closes with: its file, unless another editor shows it too (a ⌘D copy just closes).
  func fileClosing(withPane id: Int) -> String? {
    guard tree.leaves.contains(where: { $0.id == id && $0.kind == .editor }), let file = editorFiles[id] ?? active, tabs.contains(file),
      !tree.leaves.contains(where: { $0.id != id && $0.kind == .editor && (editorFiles[$0.id] ?? active) == file })
    else { return nil }
    return file
  }
  /// ⌘D / ⌘⇧D: a split editor starts on the same file and becomes current; the original keeps that file.
  /// ⌃⌘D (`stacked`): the new pane joins the focused pane's frame as a tab instead.
  mutating func splitFocused(_ axis: PaneTree.Axis, stacked: Bool = false) {
    // From the conversation: a shell right of it.
    if mateFocused { tree.openAtLeft(.terminal); return autoEqualize() }
    let folder = tree.leaves.first { $0.id == tree.focused }?.kind == .terminal ? home(ofPane: tree.focused)?.path
      : (editorFiles[tree.focused] ?? active).flatMap { f in owner(of: f)?.path }
    if tree.leaves.first(where: { $0.id == tree.focused })?.kind == .editor { pinEditors() }
    let from = tree.focused
    tree.splitFocused(axis, kind: active == nil ? .terminal : nil)
    // A shell beside a pane starts in that pane's folder.
    if let folder { homes[tree.focused] = Self.terminalKey(folder, tree.focused) }
    if stacked { tree.stackLeaf(tree.focused, onto: from) }
    autoEqualize()
  }
  /// ⌘F belongs to the focused pane: a terminal, an HTML / Markdown / CSV preview, or an editor showing a file (not a
  /// chat, browser or proposal tab, or the home screen).
  public var findTargetsFocusedPane: Bool {
    guard !panesClosed, !mateFocused else { return false }
    switch tree.leaves.first(where: { $0.id == tree.focused })?.kind {
    case .terminal: return true
    case .preview:
      guard let path = previews[tree.focused] ?? active else { return false }
      if artifacts.contains(tree.focused) { return false }  // drawn without a find bar
      return HTMLTools.isHTML(path) || MarkdownPreview.isMarkdown(path) || TableFile.separator(path) != nil
    case .editor: return active.map { !FileBrowser.isVirtualTab($0) } ?? false
    default: return false
    }
  }
  /// Every pane was closed (⌘W on the last one): the shell shows the empty panel instead of `tree`. Transient.
  public var panesClosed = false
  public var tabs: [String] = ["apple/ClairApp/ContentView.swift"]
  public var active: String? = "apple/ClairApp/ContentView.swift" {
    didSet {  // every path that makes a file active counts as opening it
      guard let active else { return dropEmptyEditors() }
      guard active != oldValue else { return }
      recent = [active] + recent.filter { $0 != active }.prefix(49)
    }
  }
  /// The home screen (an empty editor) shows only when nothing else is on screen: with no file
  /// open, empty editors beside any other pane go away, and opening a file brings one back.
  public mutating func dropEmptyEditors() {
    guard active == nil, activeDiff == nil else { return }  // an editor showing a diff is not empty
    tree.closeExtraEditors()
    autoEqualize()
    guard tree.leaves.contains(where: { $0.kind != .editor }), let editor = tree.leaves.first(where: { $0.kind == .editor }) else { return }
    tree.close(editor.id)
    autoEqualize()
  }
  /// ⌘N: an empty `Untitled-N` tab beside the active file (else at the Project root).
  mutating func openUntitled() {
    let folder = active.flatMap { a in untitled.contains(a) || files.contains { $0.path == treePath(a) } ? a : nil }
      .map { ($0 as NSString).deletingLastPathComponent } ?? root ?? ""
    let path = (1...).lazy.map { (folder as NSString).appendingPathComponent("Untitled-\($0)") }
      .first { p in !untitled.contains(p) && !files.contains { $0.path == treePath(p) } }!
    untitled.insert(path)
    openTab(path)
  }
  /// Drops pins of closed panes and closed tabs, and makes a focused pinned editor the current one: every other
  /// editor that showed `active` keeps that file, and the focused one's file becomes `active`.
  public mutating func syncEditorFiles() {
    // An editor whose file tab went away (closed, deleted, renamed) goes with it rather than showing another tab twice.
    for (id, file) in editorFiles where !tabs.contains(file) && tree.leaves.filter({ $0.kind == .editor }).count > 1 { tree.close(id) }
    let editors = tree.leaves.filter { $0.kind == .editor }.map(\.id)
    editorFiles = editorFiles.filter { editors.contains($0.key) && tabs.contains($0.value) }
    // The focused pinned editor, or the leftmost one when every editor is pinned (the current one was closed).
    let current = editorFiles[tree.focused] != nil ? tree.focused : editors.allSatisfy { editorFiles[$0] != nil } ? editors.first : nil
    guard let current, let file = editorFiles.removeValue(forKey: current) else { return }
    if let active { for e in editors where e != current && editorFiles[e] == nil { editorFiles[e] = active } }
    if active != file { editorContext = nil }
    activeDiff = nil  // the editor that becomes current shows its own file, not the diff the previous one had
    active = file
  }
  /// Recently opened files (tab paths), newest first; persisted with the layout.
  public var recent: [String] = []
  /// Current editor selection; never written to WorkspaceSnapshot.
  public var editorContext: EditorContext?
  /// ADR-0025: the active browser tab's folder and selection (`finder.selection`); never saved.
  public var browserContext: FileBrowserContext?
  /// The latest `finder.reveal`; the browser tab it names shows the folder and selects the item once per `seq`.
  public var browserReveal: FileBrowserReveal?
  /// Bumped by `finder.open` (⌥⌘B); the shell answers by showing the browser's sidebar panel. Transient.
  public var browserNavigationGeneration = 0
  /// よく使う項目: folders and files pinned to the file browser's first column, in the order they were added.
  /// The user's own list, shared by every browser tab and saved with the settings.
  public var favorites: [String] = []
  /// Agents' file-operation proposals by id (`finder.propose`). Transient: a restart drops them.
  public var fileProposals: [String: FileProposal] = [:]
  /// ⌘N buffers with nothing on disk yet (`Untitled-N`); their tabs survive rescans and the first ⌘S names them. Transient.
  public var untitled: Set<String> = []
  public var diffTabs: [WorkbenchDiffTab] = []
  public var activeDiff: WorkbenchDiffTab?
  public var dirty: Set<String> = []
  /// Explorer folders the user opened; every other folder starts closed, including ones that appear later.
  public var expanded: Set<String> = []
  public var launches: [Int: AgentLaunch] = [:]
  /// ⌘⇧T history, newest last, capped at `closedLimit`. Transient. A pane reopens as what it showed: `file` is the file of a
  /// preview or split editor (a `.file` entry with `file` was a split editor, not a tab) or a chat's session id; a terminal
  /// comes back as a fresh shell, or resumes the `agent` it ran. Without a `tab` it was the Mate column, on the card `file`.
  public struct ClosedTab: Sendable, Codable, Equatable {
    public let project: String, tab: WorkbenchTab?
    public var file: String? = nil
    public var agent: AgentLaunch? = nil
  }
  public var closedTabs: [ClosedTab] = []
  /// Delegated runs whose pane closed when they ended, by terminal key, so their parent can still collect them. Transient.
  // ponytail: one small launch per run until its parent closes it or Clair quits; cap it if a session runs thousands.
  var endedRuns: [String: AgentLaunch] = [:]
  static let closedLimit = 10
  mutating func recordClosed(_ tab: WorkbenchTab?, file: String? = nil, agent: AgentLaunch? = nil) {
    let pane: Int? = switch tab { case .terminal(let id), .chat(let id): id; default: nil }
    closedTabs.append(ClosedTab(project: pane.map(homeName) ?? project, tab: tab, file: file, agent: agent))
    if closedTabs.count > Self.closedLimit { closedTabs.removeFirst() }
  }
  /// The interactive agent in `pane`, set to resume the session it last reported or was resumed with; nil when there is
  /// none to resume (no session known, a delegated run, or a CLI without a resume command).
  func resumableAgent(_ pane: Int) -> AgentLaunch? {
    guard var l = agentLaunch(in: homeName(ofPane: pane), pane: pane), l.run == nil, AgentProfile.named(l.profile)?.resume != nil,
      let session = l.session ?? l.resume else { return nil }
    l.resume = session; l.session = nil
    return l
  }
  /// Preview pane id → the file it was opened for (CSV/TSV as a table, HTML rendered).
  public var previews: [Int: String] = [:]
  /// Preview panes that show a Mate's file as it reads (`openMatePreview`), not the buffer of an open file or an HTML tool.
  public var artifacts: Set<Int> = []
  /// Markdown tabs the editor shows as code; every other Markdown tab is drawn rendered in its editor (owner,
  /// 2026-12-17: one pane that switches, not a preview pane beside the code). ponytail: not persisted, so a restart
  /// shows them rendered again.
  public var markdownSource: Set<String> = []
  /// The editor draws `path` as the Markdown preview instead of its code.
  public func showsRendered(_ path: String?) -> Bool {
    path.map { MarkdownPreview.isMarkdown($0) && !markdownSource.contains($0) } ?? false
  }
  /// Markdown `path` as its code, ready to write in.
  mutating func showSource(_ path: String?) { if let path, MarkdownPreview.isMarkdown(path) { markdownSource.insert(path) } }
  /// ADR-0036: chat pane id → Claude Code session id (`WorkspaceLayout.chats`).
  public var chats: [Int: String] = [:]
  /// ADR-0045: the card of the request whose conversation the Mate column shows: one per window, left of the panes and not
  /// among them (owner, 2026-12-24), so switching the Project shown leaves it. The card may belong to any Project.
  public var mate: String?
  /// Card → `paneView` when its conversation was last left in this Project (owner, 2026-12-24); opening it again brings
  /// those tabs to the front (`openMate`). Persisted like `editorFiles`.
  public var mateViews: [String: [WorkbenchTab]] = [:]
  /// `paneView` when the conversation shown, or the Project, came on screen. Transient.
  var mateArrival: [WorkbenchTab] = []
  /// The keyboard was last put in the conversation, not in `tree.focused`. Transient; read `mateFocused`.
  public internal(set) var mateKeyboard = false
  /// The column is on screen: a maximized pane covers it.
  public var showsMate: Bool { mate != nil && (tree.maximized == nil || showsHome) }
  /// The conversation has the keyboard. With nothing but the home screen beside it, it takes the whole area.
  public var mateFocused: Bool { showsMate && (mateKeyboard || showsHome) }
  /// The pane with the keyboard; nil while the conversation has it.
  public var focusedPane: Int? { mateFocused ? nil : tree.focused }
  /// Nothing is open in the Project shown but the home screen.
  public var showsHome: Bool { panesClosed || (active == nil && activeDiff == nil && tree.leaves.map(\.kind) == [.editor]) }
  /// Split editor pane id → the file it keeps showing. The editor without an entry is the current one and shows `active`;
  /// focusing a pinned editor makes it current (`syncEditorFiles`), so the focused editor always shows the active tab.
  public var editorFiles: [Int: String] = [:]
  /// Pane id → points added to that pane's base font size (editor or terminal setting) by ⌘= / ⌘-; persisted like `editorFiles`.
  public var fontZoom: [Int: Int] = [:]
  /// CLI agents started by hand in Clair terminals. Refreshed from live process facts, never saved.
  public var detectedLaunches: [String: [Int: AgentLaunch]] = [:]
  /// Latest OSC 0/2 window title per `NotificationLog.paneKey`, as Ghostty shows in its tab. Transient.
  public var paneTitles: [String: String] = [:]
  /// `project#pane` → the agent's own last report (`agent.report`).
  public var agentReports: [String: AgentReport] = [:]
  public var notices = NotificationLog()
  public var settingsOpen = false
  /// The notice list panel (⇧⌘H). Transient.
  public var noticesOpen = false
  /// Bumped when an `ask.*` command changes a sheet on disk, so a Mate thread reads it again. Transient.
  public var decisionSheetVersion = 0
  /// ADR-0042: terminal key → the card an agent without one attached with `todo.attach`. Saved with the workspace.
  public var attachedCards: [String: String] = [:]
  /// Terminal key → the session of a Claude Code typed by hand in that shell (no launch), from the detection tick.
  /// Saved with the workspace so a Mac restart reopens it (`resumeReportedAgents`); a stopped agent drops out.
  public var handSessions: [String: String] = [:]
  /// Transient UI navigation request. The sidebar selection itself belongs to the app shell.
  public var debugNavigationGeneration = 0
  /// Screen and sidebar-panel requests by name (`board` flips board ⇄ IDE; `explorer` `tools` `changes` `chats` show
  /// that panel), bumped by `mate.ask` and the `*.show…` commands; the shell owns the selection. Transient.
  public var shellRequests: [String: Int] = [:]
  /// HTML preview pane id → reload count (`preview.reload`); each bump loads the page and its sibling files again. Transient.
  public var previewReloads: [Int: Int] = [:]
  /// ⌘B folds the sidebar to the traffic lights' width (ADR-0046). Transient.
  public var sidebarHidden = false
  public var debugPhase = "idle"  // transient; refreshed by the GUI before a debugger command
  /// The settings section open in the sidebar; empty = the section list (what ⌘, opens on).
  public var section = ""
  public var palette: Palette?
  /// E17: definition-jump history for ⌃- / ⌃⇧-. Transient (not in `WorkspaceSnapshot`).
  public var navigation = NavigationHistory()
  public var toggles = ["restoreLayout": true, "confirmClose": true, "hideQuota": false, "preventSleepOnBattery": false, "formatOnSave": false, "showWhitespace": false, "softWrap": false, "terminalApprovals": true, "lineNumbers": true, "minimap": true, "terminalCursorBlink": true, "notifyEnabled": true, "notifyOnBell": true, "notifyOnExit": true, "notifyWhenActive": false, "notifySound": false, "autoEqualize": false, "focusExpand": false]
    .merging(AgentProfile.all.map { (WorkbenchState.agentKey($0.id), true) }) { a, _ in a }
    .merging(WorkbenchState.autoApproveDefaults.map { (WorkbenchState.autoApproveKey($0), true) }) { a, _ in a }
  // Font sizes default to what Clair shipped with (mock editor 12px, terminal 13pt), not the smallest option.
  public var choices = WorkbenchState.choiceOptions.mapValues { $0[0] }.merging(["editorFontSize": "12", "terminalFontSize": "13", "focusExpandRatio": "60", "previewFontSize": "13"]) { $1 } {
    didSet { if choices["filesExclude"] != oldValue["filesExclude"] { WorkbenchFiles.setExcluded(choices["filesExclude"]) } }
  }
  public var fonts = ["editor": "", "terminal": ""]
  /// V11: user shortcut assignments over the registry defaults. An empty string unassigns a default.
  public var shortcuts: [String: String] = [:]
  /// File extension (lowercased, no dot) → editor language id. Overrides the built-in detection.
  public var fileAssociations = ["tpl": "terraform"]
  /// Language picked for one file in the status bar: absolute path → editor language id. Wins over detection.
  public var languageOverrides: [String: String] = [:]
  /// Language id → server command line the user chose (設定 › エディタ «言語サーバー»). User-only: it is executed.
  public var languageServers: [String: String] = [:]
  /// `"tpl=terraform,j2=python"` ⇄ the map (the settings list sends this). Malformed or empty pairs are dropped.
  public static func parseAssociations(_ text: String) -> [String: String] {
    var map: [String: String] = [:]
    for pair in text.split(whereSeparator: { $0 == "," || $0 == "\n" }) {
      let kv = pair.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
      guard kv.count == 2, !kv[1].isEmpty else { continue }
      let ext = kv[0].hasPrefix(".") ? String(kv[0].dropFirst()) : kv[0]
      if !ext.isEmpty { map[ext] = kv[1] }
    }
    return map
  }
  public static func formatAssociations(_ map: [String: String]) -> String {
    map.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: ", ")
  }

  public init() {}

  /// The shortcut a command answers to now: the user's assignment, else its default.
  public func shortcut(for d: CommandDescriptor) -> String? {
    guard let s = shortcuts[d.id] else { return d.shortcut }
    return s.isEmpty ? nil : s
  }
}

extension WorkbenchState {
  static let shortcutModifiers = ["⌃", "⌥", "⌘", "⇧"]  // canonical order; matches the registry defaults
  static let shortcutKeys = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789,./;'[]-=+`\\→←↑↓")

  /// Font sizes the settings accept: any number of points in this range, fractions included.
  public static let fontSizeRange = 1.0...100.0
  static let fontSizeKeys = ["editorFontSize", "terminalFontSize"]
  /// Terminal scrollback the settings accept: any whole number of lines (Ghostty `scrollback-limit-lines`).
  public static let scrollbackRange = 0...1_000_000
  /// Whether `key` may hold `v`: font sizes and scrollback take any value in range, every other choice one of its options.
  public static func isValidChoice(_ key: String, _ v: String) -> Bool {
    if fontSizeKeys.contains(key) { return Double(v).map { $0.isFinite && fontSizeRange.contains($0) } == true }
    // Canonical digits only: the value goes into a Ghostty config line as is.
    if key == "scrollbackLines" { return Int(v).map { scrollbackRange.contains($0) && String($0) == v } == true }
    if key == "filesExclude" { return v.count <= 1000 && !v.unicodeScalars.contains { $0 != "\n" && CharacterSet.controlCharacters.contains($0) } }
    return choiceOptions[key]?.contains(v) == true
  }
  /// The settings' base size for a pane of `kind`: terminals follow the terminal setting, everything else the editor's.
  public func baseFontSize(_ kind: PaneKind) -> Double {
    kind == .terminal ? Double(choices["terminalFontSize"] ?? "") ?? 13 : Double(choices["editorFontSize"] ?? "") ?? 12
  }
  /// A pane's font size: the settings' `base` plus its own ⌘= / ⌘- steps, within `fontSizeRange`.
  public static func fontSize(_ base: Double, zoom: Int?) -> Double {
    min(max(base + Double(zoom ?? 0), fontSizeRange.lowerBound), fontSizeRange.upperBound)
  }
  public func fontSize(pane: Int, _ kind: PaneKind) -> Double { Self.fontSize(baseFontSize(kind), zoom: fontZoom[pane]) }

  /// ⌘= / ⌘-: the focused pane alone one point up or down, within `fontSizeRange`; nil `delta` (⌘0) returns it to the base.
  mutating func stepFontSize(_ delta: Int?) {
    guard !mateFocused else { return }
    fontZoom = fontZoom.filter { id, _ in tree.leaves.contains { $0.id == id } }  // closed panes
    let pane = tree.focused
    guard let delta, let kind = tree.leaves.first(where: { $0.id == pane })?.kind else { fontZoom[pane] = nil; return }
    let base = baseFontSize(kind)
    let zoom = Int(Self.fontSize(base, zoom: (fontZoom[pane] ?? 0) + delta) - base)
    fontZoom[pane] = zoom == 0 ? nil : zoom
  }

  /// The focused pane when it is an HTML preview (`preview.reload`), else nil.
  var focusedHTMLPreview: Int? {
    let pane = tree.focused
    guard !panesClosed, !mateFocused, tree.leaves.first(where: { $0.id == pane })?.kind == .preview,
      let path = previews[pane] ?? active, HTMLTools.isHTML(path) else { return nil }
    return pane
  }

  /// `⇧⌘d` → `⌘⇧D`. nil unless it is one key plus at least one of ⌃⌥⌘ (a bare or shift-only key would eat typing).
  public static func canonicalShortcut(_ raw: String) -> String? {
    guard let key = raw.last.map({ Character($0.uppercased()) }), shortcutKeys.contains(key) else { return nil }
    let mods = raw.dropLast()
    guard Set(mods).count == mods.count, mods.allSatisfy({ shortcutModifiers.contains(String($0)) }) else { return nil }
    let ordered = shortcutModifiers.filter { mods.contains(Character($0)) }
    return ordered.contains { $0 != "⇧" } ? ordered.joined() + String(key) : nil
  }
}

/// Fixed risk class. Preflight may only raise it (ADR-0007).
public enum CommandRisk: Int, Sendable, Codable, Comparable {
  case read, additive, write, destructive, external
  public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
  public var label: String { [tr("読み取り"), tr("追加"), tr("書き込み"), tr("破壊的"), tr("外部")][rawValue] }
}

public enum CommandArg: Sendable, Codable, Equatable {
  case string(String), int(Int), double(Double), bool(Bool)

  public init(from decoder: Decoder) throws {
    let c = try decoder.singleValueContainer()
    if let v = try? c.decode(Bool.self) { self = .bool(v) }
    else if let v = try? c.decode(Int.self) { self = .int(v) }
    else if let v = try? c.decode(Double.self) { self = .double(v) }
    else { self = .string(try c.decode(String.self)) }
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.singleValueContainer()
    switch self {
    case .string(let v): try c.encode(v)
    case .int(let v): try c.encode(v)
    case .double(let v): try c.encode(v)
    case .bool(let v): try c.encode(v)
    }
  }

  var string: String? { if case .string(let v) = self { v } else { nil } }
  var int: Int? { if case .int(let v) = self { v } else { nil } }
  var bool: Bool? { if case .bool(let v) = self { v } else { nil } }
  var double: Double? {
    switch self { case .double(let v): v; case .int(let v): Double(v); default: nil }
  }
}

public typealias CommandInput = [String: CommandArg]

public struct CommandParam: Sendable, Codable, Equatable {
  public enum Kind: String, Sendable, Codable { case string, int, double, bool }
  public let name: String
  public let kind: Kind
  public let required: Bool
  public let allowed: [String]?

  public init(_ name: String, _ kind: Kind, required: Bool = true, allowed: [String]? = nil) {
    self.name = name; self.kind = kind; self.required = required; self.allowed = allowed
  }
}

public enum CommandResult: Sendable, Codable, Equatable {
  case ok
  case pane(Int)
  case snapshot(WorkbenchState)
  case text(String)
  case editorContext(EditorContext)
  case review(GitReview)
  case diagnostics([WorkbenchDiagnostic])
  case reviewThreads([WorkbenchReviewThread])
  case projects(active: String, projects: [WorkbenchProject])
  case agents([WorkbenchAgent])
  case debug(WorkbenchDebugStatus)
}

public struct CommandError: Error, Sendable, Codable, Equatable {
  public enum Code: String, Sendable, Codable { case unknownCommand, invalidInput, preconditionFailed, confirmationRequired, notAvailableToAI, denied }
  public let code: Code
  public let message: String
  public init(_ code: Code, _ message: String) { self.code = code; self.message = message }
}

public struct CommandDescriptor: Sendable, Codable, Equatable {
  public let id: String
  public let title: String
  public let risk: CommandRisk
  public let aiAvailable: Bool
  public let params: [CommandParam]
  /// Default shortcut as display string, e.g. `⌃⌘⇧D`. Last character is the key.
  public let shortcut: String?
  /// Listed in the ⌘K palette (UI-only commands and ones needing arguments are not).
  public let inPalette: Bool
}

public struct PaletteItem: Sendable, Equatable {
  public let title: String
  public let hint: String
  public let id: String
  public let input: CommandInput
  /// Secondary label shown after the title (the Japanese title when `title` is the English command name).
  public let detail: String
  /// English handle the ⌘K row shows and matches in either UI language, as snake_case subcommands `clair` takes: the
  /// command (`pane split_right`), plus the argument a row fixes (`settings set soft_wrap on`, `agent launch claude`).
  public let slug: String

  public init(title: String, hint: String, id: String, input: CommandInput, detail: String = "", slug: String? = nil) {
    self.title = title; self.hint = hint; self.id = id; self.input = input; self.detail = detail; self.slug = slug ?? Self.subcommand(id)
  }

  /// `pane.splitRight` → `pane split_right`, as `clair` takes it.
  public static func subcommand(_ id: String) -> String { id.split(separator: ".").map { snake(String($0)) }.joined(separator: " ") }

  /// `softWrap` → `soft_wrap`, `AI Providers` → `ai_providers`, `cursor-agent` → `cursor_agent`.
  public static func snake(_ s: String) -> String {
    var out = "", prev: Character?
    for c in s {
      defer { prev = c }
      if c == " " || c == "-" { out += "_"; continue }
      if c.isUppercase, let p = prev, p.isLowercase || p.isNumber { out += "_" }  // `AI` stays one word
      out += c.lowercased()
    }
    return out
  }

  /// `words` as one snake_case slug token in English: `セッション中は許可` → `allow_for_session`.
  static func slugToken(_ words: String) -> String { snake(trEnglish(words)) }

  /// Every whitespace-separated query token appears in the title, the detail or the slug (case-insensitive).
  public func matches(_ query: String) -> Bool {
    let hay = (title + " " + detail + " " + slug).lowercased()
    return query.lowercased().split(whereSeparator: \.isWhitespace).allSatisfy { hay.contains($0) }
  }
}

extension CommandDescriptor {
  /// English command name derived from the id: `pane.splitRight` → `Pane: Split Right`.
  // ponytail: derived, not authored; add an explicit English title to `cmd(...)` when a derived name reads badly.
  public var englishName: String {
    func words(_ s: Substring) -> String {
      var out = ""
      for c in s { if c.isUppercase, !out.isEmpty { out += " " }; out.append(out.isEmpty || out.last == " " ? Character(c.uppercased()) : c) }
      return out
    }
    let parts = id.split(separator: ".")
    return parts.count > 1 ? "\(words(parts[0])): \(parts.dropFirst().map(words).joined(separator: " "))" : words(parts[0])
  }
}

public struct CommandRegistry: Sendable {
  struct Command: Sendable {
    let descriptor: CommandDescriptor
    /// Throws for unmet preconditions; returns the effective risk.
    let preflight: @Sendable (WorkbenchState, CommandInput) throws(CommandError) -> CommandRisk
    /// Throws when the effect itself fails after a passing preflight (e.g. a file write).
    let run: @Sendable (inout WorkbenchState, CommandInput) throws(CommandError) -> CommandResult
  }

  private let table: [String: Command]
  public let commands: [CommandDescriptor]

  init(_ list: [Command]) {
    commands = list.map(\.descriptor)
    table = Dictionary(uniqueKeysWithValues: list.map { ($0.descriptor.id, $0) })
  }

  /// Validates input against the schema and returns the effective risk (never below the fixed one).
  public func preflight(_ id: String, _ input: CommandInput = [:], _ state: WorkbenchState) -> Result<CommandRisk, CommandError> {
    guard let c = table[id] else { return .failure(CommandError(.unknownCommand, id)) }
    do {
      try Self.validate(input, c.descriptor.params)
      return .success(max(c.descriptor.risk, try c.preflight(state, input)))
    } catch { return .failure(error) }
  }

  /// Commands that put the keyboard in a pane, so they take it from the conversation. One an agent runs from its own
  /// terminal (`parent`) does not, nor does opening a file, which leaves the keyboard where it is.
  private static let focusesPane: Set<String> = [
    "pane.focus", "pane.splitRight", "pane.splitDown", "pane.splitStacked", "pane.move", "pane.stack", "pane.stackNext", "pane.stackPrevious",
    "pane.open", "tab.split", "tab.activate", "tab.next", "tab.previous", "diff.open", "diff.activate", "terminal.show", "terminal.new",
    "git.graph", "agent.launch", "agent.chat", "file.preview", "tool.add", "tool.open",
  ]

  /// Runs a command. `destructive`/`external` effective risk requires `confirmed` (native UI approval).
  @discardableResult
  public func execute(_ id: String, _ input: CommandInput = [:], confirmed: Bool = false, state: inout WorkbenchState) -> Result<CommandResult, CommandError> {
    switch preflight(id, input, state) {
    case .failure(let e): return .failure(e)
    case .success(let risk) where risk >= .destructive && !confirmed:
      return .failure(CommandError(.confirmationRequired, "\(id) is \(risk.label)"))
    case .success:
      let focused = state.tree.focused
      if state.mateFocused { state.mateKeyboard = true }  // a file opened by an agent does not take it
      let result: CommandResult
      do { result = try table[id]!.run(&state, input) } catch { return .failure(error) }
      state.syncEditorFiles()
      state.settlePanes()
      if Self.focusesPane.contains(id), input["parent"] == nil { state.mateKeyboard = false }
      state.dropEmptyEditors()  // e.g. a split or a new terminal beside the home screen replaces it
      if state.tree.focused != focused, state.toggles["focusExpand"] == true {
        state.tree.expandFocused((Double(state.choices["focusExpandRatio"] ?? "") ?? 60) / 100)
      }
      return .success(result)
    }
  }

  /// ADR-0035: Claude Code as a chat, fresh or on the focused Claude terminal's conversation (only once its hooks reported the id).
  private func chatItems(_ state: WorkbenchState) -> [PaletteItem] {
    var items: [PaletteItem] = []
    if state.usedAgents.contains(where: { $0.id == "claude" }) {
      items.append(PaletteItem(title: tr("Clair Agent を開く"), hint: "", id: "agent.chat", input: [:]))
    }
    if let l = state.agentLaunch(in: state.homeName(ofPane: state.tree.focused), pane: state.tree.focused), l.profile == "claude", let session = l.session ?? l.resume {
      // The terminal may still be running on it: branch the conversation rather than write it from two processes.
      items.append(PaletteItem(title: tr("チャットで開く"), hint: "", id: "agent.chat", input: ["fork": .string(session)], slug: "agent chat fork"))
    }
    return items
  }

  public func paletteItems(_ kind: WorkbenchState.Palette, query: String, state: WorkbenchState) -> [PaletteItem] {
    let q = query.lowercased()
    switch kind {
    case .commands:
      return commands.filter { $0.inPalette && (state.isRepo || !($0.id.hasPrefix("git.") || $0.id.hasPrefix("worktree."))) }
        .map { PaletteItem(title: $0.englishName, hint: state.shortcut(for: $0) ?? "", id: $0.id, input: [:], detail: tr($0.title)) }
        .filter { $0.matches(q) }
        + state.usedAgents.map {
          PaletteItem(title: tr("%@ を起動", $0.title), hint: "", id: "agent.launch", input: ["profile": .string($0.id)], slug: "agent launch \(PaletteItem.snake($0.id))")
        }
          .filter { $0.matches(q) }
        + chatItems(state).filter { $0.matches(q) }
        + settingItems(state).filter { $0.matches(q) }
    case .files:
      // Recently opened files first (newest first) so an empty query is the history and ties favour it.
      // ponytail: 200-row cap keeps per-keystroke ranking/diffing cheap on big trees; page if someone needs more.
      let candidates = state.files.filter { $0.status != "D" && $0.status != "!" }
      return QuickOpen.rank(query, Self.byRecency(candidates, state.recent.compactMap(state.treePath)), limit: 200)
        .map { PaletteItem(title: $0.path, hint: "", id: "tab.open", input: ["path": .string($0.path)]) }
    case .recent:
      // Reopen a recently opened file, newest first; files gone from the tree drop out.
      let live = Set(state.files.filter { $0.status != "D" }.map(\.path))
      return QuickOpen.rank(query, state.recent.filter { $0 != state.active }.compactMap(state.treePath).filter(live.contains).map { WorkbenchFile(path: $0, status: nil) })
        .map { PaletteItem(title: $0.path, hint: "", id: "tab.open", input: ["path": .string($0.path)]) }
    case .compare:
      // VS Code's "Compare Active File With…": the picked file is the left side, the active file the right.
      guard let active = state.active.flatMap(state.treePath) else { return [] }
      // Recently opened files first (newest first), then the rest in tree order; rank keeps that order on ties.
      let candidates = state.files.filter { $0.status != "D" && $0.path != active }
      return QuickOpen.rank(query, Self.byRecency(candidates, state.recent.compactMap(state.treePath)), limit: 200)
        .map { PaletteItem(title: $0.path, hint: "", id: "diff.open",
                           input: ["path": .string(active), "staged": .bool(false), "untracked": .bool(false), "against": .string($0.path)]) }
    case .search, .symbols, .references, .branches, .languages, .projects:
      // search runs in the GUI; symbols/references come from the language server; branches load off the main thread and sit beside the repositories;
      // the language list lives in ClairEditorLanguage, which this package does not link
      return []
    }
  }

  /// `files` with those in `recent` first, newest first; the rest keep their order.
  static func byRecency(_ files: [WorkbenchFile], _ recent: [String]) -> [WorkbenchFile] {
    let order = Dictionary(recent.enumerated().map { ($1, $0) }, uniquingKeysWith: min)
    return files.enumerated().sorted {
      (order[$0.element.path] ?? .max, $0.offset) < (order[$1.element.path] ?? .max, $1.offset)
    }.map(\.element)
  }

  /// One row per settings value: flip each toggle, pick each other choice, open each section.
  private func settingItems(_ state: WorkbenchState) -> [PaletteItem] {
    let t = WorkbenchState.settingTitles
    return WorkbenchState.toggleKeys.map { k in
      let on = state.toggles[k] == true
      let agent = AgentProfile.all.first { WorkbenchState.agentKey($0.id) == k }
      return PaletteItem(title: tr("設定: %@を%@にする", agent.map { tr("%@ を使う", $0.title) } ?? tr(t[k] ?? k), on ? tr("オフ") : tr("オン")), hint: "", id: "settings.set", input: ["key": .string(k), "value": .bool(!on)],
                         slug: "settings set \(PaletteItem.snake(k)) \(on ? "off" : "on")")
    }
      + WorkbenchState.choiceOptions.keys.sorted().flatMap { k in
        WorkbenchState.choiceOptions[k]!.filter { $0 != state.choices[k] }.map {
          PaletteItem(title: tr("設定: %@を %@ にする", tr(t[k] ?? k), tr($0)), hint: "", id: "settings.choose", input: ["key": .string(k), "value": .string($0)],
                      slug: "settings choose \(PaletteItem.snake(k)) \(PaletteItem.slugToken($0))")
        }
      }
      + WorkbenchState.sections.map { PaletteItem(title: tr("設定を開く: %@", tr($0)), hint: "", id: "settings.open", input: ["section": .string($0)],
                                                  slug: "settings open \(PaletteItem.slugToken($0))") }
  }

  private static func validate(_ input: CommandInput, _ params: [CommandParam]) throws(CommandError) {
    for key in input.keys where !params.contains(where: { $0.name == key }) {
      throw CommandError(.invalidInput, tr("unknown argument %@", key))
    }
    for p in params {
      guard let v = input[p.name] else {
        if p.required { throw CommandError(.invalidInput, tr("missing %@", p.name)) }
        continue
      }
      let ok: Bool
      switch p.kind {
      case .string: ok = v.string.map { p.allowed?.contains($0) ?? true } ?? false
      case .int: ok = v.int != nil
      case .double: ok = v.double != nil
      case .bool: ok = v.bool != nil
      }
      if !ok { throw CommandError(.invalidInput, tr("%@ must be %@", p.name, "\(p.kind.rawValue)\(p.allowed.map { " in \($0)" } ?? "")")) }
    }
  }
}

// MARK: - Workbench commands

extension CommandRegistry {
  static func cmd(
    _ id: String, _ title: String, _ risk: CommandRisk, ai: Bool = true, params: [CommandParam] = [],
    shortcut: String? = nil, palette: Bool? = nil,
    preflight: @escaping @Sendable (WorkbenchState, CommandInput) throws(CommandError) -> CommandRisk = { _, _ in .read },
    _ run: @escaping @Sendable (inout WorkbenchState, CommandInput) throws(CommandError) -> CommandResult
  ) -> Command {
    Command(
      descriptor: CommandDescriptor(
        id: id, title: title, risk: risk, aiAvailable: ai, params: params, shortcut: shortcut,
        inPalette: palette ?? !params.contains(where: \.required)),
      preflight: preflight, run: run)
  }

  private static func require(_ ok: Bool, _ message: @autoclosure () -> String) throws(CommandError) {
    if !ok { throw CommandError(.preconditionFailed, message()) }
  }

  /// A card's `project=`: an open Project's name, `none`, or "" (clears it).
  private static func requireProject(_ s: WorkbenchState, _ i: CommandInput) throws(CommandError) {
    if let p = i["project"]?.string, !p.isEmpty {
      try require(p == ClairTodo.noProject || s.projects.contains { $0.name == p }, "no project \(p)")
    }
  }

  private static func launchHome(_ s: WorkbenchState, _ i: CommandInput) throws(CommandError) -> (project: WorkbenchProject, pane: Int?) {
    guard let name = i["project"]?.string else { return try s.launchHome(i["parent"]?.string) }
    if let parent = i["parent"]?.string {
      let home = try s.launchHome(parent)
      if home.project.name == name { return home }
      throw CommandError(.preconditionFailed, "an agent launches only into its own project")
    }
    guard let p = s.projects.first(where: { $0.name == name }) else { throw CommandError(.preconditionFailed, "no project \(name)") }
    return (p, nil)
  }

  /// The one Project an HTML preview or tool opens in — it never crosses into another (2026-12-07 owner request): the
  /// calling Clair terminal's or chat's (`parent`, set by the GUI from the caller), else `project=`. A GUI click (no
  /// `parent`, no `project`) uses the shown one; an IPC call from outside Clair (`parent` "", `callerAsParent`) must name it.
  static func previewHome(_ s: WorkbenchState, _ i: CommandInput) throws(CommandError) -> WorkbenchProject {
    let name = i["project"]?.string
    if let parent = i["parent"]?.string, !parent.isEmpty {
      guard let t = s.terminal(parent) ?? s.chat(parent), let p = s.projects.first(where: { $0.name == t.project }) else {
        throw CommandError(.preconditionFailed, "calling terminal \(parent) is not open in Clair")
      }
      if let name, name != p.name { throw CommandError(.preconditionFailed, "an agent previews only in its own project") }
      return p
    }
    if let name {
      guard let p = s.projects.first(where: { $0.name == name }) else { throw CommandError(.preconditionFailed, "no project \(name)") }
      return p
    }
    if i["parent"] != nil { throw CommandError(.preconditionFailed, tr("Clair の terminal / chat から呼ぶか、project=<名前> を指定してください")) }
    guard let p = s.current else { throw CommandError(.preconditionFailed, "no active project") }
    return p
  }

  /// Runs an HTML preview's / tool's open. An agent's (any `parent`) leaves the focused pane and the active tab as they
  /// were, and returns no pane for the GUI to focus: an agent's open must not take focus from what the user is doing
  /// (2026-12-07 owner request).
  private static func inPreviewHome(_ s: inout WorkbenchState, _ i: CommandInput,
                                    _ open: (inout WorkbenchState) -> CommandResult) throws(CommandError) -> CommandResult {
    _ = try previewHome(s, i)
    guard i["parent"] != nil else { return open(&s) }
    var t = s
    _ = open(&t)
    var l = t.layout
    l.tree.focus(s.tree.focused); l.active = s.active
    s.layout = l
    s.previewReloads = t.previewReloads
    return .ok
  }

  /// An HTML tool's pane (a `.preview` leaf on its absolute path): focus the one already showing it, else split
  /// the focused pane; with every pane closed it becomes the only pane.
  static func openToolPane(_ s: inout WorkbenchState, _ path: String) -> CommandResult {
    defer { if !HTMLTools.isTool(path) { s.artifacts.insert(s.tree.focused) } }  // a Mate's file (`openMatePreview`)
    if !s.panesClosed, let pane = s.tree.leaves.first(where: { $0.kind == .preview && s.previews[$0.id] == path }) {
      if s.tree.maximized != nil { s.tree.toggleMaximize() }
      s.tree.focus(pane.id)
      return .pane(pane.id)
    }
    if s.panesClosed {
      s.tree.clear(.preview); s.panesClosed = false
    } else {
      if s.tree.maximized != nil { s.tree.toggleMaximize() }
      s.tree.focus(s.addHTMLPreviewPane(beside: s.tree.focused))
    }
    s.previews[s.tree.focused] = path
    return .pane(s.tree.focused)
  }

  /// ADR-0045: a Mate's file beside its conversation, as it reads or in the editor; the Project shown never changes. A file
  /// already in an editor stays there when the owner opens it again. Without `focus` the panes gain it, and all the owner
  /// is on stays: the pane, the file in it, what is maximized.
  static func openMateFile(_ s: inout WorkbenchState, _ path: String, edit: Bool = false, focus: Bool = true) -> CommandResult {
    let was = s
    s.mateKeyboard = !focus && was.mateFocused
    if focus, !edit, !s.panesClosed, let pane = s.editorPane(showing: path) { s.tree.focus(pane); return .pane(pane) }
    let result = edit ? editMateFile(&s, path) : openMatePreview(&s, path)
    guard !focus, !was.panesClosed else { return result }
    // With the keyboard in the conversation the file may come to the front of the panes.
    if !was.mateFocused {
      if s.tree.leaves.first(where: { $0.id == was.tree.focused })?.kind == .editor, let shown = was.active, s.active != shown { s.openTab(shown) }
      s.tree.focus(was.tree.focused)
      if was.tree.maximized != nil, s.tree.maximized == nil { s.tree.toggleMaximize() }
    }
    s.activeDiff = was.activeDiff; s.settingsOpen = was.settingsOpen; s.palette = was.palette
    return .ok
  }

  /// How a Mate's file opens when nobody says (owner, 2026-12-23): a page or a picture as it reads, and what the editor
  /// cannot show; every other text, Markdown too, ready to write in.
  public static func readsAsPreview(_ path: String) -> Bool {
    HTMLTools.isHTML(path) || path.lowercased().hasSuffix(".svg") || !FileBrowser.isText(path)
  }

  /// The file as a tab, its preview pane given up for it.
  private static func editMateFile(_ s: inout WorkbenchState, _ path: String) -> CommandResult {
    let preview = s.tree.leaves.first { $0.kind == .preview && s.previews[$0.id] == path }?.id
    if s.tree.maximized != nil { s.tree.toggleMaximize() }
    s.openTab(path)
    s.showSource(path)
    if let preview { s.tree.close(preview); s.previews[preview] = nil }
    if let pane = s.editorPane(showing: path) { s.tree.focus(pane) }
    s.autoEqualize()
    return .pane(s.tree.focused)
  }

  /// A file from a conversation opens stacked onto the first preview, editor or other pane.
  static func openMatePreview(_ s: inout WorkbenchState, _ path: String) -> CommandResult {
    guard !s.panesClosed, !s.tree.leaves.contains(where: { $0.kind == .preview && s.previews[$0.id] == path }) else { return openToolPane(&s, path) }
    if s.tree.maximized != nil { s.tree.toggleMaximize() }
    let panes = s.tree.leaves
    let beside = panes.first { $0.kind == .preview } ?? panes.first { $0.kind == .editor } ?? panes[0]
    if beside.kind == .editor { s.pinEditors() }
    let id = s.tree.split(beside.id, .horizontal, kind: .preview)
    s.tree.stackLeaf(id, onto: beside.id)
    s.previews[id] = path; s.artifacts.insert(id)
    s.tree.focus(id)
    return .pane(id)
  }

  private static func todoJSON(_ object: Any) -> String {
    String(decoding: (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data("null".utf8), as: UTF8.self)
  }

  private static func todoSave(_ t: ClairTodo, appendBody: String?) throws(CommandError) -> CommandResult {
    do { try t.save(appendBody: appendBody) } catch { throw CommandError(.preconditionFailed, error.localizedDescription) }
    let saved = (try? String(contentsOf: URL(fileURLWithPath: t.path), encoding: .utf8)).map { ClairTodo.parse(path: t.path, text: $0) } ?? t
    return .text(todoJSON(saved.json))
  }

  static func historyDay(_ text: String) -> Date? {
    let f = DateFormatter()
    f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
    return f.date(from: text).flatMap { f.string(from: $0) == text ? $0 : nil }  // rejects 2026-02-30
  }

  /// [since 00:00, the day after until 00:00) in local time; today when neither is given; nil if since > until.
  static func historyPeriod(_ i: CommandInput, now: Date = .now) -> DateInterval? {
    let cal = Calendar.current
    let start = i["since"]?.string.flatMap(historyDay) ?? cal.startOfDay(for: now)
    let end = i["until"]?.string.flatMap(historyDay).flatMap { cal.date(byAdding: .day, value: 1, to: $0) } ?? .distantFuture
    return start < end ? DateInterval(start: start, end: end) : nil
  }

  public static let workbench = CommandRegistry(core + [shortcutSet(core.map(\.descriptor))])

  private static let core: [Command] = [
    cmd("pane.splitRight", "ペインを右に分割", .additive, shortcut: "⌘D") { s, _ in
      s.splitFocused(.horizontal); return .pane(s.tree.focused)
    },
    cmd("pane.splitDown", "ペインを下に分割", .additive, shortcut: "⌘⇧D") { s, _ in
      s.splitFocused(.vertical); return .pane(s.tree.focused)
    },
    cmd("pane.splitStacked", "ペインを重ねて開く", .additive, shortcut: "⌃⌘D") { s, _ in
      s.splitFocused(.horizontal, stacked: true); return .pane(s.tree.focused)
    },
    // Dropping a titlebar file tab on an editor's edge opens it there in a new editor pane; the other editors keep their files.
    cmd("tab.split", "タブを分割して開く", .additive,
        params: [CommandParam("path", .string), CommandParam("target", .int), CommandParam("edge", .string)], palette: false,
        preflight: { s, i throws(CommandError) in
          try require(s.tabs.contains(s.tabPath(i["path"]!.string!)), "no tab \(i["path"]!)")
          try require(s.tree.leaves.contains { $0.id == i["target"]?.int && $0.kind == .editor }, "target must be an editor pane")
          try require(i["edge"]?.string.flatMap(PaneTree.Edge.init(rawValue:)) != nil, "edge must be left/right/top/bottom")
          return .additive
        }) { s, i in
      let path = s.tabPath(i["path"]!.string!), edge = PaneTree.Edge(rawValue: i["edge"]!.string!)!, target = i["target"]!.int!
      // The file's own editor moves there, like a dragged pane (beside its stack mates when dropped on its own frame).
      if let pane = s.editorPane(showing: path) {
        if let to = pane != target ? target : s.tree.stack(of: pane)?.first(where: { $0 != pane }) { s.tree.moveLeaf(pane, to: to, edge) }
        s.tree.focus(pane)
        s.autoEqualize()
        return .pane(pane)
      }
      s.pinEditors()
      let pane = s.tree.split(i["target"]!.int!, edge.axis, kind: .editor, before: edge.before)
      s.tree.focus(pane)
      if s.active != path { s.editorContext = nil }
      s.active = path; s.activeDiff = nil; s.panesClosed = false
      s.autoEqualize()
      return .pane(pane)
    },
    cmd("terminal.show", "ターミナルを開く", .additive, shortcut: "⌘J") { s, _ in
      s.panesClosed = false
      if let terminal = s.tree.leaves.first(where: { $0.kind == .terminal && !s.tree.background.contains($0.id) && s.home(ofPane: $0.id)?.path == s.root }) {
        if s.tree.maximized != nil, s.tree.maximized != terminal.id { s.tree.toggleMaximize() }
        s.tree.focus(terminal.id)
      } else {
        s.tree.splitFocused(.horizontal, kind: .terminal)
        s.autoEqualize()
      }
      return .pane(s.tree.focused)
    },
    cmd("pane.focusNext", "ペインのフォーカスを右へ", .read) { s, _ in s.focusNeighbor(1); return .ok },
    cmd("pane.focusPrevious", "ペインのフォーカスを左へ", .read) { s, _ in s.focusNeighbor(-1); return .ok },
    cmd("pane.focus", "ペインにフォーカス", .read, params: [CommandParam("id", .int)],
        preflight: { s, i throws(CommandError) in
          try require(i["id"]?.int.map(s.tree.holds) == true, "no pane \(i["id"]!)"); return .read
        }) { s, i in
      s.tree.focus(i["id"]!.int!)
      s.agentReports[NotificationLog.paneKey(s.homeName(ofPane: i["id"]!.int!), i["id"]!.int!)]?.seen = true
      return .ok
    },
    cmd("pane.maximize", "ペインを最大化", .read, shortcut: "⌃⌘M",
        preflight: { s, _ throws(CommandError) in try require(!s.mateFocused, "the conversation is not a pane"); return .read }) { s, _ in
      s.tree.toggleMaximize(); return .ok
    },
    cmd("pane.equalize", "分割を均等化", .read, shortcut: "⌃⌘=") { s, _ in s.tree.equalize(); return .ok },
    cmd("pane.setRatio", "分割比を変更", .read, params: [CommandParam("id", .int), CommandParam("ratio", .double)]) { s, i in
      s.tree.setRatio(splitContaining: i["id"]!.int!, i["ratio"]!.double!); return .ok
    },
    // Dropping a header handle on another pane's edge moves the pane there.
    cmd("pane.move", "ペインを移動", .write, params: [CommandParam("id", .int), CommandParam("target", .int), CommandParam("edge", .string)],
        preflight: { s, i throws(CommandError) in
          let a = i["id"]?.int, b = i["target"]?.int
          try require(a != nil && b != nil && a != b, "need two different pane ids")
          try require(s.tree.leaves.contains { $0.id == a } && s.tree.leaves.contains { $0.id == b }, "no such pane")
          try require(i["edge"]?.string.flatMap(PaneTree.Edge.init(rawValue:)) != nil, "edge must be left/right/top/bottom")
          var moved = s.tree
          moved.moveLeaf(a!, to: b!, PaneTree.Edge(rawValue: i["edge"]!.string!)!)
          try require(moved != s.tree, "the pane is already there")
          return .write
        }) { s, i in
      s.tree.moveLeaf(i["id"]!.int!, to: i["target"]!.int!, PaneTree.Edge(rawValue: i["edge"]!.string!)!)
      s.autoEqualize()
      return .ok
    },
    // Stacked panes (pane-internal tabs): `id` joins `target`'s frame as a new tab (already stacked with it, `id` takes
    // `target`'s slot in the tab order). With neither, ⌃⌘S toggles the focused
    // pane: a stacked one leaves its stack, a lone one joins the pane before it.
    cmd("pane.stack", "ペインを重ねる", .write, params: [CommandParam("id", .int, required: false), CommandParam("target", .int, required: false)],
        shortcut: "⌃⌘S",
        preflight: { s, i throws(CommandError) in
          let a = i["id"]?.int, b = i["target"]?.int
          try require((a == nil) == (b == nil), "give both id and target, or neither")
          if let a, let b {
            try require(a != b, "need two different pane ids")
            try require(s.tree.leaves.contains { $0.id == a } && s.tree.leaves.contains { $0.id == b }, "no such pane")
          }
          var stacked = s.tree
          if let a, let b { stacked.stackLeaf(a, onto: b) } else { stacked.toggleStack() }
          try require(stacked != s.tree, a == nil ? "nothing to stack" : "already stacked there")
          return .write
        }) { s, i in
      let a = i["id"]?.int, b = i["target"]?.int
      let reorder = a.map { a in b.flatMap { s.tree.stack(of: $0) }?.contains(a) == true } ?? false
      if let a, let b { s.tree.stackLeaf(a, onto: b) } else { s.tree.toggleStack() }
      if !reorder { s.autoEqualize() }  // a reorder keeps the layout's ratios
      return .pane(s.tree.focused)
    },
    cmd("pane.stackNext", "重なりの次のペイン", .read, shortcut: "⌥⌘→") { s, _ in s.tree.cycleStack(1); return .ok },
    cmd("pane.stackPrevious", "重なりの前のペイン", .read, shortcut: "⌥⌘←") { s, _ in s.tree.cycleStack(-1); return .ok },
    // Header drag handle drop target swaps what two panes show; tree shape/ratios/focus stay put.
    cmd("pane.swap", "ペインの表示を入れ替え", .write, params: [CommandParam("idA", .int), CommandParam("idB", .int)],
        preflight: { s, i throws(CommandError) in
          let a = i["idA"]?.int, b = i["idB"]?.int
          try require(a != nil && b != nil, "missing pane ids")
          try require(a != b, "cannot swap a pane with itself")
          try require(s.tree.leaves.contains { $0.id == a }, "no pane \(a!)")
          try require(s.tree.leaves.contains { $0.id == b }, "no pane \(b!)")
          return .write
        }) { s, i in
      let a = i["idA"]!.int!, b = i["idB"]!.int!
      s.tree.swapLeaves(a, b)
      (s.homes[a], s.homes[b]) = (s.homes[b], s.homes[a])  // the shell goes with its terminal
      (s.launches[a], s.launches[b]) = (s.launches[b], s.launches[a])
      (s.editorFiles[a], s.editorFiles[b]) = (s.editorFiles[b], s.editorFiles[a])
      (s.previews[a], s.previews[b]) = (s.previews[b], s.previews[a])
      if s.artifacts.contains(a) != s.artifacts.contains(b) { s.artifacts.formSymmetricDifference([a, b]) }
      (s.chats[a], s.chats[b]) = (s.chats[b], s.chats[a])
      (s.fontZoom[a], s.fontZoom[b]) = (s.fontZoom[b], s.fontZoom[a])
      return .ok
    },
    // The main editor as the only pane is replaced on close; open buffers remain available.
    // With no file open, an editor never sits beside other panes (`dropEmptyEditors`); closing the last pane leaves the home screen.
    cmd("pane.close", "ペインを閉じる", .write, shortcut: "⌘W",
        preflight: { s, _ throws(CommandError) in
          try require(!s.panesClosed && !s.mateFocused, "no pane to close")  // the conversation: mate.close
          return s.fileClosing(withPane: s.tree.focused).map(s.dirty.contains) == true ? .destructive : .write
        }) { s, _ in
      // The editor showing a diff closes that diff tab, like a file tab; closing any other pane leaves the diff open.
      if let target = s.activeDiff, s.tree.focused == s.diffPane {
        s.recordClosed(.diff(target)); s.closeDiff(target)
        return .ok
      }
      let focused = s.tree.focused
      // A Mate's terminal goes back to the background while its agent runs; one that ended closes like any other.
      let hides = s.closesToBackground(focused)
      if !hides { s.tree.endBackground(focused) }
      // An editor closes with its file tab, like a terminal pane with its tab.
      if let file = s.fileClosing(withPane: focused) { s.closeFileTab(file); return .ok }
      switch s.tree.leaves.first(where: { $0.id == focused })?.kind {
      case .terminal where hides: break
      case .terminal: s.recordClosed(.terminal(focused), agent: s.resumableAgent(focused))
      case .graph: s.recordClosed(.graph(focused))
      case .preview: if let file = s.previews[focused] { s.recordClosed(.preview(focused), file: file) }
      case .editor where s.tree.leaves.count > 1:
        if let file = s.editorFiles[focused] ?? s.active { s.recordClosed(.file(file), file: file) }
      case .chat: if let chat = s.chats[focused] { s.recordClosed(.chat(focused), file: chat) }
      default: break
      }
      if s.tree.mainEditor == s.tree.focused, s.tree.leaves.count == 1 {
        s.tree.replaceFocusedEditor()
        return .ok
      }
      // The tree cannot be empty, so closing the last pane leaves an editor (the home screen with no file).
      if s.tree.leaves.count == 1 {
        let last = s.tree.focused
        s.tree.ensureEditorAtLeft()
        s.tree.close(last)
        s.pruneLaunches()
        return .ok
      }
      s.tree.closeFocused()
      s.pruneLaunches()
      s.autoEqualize()
      return .ok
    },
    cmd("pane.open", "ペインを開く", .additive, params: [CommandParam("kind", .string, allowed: ["editor", "terminal"])]) { s, i in
      // Beside what is open: the panes are every repository's now, so opening one never replaces them.
      if s.panesClosed { s.tree.clear(.editor); s.panesClosed = false }
      if i["kind"]!.string! == "terminal" { s.tree.splitFocused(.horizontal, kind: .terminal); s.autoEqualize() }
      else { s.tree.ensureEditorAtLeft(); s.tree.focus(s.tree.leaves.first { $0.kind == .editor }!.id) }
      return .pane(s.tree.focused)
    },
    // External: spawns a user-configured executable, so every launch is approved in the GUI (MCPGate).
    // V16: AI-available (owner decision 2026-09-24, spec §9): an agent in a Clair terminal fans out
    // children next to its own pane (`parent`, injected by the GUI from the caller's terminal, never trusted
    // from the client), optionally in a new Clair-managed worktree (`branch`), with a delegated `prompt`.
    // The client still cannot choose cwd or command: cwd is the Project root or the worktree Clair creates.
    cmd("agent.launch", "エージェントを起動", .external,
        params: [
          CommandParam("profile", .string, allowed: AgentProfile.all.map(\.id)),
          CommandParam("prompt", .string, required: false), CommandParam("branch", .string, required: false),
          CommandParam("direction", .string, required: false, allowed: ["right", "down"]),
          // resume = provider-native session id (history.list's `sessionID`), not the `<Provider>:` history id.
          CommandParam("parent", .string, required: false), CommandParam("resume", .string, required: false),
          CommandParam("review", .bool, required: false), CommandParam("opening", .string, required: false),
          // A Project other than the shown one, without switching to it (#72 schedules).
          CommandParam("project", .string, required: false),
          CommandParam("sandbox", .bool, required: false),
          CommandParam("model", .string, required: false),
          CommandParam("effort", .string, required: false, allowed: ClaudeChat.Effort.allCases.map(\.rawValue)),
        ], palette: false,
        preflight: { s, i throws(CommandError) in
          try require(i["resume"]?.string.map(AgentProfile.isSessionID) ?? true, "invalid session id")
          if i["opening"] != nil {
            try require(i["prompt"] == nil, "prompt and opening are exclusive")
            try require(AgentProfile.named(i["profile"]!.string!)?.open != nil, "\(i["profile"]!.string!) cannot open with a message")
          }
          try require(i["model"]?.string.map { $0.wholeMatch(of: /[A-Za-z0-9._\[\]-]+/) != nil } != false, "model is not a model name")
          try require(i["model"] == nil || i["profile"]!.string! == "claude", "model needs profile=claude")
          try require(i["effort"] == nil || i["profile"]!.string! == "claude", "effort needs profile=claude")
          if i["sandbox"]?.bool == true {
            try require(i["profile"]!.string! == "claude" && i["prompt"]?.string?.isEmpty == false, "sandbox needs profile=claude and a prompt")
          }
          let home = try launchHome(s, i)
          if let b = i["branch"]?.string {
            try require(FileManager.default.fileExists(atPath: home.project.path + "/.git"), "not a Git project")
            try require(WorkbenchGit.validBranch(b), "invalid branch name")
            try require(!WorkbenchGit.branchExists(home.project.path, b), "branch \(b) exists")
          }
          return .external
        }) { s, i in
      let home = try! launchHome(s, i)
      var cwd = home.project.path
      if let b = i["branch"]?.string {
        guard case .success(let wt) = WorkbenchGit.createWorktree(home.project, branch: b) else { return .text("worktree add failed") }
        s.projects.append(wt); cwd = wt.path
      }
      var launch = AgentLaunch(
        profile: i["profile"]!.string!, cwd: cwd, prompt: i["prompt"]?.string.flatMap { $0.isEmpty ? nil : $0 },
        parent: i["parent"]?.string, resume: i["resume"]?.string,
        opening: i["opening"]?.string.flatMap { $0.isEmpty ? nil : $0 }, review: i["review"]?.bool == true, folders: home.project.folders)
      if i["sandbox"]?.bool == true { launch.sandbox = "clair-" + launch.run! }
      launch.model = i["model"]?.string
      launch.effort = i["effort"]?.string
      let axis: PaneTree.Axis = i["direction"]?.string == "down" ? .vertical : .horizontal
      let pane: Int
      // What a background agent launches stays in the background with it.
      if let caller = home.pane, s.tree.background.contains(caller) {
        pane = s.tree.addBackground()
      } else {
        let before = s.tree
        pane = home.pane.map { s.tree.split($0, axis, kind: .terminal) } ?? { s.tree.splitFocused(axis, kind: .terminal); return s.tree.focused }()
        s.autoEqualize()
        // One that is not for the folder on the left was not asked for by hand (a schedule): it does not take the keyboard.
        if home.project.name != s.project, home.pane == nil {
          s.tree.focus(before.focused)
          if before.maximized != nil, s.tree.maximized == nil { s.tree.toggleMaximize() }
        }
        s.panesClosed = false
      }
      s.launches[pane] = launch
      s.homes[pane] = WorkbenchState.terminalKey(home.project.path, pane)
      return i["parent"] == nil ? .pane(pane) : .text(s.terminalKey(pane: pane))
    },
    // ADR-0035/0037: the Clair Agent chat pane (Claude models run as Claude Code's chat view). Spawns the user's own `claude` (GUI-owned, headless stream-json) in the Project
    // root, so it is approved like agent.launch; not AI-available (an agent opens panes, not a second UI on its session).
    // The GUI starts the process from the id returned here (`ClairWorkbenchStore.run`).
    cmd("agent.chat", "Clair Agent を開く", .external, ai: false,
        params: [CommandParam("resume", .string, required: false), CommandParam("fork", .string, required: false)], shortcut: "⌃⌘N", palette: false,
        preflight: { _, i throws(CommandError) in
          try require(i["resume"]?.string.map(AgentProfile.isSessionID) ?? true, "invalid session id")
          try require(i["fork"]?.string.map(AgentProfile.isSessionID) ?? true, "invalid session id")
          try require(i["resume"] == nil || i["fork"] == nil, "resume and fork are exclusive")
          return .external
        }) { s, i in
      // `fork` starts a new session id branched from that conversation (the GUI passes `--fork-session`).
      let id = i["fork"] == nil ? i["resume"]?.string ?? UUID().uuidString.lowercased() : UUID().uuidString.lowercased()
      // ADR-0036: a chat is its own pane beside the focused one (an open chat on the same session just takes focus).
      if !s.panesClosed, let open = s.chats.first(where: { $0.value == id })?.key { s.tree.focus(open); return .text(id) }
      if s.panesClosed {
        s.tree.clear(.chat); s.panesClosed = false
      } else {
        s.tree.focus(s.tree.split(s.tree.focused, .horizontal, kind: .chat))
      }
      s.chats[s.tree.focused] = id
      s.settingsOpen = false; s.palette = nil
      return .text(id)
    },
    // V16: fan-in. `key` is the `root#pane` terminal key agent.launch returned.
    cmd("agent.status", "エージェントの状態", .read, params: [CommandParam("key", .string)], palette: false,
        preflight: { s, i throws(CommandError) in _ = try s.delegated(i["key"]!.string!); return .read }) { s, i in
      let key = i["key"]!.string!, l = try! s.delegated(key)
      // Ended without writing its exit code (killed): -1, as in its notice, or `agent.wait` would wait for good.
      return .text((AgentRun(id: l.run!).exitCode ?? (s.terminal(key) == nil ? -1 : nil)).map { "exited \($0)" } ?? "running")
    },
    cmd("agent.output", "エージェントの出力", .read,
        params: [CommandParam("key", .string), CommandParam("lines", .int, required: false)], palette: false,
        preflight: { s, i throws(CommandError) in _ = try s.paneOutput(i["key"]!.string!, lines: 1); return .read }) { s, i in
      .text(try! s.paneOutput(i["key"]!.string!, lines: max(1, i["lines"]?.int ?? 200)))
    },
    // Typing into someone else's terminal steers their session, so it always asks first.
    cmd("agent.send", "エージェントに入力を送る", .write,
        params: [CommandParam("key", .string), CommandParam("text", .string)], palette: false,
        preflight: { s, i throws(CommandError) in
          guard s.terminal(i["key"]!.string!) != nil else { throw CommandError(.preconditionFailed, "\(i["key"]!.string!) is not an open terminal") }
          return .write
        }) { s, i throws(CommandError) in
      guard s.sendInput(i["key"]!.string!, i["text"]!.string!) else { throw CommandError(.preconditionFailed, "no running shell takes input") }
      return .ok
    },
    // Closing your own finished child is housekeeping; anything else ends someone's session and needs approval.
    cmd("agent.close", "エージェントのペインを閉じる", .read,
        params: [CommandParam("key", .string), CommandParam("parent", .string, required: false)], palette: false,
        preflight: { s, i throws(CommandError) in
          let l = try s.delegated(i["key"]!.string!)
          let ended = AgentRun(id: l.run!).exitCode != nil || s.terminal(i["key"]!.string!) == nil
          let own = l.parent != nil && l.parent == i["parent"]?.string && ended
          return own ? .read : .write
        }) { s, i in
      s.closeTerminal(i["key"]!.string!)
      s.endedRuns[i["key"]!.string!] = nil
      return .ok
    },
    // #75: removes `clair-*` sandboxes no open pane runs in (left by a crash or a closed Project). Only Clair's own
    // names, so it needs no approval. Runs in the background; `sbx ls` shows what is left.
    cmd("agent.sandboxes.prune", "残った sandbox を片付ける", .read, palette: false) { s, _ in
      AgentRun.pruneSandboxes(keep: s.openSandboxes)
      return .ok
    },
    // Every agent terminal in every Project (launched or detected), so a CLI caller can find a key without the GUI.
    cmd("agent.list", "エージェント一覧", .read, palette: false) { s, _ in .agents(s.agentList) },
    // The active Project's terminal panes, plain shells too: agent.list skips those, and agent.output reads any of them.
    cmd("terminal.list", "ターミナル一覧", .read, palette: false) { s, _ in
      .text(String(decoding: (try? JSONEncoder().encode(s.terminalList)) ?? Data("[]".utf8), as: UTF8.self))
    },
    // #69: agent panes that ran in [since, until] (local days, default today), closed ones included, as JSON text.
    cmd("agent.history", "エージェントペインの記録", .read,
        params: [CommandParam("since", .string, required: false), CommandParam("until", .string, required: false),
                 CommandParam("project", .string, required: false)],
        palette: false,
        preflight: { _, i throws(CommandError) in
          for key in ["since", "until"] { if let d = i[key]?.string { try require(historyDay(d) != nil, "\(key) is not YYYY-MM-DD") } }
          try require(historyPeriod(i) != nil, "since is after until")
          return .read
        }) { s, i in
      let period = historyPeriod(i)!
      let (since, until) = (period.start, period.end)
      // The file is up to one detection tick behind; the live panes refresh it. Ending is left to each window's tick.
      let rows = AgentPaneLog.filter(
        AgentPaneLog.merge(AgentPaneLog.load(), live: s.liveAgentRecords(), owned: []), since: since, until: until, project: i["project"]?.string)
      return .text(String(decoding: (try? JSONEncoder().encode(rows)) ?? Data("[]".utf8), as: UTF8.self))
    },
    // An agent's official hooks say what it is doing (`ClairClaudeHooks`); `parent` is the calling terminal,
    // filled from CLAIR_TERMINAL_KEY by the IPC layer. Display state only, so it needs no approval.
    cmd("agent.report", "エージェントの状態を報告", .read,
        params: [
          CommandParam("state", .string, allowed: AgentReport.State.allCases.map(\.rawValue)),
          CommandParam("session", .string, required: false), CommandParam("parent", .string, required: false),
          // The reply that ended the turn; the GUI records it as the "done" notice's body.
          CommandParam("message", .string, required: false),
        ],
        palette: false,
        preflight: { s, i throws(CommandError) in
          try require(i["parent"]?.string.flatMap(s.terminal) != nil, "agent.report runs only inside a Clair terminal")
          return .read
        }) { s, i in
      let t = s.terminal(i["parent"]!.string!)!
      s.agentReports[NotificationLog.paneKey(t.project, t.pane)] = AgentReport(state: AgentReport.State(rawValue: i["state"]!.string!)!)
      // The provider session to reopen after a restart; an empty or odd id (hook could not read it) is ignored.
      if let session = i["session"]?.string, AgentProfile.isSessionID(session) {
        s.launches[t.pane]?.session = session
        // #82: a card keeps its agent's conversation, so running it again resumes it after the pane is gone.
        if let card = s.launches[t.pane]?.card, ClairTodo.isTodoFile(card),
           let text = try? String(contentsOfFile: card, encoding: .utf8) {
          let c = ClairTodo.parse(path: card, text: text)
          if c.session != session { try? c.with { $0.session = session }.save() }
        }
      }
      return .ok
    },
    cmd("tab.open", "ファイルを開く", .read, params: [CommandParam("path", .string)],
        preflight: { s, i throws(CommandError) in
          let path = i["path"]!.string!, tree = s.treePath(path)
          // A terminal of another repository than the file tree's names a file of its own one.
          // Resolved first: `../` must not lead out of it.
          let own = s.acting != nil && s.treePath(s.tabPath(path)) != nil && FileManager.default.fileExists(atPath: s.tabPath(path))
          try require(own || s.untitled.contains(s.tabPath(path)) || s.files.contains { $0.path == tree && $0.status != "D" },
                      "no file \(i["path"]!)"); return .read
        }) { s, i in
      s.openTab(i["path"]!.string!); return .ok
    },
    cmd("history.open", "チャット履歴をタブで開く", .read, params: [CommandParam("id", .string)], palette: false) { s, i in
      s.openTab(AgentHistory.tabPrefix + i["id"]!.string!); return .ok
    },
    // #68: since/until are local days (until inclusive); default is today. Replies are JSON text, no message bodies.
    cmd("history.list", "チャット履歴を一覧", .read,
        params: [CommandParam("since", .string, required: false), CommandParam("until", .string, required: false),
                 CommandParam("project", .string, required: false),
                 CommandParam("provider", .string, required: false, allowed: ["claude", "codex", "opencode"]),
                 CommandParam("query", .string, required: false), CommandParam("limit", .int, required: false)],
        palette: false,
        preflight: { _, i throws(CommandError) in
          for key in ["since", "until"] { if let d = i[key]?.string { try require(historyDay(d) != nil, "\(key) is not YYYY-MM-DD") } }
          try require(historyPeriod(i) != nil, "since is after until")
          return .read
        }) { _, i in
      let period = historyPeriod(i)!
      let provider: AgentHistory.Provider? = i["provider"]?.string.map { ["claude": .claude, "codex": .codex, "opencode": .opencode][$0]! }
      // ponytail: scans provider files synchronously (mtime-filtered first); cache via AgentHistoryStore if a wide range is slow.
      let rows = AgentHistory.filter(
        // A chat still going after `until` was written after it: load by mtime from `since` on, filter by overlap.
        AgentHistoryReader.load(period: DateInterval(start: period.start, end: .distantFuture)), period: period, project: i["project"]?.string, provider: provider,
        query: i["query"]?.string ?? "", limit: i["limit"]?.int ?? 50)
      return .text(todoJSON(rows.map(\.listJSON)))
    },
    // #70: agents edit `~/.clair/todo` through these instead of writing the files; replies are JSON text.
    cmd("todo.list", "TODO 一覧", .read, params: [CommandParam("done", .bool, required: false)], palette: false) { _, i in
      .text(todoJSON(ClairTodo.list().filter { t in i["done"]?.bool.map { $0 == t.done } ?? true }.map(\.json)))
    },
    // ADR-0045: a request's conversation in the Mate column, with the keyboard. User-only: what is on screen is the person's.
    cmd("mate.open", "Mate の会話を開く", .read, ai: false, params: [CommandParam("path", .string)], palette: false,
        preflight: { _, i throws(CommandError) in
          try require(ClairTodo.isTodoFile(i["path"]!.string!), "path is not a card under ~/.clair/todo"); return .read
        }) { s, i in
      s.openMate(URL(fileURLWithPath: i["path"]!.string!).standardizedFileURL.path)
      return .ok
    },
    // Its own command, never `pane.close`: that one ends the shell of the pane the tree has focused.
    cmd("mate.close", "会話を閉じる", .read, ai: false, palette: false,
        preflight: { s, _ throws(CommandError) in try require(s.mate != nil, "no conversation"); return .read }) { s, _ in
      s.recordClosed(nil, file: s.mate); s.rememberMateView(); s.mate = nil; s.mateKeyboard = false
      return .ok
    },
    // A file a Mate made, as it reads, in a preview pane, or in the editor (`edit`; by its type when left out,
    // `readsAsPreview`). `focus=false`: a Mate opened it, and the keyboard stays where the owner has it. User-only like `file.preview`: a page runs its JavaScript.
    cmd("mate.preview", "Mate のファイルをプレビュー", .read, ai: false, params: [CommandParam("path", .string), CommandParam("edit", .bool, required: false), CommandParam("focus", .bool, required: false)], palette: false,
        preflight: { _, i throws(CommandError) in
          try require(WorkbenchProject.normalizedFile(i["path"]!.string!) != nil, "not a file \(i["path"]!.string!)"); return .read
        }) { s, i in
      openMateFile(&s, WorkbenchProject.normalizedFile(i["path"]!.string!)!, edit: i["edit"]?.bool ?? !readsAsPreview(i["path"]!.string!), focus: i["focus"]?.bool != false)
    },
    // 他の Mate の依頼の会話を読む: カードの `session` の記録から、発言(あなたと Mate の文章)だけを古い順に返す。
    cmd("mate.thread", "Mate の依頼の会話を読む", .read, params: [CommandParam("path", .string)], palette: false) { _, i throws(CommandError) in
      let path = i["path"]!.string!
      guard ClairTodo.isTodoFile(path), let text = try? String(contentsOfFile: path, encoding: .utf8) else {
        throw CommandError(.invalidInput, "path is not a card under ~/.clair/todo")
      }
      let t = ClairTodo.parse(path: path, text: text)
      guard let session = t.session, let file = AgentHistoryReader.claudeTranscript(session: session) else {
        throw CommandError(.preconditionFailed, "the card has no conversation yet")
      }
      let turns = AgentHistory.chatItems(AgentHistoryReader.chat(file: file)?.messages ?? []).compactMap { item -> [String: String]? in
        guard case .message(let m) = item else { return nil }
        return ["role": m.role, "text": m.text]
      }
      return .text(todoJSON(["title": t.title, "turns": turns]))
    },
    cmd("todo.add", "TODO を追加", .additive,
        params: [CommandParam("title", .string), CommandParam("priority", .int, required: false),
                 CommandParam("due", .string, required: false), CommandParam("body", .string, required: false),
                 CommandParam("project", .string, required: false), CommandParam("parent", .string, required: false)],
        palette: false,
        preflight: { s, i throws(CommandError) in
          try require(!i["title"]!.string!.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "title is empty")
          if let why = ClairTodo.invalid(priority: i["priority"]?.int, due: i["due"]?.string) { throw CommandError(.invalidInput, why) }
          try requireProject(s, i)
          return .additive
        }) { s, i throws(CommandError) in
      let title = i["title"]!.string!
      let project = i["project"]?.string.flatMap { $0.isEmpty ? nil : $0 } ?? s.callerProject(i["parent"]?.string)
      var t = ClairTodo.forLater(path: ClairTodo.newPath(title: title), title: title, project: project)
      t.priority = i["priority"]?.int ?? 2
      t.due = i["due"]?.string.flatMap { $0.isEmpty ? nil : $0 }
      return try todoSave(t, appendBody: i["body"]?.string)
    },
    // ADR-0042: an agent without a card (a child, a hand-started `claude`) gets one, so it can ask and report like a card's agent.
    cmd("todo.attach", "カードを付ける", .additive,
        params: [CommandParam("title", .string), CommandParam("parent", .string, required: false)], palette: false,
        preflight: { s, i throws(CommandError) in
          try require(i["parent"]?.string.flatMap { s.terminal($0) ?? s.chat($0) } != nil, "todo.attach works only from a Clair terminal or chat")
          try require(!i["title"]!.string!.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "title is empty")
          return .additive
        }) { s, i throws(CommandError) in
      let key = i["parent"]!.string!, pane = (s.terminal(key) ?? s.chat(key))!
      let own = s.attachedCards[key] ?? (s.terminal(key) == nil ? nil : s.launches[pane.pane]?.card)
      if let path = own, ClairTodo.isTodoFile(path), let text = try? String(contentsOfFile: path, encoding: .utf8) {
        return .text(todoJSON(ClairTodo.parse(path: path, text: text).json))
      }
      let title = i["title"]!.string!
      var t = ClairTodo(path: ClairTodo.newPath(title: title), title: title, priority: 2, due: nil)
      t.project = s.callerProject(key)
      t.agent = key
      let result = try todoSave(t, appendBody: nil)
      s.attachedCards[key] = t.path
      return result
    },
    cmd("todo.update", "TODO を更新", .write,
        params: [CommandParam("path", .string), CommandParam("title", .string, required: false),
                 CommandParam("priority", .int, required: false), CommandParam("due", .string, required: false),
                 CommandParam("done", .bool, required: false), CommandParam("appendBody", .string, required: false),
                 CommandParam("branch", .string, required: false), CommandParam("pr", .string, required: false),
                 CommandParam("agent", .string, required: false), CommandParam("project", .string, required: false),
                 CommandParam("result", .string, required: false), CommandParam("note", .string, required: false),
                 CommandParam("checked", .string, required: false), CommandParam("output", .string, required: false),
                 CommandParam("pending", .string, required: false), CommandParam("worktree", .string, required: false),
                 CommandParam("archived", .bool, required: false), CommandParam("later", .bool, required: false)],
        palette: false,
        preflight: { s, i throws(CommandError) in
          if let why = ClairTodo.invalid(priority: nil, due: nil, result: i["result"]?.string) { throw CommandError(.invalidInput, why) }
          try requireProject(s, i)
          try require(ClairTodo.isTodoFile(i["path"]!.string!), "no TODO file \(i["path"]!.string!) in ~/.clair/todo")
          if let title = i["title"]?.string { try require(!title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "title is empty") }
          if let why = ClairTodo.invalid(priority: i["priority"]?.int, due: i["due"]?.string) { throw CommandError(.invalidInput, why) }
          return .write
        }) { s, i throws(CommandError) in
      let path = i["path"]!.string!
      guard let text = try? String(contentsOf: URL(fileURLWithPath: path), encoding: .utf8) else { throw CommandError(.preconditionFailed, "cannot read \(path)") }
      // Archiving a card ends the agent Clair started for it (owner, 2026-12-15): its pane closes, the GUI ends the shell.
      if i["archived"]?.bool == true, let key = s.archivedAgent(path: path, text: text) { s.closeTerminal(key) }
      let t = ClairTodo.parse(path: path, text: text).with { t in
        if let v = i["title"]?.string { t.title = v }
        if let v = i["priority"]?.int { t.priority = v }
        if let v = i["due"]?.string { t.due = v.isEmpty ? nil : v }  // due="" clears it
        if let v = i["done"]?.bool { t.finish(v) }
        t.put(archived: i["archived"]?.bool, later: i["later"]?.bool)
        // "" clears a card key.
        func text(_ k: String) -> String?? { i[k]?.string.map { $0.isEmpty ? nil : $0 } }
        if let v = text("branch") { t.branch = v }
        if let v = text("pr") { t.pr = v }
        if let v = text("agent") { t.agent = v }
        if let v = text("project") { t.project = v }
        if let v = text("result") {
          t.result = v
          t.doneAt = v.map { _ in ISO8601DateFormatter().string(from: .now) }  // when a done card leaves the board
        }
        if let v = text("note") { t.note = v }
        if let v = text("checked") { t.checked = v }
        if let v = text("output") { t.output = v }
        if let v = text("pending") { t.pending = v }
        if let v = text("worktree") { t.worktree = v }
        if text("pr") != nil { t.ci = nil }  // a new PR is read again
      }
      return try todoSave(t, appendBody: i["appendBody"]?.string)
    },
    // #82: the one entry point that starts a card's agent; GUI-only, so any other caller gets the approval card.
    // `message`: the owner's next words on a finished thread (ADR-0044), sent with the resumed conversation.
    cmd("todo.run", "カードの agent を起動", .write, ai: false,
        params: [CommandParam("path", .string), CommandParam("message", .string, required: false),
                 // 2026-12-16 owner request: the Mate box's model and effort, passed on to agent.launch (validated there).
                 CommandParam("model", .string, required: false), CommandParam("effort", .string, required: false)], palette: false,
        preflight: { _, i throws(CommandError) in
          try require(ClairTodo.isTodoFile(i["path"]!.string!), "no TODO file \(i["path"]!.string!) in ~/.clair/todo")
          return .write
        }) { s, i throws(CommandError) in
      let path = i["path"]!.string!
      try s.runTodo(path: path, message: i["message"]?.string, model: i["model"]?.string, effort: i["effort"]?.string)
      return try todoSave(ClairTodo.parse(path: path, text: (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""), appendBody: nil)
    },
    // #72: the GUI fires these (ClairWorkbenchStore.runSchedules). add/remove are user-only: an agent must not
    // schedule itself to run later.
    cmd("schedule.list", "スケジュール一覧", .read, palette: false) { _, _ in
      .text(todoJSON(ClairSchedule.load().map(\.json)))
    },
    cmd("schedule.add", "スケジュールを追加", .additive, ai: false,
        params: [CommandParam("time", .string), CommandParam("days", .string, required: false),
                 CommandParam("project", .string), CommandParam("prompt", .string),
                 CommandParam("profile", .string, required: false, allowed: AgentProfile.all.map(\.id)),
                 CommandParam("key", .string, required: false), CommandParam("catchUp", .bool, required: false)],
        palette: false,
        preflight: { s, i throws(CommandError) in
          try require(ClairSchedule.parseTime(i["time"]!.string!) != nil, "time is not HH:MM")
          try require(ClairSchedule.parseDays(i["days"]?.string ?? "") != nil, "days is weekdays, daily or mon,tue,…")
          try require(s.projects.contains { $0.name == i["project"]!.string! }, "no project \(i["project"]!.string!)")
          try require((i["profile"] == nil) != (i["key"] == nil), "give exactly one of profile or key")
          try require(!i["prompt"]!.string!.isEmpty, "prompt is empty")
          return .additive
        }) { _, i in
      let t = ClairSchedule.parseTime(i["time"]!.string!)!
      let new = ClairSchedule(
        id: String(UUID().uuidString.prefix(8)).lowercased(), days: ClairSchedule.parseDays(i["days"]?.string ?? "")!,
        hour: t.hour, minute: t.minute, project: i["project"]!.string!, profile: i["profile"]?.string, key: i["key"]?.string,
        prompt: i["prompt"]!.string!, catchUp: i["catchUp"]?.bool ?? false, lastRun: Date())
      ClairSchedule.save(ClairSchedule.load() + [new])
      new.approve()  // user-only command: the user made it
      return .text(todoJSON(new.json))
    },
    cmd("schedule.remove", "スケジュールを削除", .write, ai: false, params: [CommandParam("id", .string)], palette: false,
        preflight: { _, i throws(CommandError) in
          try require(ClairSchedule.load().contains { $0.id == i["id"]!.string! }, "no schedule \(i["id"]!.string!)")
          return .write
        }) { _, i in
      ClairSchedule.save(ClairSchedule.load().filter { $0.id != i["id"]!.string! })
      return .ok
    },
    cmd("tab.activate", "タブを切り替え", .read, params: [CommandParam("path", .string)],
        preflight: { s, i throws(CommandError) in
          try require(s.tabs.contains(s.tabPath(i["path"]!.string!)), "no tab \(i["path"]!)"); return .read
        }) { s, i in
      s.selectTab(.file(s.tabPath(i["path"]!.string!)))
      return .ok
    },
    cmd("tab.next", "次のタブ", .read, shortcut: "⌃⌘→") { s, _ in s.cycleTab(1); return .ok },
    cmd("tab.previous", "前のタブ", .read, shortcut: "⌃⌘←") { s, _ in s.cycleTab(-1); return .ok },
    cmd("diff.open", "差分を開く", .read,
        params: [CommandParam("path", .string), CommandParam("staged", .bool), CommandParam("untracked", .bool),
                 CommandParam("against", .string, required: false), CommandParam("proposal", .string, required: false),
                 CommandParam("root", .string, required: false)],
        palette: false,
        preflight: { s, i throws(CommandError) in
          for path in [i["path"]!.string!] + [i["against"]?.string].compactMap({ $0 }) {
            try require(!path.isEmpty && !path.hasPrefix("/") && !path.split(separator: "/").contains(".."), "invalid diff path")
          }
          // A proposal's text only ever lives in Clair's own proposal folder (ADR-0022).
          if let proposal = i["proposal"]?.string { try require(ClaudeIDE.isProposal(proposal), "invalid proposal path") }
          try require(s.projects.contains { $0.path == i["root"]?.string ?? s.root }, "no such Project")
          return .read
        }) { s, i in
      s.openDiff(s.diffTab(i))
      return .ok
    },
    cmd("diff.activate", "差分タブを切り替え", .read,
        params: [CommandParam("path", .string), CommandParam("staged", .bool), CommandParam("untracked", .bool),
                 CommandParam("against", .string, required: false), CommandParam("proposal", .string, required: false),
                 CommandParam("root", .string, required: false)],
        palette: false) { s, i in
      s.selectTab(.diff(s.diffTab(i)))
      return .ok
    },
    cmd("diff.close", "差分タブを閉じる", .write,
        params: [CommandParam("path", .string), CommandParam("staged", .bool), CommandParam("untracked", .bool),
                 CommandParam("against", .string, required: false), CommandParam("proposal", .string, required: false),
                 CommandParam("root", .string, required: false)],
        palette: false) { s, i in
      let target = s.diffTab(i)
      if s.diffTabs.contains(target) { s.recordClosed(.diff(target)) }
      s.closeDiff(target)
      return .ok
    },
    // Pops the newest closed tab; entries whose file is gone are dropped on the way.
    cmd("tab.reopenClosed", "閉じたタブを再度開く", .additive, shortcut: "⌘⇧T",
        preflight: { s, _ throws(CommandError) in
          try require(!s.closedTabs.isEmpty, "no closed tab"); return .additive
        }) { s, _ in
      while let entry = s.closedTabs.popLast() {
        defer {  // a terminal or a chat works in the folder it was closed in
          if let tab = entry.tab, s.sessionPanes.contains(s.tree.focused), s.homes[s.tree.focused] == nil,
            let p = s.projects.first(where: { $0.name == entry.project })
          {
            switch tab { case .terminal, .chat: s.homes[s.tree.focused] = WorkbenchState.terminalKey(p.path, s.tree.focused); default: break }
          }
        }
        func exists(_ path: String) -> Bool {
          s.keepsVirtualTab(path) || s.files.contains { $0.path == path && $0.status != "D" }
            || (path.hasPrefix("/") && FileManager.default.fileExists(atPath: path))
        }
        s.panesClosed = false; s.mateKeyboard = false
        switch entry.tab {
        case .file(let path):
          guard exists(path) else { continue }
          if entry.file != nil {  // a split editor: split again beside the editor that stays
            s.pinEditors()
            s.tree.focus(s.tree.split(s.tree.focused, .horizontal, kind: .editor))
            s.autoEqualize()
          }
          s.openTab(path)
        case .diff(let target): s.openDiff(target)
        case .terminal:
          s.tree.splitFocused(.horizontal, kind: .terminal); s.autoEqualize()
          if let agent = entry.agent { s.launches[s.tree.focused] = agent }
        case .graph: s.tree.splitFocused(.horizontal, kind: .graph); s.autoEqualize()
        case .preview(let was):
          guard let file = entry.file, exists(file) else { continue }
          s.tree.splitFocused(.horizontal, kind: .preview); s.autoEqualize()
          if s.artifacts.remove(was) != nil { s.artifacts.insert(s.tree.focused) }
          s.previews[s.tree.focused] = file
        case .chat:  // the GUI resumes its process when the person reopened it (`performFromUI`)
          guard let chat = entry.file else { continue }
          if let open = s.chats.first(where: { $0.value == chat })?.key { s.tree.focus(open); return .ok }
          s.tree.splitFocused(.horizontal, kind: .chat); s.autoEqualize()
          s.chats[s.tree.focused] = chat
        case nil:
          guard let card = entry.file, FileManager.default.fileExists(atPath: card) else { continue }  // was a card when opened
          s.openMate(card)
        }
        return .ok
      }
      return .ok
    },
    cmd("tab.reorder", "タブを並べ替え", .read,
        params: [CommandParam("source", .string), CommandParam("target", .string)], palette: false,
        preflight: { s, i throws(CommandError) in
          try require(s.titlebarTabs.contains { $0.dragID == i["source"]!.string! }, "no source tab")
          try require(s.titlebarTabs.contains { $0.dragID == i["target"]!.string! }, "no target tab")
          return .read
        }) { s, i in
      let tabs = s.titlebarTabs
      s.moveTab(tabs.first { $0.dragID == i["source"]!.string! }!, to: tabs.first { $0.dragID == i["target"]!.string! }!)
      return .ok
    },
    // Drag-reorder: moves `path` into `target`'s slot.
    cmd("tab.move", "タブを移動", .read, params: [CommandParam("path", .string), CommandParam("target", .string)],
        preflight: { s, i throws(CommandError) in
          try require([i["path"]!.string!, i["target"]!.string!].map(s.tabPath).allSatisfy(s.tabs.contains), "no tab"); return .read
        }) { s, i in
      s.moveTab(.file(s.tabPath(i["path"]!.string!)), to: .file(s.tabPath(i["target"]!.string!))); return .ok
    },
    // Omitted `path` means the active tab. A dirty tab discards its buffer → destructive.
    cmd("tab.close", "タブを閉じる", .write, params: [CommandParam("path", .string, required: false)],
        preflight: { s, i throws(CommandError) in
          let p = i["path"]?.string.map(s.tabPath) ?? s.active
          try require(p.map(s.tabs.contains) ?? false, "no tab to close")
          return s.dirty.contains(p!) ? .destructive : .write
        }) { s, i in
      s.closeFileTab(i["path"]?.string.map(s.tabPath) ?? s.active!)
      return .ok
    },
    cmd("file.save", "保存", .write, shortcut: "⌘S",
        preflight: { s, _ throws(CommandError) in try require(s.active != nil, "no active file"); return .write }) { s, _ in
      s.dirty.remove(s.active!); return .ok  // ponytail: dirty flag only; real buffer write lands with V04/V05 file binding.
    },
    // The `name` every other project.* command takes (the folder name, not the shown label), and the active one.
    cmd("project.list", "プロジェクト一覧", .read, palette: false) { s, _ in .projects(active: s.project, projects: s.projects) },
    // What is chosen on the left is the person's: an agent works in its own terminal's folder (ADR-0046).
    cmd("project.switch", "プロジェクトを切り替え", .read, ai: false, params: [CommandParam("name", .string)],
        preflight: { s, i throws(CommandError) in
          try require(s.projects.contains { $0.name == i["name"]!.string! }, "no project \(i["name"]!)"); return .read
        }) { s, i in s.switchProject(to: s.projects.first { $0.name == i["name"]!.string! }!, scanFiles: false); return .ok },
    // Takes a folder off the list. Its files stay open; a terminal works in a listed folder, so those are closed first.
    cmd("project.close", "プロジェクトを閉じる", .write, ai: false, params: [CommandParam("name", .string)],
        preflight: { s, i throws(CommandError) in
          let name = i["name"]!.string!
          try require(s.projects.contains { $0.name == name }, "no project \(name)")
          try require(s.projects.count > 1, tr("最後の Project は閉じられません"))
          try require(!s.sessionPanes.contains { s.home(ofPane: $0)?.name == name }, tr("%@ のターミナルを閉じてください", name))
          return .write
        }) { s, i in
      let name = i["name"]!.string!
      if name == s.project { s.switchProject(to: s.projects.first { $0.name != name }!, scanFiles: false) }
      s.projects.removeAll { $0.name == name }
      s.forget(name)
      return .ok
    },
    // Tab-group chrome: shown name and colour, persisted with the Project. Empty label restores the folder name.
    cmd("project.rename", "プロジェクト名を変更", .write, ai: false, params: [CommandParam("name", .string), CommandParam("label", .string)],
        palette: false,
        preflight: { s, i throws(CommandError) in
          try require(s.projects.contains { $0.name == i["name"]!.string! }, "no project \(i["name"]!)"); return .write
        }) { s, i in
      let label = i["label"]!.string!.trimmingCharacters(in: .whitespacesAndNewlines)
      let idx = s.projects.firstIndex { $0.name == i["name"]!.string! }!
      s.projects[idx].label = label.isEmpty || label == s.projects[idx].name ? nil : label
      return .ok
    },
    cmd("project.setColor", "プロジェクトの色を変更", .write, ai: false, params: [CommandParam("name", .string), CommandParam("color", .string)],
        palette: false,
        preflight: { s, i throws(CommandError) in
          try require(s.projects.contains { $0.name == i["name"]!.string! }, "no project \(i["name"]!)")
          let color = i["color"]!.string!
          try require(["blue", "green", "amber", "red", "purple", "gray"].contains(color) || color.wholeMatch(of: /#[0-9a-fA-F]{6}/) != nil,
                      "unknown color \(i["color"]!)")
          return .write
        }) { s, i in
      s.projects[s.projects.firstIndex { $0.name == i["name"]!.string! }!].color = i["color"]!.string!
      return .ok
    },
    // ai: false — like project.open, an agent must not widen the readable file system on its own.
    cmd("project.addFolder", "プロジェクトにフォルダを追加", .additive, ai: false,
        params: [CommandParam("name", .string), CommandParam("path", .string)], palette: false,
        preflight: { s, i throws(CommandError) in
          guard let p = s.projects.first(where: { $0.name == i["name"]!.string! }) else { throw CommandError(.preconditionFailed, "no project \(i["name"]!)") }
          guard let path = WorkbenchProject.normalized(i["path"]!.string!) else { throw CommandError(.preconditionFailed, "not a directory \(i["path"]!)") }
          // Nested either way would list the same files twice.
          for other in [p.path] + (p.folders ?? []) {
            try require(path != other && !path.hasPrefix(other + "/") && !other.hasPrefix(path + "/"), tr("%@ は既にこの Project に含まれています", path))
          }
          return .additive
        }) { s, i in
      let idx = s.projects.firstIndex { $0.name == i["name"]!.string! }!
      s.projects[idx].folders = (s.projects[idx].folders ?? []) + [WorkbenchProject.normalized(i["path"]!.string!)!]
      s.filesCache[s.projects[idx].name] = nil
      return .ok
    },
    cmd("project.removeFolder", "プロジェクトからフォルダを外す", .write, ai: false,
        params: [CommandParam("name", .string), CommandParam("path", .string)], palette: false,
        preflight: { s, i throws(CommandError) in
          let p = s.projects.first { $0.name == i["name"]!.string! }
          try require(p?.folders?.contains(i["path"]!.string!) == true, "not an added folder \(i["path"]!)")
          return .write
        }) { s, i in
      let idx = s.projects.firstIndex { $0.name == i["name"]!.string! }!
      let p = s.projects[idx], prefix = WorkbenchFiles.relative(i["path"]!.string!, from: p.path) + "/"
      s.projects[idx].folders?.removeAll { $0 == i["path"]!.string! }
      s.filesCache[p.name] = nil
      if p.name == s.project { s.files.removeAll { $0.path.hasPrefix(prefix) } }  // its open files stay open
      return .ok
    },
    // ai: false — an agent must not widen the readable file system on its own.
    cmd("project.open", "フォルダをプロジェクトとして開く", .additive, ai: false, params: [CommandParam("path", .string)],
        preflight: { _, i throws(CommandError) in
          try require(WorkbenchProject.normalized(i["path"]!.string!) != nil, "not a directory \(i["path"]!)"); return .additive
        }) { s, i in
      let path = WorkbenchProject.normalized(i["path"]!.string!)!
      s.openProject(WorkbenchProject(name: URL(fileURLWithPath: path).lastPathComponent, path: path)); return .ok
    },
    // The status bar's repository button (ADR-0046): what the file tree, search and Git show.
    cmd("palette.projects", "リポジトリを選ぶ", .read, ai: false) { s, _ in s.palette = .projects; return .ok },
    // ⌘⇧N: the GUI shows the folder picker and answers with `project.open` (ClairWorkbenchStore.run); nothing to change here.
    cmd("project.choose", "フォルダを選んでプロジェクトを開く", .read, ai: false, shortcut: "⌘⇧N") { _, _ in .ok },
    // ⌘N, as in VS Code: an empty `Untitled-N` tab beside the active file (else at the Project root), focused and
    // with nothing on disk; the GUI gives it an empty buffer and asks for a name on its first ⌘S.
    cmd("file.new", "新しいファイル", .read, ai: false, shortcut: "⌘N",
        preflight: { s, _ throws(CommandError) in
          try require(s.projects.contains { $0.name == s.project }, "no project"); return .read
        }) { s, _ in
      s.openUntitled()
      let path = s.active!
      s.selectTab(.file(path))  // focus the editor even when ⌘N came from a terminal
      return .ok
    },
    // MCP may navigate only within a Project already open in Clair. The user's CLI keeps its wider file-open behavior.
    cmd("file.open", "パスからファイルを開く", .additive,
        // `wait`: `clair open --wait` ($VISUAL, git's editor) waits on the tab, so a Mate's call still opens one.
        params: [CommandParam("path", .string), CommandParam("line", .int, required: false), CommandParam("column", .int, required: false),
                 CommandParam("wait", .bool, required: false), CommandParam("mode", .string, required: false, allowed: ["edit", "preview"])],
        palette: false,
        preflight: { _, i throws(CommandError) in
          let path = i["path"]!.string!
          guard let file = WorkbenchProject.normalizedFile(path) else { throw CommandError(.preconditionFailed, "not a file \(path)") }
          try require(i["line"]?.int.map { $0 >= 1 } ?? true, "line must be 1 or more")
          try require(i["column"]?.int.map { $0 >= 0 } ?? true, "column must be 0 or more")
          let preview = i["mode"]?.string == "preview"
          try require(!preview || i["wait"]?.bool != true, "wait needs mode=edit")
          // The page runs its JavaScript. An IPC call never gets here with one: `openingMode` makes it a `file.preview`.
          return preview && HTMLTools.isHTML(file) ? .write : .additive
        }) { s, i in
      let file = WorkbenchProject.normalizedFile(i["path"]!.string!)!, mode = i["mode"]?.string
      if mode == "preview", !MarkdownPreview.isMarkdown(file) { return openMatePreview(&s, file) }
      s.openFile(file)
      // `wait`: someone is waiting for what the owner writes. Without either, Markdown keeps how it was last shown.
      if mode == "edit" || i["wait"]?.bool == true { s.showSource(s.active) }
      else if mode == "preview", let tab = s.active { s.markdownSource.remove(tab) }
      return .ok
    },
    cmd("file.isOpen", "ファイルがタブで開いているか", .read, params: [CommandParam("path", .string)], palette: false) { s, i in
      .text(WorkbenchProject.normalizedFile(i["path"]!.string!).map { s.isOpen($0) ? "open" : "closed" } ?? "closed")
    },
    // Terminal agents may request this with `clair preview`; the CLI gate asks before executing HTML/JS.
    // `.write` so an agent's call waits on a card (the page runs JavaScript) unless the owner auto-approves it (ADR-0027).
    cmd("file.preview", "HTML をプレビュー", .write,
        params: [CommandParam("path", .string), CommandParam("project", .string, required: false), CommandParam("parent", .string, required: false)], palette: false,
        preflight: { s, i throws(CommandError) in
          let path = i["path"]!.string!
          guard let file = WorkbenchProject.normalizedFile(path) else { throw CommandError(.preconditionFailed, "not a file \(path)") }
          try require(file.lowercased().hasSuffix(".html") || file.lowercased().hasSuffix(".htm"), tr("HTML ファイルを指定してください"))
          _ = try previewHome(s, i)
          return .write
        }) { s, i throws(CommandError) in
      let path = WorkbenchProject.normalizedFile(i["path"]!.string!)!
      return try inPreviewHome(&s, i) { s in
        // Already previewing this file: only reload it — no tab open, no focus or layout change.
        if let open = s.tree.leaves.first(where: { $0.kind == .preview && s.previews[$0.id] == path }) {
          s.previewReloads[open.id, default: 0] += 1
          return .ok
      }
      // A tab of this Project even when another open Project owns the file: never switch to its owner.
      s.openTab(path)
      guard let active = s.active, let editor = s.tree.leaves.first(where: { $0.kind == .editor }) else { return .ok }
      if let preview = s.tree.leaves.first(where: { $0.kind == .preview && s.previews[$0.id] == active }) {
        if s.tree.maximized != nil { s.tree.toggleMaximize() }
        s.tree.focus(preview.id)
        return .pane(preview.id)
      }
      let id = s.addHTMLPreviewPane(beside: editor.id)
      s.previews[id] = active
      s.tree.focus(id)
      return .pane(id)
      }
    },
    // ADR-0033: HTML tools — 標準 (shipped) + マイツール (`~/.clair/tools`), each opened as a pane showing only its page.
    cmd("tool.list", "HTML ツール一覧", .read, palette: false) { _, _ in
      .text(todoJSON(HTMLTools.list().map { ["name": $0.name, "path": $0.path, "builtin": $0.builtin] as [String: Any] }))
    },
    // `.write` like `file.preview`: an agent's call waits on a card unless the owner auto-approves it.
    cmd("tool.add", "HTML ツールを追加", .write,
        params: [CommandParam("path", .string), CommandParam("open", .bool, required: false), CommandParam("project", .string, required: false),
                 CommandParam("parent", .string, required: false)], palette: false,
        preflight: { s, i throws(CommandError) in
          let path = i["path"]!.string!
          try require(HTMLTools.isHTML(path), tr("HTML ファイルを指定してください"))
          try require(WorkbenchProject.normalizedFile(path) != nil, "not a file \(path)")
          if i["open"]?.bool != false { _ = try previewHome(s, i) }
          return .write
        }) { s, i throws(CommandError) in
      let copy: String
      do { copy = try HTMLTools.add(WorkbenchProject.normalizedFile(i["path"]!.string!)!) } catch {
        throw CommandError(.preconditionFailed, error.localizedDescription)
      }
      if i["open"]?.bool == false { return .text(copy) }
      return try inPreviewHome(&s, i) { openToolPane(&$0, copy) }
    },
    cmd("tool.gallery", "HTML ツールの一覧を開く", .read, ai: false) { s, _ in
      s.openTab(HTMLTools.galleryTab)
      return .ok
    },
    cmd("tool.open", "HTML ツールを開く", .write,
        params: [CommandParam("name", .string), CommandParam("project", .string, required: false), CommandParam("parent", .string, required: false)], palette: false,
        preflight: { s, i throws(CommandError) in
          try require(HTMLTools.find(i["name"]!.string!) != nil, "no HTML tool \(i["name"]!.string!)")
          _ = try previewHome(s, i)
          return .write
        }) { s, i throws(CommandError) in
      let path = HTMLTools.find(i["name"]!.string!)!.path
      return try inPreviewHome(&s, i) { openToolPane(&$0, path) }
    },
    // ADR-0025: the file browser — Finder's column view as an editor tab (`finder:<folder>`), any folder on disk.
    cmd("finder.open", "ファイルブラウザを開く", .read, ai: false, params: [CommandParam("path", .string, required: false)],
        shortcut: "⌥⌘B",
        preflight: { _, i throws(CommandError) in
          if let raw = i["path"]?.string { try require(FileBrowser.isFolder(FileBrowser.expand(raw)), "not a folder \(raw)") }
          return .read
        }) { s, i in
      let folder = i["path"]?.string.map(FileBrowser.expand) ?? s.current?.path ?? NSHomeDirectory()
      s.openTab(s.tabs.first { FileBrowser.root(tab: $0) == folder } ?? FileBrowser.tabPath(folder))
      s.browserNavigationGeneration += 1
      return .ok
    },
    // `clair reveal <path>`: an agent shows the user a file (or folder) selected in its folder. Shows only — nothing is
    // read back — so it needs no approval; the active browser tab moves there, else one opens.
    cmd("finder.reveal", "ファイルブラウザで表示", .additive, params: [CommandParam("path", .string)], palette: false,
        preflight: { _, i throws(CommandError) in
          try require(FileManager.default.fileExists(atPath: FileBrowser.expand(i["path"]!.string!)), "no such item \(i["path"]!)")
          return .additive
        }) { s, i in
      let path = FileBrowser.expand(i["path"]!.string!)
      let folder = (path as NSString).deletingLastPathComponent
      let tab = s.active.flatMap { FileBrowser.root(tab: $0) != nil ? $0 : nil }
        ?? s.tabs.first { FileBrowser.root(tab: $0) == folder } ?? FileBrowser.tabPath(folder)
      s.openTab(tab)
      s.browserReveal = FileBrowserReveal(tab: tab, folder: folder, select: path, seq: (s.browserReveal?.seq ?? 0) + 1)
      return .ok
    },
    cmd("finder.selection", "ファイルブラウザの選択を取得", .read, palette: false,
        preflight: { s, _ throws(CommandError) in
          try require(s.active.flatMap(FileBrowser.root(tab:)) != nil && s.browserContext != nil, "no file browser tab is active")
          return .read
        }) { s, _ in
      let enc = JSONEncoder(); enc.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
      return .text(String(decoding: (try? enc.encode(s.browserContext!)) ?? Data(), as: UTF8.self))
    },
    // An agent proposes how to reorganise a folder; the user applies or rejects it in a tab. Proposing changes
    // nothing on disk, so it needs no approval; the answer is read with finder.proposal (or `clair finder wait`).
    cmd("finder.propose", "ファイル操作を提案", .additive,
        params: [CommandParam("folder", .string), CommandParam("ops", .string)], palette: false,
        preflight: { _, i throws(CommandError) in
          _ = try FileProposal.validate(i["ops"]!.string!, folder: i["folder"]!.string!); return .additive
        }) { s, i in
      let v = try! FileProposal.validate(i["ops"]!.string!, folder: i["folder"]!.string!)
      let id = String(UUID().uuidString.lowercased().prefix(8))
      let proposal = FileProposal(id: id, folder: v.folder, ops: v.ops)
      s.fileProposals[id] = proposal
      s.openTab(proposal.tabPath)
      return .text(id)
    },
    cmd("finder.proposal", "提案の結果を取得", .read, params: [CommandParam("id", .string)], palette: false,
        preflight: { s, i throws(CommandError) in try require(s.fileProposals[i["id"]!.string!] != nil, "no proposal \(i["id"]!)"); return .read }) { s, i in
      .text(s.fileProposals[i["id"]!.string!]!.report)
    },
    // ADR-0030: an agent asks the owner about a card. Asking changes nothing but the card's ask.json, so no approval;
    // the answers come back typed into the asker's pane (`parent`, set by the IPC layer).
    cmd("ask.post", "判断シートで質問", .additive,
        params: [CommandParam("card", .string), CommandParam("questions", .string),
                 CommandParam("parent", .string, required: false)], palette: false,
        preflight: { s, i throws(CommandError) in
          let card = i["card"]!.string!
          try require(ClairTodo.isTodoFile(card), "no TODO file \(card) in ~/.clair/todo")
          // Only the card's own agent asks, and never over another asker's open sheet.
          let caller = i["parent"]?.string
          try require(caller.map { s.cardAgent($0, path: card) } == true, "only the card's own agent can ask about \(card)")
          if let open = DecisionSheet.load(card: card), open.state == .pending, open.asker != caller {
            throw CommandError(.preconditionFailed, "another agent's sheet on \(card) is still unanswered")
          }
          _ = try DecisionSheet.validate(i["questions"]!.string!, card: card)
          return .additive
        }) { s, i throws(CommandError) in
      let card = i["card"]!.string!
      var sheet = try DecisionSheet.validate(i["questions"]!.string!, card: card)
      sheet.asker = i["parent"]?.string
      do { try sheet.save(card: card) } catch { throw CommandError(.preconditionFailed, error.localizedDescription) }
      s.decisionSheetVersion += 1
      return .text("判断シートを出しました。回答は1問ずつこのペインに届きます。ここでターンを終えて待ってください。")
    },
    // ADR-0041: the agent answers the owner's consult or send-back on one question; `revised` rewrites it.
    cmd("ask.reply", "判断シートの相談に返事", .additive,
        params: [CommandParam("card", .string), CommandParam("question", .string), CommandParam("text", .string),
                 CommandParam("revised", .string, required: false), CommandParam("parent", .string, required: false)], palette: false,
        preflight: { s, i throws(CommandError) in
          let card = i["card"]!.string!
          guard let sheet = DecisionSheet.load(card: card) else { throw CommandError(.preconditionFailed, "no decision sheet for \(card)") }
          try require(i["parent"]?.string.map { $0 == sheet.asker && s.cardAgent($0, path: card) } == true, "only the agent that asked can reply on \(card)")
          let q = i["question"]!.string!
          try require(sheet.state == .pending && sheet.questions.contains { $0.id == q && !$0.settled }, "no open question \(q)")
          return .additive
        }) { s, i throws(CommandError) in
      let card = i["card"]!.string!
      var sheet = DecisionSheet.load(card: card)!
      try sheet.reply(i["question"]!.string!, text: i["text"]!.string!, revised: i["revised"]?.string, card: card)
      s.decisionSheetVersion += 1
      return .text("返事を判断シートに出しました。ここでターンを終えて待ってください。")
    },
    // ADR-0041: 「この問について聞く」. The owner's words, so agents cannot call it.
    cmd("ask.consult", "判断シートで相談", .write, ai: false,
        params: [CommandParam("card", .string), CommandParam("question", .string), CommandParam("text", .string)], palette: false,
        preflight: { _, i throws(CommandError) in
          guard let sheet = DecisionSheet.load(card: i["card"]!.string!) else { throw CommandError(.preconditionFailed, "no decision sheet") }
          _ = try sheet.live(i["question"]!.string!); return .write
        }) { s, i throws(CommandError) in
      let card = i["card"]!.string!
      var sheet = DecisionSheet.load(card: card)!
      let line = try sheet.consult(i["question"]!.string!, text: i["text"]!.string!, card: card)
      s.decisionSheetVersion += 1
      let sent = sheet.asker.map { WorkbenchState.keyInput($0, line) } ?? false
      return .text(sent ? "ok" : "記録しました(質問した agent のペインが無いため、届けていません)")
    },
    // ADR-0041: 「突き返す」 with a reason, or 「それは任せる」 (`delegate`). The owner's, so agents cannot call it.
    cmd("ask.return", "判断シートの問を突き返す", .write, ai: false,
        params: [CommandParam("card", .string), CommandParam("question", .string), CommandParam("reason", .string, required: false),
                 CommandParam("delegate", .bool, required: false)], palette: false,
        preflight: { _, i throws(CommandError) in
          guard let sheet = DecisionSheet.load(card: i["card"]!.string!) else { throw CommandError(.preconditionFailed, "no decision sheet") }
          _ = try sheet.live(i["question"]!.string!); return .write
        }) { s, i throws(CommandError) in
      let card = i["card"]!.string!
      var sheet = DecisionSheet.load(card: card)!
      let line = try sheet.sendBack(i["question"]!.string!, reason: i["reason"]?.string ?? "", delegate: i["delegate"]?.bool == true, card: card)
      s.decisionSheetVersion += 1
      let sent = sheet.asker.map { WorkbenchState.keyInput($0, line) } ?? false
      return .text(sent ? "ok" : "記録しました(質問した agent のペインが無いため、届けていません)")
    },
    // 見送る: the owner sets the whole sheet aside unanswered (the asking chat already ended). The owner's, so agents
    // cannot call it; nothing is typed into the asker's pane.
    cmd("ask.dismiss", "判断シートを見送る", .write, ai: false, params: [CommandParam("card", .string)], palette: false,
        preflight: { _, i throws(CommandError) in
          try require(DecisionSheet.pending(card: i["card"]!.string!), "no pending decision sheet for \(i["card"]!.string!)"); return .write
        }) { s, i throws(CommandError) in
      let card = i["card"]!.string!
      var sheet = DecisionSheet.load(card: card)!
      try sheet.dismiss(card: card)
      s.decisionSheetVersion += 1
      return .ok
    },
    // The sheet's これで決める button: the owner's own answer, so agents cannot call it.
    cmd("ask.answer", "判断シートに回答", .write, ai: false,
        params: [CommandParam("card", .string), CommandParam("answers", .string), CommandParam("comment", .string, required: false),
                 CommandParam("notes", .string, required: false)],
        palette: false,
        preflight: { _, i throws(CommandError) in
          try require(DecisionSheet.pending(card: i["card"]!.string!), "no pending decision sheet for \(i["card"]!.string!)")
          guard let a = try? JSONDecoder().decode([String: [String]].self, from: Data(i["answers"]!.string!.utf8)) else {
            throw CommandError(.invalidInput, "answers must be JSON {question id: [option ids or text]}")
          }
          let sheet = DecisionSheet.load(card: i["card"]!.string!)!
          _ = try sheet.checked(a)
          if let n = i["notes"]?.string {
            guard let notes = try? JSONDecoder().decode([String: String].self, from: Data(n.utf8)) else {
              throw CommandError(.invalidInput, "notes must be JSON {question id: text}")
            }
            _ = try sheet.checked(notes: notes)
          }
          return .write
        }) { s, i throws(CommandError) in
      let card = i["card"]!.string!
      var sheet = DecisionSheet.load(card: card)!
      let answers = try! JSONDecoder().decode([String: [String]].self, from: Data(i["answers"]!.string!.utf8))
      let notes = i["notes"]?.string.flatMap { try? JSONDecoder().decode([String: String].self, from: Data($0.utf8)) } ?? [:]
      try sheet.answer(answers, comment: i["comment"]?.string, notes: notes, card: card)
      s.decisionSheetVersion += 1
      let ids = DecisionSheet.whole(Set(answers.keys).union(notes.keys), of: sheet)
      let sent = sheet.asker.map { WorkbenchState.keyInput($0, sheet.reply(card: card, of: ids)) } ?? false
      return .text(sent ? "ok" : "回答を記録しました(質問した agent のペインが無いため、届けていません)")
    },
    // The proposal tab's 適用 button is the approval; trash makes it destructive (the GUI passes `confirmed`).
    cmd("finder.applyProposal", "提案を適用", .write, ai: false,
        params: [CommandParam("id", .string), CommandParam("picked", .string)], palette: false,
        preflight: { s, i throws(CommandError) in
          let p = s.fileProposals[i["id"]!.string!]
          try require(p?.state == .pending, "no pending proposal \(i["id"]!)")
          let picked = FileProposal.picked(i["picked"]!.string!)
          try require(!picked.isEmpty && picked.allSatisfy { p!.ops.indices.contains($0) }, "picked must list operation indices")
          return picked.contains { p!.ops[$0].isDestructive } ? .destructive : .write
        }) { s, i in
      let id = i["id"]!.string!
      s.fileProposals[id]!.apply(FileProposal.picked(i["picked"]!.string!))
      return .text(s.fileProposals[id]!.report)
    },
    cmd("finder.rejectProposal", "提案を却下", .write, ai: false, params: [CommandParam("id", .string)], palette: false,
        preflight: { s, i throws(CommandError) in
          try require(s.fileProposals[i["id"]!.string!]?.state == .pending, "no pending proposal \(i["id"]!)"); return .write
        }) { s, i in
      s.fileProposals[i["id"]!.string!]!.state = .rejected
      return .ok
    },
    // The user's own list: agents neither read nor change it (ai: false).
    cmd("finder.addFavorite", "よく使う項目に追加", .write, ai: false, params: [CommandParam("path", .string)], palette: false,
        preflight: { _, i throws(CommandError) in
          try require(FileManager.default.fileExists(atPath: FileBrowser.expand(i["path"]!.string!)), "no such item \(i["path"]!)")
          return .write
        }) { s, i in
      let path = FileBrowser.expand(i["path"]!.string!)
      if !s.favorites.contains(path) { s.favorites.append(path) }
      return .ok
    },
    cmd("finder.removeFavorite", "よく使う項目から外す", .write, ai: false, params: [CommandParam("path", .string)], palette: false) { s, i in
      s.favorites.removeAll { $0 == i["path"]!.string! || $0 == FileBrowser.expand(i["path"]!.string!) }
      return .ok
    },
    cmd("editor.context", "現在のファイルと選択範囲を取得", .read, palette: false,
        preflight: { s, _ throws(CommandError) in
          guard let context = s.editorContext, let active = s.active, s.root != nil
          else { throw CommandError(.preconditionFailed, "no active editor context") }
          try require(context.path == active, "editor context is stale")
          return .read
        }) { s, _ in .editorContext(s.editorContext!) },
    // E17: the GUI reveals `navigation.current` after these succeed (the caret belongs to the editor).
    cmd("editor.navigateBack", "前の位置に戻る", .read, ai: false, shortcut: "⌃-",
        preflight: { s, _ throws(CommandError) in try require(s.navigation.canGoBack, tr("戻る位置がありません")); return .read }) { s, _ in
      if let to = s.navigation.back(), let file = WorkbenchProject.normalizedFile(to.path) { s.openFile(file) }
      return .ok
    },
    cmd("editor.navigateForward", "次の位置に進む", .read, ai: false, shortcut: "⌃⇧-",
        preflight: { s, _ throws(CommandError) in try require(s.navigation.canGoForward, tr("進む位置がありません")); return .read }) { s, _ in
      if let to = s.navigation.forward(), let file = WorkbenchProject.normalizedFile(to.path) { s.openFile(file) }
      return .ok
    },
    cmd("explorer.toggle", "フォルダを開閉", .read, params: [CommandParam("path", .string)]) { s, i in
      let p = i["path"]!.string!
      if !s.expanded.insert(p).inserted { s.expanded.remove(p) }
      return .ok
    },
    cmd("settings.open", "設定を開く", .read, params: [CommandParam("section", .string, required: false, allowed: WorkbenchState.sections)],
        shortcut: "⌘,") { s, i in
      s.palette = nil
      s.section = i["section"]?.string ?? ""
      s.settingsOpen = true
      if s.section != WorkbenchState.usageSection { s.sidebarHidden = false }  // it opens in the sidebar
      return .ok
    },
    // The GUI performs these after success (they touch the file system outside any Project); state is unchanged here.
    cmd("cli.install", "clair コマンドをインストール", .write, ai: false) { _, _ in .ok },
    cmd("skill.install", "Agent skill をインストール(Codex など)", .write, ai: false) { _, _ in .ok },
    cmd("cli.uninstall", "clair コマンドをアンインストール", .write, ai: false) { _, _ in .ok },
    cmd("skill.uninstall", "Agent skill をアンインストール(Codex など)", .write, ai: false) { _, _ in .ok },
    cmd("claudeEditor.install", "Claude Code の Ctrl+G で Clair を使う", .write, ai: false) { _, _ in .ok },
    cmd("claudeEditor.uninstall", "Claude Code の Ctrl+G で Clair を使わない", .write, ai: false) { _, _ in .ok },
    // ADR-0043: MCP, skills and hooks as one Claude Code plugin.
    cmd("claudePlugin.install", "Claude Code に Clair の plugin を入れる", .write, ai: false) { _, _ in .ok },
    cmd("claudePlugin.uninstall", "Claude Code から Clair の plugin を外す", .write, ai: false) { _, _ in .ok },
    cmd("settings.close", "設定を閉じる", .read) { s, _ in s.settingsOpen = false; return .ok },
    cmd("settings.set", "設定を変更", .write, ai: false,
        params: [CommandParam("key", .string, allowed: WorkbenchState.toggleKeys), CommandParam("value", .bool)]) { s, i in
      s.toggles[i["key"]!.string!] = i["value"]!.bool!; return .ok
    },
    cmd("settings.choose", "設定の選択肢を変更", .write, ai: false,
        params: [CommandParam("key", .string, allowed: WorkbenchState.choiceOptions.keys.sorted()), CommandParam("value", .string)],
        preflight: { _, i throws(CommandError) in
          let key = i["key"]?.string ?? "", v = i["value"]?.string ?? ""
          try require(WorkbenchState.isValidChoice(key, v), tr("%@ に %@ は選べません", key, v))
          return .write
        }) { s, i in
      s.choices[i["key"]!.string!] = i["value"]!.string!; return .ok
    },
    cmd("settings.font", "フォントを変更", .write, ai: false,
        params: [CommandParam("key", .string, allowed: WorkbenchState.fontKeys), CommandParam("value", .string)],
        preflight: { _, i throws(CommandError) in
          try require(WorkbenchState.isValidFontFamily(i["value"]?.string ?? ""), tr("フォント名が不正です"))
          return .write
        }) { s, i in
      s.fonts[i["key"]!.string!] = i["value"]!.string!; return .ok
    },
    cmd("settings.fileAssociations", "拡張子の言語を設定", .write, ai: false,
        params: [CommandParam("value", .string)]) { s, i in
      s.fileAssociations = WorkbenchState.parseAssociations(i["value"]!.string!); return .ok
    },
    // An override is a command Clair executes: user-only (ai: false), never in MCP. Empty `value` removes it.
    cmd("settings.languageServer", "言語サーバーを設定", .write, ai: false,
        params: [CommandParam("language", .string), CommandParam("value", .string)],
        preflight: { _, i throws(CommandError) in
          try require(!(i["language"]?.string ?? "").isEmpty, "language required"); return .write
        }) { s, i in
      let value = i["value"]!.string!.trimmingCharacters(in: .whitespaces)
      s.languageServers[i["language"]!.string!] = value.isEmpty ? nil : value; return .ok
    },
    // A new terminal pane every time (terminal.show reuses a running one, which may hold an agent).
    cmd("terminal.new", "新しいターミナルを開く", .additive, ai: false) { s, _ in
      s.panesClosed = false
      s.tree.splitFocused(.horizontal, kind: .terminal)
      s.autoEqualize()
      return .pane(s.tree.focused)
    },
    cmd("sidebar.toggle", "サイドバーの表示切替", .read, ai: false, shortcut: "⌘B") { s, _ in s.sidebarHidden.toggle(); return .ok },
    // The focused pane only: each pane keeps its own size (`fontZoom`).
    cmd("editor.zoomIn", "文字を大きく", .read, ai: false, shortcut: "⌘=") { s, _ in s.stepFontSize(1); return .ok },
    // ⌘+ for layouts where + is its own key (JIS), like palette.commandsAlt.
    cmd("editor.zoomInAlt", "文字を大きく", .read, ai: false, shortcut: "⌘+", palette: false) { s, _ in s.stepFontSize(1); return .ok },
    cmd("editor.zoomOut", "文字を小さく", .read, ai: false, shortcut: "⌘-") { s, _ in s.stepFontSize(-1); return .ok },
    cmd("editor.zoomReset", "文字サイズを元に戻す", .read, ai: false, shortcut: "⌘0") { s, _ in s.stepFontSize(nil); return .ok },
    cmd("window.restart", "ウインドウを再起動", .write, ai: false, shortcut: "⌘R") { s, _ in s.palette = nil; return .ok },
    cmd("app.restart", "アプリを再起動", .external, ai: false) { s, _ in s.palette = nil; return .ok },
    cmd("app.investigateCrash", "前回のクラッシュを調査", .external, ai: false) { s, _ in s.palette = nil; return .ok },
    cmd("palette.commands", "コマンドパレット", .read, ai: false, shortcut: "⌘K", palette: false) { s, _ in s.palette = .commands; return .ok },
    // VS Code habit: ⌘⇧P opens the same command palette as ⌘K.
    cmd("palette.commandsAlt", "コマンドパレット", .read, ai: false, shortcut: "⌘⇧P", palette: false) { s, _ in s.palette = .commands; return .ok },
    cmd("palette.files", "ファイルへ移動", .read, ai: false, shortcut: "⌘P", palette: false) { s, _ in s.palette = .files; return .ok },
    cmd("palette.search", "Project を検索", .read, ai: false, shortcut: "⌘⇧F", palette: false) { s, _ in s.palette = .search; return .ok },
    // ⌘F searches the focused pane: the GUI opens the editor's find bar, the terminal's or the preview's search. Any other
    // pane kind falls back to the Project search panel.
    cmd("palette.find", "検索", .read, ai: false, shortcut: "⌘F", palette: false) { s, _ in
      if !s.findTargetsFocusedPane { s.palette = .search }
      return .ok
    },
    cmd("editor.replace", "置換", .read, ai: false, shortcut: "⌥⌘F",
        preflight: { s, _ throws(CommandError) in try require(s.active != nil, tr("ファイルが開かれていません")); return .read }) { _, _ in .ok },
    cmd("palette.compare", "Compare With…（アクティブファイルと比較）", .read, ai: false,
        preflight: { s, _ throws(CommandError) in try require(s.active != nil, "no active file"); return .read }) { s, _ in
      s.palette = .compare; return .ok
    },
    cmd("palette.recent", "Open Recent…（最近開いたファイル）", .read, ai: false) { s, _ in s.palette = .recent; return .ok },
    cmd("palette.close", "パレットを閉じる", .read, ai: false, palette: false) { s, _ in s.palette = nil; return .ok },
    // E12: language-server navigation. The registry only validates and opens the palette; the GUI asks the
    // server for the active file's caret (the answer is async and belongs to the editor, not to this state).
    cmd("palette.symbols", "シンボルへ移動", .read, ai: false, shortcut: "⌘T", palette: false) { s, _ in s.palette = .symbols; return .ok },
    cmd("palette.references", "参照一覧", .read, ai: false, palette: false) { s, _ in s.palette = .references; return .ok },
    // E13: soft wrap is a persisted setting (ccedit: 設定 › エディタ「行の折り返し」, ⌥Z). Folding acts on the active
    // editor's caret, so like editor.definition the registry validates and the GUI performs it on the view.
    cmd("editor.toggleWrap", "行の折り返しを切り替え", .write, ai: false, shortcut: "⌥Z") { s, _ in
      s.toggles["softWrap"] = !(s.toggles["softWrap"] ?? false); return .ok
    },
    cmd("editor.fold", "折りたたむ", .read, ai: false, shortcut: "⌥⌘[",
        preflight: { s, _ throws(CommandError) in try require(s.active != nil, tr("ファイルが開かれていません")); return .read }) { _, _ in .ok },
    cmd("editor.unfold", "展開する", .read, ai: false, shortcut: "⌥⌘]",
        preflight: { s, _ throws(CommandError) in try require(s.active != nil, tr("ファイルが開かれていません")); return .read }) { _, _ in .ok },
    cmd("editor.foldAll", "すべて折りたたむ", .read, ai: false, shortcut: "⌃⌥[",
        preflight: { s, _ throws(CommandError) in try require(s.active != nil, tr("ファイルが開かれていません")); return .read }) { _, _ in .ok },
    cmd("editor.unfoldAll", "すべて展開する", .read, ai: false, shortcut: "⌃⌥]",
        preflight: { s, _ throws(CommandError) in try require(s.active != nil, tr("ファイルが開かれていません")); return .read }) { _, _ in .ok },
    cmd("editor.definition", "定義へ移動", .read, ai: false, shortcut: "⌃⌘J",
        preflight: { s, _ throws(CommandError) in try require(s.active != nil, tr("ファイルが開かれていません")); return .read }) { _, _ in .ok },
    // Markdown switches its editor between rendered and code in place. CSV/TSV (an editable table) and HTML open a
    // preview pane bound to the file, which keeps showing it when the editor switches files; asking again for the
    // same file just focuses it.
    cmd("editor.markdownPreview", "プレビュー / 表で開く", .additive, ai: false, shortcut: "⌘⇧V",
        preflight: { s, _ throws(CommandError) in
          try require(s.active.map { MarkdownPreview.isMarkdown($0) || TableFile.separator($0) != nil || $0.lowercased().hasSuffix(".html") || $0.lowercased().hasSuffix(".htm") } == true, tr("Markdown / CSV / HTML ファイルが開かれていません")); return .additive
        }) { s, _ in
      guard let path = s.active else { return .ok }
      if MarkdownPreview.isMarkdown(path) {
        if s.markdownSource.remove(path) == nil { s.markdownSource.insert(path) }
        return .ok
      }
      s.panesClosed = false
      if let preview = s.tree.leaves.first(where: { $0.kind == .preview && s.previews[$0.id] == path }) {
        if s.tree.maximized != nil { s.tree.toggleMaximize() }
        return .pane(preview.id)
      }
      guard let editor = s.tree.leaves.first(where: { $0.kind == .editor }) else { return .ok }
      let id: Int
      if HTMLTools.isHTML(path) {
        id = s.addHTMLPreviewPane(beside: editor.id)
      } else {
        id = s.tree.split(editor.id, .horizontal, kind: .preview)
        s.autoEqualize()
      }
      s.previews[id] = path
      return .pane(id)
    },
    cmd("editor.references", "参照を検索", .read, ai: false, shortcut: "⌃⌘R",
        preflight: { s, _ throws(CommandError) in try require(s.active != nil, tr("ファイルが開かれていません")); return .read }) { _, _ in .ok },
    // The language server's `textDocument/formatting`, else a server-free formatter (JSON via `DocumentFormatter`).
    // The GUI performs the actual buffer edit, like editor.fold.
    // Whether the file's language can be formatted is only known to the GUI (built-in or server); it reports a miss.
    cmd("editor.format", "ドキュメントを整形", .write, ai: false, shortcut: "⌃⌥F",
        preflight: { s, _ throws(CommandError) in try require(s.active != nil, tr("ファイルが開かれていません")); return .write }) { _, _ in .ok },
    // The status bar's language menu: "" returns the active file to automatic detection.
    cmd("editor.language", "ファイルの言語を指定", .write, ai: false, params: [CommandParam("language", .string)],
        preflight: { s, _ throws(CommandError) in
          try require(s.active != nil && s.projects.contains { $0.name == s.project }, tr("ファイルが開かれていません")); return .write
        }) { s, i in
      let path = s.active!
      let language = i["language"]!.string!
      s.languageOverrides[path] = language.isEmpty ? nil : language
      return .ok
    },
    // The status bar's language button: a flat, searchable list of every language (the GUI fills it).
    cmd("palette.languages", "言語モードを変更", .read, ai: false,
        preflight: { s, _ throws(CommandError) in try require(s.active != nil, tr("ファイルが開かれていません")); return .read }) { s, _ in
      s.palette = .languages; return .ok
    },
    // Language features at the active editor's caret; like editor.definition the registry validates and the GUI asks
    // the language server and shows the result on the view.
    cmd("editor.hover", "ホバー情報を表示", .read, ai: false,
        preflight: { s, _ throws(CommandError) in try require(s.active != nil, tr("ファイルが開かれていません")); return .read }) { _, _ in .ok },
    cmd("editor.rename", "シンボルの名前を変更", .read, ai: false,
        preflight: { s, _ throws(CommandError) in try require(s.active != nil, tr("ファイルが開かれていません")); return .read }) { _, _ in .ok },
    cmd("editor.codeAction", "クイックフィックス…", .read, ai: false, shortcut: "⌘.",
        preflight: { s, _ throws(CommandError) in try require(s.active != nil, tr("ファイルが開かれていません")); return .read }) { _, _ in .ok },
    cmd("editor.fileSymbols", "ファイル内のシンボルへ移動", .read, ai: false, shortcut: "⌘⇧O",
        preflight: { s, _ throws(CommandError) in try require(s.active != nil, tr("ファイルが開かれていません")); return .read }) { _, _ in .ok },
    cmd("editor.problems", "問題の一覧", .read, ai: false, shortcut: "⌘⇧M") { _, _ in .ok },
    // ADR-0022: puts the selection (or the file) into every connected Claude Code's prompt. The GUI sends it.
    cmd("agent.mention", "選択範囲を Claude Code に送る", .read, ai: false, shortcut: "⌥⌘K",
        preflight: { s, _ throws(CommandError) in try require(s.active != nil, tr("ファイルが開かれていません")); return .read }) { _, _ in .ok },
    // Typed into the Project's running agent terminal without Return; the user reviews and sends.
    cmd("agent.ask", "選択範囲を Agent に送る", .read, ai: false,
        preflight: { s, _ throws(CommandError) in try require(s.active != nil, tr("ファイルが開かれていません")); return .read }) { _, _ in .ok },
    cmd("terminal.askAgent", "ターミナルの選択範囲を Agent に聞く", .read, ai: false,
        preflight: { s, _ throws(CommandError) in
          try require(s.tree.leaves.first { $0.id == s.tree.focused }?.kind == .terminal, tr("ターミナルを選択してください")); return .read
        }) { _, _ in .ok },
    // V08. Reading history is `state.snapshot`; mute changes what the user is told, so ai: false.
    cmd("notice.markRead", "通知を既読にする", .write, params: [CommandParam("project", .string, required: false)]) { s, i in
      s.notices.markRead(project: i["project"]?.string); return .ok
    },
    // #71: an agent tells the user something a chat reply would not surface. Mute and history apply as for
    // terminal facts; the GUI announces it. Rate-limited per `NotificationLog.postLimit`.
    cmd("notice.post", "通知を出す", .additive,
        params: [
          CommandParam("title", .string), CommandParam("body", .string, required: false),
          CommandParam("project", .string, required: false), CommandParam("open", .string, required: false),
          CommandParam("parent", .string, required: false),  // set by the GUI from the caller's terminal, for pane mute
        ],
        palette: false,
        preflight: { s, i throws(CommandError) in
          let project = i["project"]?.string ?? s.here
          try require(s.projects.contains { $0.name == project }, "no project \(project)")
          try require(!i["title"]!.string!.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "title is empty")
          try require(s.notices.postAllowed(), "too many notices: at most \(NotificationLog.postLimit) per minute")
          return .additive
        }) { s, i in
      let caller = i["parent"]?.string.flatMap { s.terminal($0) }
      let project = i["project"]?.string ?? caller?.project ?? s.here
      s.notices.record(
        project: project, pane: caller?.project == project ? caller!.pane : 0, kind: .posted,
        sourceBody: i["body"]?.string, sessionTitle: String(i["title"]!.string!.prefix(120)), open: i["open"]?.string)
      return .ok
    },
    cmd("notice.clear", "通知履歴を消去", .write, ai: false) { s, _ in s.notices.clear(); return .ok },
    cmd("notice.toggle", "通知一覧", .read, ai: false, shortcut: "⌘⇧H") { s, _ in s.noticesOpen.toggle(); return .ok },
    cmd("notice.muteProject", "Project の通知をミュート", .write, ai: false,
        params: [CommandParam("name", .string), CommandParam("muted", .bool)],
        preflight: { s, i throws(CommandError) in
          try require(s.projects.contains { $0.name == i["name"]!.string! }, "no project \(i["name"]!)"); return .write
        }) { s, i in
      let n = i["name"]!.string!
      if i["muted"]!.bool! { s.notices.mutedProjects.insert(n) } else { s.notices.mutedProjects.remove(n) }
      return .ok
    },
    cmd("notice.mutePane", "ターミナルの通知をミュート", .write, ai: false,
        params: [CommandParam("id", .int), CommandParam("muted", .bool)],
        preflight: { s, i throws(CommandError) in
          try require(s.tree.leaves.contains { $0.id == i["id"]!.int! }, "no pane \(i["id"]!)"); return .write
        }) { s, i in
      let k = NotificationLog.paneKey(s.homeName(ofPane: i["id"]!.int!), i["id"]!.int!)
      if i["muted"]!.bool! { s.notices.mutedPanes.insert(k) } else { s.notices.mutedPanes.remove(k) }
      return .ok
    },
    // V13: all debugger controls share the typed command boundary. The GUI owns
    // the live adapter; these commands validate targets before it performs I/O.
    cmd("debug.open", "実行とデバッグ", .read, ai: false) { s, _ in
      s.debugNavigationGeneration += 1; return .ok
    },
    // The sidebar's panels: the shell owns which is showing, so these only ask.
    // ADR-0044: the request bar, from any screen (⌘J stays terminal.show).
    cmd("mate.ask", "Mate に頼む", .read, ai: false, shortcut: "⌘⇧I") { s, _ in s.shellRequests["mate", default: 0] += 1; return .ok },
    cmd("explorer.show", "エクスプローラーを表示", .read, ai: false) { s, _ in s.shellRequests["explorer", default: 0] += 1; return .ok },
    cmd("tool.showPanel", "HTML ツールを表示", .read, ai: false) { s, _ in s.shellRequests["tools", default: 0] += 1; return .ok },
    cmd("git.showChanges", "変更を表示", .read, ai: false) { s, _ in s.shellRequests["changes", default: 0] += 1; return .ok },
    cmd("history.showPanel", "Mate の一覧を表示", .read, ai: false) { s, _ in s.shellRequests["chats", default: 0] += 1; return .ok },
    // The Restart Window key (⌘R) on a focused HTML preview lands here (the menu routes it); the palette and CLI too.
    // User-only like `file.preview`: the page runs JavaScript.
    cmd("preview.reload", "HTML プレビューを再読み込み", .read, ai: false,
        preflight: { s, _ throws(CommandError) in
          try require(s.focusedHTMLPreview != nil, tr("フォーカス中のペインは HTML プレビューではありません")); return .read
        }) { s, _ in
      s.previewReloads[s.focusedHTMLPreview!, default: 0] += 1; return .ok
    },
    cmd("debug.launch", "Go をデバッグ起動", .external, ai: false,
        params: [CommandParam("program", .string), CommandParam("mode", .string, required: false, allowed: ["debug", "test", "exec"])], palette: false,
        preflight: { s, i throws(CommandError) in
          guard let root = s.projects.first(where: { $0.name == s.project })?.path else { throw CommandError(.preconditionFailed, tr("Project が開かれていません")) }
          let path = URL(fileURLWithPath: i["program"]!.string!, relativeTo: URL(fileURLWithPath: root)).standardizedFileURL.resolvingSymlinksInPath().path
          try require(path == root || path.hasPrefix(root + "/"), tr("起動対象は Project 内にしてください"))
          try require(FileManager.default.fileExists(atPath: path), tr("起動対象がありません: %@", path))
          try require(["idle", "ended", "failed"].contains(s.debugPhase), tr("デバッグセッションが既に実行中です"))
          return .external
        }) { _, _ in .ok },
    cmd("debug.attach", "Go プロセスに接続", .external, ai: false, params: [CommandParam("pid", .int)], palette: false,
        preflight: { s, i throws(CommandError) in
          try require(s.projects.contains { $0.name == s.project }, tr("Project が開かれていません"))
          try require(i["pid"]!.int! > 0, tr("PID は正の整数にしてください"))
          try require(["idle", "ended", "failed"].contains(s.debugPhase), tr("デバッグセッションが既に実行中です"))
          return .external
        }) { _, _ in .ok },
    cmd("debug.breakpoint", "ブレークポイントを切り替え", .write, ai: false,
        params: [CommandParam("path", .string), CommandParam("line", .int)], palette: false,
        preflight: { s, i throws(CommandError) in
          guard let root = s.projects.first(where: { $0.name == s.project })?.path else { throw CommandError(.preconditionFailed, tr("Project が開かれていません")) }
          let path = URL(fileURLWithPath: i["path"]!.string!).standardizedFileURL.resolvingSymlinksInPath().path
          try require(path.hasPrefix(root + "/"), tr("ファイルが Project 外です"))
          try require(FileManager.default.fileExists(atPath: path), tr("ファイルがありません: %@", path))
          try require(i["line"]!.int! > 0, tr("行は 1 以上にしてください"))
          return .write
        }) { _, _ in .ok },
    cmd("debug.selectThread", "デバッグスレッドを選択", .read, ai: false,
        params: [CommandParam("id", .int)], palette: false,
        preflight: { s, _ throws(CommandError) in try require(s.debugPhase == "stopped", tr("停止中の session がありません")); return .read }) { _, _ in .ok },
    cmd("debug.selectFrame", "スタックフレームを選択", .read, ai: false,
        params: [CommandParam("id", .int)], palette: false,
        preflight: { s, _ throws(CommandError) in try require(s.debugPhase == "stopped", tr("停止中の session がありません")); return .read }) { _, _ in .ok },
    cmd("debug.expandVariable", "変数を展開", .read, ai: false,
        params: [CommandParam("id", .string)], palette: false,
        preflight: { s, _ throws(CommandError) in try require(s.debugPhase == "stopped", tr("停止中の session がありません")); return .read }) { _, _ in .ok },
    cmd("debug.continue", "デバッグを続行", .write, ai: false,
        preflight: { s, _ throws(CommandError) in try require(s.debugPhase == "stopped", tr("停止中の session がありません")); return .write }) { _, _ in .ok },
    cmd("debug.pause", "デバッグを一時停止", .write, ai: false,
        preflight: { s, _ throws(CommandError) in try require(s.debugPhase == "running", tr("実行中の session がありません")); return .write }) { _, _ in .ok },
    cmd("debug.stepOver", "ステップオーバー", .write, ai: false,
        preflight: { s, _ throws(CommandError) in try require(s.debugPhase == "stopped", tr("停止中の session がありません")); return .write }) { _, _ in .ok },
    cmd("debug.stepInto", "ステップイン", .write, ai: false,
        preflight: { s, _ throws(CommandError) in try require(s.debugPhase == "stopped", tr("停止中の session がありません")); return .write }) { _, _ in .ok },
    cmd("debug.stepOut", "ステップアウト", .write, ai: false,
        preflight: { s, _ throws(CommandError) in try require(s.debugPhase == "stopped", tr("停止中の session がありません")); return .write }) { _, _ in .ok },
    cmd("debug.restart", "デバッグを再起動", .external, ai: false,
        preflight: { s, _ throws(CommandError) in try require(!["idle", "ended"].contains(s.debugPhase), tr("再起動する session がありません")); return .external }) { _, _ in .ok },
    cmd("debug.stop", "デバッグを終了", .write, ai: false,
        preflight: { s, _ throws(CommandError) in try require(!["idle", "ended"].contains(s.debugPhase), tr("終了する session がありません")); return .write }) { _, _ in .ok },
    // The GUI answers from its live session; ai: false like every debug.* (variables can hold the debuggee's data).
    cmd("debug.status", "デバッグの状態", .read, ai: false, palette: false) { s, _ in .debug(WorkbenchDebugStatus(phase: s.debugPhase)) },
    cmd("state.snapshot", "状態を取得", .read, palette: false) { s, _ in var s = s; s.migrated = nil; return .snapshot(s) },
  ] + gitCommands + agentContextCommands + mergeCommands

  private static func shortcutSet(_ known: [CommandDescriptor]) -> Command {
    // V11. Only commands runnable without arguments can hold a shortcut. "" unassigns. ai: false — keys are the user's.
    cmd("shortcut.set", "ショートカットを割り当て", .write, ai: false,
        params: [CommandParam("command", .string), CommandParam("shortcut", .string)], palette: false,
        preflight: { s, i throws(CommandError) in
          let id = i["command"]!.string!, raw = i["shortcut"]!.string!
          guard let d = known.first(where: { $0.id == id }) else { throw CommandError(.invalidInput, "unknown command \(id)") }
          try require(!d.params.contains(where: \.required), "\(id) needs arguments, so a key cannot run it")
          if raw.isEmpty { return .write }
          guard let key = WorkbenchState.canonicalShortcut(raw) else { throw CommandError(.invalidInput, "\(raw) is not a shortcut (modifiers ⌃⌥⌘⇧ + one key, at least one of ⌃⌥⌘)") }
          let taken = known.first { $0.id != id && s.shortcut(for: $0) == key }
          try require(taken == nil, "\(key) is already \(taken!.id)")
          return .write
        }) { s, i in
      let raw = i["shortcut"]!.string!
      s.shortcuts[i["command"]!.string!] = WorkbenchState.canonicalShortcut(raw) ?? ""
      return .ok
    }
  }
}

/// A place in a file: absolute path, 1-based line, 0-based UTF-16 column (the `file.open` inputs).
public struct EditorLocation: Sendable, Codable, Equatable {
  public let path: String
  public let line: Int
  public let column: Int
  public init(path: String, line: Int, column: Int) { self.path = path; self.line = line; self.column = column }
}

/// E17: browser-style back/forward list. A jump drops the forward entries, records where it left from
/// (the caret may have moved since the last visit) and where it landed.
public struct NavigationHistory: Sendable, Codable, Equatable {
  public private(set) var entries: [EditorLocation] = []
  public private(set) var index = -1
  static let limit = 50

  public init() {}

  public var current: EditorLocation? { entries.indices.contains(index) ? entries[index] : nil }
  public var canGoBack: Bool { index > 0 }
  public var canGoForward: Bool { index + 1 < entries.count }

  public mutating func jump(from: EditorLocation, to: EditorLocation) {
    entries = Array(entries.prefix(max(index, 0))) + [from, to]
    if entries.count > Self.limit { entries.removeFirst(entries.count - Self.limit) }
    index = entries.count - 1
  }

  public mutating func back() -> EditorLocation? { guard canGoBack else { return nil }; index -= 1; return current }
  public mutating func forward() -> EditorLocation? { guard canGoForward else { return nil }; index += 1; return current }
}
