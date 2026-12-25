import ClairWorkspace
import Foundation

/// Field-level observation of `ClairWorkbenchStore.state`.
///
/// `WorkbenchState` stays one value (the registry mutates it, the IPC snapshots it, persistence encodes it), but a
/// view that reads only `files` must not re-render when a terminal title changes: with one observed `state`, every
/// write re-rendered the whole shell. Each field below has its own observation slot; a write notifies the slots of the
/// fields it changed, plus `allStateSlot`, which is what reading `state` as a whole (or an unlisted field) depends on.
/// So a field missing here is only coarser, never stale.
extension ClairWorkbenchStore {
  private typealias Field = (path: PartialKeyPath<WorkbenchState>, same: (WorkbenchState, WorkbenchState) -> Bool)
  private static func field<T: Equatable>(_ path: KeyPath<WorkbenchState, T>) -> Field {
    (path, { $0[keyPath: path] == $1[keyPath: path] })
  }

  private static let fields: [Field] = [
    field(\.files), field(\.projects), field(\.project), field(\.homes), field(\.explorers), field(\.acting), field(\.tree), field(\.panesClosed),
    field(\.tabs), field(\.active), field(\.recent), field(\.editorContext), field(\.browserContext),
    field(\.browserReveal), field(\.browserNavigationGeneration), field(\.favorites), field(\.fileProposals),
    field(\.untitled), field(\.diffTabs), field(\.activeDiff), field(\.dirty), field(\.expanded),
    field(\.launches), field(\.closedTabs), field(\.previews), field(\.artifacts), field(\.mate), field(\.mateViews), field(\.mateKeyboard), field(\.editorFiles), field(\.fontZoom),
    field(\.detectedLaunches), field(\.paneTitles), field(\.agentReports), field(\.notices), field(\.settingsOpen),
    field(\.noticesOpen), field(\.decisionSheetVersion), field(\.debugNavigationGeneration), field(\.shellRequests), field(\.previewReloads), field(\.sidebarHidden),
    field(\.debugPhase), field(\.section), field(\.palette), field(\.navigation), field(\.toggles), field(\.choices),
    field(\.fonts), field(\.shortcuts), field(\.fileAssociations), field(\.languageOverrides), field(\.languageServers),
  ]
  static let allStateSlot = fields.count

  private static let index: [PartialKeyPath<WorkbenchState>: Int] = Dictionary(
    uniqueKeysWithValues: fields.enumerated().map { ($0.element.path, $0.offset) })

  /// Computed properties views read, by the stored fields they are computed from. Anything else unlisted is `all`.
  private static let derived: [PartialKeyPath<WorkbenchState>: [PartialKeyPath<WorkbenchState>]] = {
    let layout: [PartialKeyPath<WorkbenchState>] = [\.tree, \.tabs, \.active, \.diffTabs, \.activeDiff, \.editorFiles]
    let home: [PartialKeyPath<WorkbenchState>] = [\.tree, \.active, \.activeDiff, \.panesClosed]
    return [
      \.titlebarTabs: layout, \.selectedTitlebarTab: layout, \.diffPane: layout,
      \.showsHome: home, \.showsMate: home + [\.mate], \.mateFocused: home + [\.mate, \.mateKeyboard], \.focusedPane: home + [\.mate, \.mateKeyboard],
      \.isRepo: [\.projects, \.project],
      \.usedAgents: [\.toggles],
      \.agentSessions: [\.projects, \.homes, \.launches, \.project, \.detectedLaunches, \.notices, \.agentReports, \.paneTitles],
    ]
  }()

  /// The observation slots a read of `field` depends on.
  static func slots(reading field: PartialKeyPath<WorkbenchState>) -> [Int] {
    if let i = index[field] { return [i] }
    if let deps = derived[field] { return deps.compactMap { index[$0] } }
    return [allStateSlot]
  }

  /// The slots a write from `old` to `new` notifies: every changed field, and always `all` (as any write did before).
  static func changedSlots(_ old: WorkbenchState, _ new: WorkbenchState) -> [Int] {
    fields.indices.filter { !fields[$0].same(old, new) } + [allStateSlot]
  }

  /// What `WorkbenchState.board` is computed from: the cards' agent panes and their states, not titles or files.
  static let boardFields: [PartialKeyPath<WorkbenchState>] = [
    \.projects, \.project, \.homes, \.tree, \.tabs, \.active, \.dirty, \.expanded, \.launches, \.panesClosed,
    \.diffTabs, \.activeDiff, \.previews, \.editorFiles, \.recent, \.detectedLaunches, \.notices,
    \.agentReports, \.choices, \.decisionSheetVersion,
  ]

  /// The board (#82) depending only on `boardFields`: through `state` it re-rendered the board screen and the ⌥⌘Y/N
  /// keys on every write, re-reading every card's files each time.
  /// The cards' files come from `cardFiles`, read by the TODO poll: read per render, the Mate list stalled on each keystroke.
  func board(_ todos: [ClairTodo]) -> (cards: [TodoBoardCard], archived: [TodoBoardCard]) {
    for slot in Set(Self.boardFields.flatMap { Self.slots(reading: $0) }) { access(keyPath: Self.stateSlot(slot)) }
    let version = unobservedState.decisionSheetVersion
    if cardFiles.version != version { cardFiles = (version, [:]) }
    return unobservedState.board(todos, files: { t in
      if let hit = cardFiles.files[t.path], hit.todo == t { return hit.files }
      let f = TodoCardFiles.read(t)
      cardFiles.files[t.path] = (t, f)
      return f
    }, now: Date())
  }

  /// The board's disk reads for `todos`, done off the main thread by the TODO poll: they replace the cache.
  nonisolated static func readCardFiles(_ todos: [ClairTodo]) -> [String: (todo: ClairTodo, files: TodoCardFiles)] {
    Dictionary(todos.map { ($0.path, ($0, TodoCardFiles.read($0))) }) { a, _ in a }
  }

  func cardFilesRead(_ files: [String: (todo: ClairTodo, files: TodoCardFiles)]) {
    cardFiles = (unobservedState.decisionSheetVersion, files)
  }

  private static let slotPaths: [KeyPath<ClairWorkbenchStore, Int>] = (0...allStateSlot).map { \.[stateSlot: $0] }
  static func stateSlot(_ slot: Int) -> KeyPath<ClairWorkbenchStore, Int> { slotPaths[slot] }
}

/// `st.files` in a view: reads one field of the store's state and depends on that field only.
/// Methods of `WorkbenchState` are not reachable through it; call them on `st.all` (depends on every field).
@MainActor @dynamicMemberLookup struct ClairStateReader {
  let store: ClairWorkbenchStore
  subscript<T>(dynamicMember field: KeyPath<WorkbenchState, T>) -> T { store.read(field) }
  /// `WorkbenchState`'s of the same names, depending on the Projects and the panes' folders only.
  func terminalKey(pane: Int) -> String { store.read(\.homes)[pane] ?? WorkbenchState.terminalKey(store.activeRoot ?? store.read(\.project), pane) }
  func home(ofPane pane: Int) -> WorkbenchProject? {
    let key = terminalKey(pane: pane)
    return key.lastIndex(of: "#").flatMap { i in store.read(\.projects).first { $0.path == key[..<i] } }
  }
  func homeName(ofPane pane: Int) -> String { home(ofPane: pane)?.name ?? store.read(\.project) }
  /// The tabs on top of the frame holding the panes `ids`, and the one pane `id` shows.
  func paneTabs(_ ids: [Int]) -> [WorkbenchTab] { store.read(of: \.titlebarTabs) { $0.paneTabs(ids) } }
  func tab(in id: Int) -> WorkbenchTab? { store.read(of: \.titlebarTabs) { $0.tab(in: id) } }
  /// `WorkbenchState`'s of the same names, depending on the Projects only.
  func treePath(_ path: String) -> String? {
    let name = store.read(\.project)
    return path.hasPrefix("/") ? store.read(\.projects).first { $0.name == name }.map { $0.treePath(path) } ?? path : path
  }
  func tabPath(_ path: String) -> String { store.activeRoot.map { WorkbenchState.absolute(path, in: $0) } ?? path }
  func home(of path: String) -> (root: String, path: String)? { store.home(of: path) }
  /// The whole state, for a method call: depends on every field.
  var all: WorkbenchState { store.state }
}
