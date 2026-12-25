import Foundation

public struct WorkbenchDiffTab: Sendable, Codable, Hashable {
  /// Relative to `root`.
  public let path: String
  public let staged: Bool
  public let untracked: Bool
  /// Set for a two-file compare: `against` (left) → `path` (right), no Git involved.
  public let against: String?
  /// ADR-0022: an edit Claude Code proposes for `path`, as the absolute path of its proposed text under
  /// `ClaudeIDE.proposalDirectory`. The tab shows `path` (left) → the proposal (right) until the user accepts or rejects.
  public var proposal: String? = nil
  /// The Project the diff is in: `path` and `against` are relative to it.
  public var root: String? = nil

  public init(path: String, staged: Bool, untracked: Bool, against: String? = nil, proposal: String? = nil, root: String? = nil) {
    self.path = path; self.staged = staged; self.untracked = untracked; self.against = against; self.proposal = proposal; self.root = root
  }
}

public enum WorkbenchTab: Sendable, Codable, Hashable {
  /// `WorkbenchState.tabPath`: the file's absolute path.
  case file(String)
  case terminal(Int)
  case graph(Int)
  case preview(Int)
  case chat(Int)
  case diff(WorkbenchDiffTab)

  public var dragID: String {
    switch self {
    case .file(let path): return "file:\(path)"
    case .terminal(let id): return "terminal:\(id)"
    case .graph(let id): return "graph:\(id)"
    case .preview(let id): return "preview:\(id)"
    case .chat(let id): return "chat:\(id)"
    case .diff(let target): return "diff:\(target.staged):\(target.untracked):\(target.root.map { $0 + "/" } ?? "")\(target.path)" + (target.against.map { "<\($0)" } ?? "")
    }
  }
}

// V04: Project model, real file tree, and layout persistence for the Mac workbench.
// A Project is any local folder (Git optional). Per-Project layout/tabs are kept
// while switching and restored across launches; anything unrestorable degrades
// to the default layout instead of failing.

public struct WorkbenchProject: Sendable, Codable, Equatable {
  public let name: String
  public let path: String
  /// Managed worktree only: the repository it was created from and its branch (V06).
  public var origin: String? = nil
  public var branch: String? = nil
  /// Titlebar tab group: display name and `GroupColor` key. `name` stays the identity key
  /// (layouts, terminal reattach by `project#pane`), so a rename only changes what is shown.
  public var label: String? = nil
  public var color: String? = nil
  /// Extra folders (absolute) shown beside the root. Their files sit in `files` under their path
  /// relative to the root (`../docs/…`), so every `root + "/" + rel` join resolves them unchanged.
  /// Optional so workspaces saved before this field still decode.
  public var folders: [String]? = nil

  /// A random hue at a fixed, chrome-friendly saturation/brightness, as `#rrggbb`.
  public static func randomColor() -> String {
    let h = Double.random(in: 0..<6), s = 0.55, v = 0.9, c = v * s, x = c * (1 - abs(h.truncatingRemainder(dividingBy: 2) - 1))
    let (r, g, b): (Double, Double, Double) = [(c, x, 0), (x, c, 0), (0, c, x), (0, x, c), (x, 0, c), (c, 0, x)][Int(h)]
    let hex = { (d: Double) in String(format: "%02x", Int(((d + v - c) * 255).rounded())) }
    return "#" + hex(r) + hex(g) + hex(b)
  }

  /// Relative prefixes of `folders`, in order — the explorer's extra top-level rows.
  public var folderPrefixes: [String] { (folders ?? []).map { WorkbenchFiles.relative($0, from: path) } }

  public var displayName: String { label ?? name }

  public init(name: String, path: String, origin: String? = nil, branch: String? = nil) {
    self.name = name
    self.path = path
    self.origin = origin
    self.branch = branch
  }

  /// Absolute, symlink-resolved directory path, or nil if `path` is not an existing directory.
  public static func normalized(_ path: String) -> String? {
    guard path.hasPrefix("/") else { return nil }
    let url = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath()
    var isDir: ObjCBool = false
    return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue ? url.path : nil
  }

  /// Absolute, symlink-resolved path of an existing regular file, or nil.
  static func normalizedFile(_ path: String) -> String? {
    guard path.hasPrefix("/") else { return nil }
    let url = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath()
    var isDir: ObjCBool = false
    return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && !isDir.boolValue ? url.path : nil
  }

  /// The Project a file outside every open Project becomes: its nearest Git root, else its folder.
  static func root(containing file: String) -> WorkbenchProject {
    let dir = gitRoot(containing: file) ?? URL(fileURLWithPath: file).deletingLastPathComponent()
    return WorkbenchProject(name: dir.lastPathComponent, path: dir.path)
  }

  static func owner(of file: String, in projects: [WorkbenchProject]) -> WorkbenchProject? {
    projects.filter { file.hasPrefix($0.path + "/") }.max { $0.path.count < $1.path.count }
  }

  /// `WorkbenchState.home(of:)` for an absolute path.
  public static func home(of path: String, in projects: [WorkbenchProject]) -> (root: String, path: String) {
    let owner = owner(of: path, in: projects) ?? projects.first { ($0.folders ?? []).contains { path.hasPrefix($0 + "/") } }
      ?? root(containing: path)
    return (owner.path, WorkbenchFiles.relative(path, from: owner.path))
  }

  /// `WorkbenchState.treePath` in this Project's file tree, for an absolute path.
  public func treePath(_ file: String) -> String? {
    if file.hasPrefix(path + "/") { return String(file.dropFirst(path.count + 1)) }
    return (folders ?? []).contains { file.hasPrefix($0 + "/") } ? WorkbenchFiles.relative(file, from: path) : nil
  }

  static func gitRoot(containing file: String) -> URL? {
    var dir = URL(fileURLWithPath: file).deletingLastPathComponent()
    while dir.path != "/" {
      if FileManager.default.fileExists(atPath: dir.appending(path: ".git").path) { return dir }
      dir.deleteLastPathComponent()
    }
    return nil
  }
}

/// Restorable per-Project UI state.
public struct ProjectLayout: Sendable, Codable, Equatable {
  public var tree = PaneTree(single: .editor)
  public var tabs: [String] = []
  public var active: String?
  public var diffTabs: [WorkbenchDiffTab] = []
  public var activeDiff: WorkbenchDiffTab?
  public var dirty: Set<String> = []
  public var expanded: Set<String> = []
  /// Recently opened files, newest first (Compare With… lists them first).
  public var recent: [String] = []
  /// Agent terminals by pane id. Interactive ones are persisted so a restart keeps a board card's `agent=` link and
  /// can resume the reported session; delegated runs are not (a restore must not re-run a task).
  public var launches: [Int: AgentLaunch] = [:]
  /// Preview pane id → bound file, persisted so a restored preview keeps showing its own file.
  public var previews: [Int: String] = [:]
  /// `WorkbenchState.artifacts`, persisted like `previews`.
  public var artifacts: Set<Int> = []
  /// ADR-0036: chat pane id → its Claude Code session id, persisted so a restored chat pane can resume its conversation.
  public var chats: [Int: String] = [:]
  /// The conversation this layout had among its panes when saved before 2026-12-24; `restore` moves it to its column.
  var oldMate: String?
  /// Split editor pane id → its own file (`WorkbenchState.editorFiles`), persisted like `previews`.
  public var editorFiles: [Int: String] = [:]
  /// Pane id → its own font size steps (`WorkbenchState.fontZoom`).
  public var fontZoom: [Int: Int] = [:]
  /// Card → the tabs its conversation was last left with (`WorkbenchState.mateViews`).
  public var mateViews: [String: [WorkbenchTab]] = [:]
  /// Every pane closed in this Project only; not persisted (restore reopens the layout).
  public var panesClosed = false
  private enum CodingKeys: String, CodingKey { case tree, tabs, active, dirty, expanded, launches, diffTabs, activeDiff, recent, previews, artifacts, chats, editorFiles, fontZoom, mateViews }
  private enum OldKeys: String, CodingKey { case mates }

  public init() {}

  /// The tabs in the order their panes stand on screen, left to right and top to bottom (owner, 2026-12-24). What has no
  /// pane of its own — a file no editor shows, a diff — stands with the file of the editor it opens in.
  public var titlebarTabs: [WorkbenchTab] {
    let editors = tree.leaves.filter { $0.kind == .editor }.map(\.id)
    let current = editors.first { editorFiles[$0] == nil } ?? editors.first
    let others = Set(editors.filter { $0 != current }.compactMap { editorFiles[$0] ?? active })
    let here = tabs.filter { !others.contains($0) }.map(WorkbenchTab.file) + diffTabs.map(WorkbenchTab.diff)
    var seen = Set<String>()  // a ⌘D copy of a file is not a second tab
    return (current == nil ? here : []) + tree.leaves.flatMap { leaf -> [WorkbenchTab] in
      switch leaf.kind {
      case .terminal: return [.terminal(leaf.id)]
      case .graph: return [.graph(leaf.id)]
      case .preview: return [.preview(leaf.id)]
      case .chat: return [.chat(leaf.id)]
      case .editor:
        guard leaf.id != current else { return here }
        guard let file = editorFiles[leaf.id] ?? active, tabs.contains(file), seen.insert(file).inserted else { return [] }
        return [.file(file)]
      }
    }
  }

  public init(tree: PaneTree, tabs: [String], active: String?, dirty: Set<String>, expanded: Set<String>, launches: [Int: AgentLaunch], panesClosed: Bool, diffTabs: [WorkbenchDiffTab], activeDiff: WorkbenchDiffTab?) {
    self.tree = tree; self.tabs = tabs; self.active = active; self.dirty = dirty; self.expanded = expanded
    self.launches = launches; self.panesClosed = panesClosed; self.diffTabs = diffTabs; self.activeDiff = activeDiff
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    tree = try c.decode(PaneTree.self, forKey: .tree)
    tabs = try c.decode([String].self, forKey: .tabs)
    active = try c.decodeIfPresent(String.self, forKey: .active)
    dirty = try c.decode(Set<String>.self, forKey: .dirty)
    // A layout saved with the old `collapsed` key restores with every folder closed.
    expanded = try c.decodeIfPresent(Set<String>.self, forKey: .expanded) ?? []
    diffTabs = try c.decodeIfPresent([WorkbenchDiffTab].self, forKey: .diffTabs) ?? []
    activeDiff = try c.decodeIfPresent(WorkbenchDiffTab.self, forKey: .activeDiff)
    recent = try c.decodeIfPresent([String].self, forKey: .recent) ?? []
    previews = try c.decodeIfPresent([Int: String].self, forKey: .previews) ?? [:]
    // Before ADR-0046 only a Mate's file and an HTML tool had an absolute path.
    artifacts = try c.decodeIfPresent(Set<Int>.self, forKey: .artifacts)
      ?? Set(previews.filter { $0.value.hasPrefix("/") && !HTMLTools.isTool($0.value) }.keys)
    chats = try c.decodeIfPresent([Int: String].self, forKey: .chats) ?? [:]
    editorFiles = try c.decodeIfPresent([Int: String].self, forKey: .editorFiles) ?? [:]
    fontZoom = try c.decodeIfPresent([Int: Int].self, forKey: .fontZoom) ?? [:]
    mateViews = try c.decodeIfPresent([String: [WorkbenchTab]].self, forKey: .mateViews) ?? [:]
    launches = (try c.decodeIfPresent([Int: AgentLaunch].self, forKey: .launches) ?? [:]).filter(\.value.persists)
    // Saved while a Mate's agent was a tab among the panes (before 2026-12-23).
    if tree.isValid { for (id, l) in launches where l.card != nil { tree.sendToBackground(id) } }
    // Saved while conversations were panes (before 2026-12-24): a sole one is left as the home screen.
    if tree.isValid, let mates = try decoder.container(keyedBy: OldKeys.self).decodeIfPresent([Int: String].self, forKey: .mates) {
      oldMate = mates[tree.focused] ?? mates.min { $0.key < $1.key }?.value
      for id in mates.keys { tree.close(id) }
    }
  }
}

extension ProjectLayout {
  /// Saved before ADR-0046: the files were relative to the Project at `root`. Paths that are absolute already stay.
  func absolute(from root: String) -> ProjectLayout {
    func file(_ p: String) -> String { WorkbenchState.absolute(p, in: root) }
    func diff(_ d: WorkbenchDiffTab) -> WorkbenchDiffTab { var d = d; d.root = d.root ?? root; return d }
    var l = self
    l.tabs = tabs.map(file); l.active = active.map(file); l.recent = recent.map(file)
    l.editorFiles = editorFiles.mapValues(file); l.previews = previews.mapValues(file)
    l.diffTabs = diffTabs.map(diff); l.activeDiff = activeDiff.map(diff)
    l.mateViews = mateViews.mapValues { $0.map { switch $0 { case .file(let p): .file(file(p)); case .diff(let d): .diff(diff(d)); default: $0 } } }
    return l
  }
}

extension WorkbenchState {
  /// The folder chosen on the left: the file tree, search and Git show it.
  var root: String? { current?.path }

  public static func absolute(_ path: String, in root: String) -> String {
    path.hasPrefix("/") || FileBrowser.isVirtualTab(path) ? path
      : URL(fileURLWithPath: path, relativeTo: URL(fileURLWithPath: root, isDirectory: true)).standardizedFileURL.path
  }

  /// A file's tab is its absolute path, so it means the same file whatever is chosen on the left (ADR-0046). A relative
  /// path is one of the file tree's; what is no file (a browser, a chat, a proposal) keeps its own name.
  public func tabPath(_ path: String) -> String { root.map { Self.absolute(path, in: $0) } ?? path }

  /// What the file tree calls the file of a tab; nil when it is in neither the folder chosen on the left nor its added ones.
  public func treePath(_ path: String) -> String? {
    path.hasPrefix("/") ? current.map { $0.treePath(path) } ?? path : path
  }

  /// The folder a tab's file works in (Git, the language server, the breadcrumb) and its path there: its Project (as an
  /// added folder's too), else the Git root or the folder around it.
  public func home(of path: String) -> (root: String, path: String)? {
    path.hasPrefix("/") ? WorkbenchProject.home(of: path, in: projects) : root.map { ($0, path) }
  }

  var layout: ProjectLayout {
    get {
      var l = ProjectLayout(tree: tree, tabs: tabs, active: active, dirty: dirty, expanded: expanded, launches: launches, panesClosed: panesClosed, diffTabs: diffTabs, activeDiff: activeDiff)
      l.previews = previews; l.artifacts = artifacts; l.chats = chats; l.editorFiles = editorFiles; l.fontZoom = fontZoom; l.mateViews = mateViews; l.recent = recent
      return l
    }
    set { tree = newValue.tree; tabs = newValue.tabs; activeDiff = newValue.activeDiff; active = newValue.active; dirty = newValue.dirty; expanded = newValue.expanded; launches = newValue.launches; previews = newValue.previews; artifacts = newValue.artifacts; chats = newValue.chats; editorFiles = newValue.editorFiles; fontZoom = newValue.fontZoom; mateViews = newValue.mateViews; panesClosed = newValue.panesClosed; diffTabs = newValue.diffTabs; recent = newValue.recent }
  }

  /// The open Project with the deepest root containing `file` (a nested Project wins over its parent).
  func owner(of file: String) -> WorkbenchProject? { WorkbenchProject.owner(of: file, in: projects) }

  /// Switches to the Project at `p.path`, adding it (under a unique name) if it is not open yet.
  public mutating func openProject(_ p: WorkbenchProject, scanFiles: Bool = true) {
    switchProject(to: addProject(p), scanFiles: scanFiles)
  }

  /// The open Project at `p.path`, else `p` added under a free name, without switching to it.
  mutating func addProject(_ p: WorkbenchProject) -> WorkbenchProject {
    if let open = projects.first(where: { $0.path == p.path }) { return open }
    var name = p.name, n = 2
    while projects.contains(where: { $0.name == name }) { name = "\(p.name) \(n)"; n += 1 }
    var added = WorkbenchProject(name: name, path: p.path, origin: p.origin, branch: p.branch)
    added.color = WorkbenchProject.randomColor()
    projects.append(added)
    return added
  }

  /// Opens an absolute, normalized file path in its owning Project. The requested file opens immediately;
  /// the GUI fills the rest of a newly discovered Project in the background instead of blocking on a full walk.
  mutating func openFile(_ file: String) {
    // Ad-hoc (outside every open Project, Git repository or not): a tab at the end of the active Project, instead of
    // turning the file's repository or folder into a Project — agents open files across many repositories and each new
    // Project crowded the tab bar (2026-11-17 owner request). Not added to the explorer.
    if owner(of: file) == nil, root != nil { openTab(file); return }
    let owner = owner(of: file) ?? WorkbenchProject.root(containing: file)
    openProject(owner, scanFiles: false)
    let rel = String(file.dropFirst(owner.path.count + 1))
    if !files.contains(where: { $0.path == rel }) { files.append(WorkbenchFile(path: rel, status: nil)) }  // outside the scan (skipped dir)
    openTab(file)
  }

  /// `clair open --wait`: whether any open Project still has a tab on `file` (absolute, normalized).
  func isOpen(_ file: String) -> Bool {
    projects.contains { p in
      (p.name == project ? tabs : layouts[p.name]?.tabs ?? []).contains(file)
    }
  }

  /// A browser or history tab is not a Project file, so a rescan of the tree keeps it; a proposal tab lives only as long
  /// as its (transient) proposal.
  /// A tab survives a rescan or restart while its file is on disk, even when the scan does not list it: an agent's file
  /// outside the Project (`../`), or one in a skipped or capped folder. Only a vanished file closes its tab.
  public func keepsTab(_ path: String, scanned: Set<String>) -> Bool {
    treePath(path).map(scanned.contains) == true || keepsVirtualTab(path)
      || (path.hasPrefix("/") && FileManager.default.fileExists(atPath: path))
  }

  func keepsVirtualTab(_ path: String) -> Bool {
    untitled.contains(path) || (FileProposal.id(tab: path).map { fileProposals[$0] != nil } ?? FileBrowser.isVirtualTab(path))
  }

  /// One open file is one editor pane, like a terminal or preview (2026-12-07 owner request). An editor already showing
  /// the file brings it forward; else, when the current editor shows another file, the file gets its own editor stacked
  /// onto that one; with no editor it opens on the left edge. Focus stays where it was unless it was on an editor.
  mutating func openTab(_ path: String) {
    let path = tabPath(path)
    let editors = tree.leaves.filter { $0.kind == .editor }.map(\.id)
    guard let current = editors.first(where: { editorFiles[$0] == nil }), let shown = active, shown != path, tabs.contains(shown),
      !panesClosed
    else { return showInCurrentEditor(path) }
    let before = tree.focused
    if let pinned = editorFiles.first(where: { $0.value == path })?.key {
      editorFiles[pinned] = nil
    } else {
      tree.stackLeaf(tree.split(current, .horizontal, kind: .editor), onto: current)
    }
    editorFiles[current] = shown
    tree.focus(before)  // the split took it
    showInCurrentEditor(path)
  }

  /// The current editor (or a new one on the left edge) shows `path`, in sight: not behind a maximized pane or its stack.
  private mutating func showInCurrentEditor(_ path: String) {
    if active != path { editorContext = nil }
    panesClosed = false
    tree.ensureEditorAtLeft()
    if !tabs.contains(path) { tabs.append(path) }
    active = path; activeDiff = nil; settingsOpen = false; palette = nil
    guard let target = editorPane(showing: path) else { return }
    let keep = tree.leaves.first { $0.id == tree.focused }?.kind == .editor ? nil : tree.focused
    let mates = tree.stack(of: target) ?? [target]
    if let m = tree.maximized, !mates.contains(m) { tree.toggleMaximize() }
    tree.focus(target)  // selects it in its stack
    // A pane stacked with the editor would hide it again.
    if let keep, !mates.contains(keep) { tree.focus(keep) }
  }

  /// The editor pane showing `path`: one that keeps it, or the current one when it is active.
  func editorPane(showing path: String) -> Int? {
    let editors = tree.leaves.filter { $0.kind == .editor }.map(\.id)
    return editors.first { editorFiles[$0] == path } ?? (active == path ? editors.first { editorFiles[$0] == nil } : nil)
  }

  /// Titlebar order and selection are shared by shortcuts and native chrome.
  /// The focused editor shows the active file; split editors' files are ordinary file tabs, not extra ones.
  public var titlebarTabs: [WorkbenchTab] { layout.titlebarTabs }

  /// The editor pane showing `activeDiff` in place of its file: the current (unpinned) editor. Other panes stay on screen.
  public var diffPane: Int? {
    guard activeDiff != nil else { return nil }
    let editors = tree.leaves.filter { $0.kind == .editor }
    return (editors.first { editorFiles[$0.id] == nil } ?? editors.first)?.id
  }

  public var selectedTitlebarTab: WorkbenchTab? { tab(in: tree.focused) }

  /// What pane `id` shows, as its tab; nil for the home screen.
  func tab(in id: Int) -> WorkbenchTab? {
    guard let pane = tree.leaves.first(where: { $0.id == id }) else { return nil }
    switch pane.kind {
    case .editor:
      if let activeDiff, pane.id == diffPane { return .diff(activeDiff) }
      return (editorFiles[id] ?? active).flatMap { tabs.contains($0) ? .file($0) : nil }
    case .preview: return .preview(pane.id)
    case .chat: return .chat(pane.id)
    case .terminal: return .terminal(pane.id)
    case .graph: return .graph(pane.id)
    }
  }

  mutating func selectTab(_ tab: WorkbenchTab) {
    switch tab {
    case .file(let path):
      // Like a terminal tab: focus the file's own editor (`syncEditorFiles` makes it current), opening one if it has none.
      guard tabs.contains(path) else { return }
      if let pane = editorPane(showing: path) { tree.focus(pane); activeDiff = nil; return }
      openTab(path)
      if let pane = editorPane(showing: path) { tree.focus(pane) }
    case .terminal(let id):
      guard tree.leaves.contains(where: { $0.id == id && $0.kind == .terminal }) else { return }
      tree.focus(id)
    case .graph(let id), .preview(let id), .chat(let id):
      let kind: PaneKind = tab == .graph(id) ? .graph : tab == .chat(id) ? .chat : .preview
      guard tree.leaves.contains(where: { $0.id == id && $0.kind == kind }) else { return }
      tree.focus(id)
    case .diff(let target):
      guard diffTabs.contains(target) else { return }
      showDiff(target)
    }
  }

  mutating func openDiff(_ target: WorkbenchDiffTab) {
    if !diffTabs.contains(target) { diffTabs.append(target) }
    showDiff(target); settingsOpen = false; palette = nil
  }

  /// A diff is shown by an editor pane, so one must exist and take focus (which also un-hides it under a maximized pane).
  private mutating func showDiff(_ target: WorkbenchDiffTab) {
    activeDiff = target
    panesClosed = false
    tree.ensureEditorAtLeft()
    if let diffPane { tree.focus(diffPane) }
  }

  mutating func closeDiff(_ target: WorkbenchDiffTab) {
    guard let index = diffTabs.firstIndex(of: target) else { return }
    let selected = activeDiff == target
    let position = titlebarTabs.firstIndex(of: .diff(target)) ?? 0
    diffTabs.remove(at: index)
    if selected {
      activeDiff = nil
      let remaining = titlebarTabs
      if !remaining.isEmpty { selectTab(remaining[min(position, remaining.count - 1)]) }
      if activeDiff == nil { dropEmptyEditors() }
    }
  }

  /// A tab dragged onto another takes its place, and its pane moves with it: the tabs stand in the panes' order. A diff has
  /// no pane of its own, so it moves only among diffs, as a file no editor shows does among files.
  mutating func moveTab(_ source: WorkbenchTab, to target: WorkbenchTab) {
    func move<T: Equatable>(_ list: inout [T], _ a: T, _ b: T) {
      guard let from = list.firstIndex(of: a), let to = list.firstIndex(of: b) else { return }
      list.insert(list.remove(at: from), at: to)
    }
    func pane(_ tab: WorkbenchTab) -> Int? {
      switch tab {
      case .file(let path): editorPane(showing: path)
      case .terminal(let id), .graph(let id), .preview(let id), .chat(let id): id
      case .diff: nil
      }
    }
    if case .file(let a) = source, case .file(let b) = target { move(&tabs, a, b) }
    if case .diff(let a) = source, case .diff(let b) = target { move(&diffTabs, a, b) }
    if let from = pane(source), let to = pane(target) { tree.reorder(from, to: to) }
  }

  mutating func cycleTab(_ direction: Int) {
    // Every Project's tabs in titlebar order, so cycling past a group's edge switches Project.
    // The shown layout always takes part, even before its Project is registered.
    var groups = projects
    if !groups.contains(where: { $0.name == project }) { groups.insert(WorkbenchProject(name: project, path: ""), at: 0) }
    let all = groups.flatMap { p in
      (p.name == project ? titlebarTabs : layouts[p.name]?.titlebarTabs ?? []).map { (p, $0) }
    }
    guard !all.isEmpty else { return }
    let current = all.firstIndex { $0.0.name == project && $0.1 == selectedTitlebarTab }
      ?? all.firstIndex { $0.0.name == project } ?? 0
    // A folded group's tabs are skipped; with every group folded there is nothing to cycle to.
    guard let step = (1...all.count).first(where: { !collapsedGroups.contains(all[(current + direction * $0 + all.count * $0) % all.count].0.name) })
    else { return }
    let (target, tab) = all[(current + direction * step + all.count * step) % all.count]
    if target.name != project { switchProject(to: target, scanFiles: false) }
    selectTab(tab)
  }

  /// Stashes the current Project's layout and loads the target's layout. The GUI can skip the
  /// initial disk/Git scan so its first frame is never held up; its file watcher fills the tree
  /// immediately afterwards on a utility queue.
  public mutating func switchProject(to p: WorkbenchProject, scanFiles: Bool = true) {
    if project != p.name { editorContext = nil }
    // A tree that was never scanned (switched away before the deferred scan landed) is not a cache: reconciling the
    // tabs against it on return would close every tab.
    rememberMateView()
    if !project.isEmpty { layouts[project] = layout; if !files.isEmpty { filesCache[project] = files } }
    // A managed worktree Project left with nothing in it (no tab, diff, unsaved change, launch or non-editor pane) closes
    // itself, so board cards do not pile worktrees up in the tab bar (2026-11-17 owner request). One never shown has no
    // layout yet and stays.
    let idle = projects.filter { q in
      q.origin != nil && q.name != p.name && layouts[q.name].map { l in
        l.tabs.isEmpty && l.diffTabs.isEmpty && l.dirty.isEmpty && l.launches.isEmpty && l.tree.leaves.allSatisfy { $0.kind == .editor }
      } == true
    }.map(\.name)
    projects.removeAll { idle.contains($0.name) }
    for n in idle { layouts[n] = nil; filesCache[n] = nil }
    project = p.name
    // A revisited Project shows its last tree at once; the GUI rescans in the background (a scan walks the disk and runs `git status`).
    let cached = filesCache[p.name]
    WorkbenchFiles.setOpened(layouts[p.name]?.expanded ?? [], root: p.path, folders: p.folders ?? [])
    files = cached ?? (scanFiles ? WorkbenchFiles.scan(p.path, folders: p.folders ?? []) : [])
    var l = layouts[p.name] ?? ProjectLayout()
    // A managed worktree keeps the single editor: a terminal would stop it closing itself when left idle (above).
    if layouts[p.name] == nil, p.origin == nil, choices["projectLayout"] != "空" { l.tree = .recommended }
    // With a deferred first scan, keep restored tabs until the background result tells us which
    // paths still exist. Cached and synchronous trees can be reconciled immediately.
    if cached != nil || scanFiles {
      let paths = Set(files.map(\.path))
      l.tabs = l.tabs.filter { keepsTab($0, scanned: paths) }
      l.dirty.formIntersection(l.tabs)
      if l.active.map(l.tabs.contains) != true { l.active = l.tabs.last }
    }
    l.diffTabs = l.diffTabs.filter { target in
      !target.path.isEmpty && !target.path.hasPrefix("/") && !target.path.split(separator: "/").contains("..")
    }
    if l.activeDiff.map(l.diffTabs.contains) != true { l.activeDiff = nil }
    if !l.tree.isValid { l.tree = PaneTree(single: .editor) }
    if l.activeDiff != nil { l.tree.ensureEditorAtLeft() }  // layouts saved while a diff covered the whole pane area may have no editor
    l.launches = l.launches.filter { id, _ in l.tree.holds(id) }
    l.previews = l.previews.filter { id, _ in l.tree.leaves.contains { $0.id == id } }
    l.artifacts.formIntersection(l.previews.keys)
    l.chats = l.chats.filter { id, _ in l.tree.leaves.contains { $0.id == id && $0.kind == .chat } }
    l.editorFiles = l.editorFiles.filter { id, file in l.tabs.contains(file) && l.tree.leaves.contains { $0.id == id && $0.kind == .editor } }
    l.fontZoom = l.fontZoom.filter { id, _ in l.tree.leaves.contains { $0.id == id } }
    let open = Set(l.titlebarTabs)
    l.mateViews = l.mateViews.mapValues { $0.filter(open.contains) }.filter { !$0.value.isEmpty }
    layout = l
    mateArrival = paneView
    notices.markRead(project: p.name)  // looking at a Project clears its badge
  }
}

public enum WorkbenchFiles {
  /// Settings › 一般 › 除外するファイル (`filesExclude`): name globs the file tree, search and quick open never list.
  /// Everything else is listed; gitignored folders (`node_modules/`, `.build/`) show dimmed and unread until opened.
  public static let defaultExclude = ".DS_Store"
  nonisolated(unsafe) private static var excluded = [defaultExclude]
  /// `setting`: comma- or newline-separated `fnmatch` globs matched against each file and folder name.
  public static func setExcluded(_ setting: String?) {
    let p = (setting ?? defaultExclude).split { $0 == "," || $0.isNewline }.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    cappedLock.withLock { excluded = p }
  }
  /// `.git` is Git's own store, not project files (Git never lists it); the rest is the user's setting.
  // ponytail: name-only globs; a `a/b` path pattern never matches. Add path matching if someone asks for it.
  static func isHidden(_ name: String) -> Bool { name == ".git" || cappedLock.withLock { excluded }.contains { fnmatch($0, name, 0) == 0 } }
  /// `folder` relative to `root` (both normalized absolute), e.g. `../docs`.
  public static func relative(_ folder: String, from root: String) -> String {
    let f = folder.split(separator: "/"), r = root.split(separator: "/")
    var common = 0
    while common < min(f.count, r.count), f[common] == r[common] { common += 1 }
    return (Array(repeating: "..", count: r.count - common) + f[common...].map(String.init)).joined(separator: "/")
  }

  /// The root's files, then each extra folder's under its relative prefix (kept contiguous for the explorer).
  /// ponytail: extra folders carry no Git status.
  public static func scan(_ root: String, folders: [String]) -> [WorkbenchFile] {
    scan(root) + scanFolders(folders, from: root)
  }

  public static func scanFolders(_ folders: [String], from root: String) -> [WorkbenchFile] {
    folders.flatMap { folder in
      let prefix = relative(folder, from: root)
      return scan(folder).map { WorkbenchFile(path: prefix + "/" + $0.path, status: nil) }
    }
  }

  /// Every directory that contains a file, as root-relative paths.
  static func directories(of files: [WorkbenchFile]) -> Set<String> {
    var out = Set<String>()
    for f in files {
      let parts = f.path.split(separator: "/")
      for d in 0..<max(parts.count - 1, 0) { out.insert(parts[0...d].joined(separator: "/")) }
    }
    return out
  }
  /// True for a root-relative path that is or lies inside a hidden name (`isHidden`).
  static func isSkipped(_ relative: String) -> Bool { relative.split(separator: "/").contains { isHidden(String($0)) } }
  /// Regular files under `root` (relative, sorted), never following symlinks, with Git status if `root` is a repo.
  public static func scan(_ root: String) -> [WorkbenchFile] {
    var capped: [String] = []
    let files = scan(root, open: cappedLock.withLock { opened[root] ?? [] }, capped: &capped)
    setCappedIgnored(root, capped)
    return files
  }

  /// `open`: expanded ignored folders to list whole; `capped` gets the ignored folders left unread, a nested repo's too.
  static func scan(_ root: String, open: Set<String>, capped: inout [String]) -> [WorkbenchFile] {
    let base = URL(fileURLWithPath: root).resolvingSymlinksInPath()
    let keys: [URLResourceKey] = [.isRegularFileKey, .isSymbolicLinkKey, .isDirectoryKey]
    guard let e = FileManager.default.enumerator(at: base, includingPropertiesForKeys: keys, options: [.skipsPackageDescendants])
    else { return [] }
    // The enumerator yields realpath(3) paths (`/private/var/…`), which `resolvingSymlinksInPath` strips to `/var/…`.
    let prefix = (realpath(base.path, nil).map { p in defer { free(p) }; return String(cString: p) } ?? base.path).count + 1
    var paths: [String] = [], ignored: Set<String> = [], nested: [WorkbenchFile] = []
    /// A repo inside the root (submodule, or a clone in a plain folder) scanned through its own Git, keeping its statuses.
    func scanNested(_ rel: String) {
      let p = rel + "/"
      var inner: [String] = []
      nested += scan(base.appendingPathComponent(rel).path, open: Set(open.compactMap { $0.hasPrefix(p) ? String($0.dropFirst(p.count)) : nil }), capped: &inner)
        .map { WorkbenchFile(path: p + $0.path, status: $0.status) }
      capped += inner.map { p + $0 }
    }
    // A Git repo lists tracked + untracked-but-not-ignored files, so a huge ignored cache cannot eat the cap.
    if FileManager.default.fileExists(atPath: root + "/.git"), case let r = WorkbenchGit.run(root, ["ls-files", "-co", "--exclude-standard", "-z"]), r.ok {
      for raw in r.out.split(separator: "\0").map(String.init) where !isSkipped(raw) {
        let rel = raw.hasSuffix("/") ? String(raw.dropLast()) : raw
        let v = try? base.appendingPathComponent(rel).resourceValues(forKeys: Set(keys))
        if v?.isDirectory == true, v?.isSymbolicLink != true {  // submodule / nested repo: Git lists it as one entry
          scanNested(rel)
          continue
        }
        guard v?.isRegularFile == true, v?.isSymbolicLink != true else { continue }  // also drops deleted rows; status re-adds them
        paths.append(rel)
      }
      ignored = ignoredFiles(base, open: open, capped: &capped)
      paths += ignored
    } else {
      for case let u as URL in e {
        let v = try? u.resourceValues(forKeys: Set(keys))
        // skipDescendants skips the last directory entered, not `u`: called for a hidden file (`.DS_Store`) it dropped a sibling folder.
        if isHidden(u.lastPathComponent) { if v?.isDirectory == true { e.skipDescendants() }; continue }
        if v?.isDirectory == true, v?.isSymbolicLink != true, FileManager.default.fileExists(atPath: u.path + "/.git") {
          scanNested(String(u.path.dropFirst(prefix))); e.skipDescendants(); continue  // its ignored `.build/` stays unread
        }
        guard v?.isRegularFile == true, v?.isSymbolicLink != true else { continue }
        paths.append(String(u.path.dropFirst(prefix)))  // `base` is resolved and the enumerator never follows links, so no per-file realpath
      }
    }
    let status = gitStatus(root)
    paths += status.compactMap { $0.value == "D" ? $0.key : nil }  // deleted files: kept so folders can turn red; hidden from explorer and quick open
    return (paths.map { WorkbenchFile(path: $0, status: status[$0] ?? (ignored.contains($0) ? "!" : nil)) } + nested)
      .sorted { treeOrder($0.path, $1.path) }
  }

  /// Gitignored files (status `!`): the explorer shows them dimmed, search and quick open leave them out.
  /// An ignored folder is not read (shown as an empty dimmed folder, as Zed does) unless it is in `open` (expanded in
  /// the explorer, root-relative, no trailing `/`): then it is listed whole.
  // ponytail: an opened ignored folder is read whole, not a level at a time; a 70k-file cache left open slows every rescan.
  static func ignoredFiles(_ base: URL, open: Set<String> = [], capped: inout [String]) -> Set<String> {
    let r = WorkbenchGit.run(base.path, ["ls-files", "-o", "-i", "--exclude-standard", "--directory", "-z"])
    guard r.ok else { return [] }
    var out = Set<String>()
    for raw in r.out.split(separator: "\0").map(String.init) where !isSkipped(raw) {
      let url = base.appendingPathComponent(raw)
      guard raw.hasSuffix("/") else {
        let v = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        if v?.isRegularFile == true, v?.isSymbolicLink != true { out.insert(raw) }
        continue
      }
      guard open.contains(String(raw.dropLast())) else { capped.append(raw); continue }
      // URL enumerator with prefetched keys: `fileAttributes` reads every file's xattrs and dominated scans.
      let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .isDirectoryKey]
      guard let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(keys)) else { continue }
      let prefix = (realpath(url.path, nil).map { p in defer { free(p) }; return String(cString: p) } ?? url.path).count + 1  // enumerator yields realpaths
      for case let u as URL in e {
        let v = try? u.resourceValues(forKeys: keys)
        if isHidden(u.lastPathComponent) { if v?.isDirectory == true { e.skipDescendants() }; continue }  // see `scan`
        guard v?.isRegularFile == true, v?.isSymbolicLink != true else { continue }
        out.insert(raw + String(u.path.dropFirst(prefix)))
      }
    }
    return out
  }

  /// Ignored folders the last scan of each root left out whole (not opened), root-relative with a trailing
  /// `/`. Nothing inside them can change a scan, so `FileWatcher` drops their events: an agent's build writing `dist/`
  /// or a worktree under the root rescanned the Project (3 git spawns) every second.
  private static let cappedLock = NSLock()
  nonisolated(unsafe) private static var capped: [String: [String]] = [:]
  static func cappedIgnored(_ root: String) -> [String] { cappedLock.withLock { capped[root] ?? [] } }
  private static func setCappedIgnored(_ root: String, _ dirs: [String]) { cappedLock.withLock { capped[root] = dirs } }

  /// The capped folders of the last scan of `root` and its added `folders`, as explorer ids (`data`, `../docs/out`).
  public static func cappedFolders(root: String, folders: [String]) -> [String] {
    cappedIgnored(root).map { String($0.dropLast()) }
      + folders.flatMap { f in cappedIgnored(f).map { relative(f, from: root) + "/" + $0.dropLast() } }
  }

  /// Explorer-expanded folders by scan root: a capped folder among them is listed whole by the next scan.
  nonisolated(unsafe) private static var opened: [String: Set<String>] = [:]
  public static func setOpened(_ expanded: Set<String>, root: String, folders: [String]) {
    cappedLock.withLock {
      opened[root] = expanded
      for f in folders {
        let p = relative(f, from: root) + "/"
        opened[f] = Set(expanded.compactMap { $0.hasPrefix(p) ? String($0.dropFirst(p.count)) : nil })
      }
    }
  }

  /// Appends `path` (root-relative) to `root/.gitignore`, anchored to the root, glob characters escaped.
  public static func addToGitignore(_ path: String, dir: Bool, root: String) throws {
    var pattern = "/" + path.map { "\\*?[".contains($0) ? "\\\($0)" : String($0) }.joined()
    if pattern.hasSuffix(" ") { pattern = String(pattern.dropLast()) + "\\ " }
    if dir { pattern += "/" }
    let url = URL(fileURLWithPath: root).appendingPathComponent(".gitignore")
    // Only a missing file starts empty: an unreadable one must not be overwritten.
    let old = FileManager.default.fileExists(atPath: url.path) ? try Data(contentsOf: url) : Data()
    let lead = old.isEmpty || old.last == UInt8(ascii: "\n") ? "" : "\n"
    try (old + Data((lead + pattern + "\n").utf8)).write(to: url, options: .atomic)
  }

  /// Explorer order: in every directory, folders before files, each by name (case-insensitive, raw name breaks ties).
  public static func treeOrder(_ a: String, _ b: String) -> Bool {
    let x = a.split(separator: "/"), y = b.split(separator: "/")
    for i in 0..<min(x.count, y.count) {
      if x[i] == y[i] { continue }
      let xf = i == x.count - 1, yf = i == y.count - 1  // last component = file
      if xf != yf { return yf }
      let (l, r) = (x[i].lowercased(), y[i].lowercased())
      return l != r ? l < r : x[i] < y[i]
    }
    return x.count < y.count
  }

  /// `M`/`A`/`D`/`R`… from `git status`, `U` for untracked. Empty if not a repo or git fails.
  static func gitStatus(_ root: String) -> [String: String] {
    #if os(macOS)
    guard FileManager.default.fileExists(atPath: root + "/.git") else { return [:] }
    let p = Process(), out = Pipe()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/git")
    p.arguments = ["-C", root, "status", "--porcelain=v1", "-z", "--untracked-files=all"]
    p.environment = ProcessInfo.processInfo.environment.merging(["GIT_OPTIONAL_LOCKS": "0"]) { _, v in v }  // never rewrite .git/index: the watcher listens to it
    p.standardOutput = out; p.standardError = FileHandle.nullDevice
    guard (try? p.run()) != nil else { return [:] }
    let deadline = p.terminate(after: WorkbenchGit.timeout)
    defer { deadline.cancel() }
    let data = out.fileHandleForReading.readDataToEndOfFile()
    p.waitWithoutRunLoop()
    guard p.terminationReason == .exit else { return [:] }
    var result: [String: String] = [:]
    var fields = String(decoding: data, as: UTF8.self).split(separator: "\0", omittingEmptySubsequences: true).makeIterator()
    while let f = fields.next(), f.count > 3 {
      let xy = f.prefix(2), path = String(f.dropFirst(3))
      if xy.contains(where: { $0 == "R" || $0 == "C" }) { _ = fields.next() }  // skip the original path
      let c = xy == "??" ? "U" : String(xy.first { $0 != " " } ?? "M")
      result[path] = c
    }
    return result
    #else
    return [:]  // ponytail: iOS has no git subprocess; the host supplies status over the wire.
    #endif
  }
}

// MARK: - Persistence

private struct WorkspaceSnapshot: Codable {
  var projects: [WorkbenchProject]
  var project: String
  var layouts: [String: ProjectLayout]
  var toggles: [String: Bool]
  var choices: [String: String]?
  var shortcuts: [String: String]?
  var fileAssociations: [String: String]?
  var languageOverrides: [String: String]?
  var languageServers: [String: String]?
  var fonts: [String: String]?
  var favorites: [String]?
  /// ADR-0042: `todo.attach`'s terminal key → card, so an agent keeps its card across a GUI restart (the daemon keeps its shell).
  var attachedCards: [String: String]?
  var handSessions: [String: String]?
  /// The card of the conversation in the Mate column (`WorkbenchState.mate`).
  var mate: String?
}

extension WorkbenchState {
  public func save(to url: URL) throws {
    var s = self
    s.rememberMateView()
    if !s.project.isEmpty { s.layouts[s.project] = s.layout }
    s.layouts = s.layouts.mapValues { var l = $0; l.launches = l.launches.filter(\.value.persists); return l }
    let data = try JSONEncoder().encode(WorkspaceSnapshot(projects: s.projects, project: s.project, layouts: s.layouts, toggles: s.toggles, choices: s.choices, shortcuts: s.shortcuts, fileAssociations: s.fileAssociations, languageOverrides: s.languageOverrides, languageServers: s.languageServers, fonts: s.fonts, favorites: s.favorites, attachedCards: s.attachedCards, handSessions: s.handSessions, mate: s.mate))
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try data.write(to: url, options: .atomic)
  }

  /// nil if nothing usable is stored. Missing roots are dropped; unsaved-edit markers are never restored (principle 8).
  public static func restore(from url: URL, scanFiles: Bool = true, home: URL = .homeDirectory) -> WorkbenchState? {
    guard let data = try? Data(contentsOf: url), let snap = try? JSONDecoder().decode(WorkspaceSnapshot.self, from: data)
    else { return nil }
    var s = WorkbenchState()
    for (k, v) in snap.toggles where s.toggles[k] != nil || WorkbenchState.toggleKeys.contains(k) { s.toggles[k] = v }
    for (k, v) in snap.choices ?? [:] where WorkbenchState.isValidChoice(k, v) { s.choices[k] = v }
    for (id, key) in snap.shortcuts ?? [:] where key.isEmpty || WorkbenchState.canonicalShortcut(key) == key { s.shortcuts[id] = key }
    if let a = snap.fileAssociations { s.fileAssociations = a }
    s.languageOverrides = snap.languageOverrides ?? [:]
    s.languageServers = snap.languageServers ?? [:]
    // A pin whose item is gone stays (dimmed in the column) until the user removes it, like Finder's.
    s.favorites = (snap.favorites ?? []).filter { $0.hasPrefix("/") }
    s.attachedCards = (snap.attachedCards ?? [:]).filter { ClairTodo.isTodoFile($0.value) }
    s.handSessions = (snap.handSessions ?? [:]).filter { AgentProfile.isSessionID($0.value) }
    for (k, v) in snap.fonts ?? [:] where s.fonts[k] != nil && WorkbenchState.isValidFontFamily(v) { s.fonts[k] = v }
    s.projects = snap.projects.filter { WorkbenchProject.normalized($0.path) != nil }.map {
      var p = $0; p.folders = p.folders?.filter { WorkbenchProject.normalized($0) != nil }; return p
    }
    guard let current = s.projects.first(where: { $0.name == snap.project }) ?? s.projects.first else { return s }
    if s.toggles["restoreLayout"] == true {
      // A dropped Project's layout goes with it: its agents would stay listed as running, with no pane to open.
      s.layouts = snap.layouts.filter { name, _ in s.projects.contains { $0.name == name } }.map { name, l in
        var l = l.absolute(from: s.projects.first { $0.name == name }!.path); l.dirty = []; return (name, l)
      }.reduce(into: [:]) { $0[$1.0] = $1.1 }
      s.mate = (snap.mate ?? s.layouts[current.name]?.oldMate).flatMap { ClairTodo.isTodoFile($0, home: home) ? $0 : nil }
    }
    s.switchProject(to: current, scanFiles: scanFiles)
    return s
  }
}
