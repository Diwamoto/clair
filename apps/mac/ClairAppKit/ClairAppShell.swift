#if os(macOS)
  import ClairShared
  import ClairDaemonKit
  import ClairDesignSystem
  import ClairEditorCore
  import ClairEditorLanguage
  import ClairReview
  import ClairWorkspace
  import IOKit.pwr_mgt
import IOKit.ps
import Observation
  import SwiftUI
@preconcurrency import UserNotifications
  import UniformTypeIdentifiers

  private typealias C = DesignTokens.Color
  private typealias L = DesignTokens.Line
  private typealias W = DesignTokens.Wash

  /// Plain button plus the Workbench hover wash, so every chrome control answers the pointer.
  struct HoverWashStyle: ButtonStyle {
    var radius: CGFloat = Radius.card
    func makeBody(configuration: Configuration) -> some View { HoverBody(configuration: configuration, radius: radius) }
    private struct HoverBody: View {
      let configuration: ButtonStyleConfiguration
      let radius: CGFloat
      @State private var hovered = false
      @Environment(\.isEnabled) private var enabled
      @Environment(\.accessibilityReduceMotion) private var reduceMotion
      var body: some View {
        configuration.label
          // Pressed is a deeper wash plus a slight sink, so a click reads distinctly from a hover.
          .overlay(configuration.isPressed ? DesignTokens.Wash.strongest : (hovered && enabled) ? DesignTokens.Wash.selected : .clear, in: RoundedRectangle(cornerRadius: radius))
          .scaleEffect(configuration.isPressed && !reduceMotion ? CGFloat(Motion.pressScale) : 1)
          .contentShape(Rectangle())
          .onHover { hovered = $0 }
          .animation(reduceMotion ? nil : .easeOut(duration: Motion.overlayDuration), value: hovered)
          .animation(reduceMotion ? nil : .easeOut(duration: 0.08), value: configuration.isPressed)
      }
    }
  }

  extension ButtonStyle where Self == HoverWashStyle {
    static var hoverWash: HoverWashStyle { HoverWashStyle() }
  }

  extension View {
    /// One status-bar item: hit and hover area runs the bar's full height and a few points either side,
    /// so a popover or tooltip does not need the pointer on the glyphs themselves.
    /// `pressable`: something you can press — a wider hit and hover area; no fill, as the capsule's read as ovals (owner, 2026-12-15).
    func footerItem(pressable: Bool = false) -> some View { modifier(FooterItem(pressable: pressable)) }

    /// A status-bar item's hover card (a `FooterCard`), shown while the pointer is on it (one at a time via `hovered`).
    /// It stays open while the pointer is on the card itself, so its rows and buttons can be clicked.
    /// `trailing`: the item sits on the bar's right half, so the card grows leftward from its trailing edge.
    func footerPopover<Content: View>(_ id: String, _ hovered: Binding<String?>, trailing: Bool = false,
      @ViewBuilder _ content: @escaping () -> Content) -> some View
    {
      modifier(FooterPopover(id: id, hovered: hovered, trailing: trailing, content: content))
    }
  }

  private struct FooterItem: ViewModifier {
    let pressable: Bool
    func body(content: Content) -> some View {
      content.padding(.horizontal, pressable ? 8 : 4).frame(maxHeight: .infinity).contentShape(Rectangle())
    }
  }

  /// Not the system popover (its arrow and Liquid Glass, owner 2026-12-10): a Clair sheet 6 pt above the item, drawn
  /// in the status bar's overflow, which sits above the panes because the bar is the shell's last row.
  private struct FooterPopover<PopoverContent: View>: ViewModifier {
    let id: String
    @Binding var hovered: String?
    let trailing: Bool
    let content: () -> PopoverContent
    @State private var onItem = false
    @State private var onPopover = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Grace period so the pointer can travel from the item into the popover.
    private func closeSoon() {
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
        if !onItem, !onPopover, hovered == id { hovered = nil }
      }
    }

    func body(content item: Content) -> some View {
      item.onHover { inside in
        onItem = inside
        if inside { hovered = id } else { closeSoon() }
      }
      .overlay(alignment: trailing ? .topTrailing : .topLeading) {
        if hovered == id {
          content()
            .fixedSize()
            .onHover { inside in
              onPopover = inside
              if !inside { closeSoon() }
            }
            // Opens from 0.97 at the edge nearest the item; closing is not animated (canvas motion rules).
            .transition(.asymmetric(insertion: reduceMotion ? .identity : .scale(scale: Motion.overlayOpenScale, anchor: trailing ? .bottomTrailing : .bottomLeading).combined(with: .opacity), removal: .identity))
            // A zero-size anchor at the item's top corner: the card hangs upward from it, 6 pt clear.
            .frame(width: 0, height: 0, alignment: trailing ? .bottomTrailing : .bottomLeading)
            .offset(y: -6)
        }
      }
      .animation(reduceMotion ? nil : .easeOut(duration: Motion.overlayDuration), value: hovered == id)
    }
  }

  /// V01: the GUI process owns `WorkbenchState` (ADR-0007 state owner). Every
  /// mutation goes through `CommandRegistry.workbench`; a destructive effective
  /// risk parks the call in `pending` until the native confirmation approves it.
  @MainActor @Observable public final class ClairWorkbenchStore {
    /// The whole state. Views read it field by field through `read` / `ClairStateReader` (see
    /// `ClairStateObservation.swift`), so a write re-renders only the views that read a field it changed; reading
    /// `state` itself depends on every field, as before.
    @ObservationIgnored private var _state = WorkbenchState()
    public var state: WorkbenchState {
      get { access(keyPath: Self.stateSlot(Self.allStateSlot)); return _state }
      set { let old = _state; _state = newValue; publish(from: old) }
      _modify { let old = _state; yield &_state; publish(from: old) }
    }
    /// What the menu bar reads: only the values its items are made of, so a terminal title does not rebuild it.
    struct MenuKeys: Equatable { var shortcuts: [String: String] = [:], language: String? }
    private(set) var menuKeys = MenuKeys()
    func stateChanged() {
      ClairLanguage.current = ClairLanguage(rawValue: _state.choices["language"] ?? "") ?? .english
      let menu = MenuKeys(shortcuts: _state.shortcuts, language: _state.choices["language"])
      if menu != menuKeys { menuKeys = menu }
    }
    /// A field read for the observation slot it notifies (`ClairStateObservation.swift`).
    func read<T>(_ field: KeyPath<WorkbenchState, T>) -> T {
      for slot in Self.slots(reading: field) { access(keyPath: Self.stateSlot(slot)) }
      return _state[keyPath: field]
    }
    private func publish(from old: WorkbenchState) {
      for slot in Self.changedSlots(old, _state) { withMutation(keyPath: Self.stateSlot(slot)) {} }
      stateChanged()
    }
    nonisolated subscript(stateSlot slot: Int) -> Int { slot }
    /// `state` without depending on it, for a read whose dependencies the caller registered itself.
    var unobservedState: WorkbenchState { _state }
    /// `board`'s cache of what each card keeps on disk, valid while `decisionSheetVersion` is.
    @ObservationIgnored var cardFiles: (version: Int, files: [String: (todo: ClairTodo, files: TodoCardFiles)]) = (0, [:])

    /// Writes `state` without re-rendering anything, for values no view shows that change on every keystroke or
    /// caret move (the editor context Claude Code and `editor.context` read).
    private func setUnobserved(_ change: (inout WorkbenchState) -> Void) { change(&_state) }
    public var pending: (id: String, input: CommandInput)?
    public var lastError: CommandError?
    public let registry = CommandRegistry.workbench
    /// U05: open editor buffers of the active Project, keyed by relative path.
    public let buffers = EditorBuffers()
    func editorSelectionChanged(_ path: String, _ selection: TextSelectionSet, in snapshot: TextSnapshot) {
      buffers.setCaret(path, selection, in: snapshot)
      guard state.active == path, let root = activeRoot, let first = selection.selections.first,
        let start = try? snapshot.position(at: first.range.lowerBound, columnUnit: UTF16Unit.self),
        let end = try? snapshot.position(at: first.range.upperBound, columnUnit: UTF16Unit.self)
      else { return }
      let length = first.range.upperBound.value - first.range.lowerBound.value
      let text = first.isEmpty || length > 16_384 ? nil : try? snapshot.text(in: first.range)
      setUnobserved { $0.editorContext = EditorContext(
        path: URL(fileURLWithPath: root).appending(path: path).standardizedFileURL.path,
        startLine: start.line.value + 1, startColumn: start.column.value,
        endLine: end.line.value + 1, endColumn: end.column.value, selectedText: text) }
      broadcastSelection()
    }
    let reviews = ReviewStore()
    /// ADR-0022: the socket Claude Code connects to, and the proposed edits waiting for the user (by proposal path).
    let claudeIDE = ClaudeIDEServer()
    var proposals: [String: ClaudeProposal] = [:]
    /// ADR-0035: the Claude Code chat processes, by tab id.
    let chats = ClaudeChatHub()
    /// The chat that had focus after the last command: leaving it marks what it showed as read.
    @ObservationIgnored private var focusedChat: String?

    /// ADR-0036: every chat pane, in every Project, as an Agents panel row.
    var chatRows: [AgentSession] {
      state.projects.flatMap { p -> [AgentSession] in
        let panes = p.name == state.project ? state.chats : state.layouts[p.name]?.chats ?? [:]
        return panes.sorted { $0.key < $1.key }.map { pane, id in
          let s = chats.sessions[id]
          let (status, detail) = Self.chatRow(s, read: p.name == state.project && pane == state.tree.focused)
          var title: String?
          for item in s?.transcript.items ?? [] { if case .user(let t, _) = item.kind, !t.isEmpty { title = String(t.prefix(60)); break } }
          var row = AgentSession(chat: p.name, pane: pane, title: AgentHistory.Provider.claude.rawValue, cwd: s?.cwd ?? p.path,
            status: status, activity: title ?? tr("新しいチャット"), detail: detail, since: s?.turnStarted)
          row.sessionID = s?.sessionID  // its conversation is not a past chat too
          return row
        }
      }
    }

    /// A chat's state in the panel's vocabulary, and its second line: what it waits on or is doing, or its last answer.
    static func chatRow(_ s: ClaudeChatSession?, read: Bool) -> (AgentSession.Status, String) {
      guard let s else { return (.idle, tr("再開できます")) }
      if let p = s.transcript.pending.first { return (.blocked, tr("%@ の許可を待っています", p.tool)) }
      if !s.started { return (.idle, tr("まだ何も頼んでいません")) }
      if !s.alive { return (.exited(1), tr("止まりました · 再開できます")) }
      if s.transcript.running {
        if case .tool(let t)? = s.transcript.items.last?.kind, t.result == nil { return (.running, "\(t.name) " + t.summary) }
        return (.running, tr("考えています"))
      }
      var last = tr("待機")
      for item in s.transcript.items.reversed() {
        if case .text(let t, _) = item.kind, let line = t.split(whereSeparator: \.isNewline).first { last = String(line.prefix(80)); break }
      }
      return (s.unread && !read ? .done : .idle, last)
    }

    /// Panes waiting on the person, terminal agents and chats alike, in titlebar order (status bar「あなた待ち N」, ⌥⇥).
    var waitingPanes: [(project: String, pane: Int)] {
      let order = Dictionary(state.projects.enumerated().map { ($1.name, $0) }, uniquingKeysWith: { a, _ in a })
      return (state.agentSessions + chatRows).filter { $0.status == .blocked || $0.status == .attention }
        .sorted { (order[$0.project] ?? .max, $0.pane) < (order[$1.project] ?? .max, $1.pane) }
        .map { ($0.project, $0.pane) }
    }

    /// ⌥⇥: the next pane waiting on the person after the focused one, across Projects.
    func focusNextWaiting() {
      let all = waitingPanes
      guard !all.isEmpty else { return }
      let here = all.firstIndex { $0.project == state.project && $0.pane == state.tree.focused }
      let next = all[here.map { ($0 + 1) % all.count } ?? 0]
      if next.project != state.project { _ = run("project.switch", ["name": .string(next.project)]) }
      _ = run("pane.focus", ["id": .int(next.pane)])
    }
    /// ADR-0025: each file browser tab's columns and history, kept while the tab is switched away. Not observed itself:
    /// the model is, so creating one while a view reads it does not re-render the reader.
    @ObservationIgnored private var browsers: [String: FileBrowserModel] = [:]
    func browser(_ tab: String) -> FileBrowserModel {
      if let m = browsers[tab] { return m }
      let m = FileBrowserModel(root: FileBrowser.root(tab: tab) ?? NSHomeDirectory())
      browsers[tab] = m
      return m
    }
    var selectionBroadcast: Task<Void, Never>?
    /// V13: a managed worktree is a separate Project and keeps its own debug session.
    private var debugSessions: [String: ClairDebugSession] = [:]
    var debugSession: ClairDebugSession? { activeRoot.flatMap { debugSessions[$0] } }
    /// The registry's debug.* preflights read `state.debugPhase`; refresh it from the live session first.
    /// The IPC gate preflights on its own snapshot, so it calls this too (a stale phase refused `clair debug continue`).
    func syncDebugPhase() {
      let phase = debugSession?.phaseName ?? "idle"
      if state.debugPhase != phase { state.debugPhase = phase }
    }
    private func debugger() -> ClairDebugSession? {
      guard let project = state.projects.first(where: { $0.name == state.project }) else { return nil }
      if let existing = debugSessions[project.path] { return existing }
      let session = ClairDebugSession(project: project)
      debugSessions[project.path] = session
      return session
    }

    /// V09: update flow state (Stable only; Dev has no feed).
    public enum UpdateStatus: Equatable { case idle, checking, available(ClairUpdate), installing, failed(String) }
    public var update: UpdateStatus = .idle
    /// Version whose bottom-right popup the user dismissed; a newer release shows it again.
    public var dismissedUpdate: String?
    public let updateConfig = ClairUpdateConfiguration.live()
    private var updateTask: Task<Void, Never>?
    private var sleepAssertion: IOPMAssertionID = 0
    private var persistenceTask: Task<Void, Never>?
    public private(set) var windowGeneration = 0
    /// A ⌘N buffer's first ⌘S asks for a name (`state.untitled`) instead of saving in place.
    public var nameRequest: String?

    /// Claude Code subagents by parent session id, re-read on the detection tick (meta files only).
    public var subagents: [String: [ClaudeSubagent]] = [:]
    /// ADR-0036: each terminal Claude Code's session (by pane key, from its process) and a glance at it (by session id),
    /// re-read on the detection tick so its panel row shows the first prompt, the tool it runs and the turn's time.
    var claudeSessions: [String: ClairCLIProcessScanner.ClaudeLive] = [:]
    var glances: [String: ClaudeGlance] = [:]

    /// Map manually started CLI processes back to the terminal panes Clair already owns.
    func refreshDetectedAgents() async {
      var candidates: [String: (project: String, pane: Int, cwd: String)] = [:]
      for project in state.projects {
        let tree = project.name == state.project ? state.tree : state.layouts[project.name]?.tree
        let launches = project.name == state.project ? state.launches : state.layouts[project.name]?.launches
        guard let tree else { continue }
        for leaf in tree.leaves where leaf.kind == .terminal && launches?[leaf.id] == nil {
          candidates[Self.terminalKey(root: project.path, pane: leaf.id)] = (project.name, leaf.id, project.path)
        }
      }
      let keys = Array(candidates.keys)
      let found = await Task.detached(priority: .utility) {
        ClairCLIProcessScanner.profiles(keys: keys)
      }.value
      guard !Task.isCancelled else { return }
      var detected: [String: [Int: AgentLaunch]] = [:]
      for (key, profile) in found {
        guard let candidate = candidates[key] else { continue }
        detected[candidate.project, default: [:]][candidate.pane] = AgentLaunch(profile: profile, cwd: candidate.cwd)
      }
      if state.detectedLaunches != detected {
        state.detectedLaunches = detected
        refreshSleepAssertion()
      }
      var claudePanes: [String: String] = [:]  // terminal key → pane key
      for s in state.agentSessions where !s.status.isExited && state.agentLaunch(in: s.project, pane: s.pane)?.profile == "claude" {
        if let root = state.projects.first(where: { $0.name == s.project })?.path { claudePanes[Self.terminalKey(root: root, pane: s.pane)] = s.id }
      }
      let reported = state.agentSessions.compactMap(\.sessionID)
      // The rows' states first, and at the user's priority so they do not queue behind the agents' own builds.
      let reports = state.agentReports
      let claudeKeys = Array(claudePanes.keys)
      let byKey = await Task.detached(priority: .userInitiated) { ClairCLIProcessScanner.claudeSessions(keys: claudeKeys) }.value
      var live: [String: ClairCLIProcessScanner.ClaudeLive] = [:]
      for (key, found) in byKey { if let pane = claudePanes[key] { live[pane] = found } }
      if live != claudeSessions { claudeSessions = live }
      settleReports(reports, live)
      let (subs, looks) = await Task.detached(priority: .utility) { [live] in
        let sessions = Set(reported + live.values.map(\.session))
        let subs = sessions.reduce(into: [String: [ClaudeSubagent]]()) { all, id in
          let list = ClaudeSubagents.list(session: id)
          if !list.isEmpty { all[id] = list }
        }
        let looks = Dictionary(uniqueKeysWithValues: live.values.map { ($0.session, AgentHistoryReader.claudeGlance(session: $0.session)) })
        return (subs, looks)
      }.value
      // A Claude Code typed by hand has no launch to save: keep its session so a Mac restart resumes it.
      let hand = byKey.filter { candidates[$0.key] != nil }.mapValues(\.session)
      if hand != state.handSessions { state.handSessions = hand; persistState() }
      if subs != subagents { subagents = subs }
      if looks != glances { glances = looks }
      recordAgentPanes()
      runSchedules()
    }

    /// Each Claude Code's last report beside its own status, as the look before saw them.
    @ObservationIgnored private var looked: [String: (AgentReport, String?)] = [:]

    /// Corrects the reports Claude Code's own status contradicts (`AgentReport.settled`). `reports` were taken before the
    /// statuses, and both must say the same on two looks: a hook and the status file are not written in one step.
    func settleReports(_ reports: [String: AgentReport], _ live: [String: ClairCLIProcessScanner.ClaudeLive]) {
      let now = live.reduce(into: [String: (AgentReport, String?)]()) { all, l in all[l.key] = reports[l.key].map { ($0, l.value.status) } }
      for (pane, look) in now where looked[pane].map({ $0 == look }) == true && state.agentReports[pane] == look.0 {
        if let right = look.0.settled(by: look.1) { state.agentReports[pane] = right }
      }
      looked = now
    }

    /// A terminal Claude Code's row with what its process and transcript say: its session, idle while Claude Code says
    /// so (a terminal without hooks otherwise reads as working), the first prompt as its title when the terminal set
    /// none, and while it works the tool it runs and the turn's time.
    func glanced(_ s: AgentSession) -> AgentSession {
      guard let live = claudeSessions[s.id] else { return s }
      var s = s
      s.sessionID = live.session
      if s.status == .running, live.status == "idle" { s.status = .idle }
      guard let g = glances[live.session] else { return s }
      let generic = s.activity.map { $0.trimmingCharacters(in: CharacterSet.letters.union(.whitespaces).inverted) == s.title } ?? true
      if generic, let title = g.title { s.activity = title }
      if s.status == .running { s.since = g.since; s.doing = g.doing }
      return s
    }

    /// #72: fires due schedules on the detection tick (2 s). One made by `schedule.add` runs as is; one that
    /// appeared or changed in the file some other way asks once first (an agent must not schedule itself).
    private func runSchedules() {
      guard persistURL != nil else { return }
      var all = ClairSchedule.load()
      var changed = false
      for (n, schedule) in all.enumerated() {
        switch schedule.decide(now: Date()) {
        case .wait: continue
        case .skip(let fire): all[n].lastRun = fire
        case .run(let fire):
          all[n].lastRun = fire
          if schedule.isApproved { runSchedule(schedule); break }
          var input: CommandInput = ["project": .string(schedule.project), "prompt": .string(schedule.prompt)]
          input["profile"] = schedule.profile.map(CommandArg.string); input["key"] = schedule.key.map(CommandArg.string)
          Task.detached { [weak self] in
            guard let self else { return }
            let ok = self.requestMCPApproval("schedule.run", input, .external)
            await MainActor.run { if ok { schedule.approve(); self.runSchedule(schedule) } }
          }
        }
        changed = true
      }
      if changed { ClairSchedule.save(all) }
    }

    /// Launches into the schedule's Project without switching the shown one; either outcome is a notice, so a run
    /// the user did not watch start is never silent (2026-12-17 owner).
    private func runSchedule(_ schedule: ClairSchedule) {
      let result = schedule.key.map { run("agent.send", ["key": .string($0), "text": .string(schedule.prompt)], confirmed: true) }
        ?? schedule.profile.map {
          run("agent.launch", ["profile": .string($0), "prompt": .string(schedule.prompt), "project": .string(schedule.project)], confirmed: true)
        }
      let project = state.projects.contains { $0.name == schedule.project } ? schedule.project : state.project
      let when = String(format: "%02d:%02d", schedule.hour, schedule.minute)
      if case .failure(let e)? = result {
        run("notice.post", ["title": .string(tr("スケジュールを実行できませんでした")), "body": .string(e.message), "project": .string(project)])
      } else {
        run("notice.post", ["title": .string(tr("%@ のスケジュールを開始しました", when)), "body": .string(schedule.prompt), "project": .string(project)])
      }
    }

    /// #69: `agent.history`'s file, folded from this window's panes on each detection tick (2 s), so a closed
    /// pane's end is at most one tick late. Off when workspace persistence is.
    @ObservationIgnored private var ownedAgentKeys: Set<String> = []
    private func recordAgentPanes() {
      guard persistURL != nil else { return }
      // The file read, merge and write run off the main actor (every window does this every 2 s), one at a time in
      // call order as on the main actor: two windows merging at once would drop each other's records.
      let live = state.liveAgentRecords(), owned = ownedAgentKeys
      ownedAgentKeys = Set(live.map(\.key))  // what `record` leaves in `owned`
      Self.paneLogQueue.async { var owned = owned; AgentPaneLog.record(live: live, owned: &owned) }
    }
    private static let paneLogQueue = DispatchQueue(label: "clair.agent-history", qos: .utility)
    /// Quit: after any record still queued, every open run ends (#69).
    public static func endAgentRuns() { paneLogQueue.sync { AgentPaneLog.endOpen() } }

    /// V02: serves this store to `clair` CLI. Only the first window's store wins the socket.
    // ponytail: multi-window shares one socket owner; route by window when V04 adds per-Project windows.
    private var ipc: WorkbenchIPCServer?

    /// V04: workspace file (Projects + per-Project layout). nil disables persistence.
    // ponytail: single shared path; Stable/Dev data separation lands with V09.
    private let persistURL: URL?
    private let scanFiles: @Sendable (String) -> [WorkbenchFile]

    /// The first window's store: Finder / `open -a` requests (the app as the default editor) land here.
    private(set) static weak var main: ClairWorkbenchStore?
    private static var pendingOpens: [String] = []

    /// ADR-0022: Clair is quitting; Claude Code must stop finding it.
    public static func stopClaudeIDE() { main?.stopClaudeIDE() }

    /// `application(_:open:)`: each file opens like `clair open path`. Before the first window exists, queued.
    public static func open(files: [String]) {
      guard let main else { pendingOpens += files; return }
      main.open(paths: files)
    }

    /// Folders open as Projects, files in the editor: Finder / Dock (`application(_:open:)`) and a drop on the tab strip.
    func open(paths: [String]) {
      for path in paths { _ = run(WorkbenchProject.normalized(path) == nil ? "file.open" : "project.open", ["path": .string(path)]) }
    }

    public convenience init(persistAt url: URL? = ClairWorkbenchStore.defaultPersistURL) {
      self.init(persistAt: url, scanFiles: WorkbenchFiles.scan)
    }

    /// Injectable so the checkout/watcher race can be tested without slowing production scans.
    init(
      persistAt url: URL?,
      scanFiles: @escaping @Sendable (String) -> [WorkbenchFile]
    ) {
      persistURL = url
      self.scanFiles = scanFiles
      if let url, let restored = WorkbenchState.restore(from: url, scanFiles: false) {
        state = restored
        state.resumeReportedAgents(live: ClairDaemonLauncher.hasLiveShell)
      }
      if state.projects.isEmpty {
        let root = Self.seedRoot
        state.openProject(WorkbenchProject(name: URL(fileURLWithPath: root).lastPathComponent, path: root), scanFiles: false)
      }
      let store = self
      if Self.main == nil {
        Self.main = self
        let queued = Self.pendingOpens
        Self.pendingOpens = []
        Self.open(files: queued)
        // ADR-0021: crashes of the app, daemon or CLI since the last look, once per app process.
        Task.detached(priority: .utility) {
          while true {
            ClairIssueReporter.reportNewCrashes()
            try? await Task.sleep(for: .seconds(3600))
          }
        }
      }
      WorkbenchState.screenText = { ClairGhosttySurfaceView.screenText(inPane: $0) }
      WorkbenchState.keyInput = { key, text in
        // ADR-0042: a chat asked through the decision sheet; its answers arrive as chat messages. Commands run on main.
        if key.hasPrefix("chat:") { return MainActor.assumeIsolated { store.chats.sessions[String(key.dropFirst(5))]?.deliver(text) ?? false } }
        // `!cmd`: Claude Code's bash mode starts only from a typed `!`, a pasted one stays text. Type it, then the rest.
        if text.count > 1, text.hasPrefix("!") {
          guard ClairGhosttySurfaceView.typeBang(key: key) || ClairDaemonLauncher.type("!", key: key) else { return false }
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            _ = ClairGhosttySurfaceView.submit(String(text.dropFirst()), key: key) || ClairDaemonLauncher.submit(String(text.dropFirst()), key: key)
          }
          return true
        }
        return ClairGhosttySurfaceView.submit(text, key: key) || ClairDaemonLauncher.submit(text, key: key)
      }
      let server = WorkbenchIPCServer(callerOf: { pid in
        let (keys, chats) = DispatchQueue.main.sync {
          MainActor.assumeIsolated {
            (store.state.projects.flatMap { p in
              let tree = p.name == store.state.project ? store.state.tree : store.state.layouts[p.name]?.tree
              return (tree?.leaves ?? []).filter { $0.kind == .terminal }.map { ClairWorkbenchStore.terminalKey(root: p.path, pane: $0.id) }
            }, store.chats.pids)
          }
        }
        return ClairCLIProcessScanner.terminal(of: pid, keys: keys, extra: chats)
      }) { req in
        let req = req.callerAsParent()
        return MCPGate.handle(
          req, registry: CommandRegistry.workbench,
          snapshot: {
            DispatchQueue.main.sync {
              MainActor.assumeIsolated {
                if req.command.hasPrefix("debug.") { store.syncDebugPhase() }
                return store.state
              }
            }
          },
          approve: { store.approve($0, $1, $2, caller: req.caller) },
          run: { recheck, confirmed in
            DispatchQueue.main.sync {
              MainActor.assumeIsolated {
                if req.command.hasPrefix("debug.") { store.syncDebugPhase() }
                if let e = recheck(store.state) { return .failure(e) }
                if store.openFromMate(req.command, req.input, caller: req.caller, confirmed: confirmed) { return .success(.ok) }
                return store.run(req.command, req.input, confirmed: confirmed)
              }
            }
          })
      }
      Task.detached(priority: .utility) { [weak self] in
        let started = (try? server.start()) != nil
        await MainActor.run {
          guard started, let self else { if started { server.stop() }; return }
          self.ipc = server
        }
      }
      let config = updateConfig
      Task.detached(priority: .utility) { _ = ClairUpdater.markStartupSuccess(config) }
      startAutomaticUpdateChecks()
      watchProject(refresh: true)
      buffers.language.onWorkspaceEdit = { [weak self] in self?.applyWorkspaceEdit($0) ?? false }
      buffers.onAskAgent = { [weak self] in self?.askAgent($0) }
      buffers.onMarkResolved = { [weak self] path in
        guard let self else { return }
        Task {
          guard await self.saveFile(path) else { return }
          self.run("git.stage", ["path": .string(path)])
          self.gitRevision += 1
        }
      }
      state.dropProposalTabs()
      stateChanged()
      // Only the running app announces itself to Claude Code; a test's store must not write ~/.claude/ide.
      if Self.main === self, persistURL != nil, Bundle.main.bundleURL.pathExtension == "app" { startClaudeIDE() }
    }

    isolated deinit { ipc?.stop(); updateTask?.cancel(); persistenceTask?.cancel(); releaseSleepAssertion() }

    /// ADR-0009: 5 s after launch, then hourly. Never applies on its own.
    private func startAutomaticUpdateChecks() {
      guard updateConfig.channel.hasUpdateFeed, updateConfig.publicKeyBase64 != nil, updateConfig.isInstalled else { return }
      updateTask = Task { [weak self] in
        try? await Task.sleep(for: .seconds(5))
        while !Task.isCancelled {
          await self?.checkForUpdate(manual: false)
          try? await Task.sleep(for: .seconds(3600))
        }
      }
    }

    public func checkForUpdate(manual: Bool) async {
      if case .installing = update { return }
      update = .checking
      do { update = .available(try await ClairUpdater.check(updateConfig)) } catch {
        if case ClairUpdateError.notNewer = error { update = .idle } else { update = manual ? .failed("\(error)") : .idle }
      }
    }

    /// The user pressed 適用: download, verify, stage, then quit so the helper can swap and relaunch.
    public func installUpdate() async {
      guard case .available(let u) = update else { return }
      update = .installing
      do {
        try await ClairUpdater.install(u, updateConfig)
        // The relaunched app must restore these pane ids to find its shells again: flush now, not in 100 ms.
        persistenceTask?.cancel()
        if let persistURL { try? state.save(to: persistURL) }
        ClairDaemonLauncher.keepsSessionsOnQuit = true
        NSApp.terminate(nil)
      } catch {
        update = .failed("\(error)")
        ClairIssueReporter.reportInBackground(
          "update: install failed (\(ClairIssueReporter.kind(of: error)))",
          "Installing \(u.version) over \(u.currentVersion) failed: \(error)\n\nArtifact: \(u.artifact.url)")
      }
    }

    /// Closes a terminal pane the GUI itself opened, in any Project, and ends its shell (the review chat).
    func closeTerminal(_ key: String) {
      state.closeTerminal(key)
      ClairDaemonLauncher.closeSession(key: key); ClairGhosttySurfaceView.discard(key: key)
      refreshSleepAssertion(); persistState()
    }

    /// V09: block idle system sleep while agents run (AC power; battery only if opted in). Display may still sleep.
    private func refreshSleepAssertion() {
      let ac = (IOPSGetProvidingPowerSourceType(nil)?.takeRetainedValue() as String?) == kIOPSACPowerValue
      if state.preventsSleep(onACPower: ac) {
        guard sleepAssertion == 0 else { return }
        IOPMAssertionCreateWithName(kIOPMAssertPreventUserIdleSystemSleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
          "Clair: agent running" as CFString, &sleepAssertion)
      } else { releaseSleepAssertion() }
    }

    private func releaseSleepAssertion() {
      guard sleepAssertion != 0 else { return }
      IOPMAssertionRelease(sleepAssertion); sleepAssertion = 0
    }

    public static var defaultPersistURL: URL {
      ClairChannel.current.migrateLegacyWorkspace()
      return ProcessInfo.processInfo.environment["CLAIR_WORKSPACE_FILE"].map { URL(fileURLWithPath: $0) }
        ?? ClairChannel.current.dataURL.appending(path: "workspace.json")
    }

    /// First launch: `CLAIR_PROJECT_ROOT`, else the launch directory, else home.
    private static var seedRoot: String {
      let cwd = FileManager.default.currentDirectoryPath
      return ProcessInfo.processInfo.environment["CLAIR_PROJECT_ROOT"] ?? (cwd == "/" ? NSHomeDirectory() : cwd)
    }

    /// `card`: a page, picture or note a Mate made (`path` absolute), shown as it reads rather than in the editor, and only
    /// while that request's thread is open (owner, 2026-12-16).
    /// `shell`: one of ⌘J's shells, `path` its daemon key.
    /// `editing`: a Mate's file in the real editor instead of as it reads, switched in place in the same tab — the Mate
    /// opens it that way when it wants the owner to write in it (`file.open`), as it reads to review (owner, 2026-12-18).
    struct ConciergeFile: Hashable {
      let project: String, root: String, path: String
      var card: String? = nil
      var shell = false
      var editing = false
      var preview: Bool { card != nil && !editing }
      var kind: PaneKind { shell ? .terminal : preview ? .preview : .editor }
    }
    /// The concierge screen's right column, split like the IDE's panes (owner, 2026-12-21): ⌘D / ⌘⇧D put a shell
    /// right of / below the focused pane, ⌃⌘D stacks one onto it, and whatever else the screen opens — files of any
    /// Project (shown with the Project's own buffers), a Mate's previews — stacks onto the focused pane. Leaf ids name
    /// `conciergeItems`. ponytail: kept for the session only.
    var conciergeTree: PaneTree?
    var conciergeItems: [Int: ConciergeFile] = [:]
    /// Previews of threads not open now, oldest first: they leave the column with their thread and come back with it
    /// (stacked onto the focused pane; their old place is not kept).
    var conciergeParked: [ConciergeFile] = []
    /// ⌘J with a shell in front hides the column; what it holds stays.
    var conciergeHidden = false
    /// The column's focused pane, also while hidden.
    private var conciergeFocused: (id: Int, file: ConciergeFile)? {
      conciergeTree.flatMap { t in conciergeItems[t.focused].map { (t.focused, $0) } }
    }
    /// The focused pane's item, nil while the column is hidden or empty.
    var conciergeFile: ConciergeFile? { conciergeHidden ? nil : conciergeFocused?.file }
    /// The column as shown, nil while hidden or empty.
    var conciergeShownTree: PaneTree? { conciergeHidden ? nil : conciergeTree }
    /// The Mate thread open on the concierge screen: its previews come into the column and the other threads' leave;
    /// opening a thread brings its latest preview forward unless a file or shell is in front.
    var conciergeCard: String? {
      didSet {
        guard conciergeCard != oldValue else { return }
        // A thread's files (previews and ones switched to the editor) go and come with it.
        let keep = conciergeFocused.flatMap { $0.file.card != nil ? nil : $0.id }
        for (id, f) in conciergeItems.sorted(by: { $0.key < $1.key }) where f.card != nil && f.card != conciergeCard {
          dropConciergeLeaf(id); conciergeParked.append(f)
        }
        let back = conciergeParked.filter { $0.card == conciergeCard }
        conciergeParked.removeAll { $0.card == conciergeCard }
        for f in back { addConciergeLeaf(f) }
        if let keep { conciergeTree?.focus(keep) }
        // The focused pane changed: a file shows only once it is its Project's active one.
        if conciergeShown, let f = conciergeFile, f.kind == .editor, !isActive(f) {
          selectConciergeFile(f)
        }
      }
    }
    /// Set by the shell while the concierge screen is up: `file.open` then lands in the column instead of the IDE.
    /// The column's editor is the Project's own, so a file opened there is a tab of its Project while the screen is up;
    /// leaving the screen closes the ones the column put there, and coming back opens the focused one again (2026-12-16
    /// owner request: a Mate's files are not opened in the IDE).
    var conciergeShown = false {
      didSet {
        guard conciergeShown != oldValue else { return }
        if conciergeShown {
          if let f = conciergeFile, f.kind == .editor { selectConciergeFile(f) }
        } else {
          for (project, files) in Dictionary(grouping: conciergeOwned, by: \.project) {
            state.closeCleanTabs(files.map(\.path), project: project)
          }
          conciergeOwned = []
        }
      }
    }
    /// Files the column opened that were not tabs of their Project before. ponytail: not persisted, so quitting on the
    /// concierge screen leaves them as IDE tabs; release them at quit if that shows up.
    var conciergeOwned: Set<ConciergeFile> = []
    /// ⌘J on the concierge screen: a scratch shell in the column, for a quick command (2026-11-16 owner request).
    /// Hidden, it lives on in the daemon under `scratchKey`.
    static let conciergeShell = ConciergeFile(project: "", root: "", path: ClairAppShell.scratchKey, shell: true)

    /// ⌘J: hides the column when a shell is in front, else brings a shell forward (the first one, made if none).
    func toggleConciergeTerminal() {
      if conciergeFile?.shell == true { conciergeHidden = true }
      else if conciergeHidden, conciergeFocused?.file.shell == true { conciergeHidden = false }
      else {
        let first = conciergeItems.filter(\.value.shell).min { $0.key < $1.key }?.value
        selectConciergeFile(first ?? Self.conciergeShell)
      }
    }

    /// ⌘D / ⌘⇧D: another shell right of / below the focused pane; ⌃⌘D (`axis` nil) stacks it onto the focused pane.
    /// It takes the first free key.
    func addConciergeShell(_ axis: PaneTree.Axis? = nil) {
      let keys = Set(conciergeItems.values.map(\.path))
      let key = sequence(first: 1) { $0 + 1 }.lazy.map { $0 == 1 ? ClairAppShell.scratchKey : "\(ClairAppShell.scratchKey)-\($0)" }
        .first { !keys.contains($0) }!
      conciergeHidden = false
      addConciergeLeaf(ConciergeFile(project: "", root: "", path: key, shell: true), split: axis)
    }

    /// Focuses `f`'s pane (stacked onto the focused pane if new); a file through `file.open`, so it is its Project's
    /// active one.
    func selectConciergeFile(_ f: ConciergeFile) {
      // A Mate's file in the editor opens as its Project's tab only while the screen is up; showing it opens it then.
      guard f.kind == .editor, !f.editing || conciergeShown else { return putConciergeInFront(f) }
      run("file.open", ["path": .string(f.editing ? f.path : URL(fileURLWithPath: f.root).appending(path: f.path).standardizedFileURL.path)])
    }

    /// A click on a column pane: it takes the focus.
    func focusConcierge(_ id: Int) {
      if let f = conciergeItems[id] { selectConciergeFile(f) }
    }

    /// Whether the editor's active file is `f` (a Mate's file in the editor, by its absolute path).
    func isActive(_ f: ConciergeFile) -> Bool {
      guard f.editing, let p = state.active, let root = activeRoot else { return f.project == state.project && f.path == state.active }
      return Self.canonical(URL(fileURLWithPath: root).appending(path: p).path) == Self.canonical(f.path)
    }

    /// Whether the editor's active file is one the Mate screen's column shows; when not, the IDE comes back.
    var conciergeHoldsActive: Bool { conciergeItems.values.contains(where: isActive) }

    private static func canonical(_ path: String) -> String { URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath().path }

    private func putConciergeInFront(_ f: ConciergeFile) {
      conciergeHidden = false
      if let id = conciergeItems.first(where: { $0.value == f })?.key { conciergeTree?.focus(id) } else { addConciergeLeaf(f) }
    }

    /// A new pane for `f`, focused: beside the focused pane on `axis`, else stacked onto it.
    private func addConciergeLeaf(_ f: ConciergeFile, split axis: PaneTree.Axis? = nil) {
      guard var t = conciergeTree else {
        conciergeTree = PaneTree(single: f.kind)
        conciergeItems = [conciergeTree!.focused: f]
        return
      }
      let at = t.focused, id = t.split(at, axis ?? .horizontal, kind: f.kind)
      if axis == nil { t.stackLeaf(id, onto: at) }
      t.focus(id)
      conciergeItems[id] = f
      conciergeTree = t
    }

    /// Takes a pane out of the column; the last one empties it.
    private func dropConciergeLeaf(_ id: Int) {
      guard conciergeItems.removeValue(forKey: id) != nil else { return }
      if conciergeItems.isEmpty { conciergeTree = nil } else { conciergeTree?.close(id) }
    }

    /// A pane header dragged onto another pane: beside it on `edge`, or stacked onto it (`edge` nil). A tab dragged
    /// along its own stack's tab row takes the target's place there.
    func moveConcierge(_ id: Int, to target: Int, _ edge: PaneTree.Edge?) {
      if let edge { conciergeTree?.moveLeaf(id, to: target, edge) } else { conciergeTree?.stackLeaf(id, onto: target) }
      if let f = conciergeFile, f.kind == .editor { selectConciergeFile(f) }
    }

    /// One pane header dropped on another: the two trade what they show.
    func swapConcierge(_ a: Int, _ b: Int) {
      guard let x = conciergeItems[a], let y = conciergeItems[b] else { return }
      (conciergeItems[a], conciergeItems[b]) = (y, x)
    }

    /// A Mate's attachment or question material, shown in the column.
    func openConciergePreview(_ path: String, card: String) {
      conciergeCard = card
      showMatePreview(path, card: card)
    }

    /// A file of `card`'s thread, as it reads or in the editor: in the column now if that thread is open, else when it is
    /// opened next. A file already there switches in its own pane; `editing` nil keeps how it is shown.
    func showMatePreview(_ path: String, card: String, editing: Bool? = nil) {
      let same = { (f: ConciergeFile) in f.card == card && f.path == path }
      let id = conciergeItems.first { same($0.value) }?.key, parked = conciergeParked.firstIndex(where: same)
      let was = id.flatMap { conciergeItems[$0] } ?? parked.map { conciergeParked[$0] }
      let f = ConciergeFile(project: "", root: "", path: path, card: card, editing: editing ?? was?.editing ?? false)
      // In the column before `file.open` runs, so the opened file lands in this pane, not a new one.
      if let id { conciergeItems[id] = f } else if conciergeCard == card { addConciergeLeaf(f) }
      if conciergeCard == card { selectConciergeFile(f) }
      else if let parked { conciergeParked[parked] = f } else if id == nil { conciergeParked.append(f) }
    }

    /// A Mate's agent showing a file — `clair open`, `file.preview`, `tool.add` / `tool.open` — shows it in its request's
    /// thread on the Mate screen, never in the IDE, on either screen (owner, 2026-12-17). Returns false when the call is
    /// not a Mate's or names no file, and the command then runs as usual.
    func openFromMate(
      _ command: String, _ input: CommandInput, caller: String?, confirmed: Bool = false, todos: @autoclosure () -> [ClairTodo] = ClairTodo.list()
    ) -> Bool {
      guard ["file.open", "file.preview", "tool.add", "tool.open"].contains(command), input["open"] != .bool(false),
        input["wait"] != .bool(true), let caller, let card = todos().first(where: { $0.mate && $0.agent == caller })
      else { return false }
      let named: String? = switch input[command == "tool.open" ? "name" : "path"] {
      case .string(let v)?: command == "tool.open" ? HTMLTools.find(v)?.path : v
      default: nil
      }
      guard let path = named.map({ URL(fileURLWithPath: $0).standardizedFileURL.path }), path.hasPrefix("/"),
        FileManager.default.fileExists(atPath: path)
      else { return false }
      // `tool.add` still keeps its copy among the HTML tools; only the pane is not opened.
      if command == "tool.add" { var i = input; i["open"] = .bool(false); _ = run(command, i, confirmed: confirmed) }
      // `file.open` asks the owner to write in it, so it opens in the editor; the others are to read.
      showMatePreview(path, card: card.path, editing: command == "file.open")
      return true
    }

    /// Takes `f`'s pane (the focused one by default) out of the column; closing a shell also ends it, and a preview does
    /// not come back with its thread. The focus goes where the IDE's ⌘W sends it.
    func closeConciergeFile(_ f: ConciergeFile? = nil) {
      guard let id = f.map({ f in conciergeItems.first { $0.value == f }?.key }) ?? conciergeFocused?.id, let item = conciergeItems[id]
      else { return }
      let focused = conciergeFocused?.id == id
      if item.shell { closeTerminal(item.path) }
      dropConciergeLeaf(id)
      if focused, let g = conciergeFile, g.kind == .editor { selectConciergeFile(g) }
    }

    /// The pane, split and stack commands on the concierge screen act on the column (the IDE's panes are hidden under
    /// it); true when `id` was one of them.
    private func runConciergePane(_ id: String) -> Bool {
      switch id {
      case "pane.close": closeConciergeFile()
      case "terminal.show": toggleConciergeTerminal()
      case "pane.splitRight": addConciergeShell(.horizontal)
      case "pane.splitDown": addConciergeShell(.vertical)
      case "pane.splitStacked": addConciergeShell()
      case "pane.equalize": conciergeTree?.equalize()
      // ⌥⌘→ / ⌥⌘← and ⌃Tab / ⌃⇧Tab cycle the focused pane's stack, wrapping at the ends; the pane focus keys move
      // between the column's panes.
      case "tab.next", "pane.stackNext": conciergeTree?.cycleStack(1)
      case "tab.previous", "pane.stackPrevious": conciergeTree?.cycleStack(-1)
      case "pane.focusNext": conciergeTree?.focusNext()
      case "pane.focusPrevious": conciergeTree?.focusPrevious()
      default: return false
      }
      if id != "pane.close", let f = conciergeFile, f.kind == .editor, f.project != state.project || f.path != state.active {
        selectConciergeFile(f)
      }
      return true
    }

    @discardableResult
    public func run(_ id: String, _ input: CommandInput = [:], confirmed: Bool = false) -> Result<CommandResult, CommandError> {
      // ⌘W on the concierge screen closes the column's focused pane; a file the column opened leaves its Project with the screen.
      if conciergeShown, runConciergePane(id) { return .success(.ok) }
      let previousEditor = (state.project, state.active)
      let untitledBefore = state.untitled
      let tabsBefore = id == "file.open" && conciergeShown ? state.layouts.mapValues(\.tabs).merging([state.project: state.tabs]) { $1 } : [:]
      if id.hasPrefix("debug.") { syncDebugPhase() }
      // `file.save` from any caller (⌘S, CLI, MCP) writes the buffer first; a failed write keeps the dirty marker.
      if id == "file.save", let p = state.active, let root = activeRoot, buffers.isOpen(p) {
        let formatting = state.toggles["formatOnSave"] == true && !savingFormatted.contains(p)
        let builtin = formatting && formatBuffer(p, explicit: false)
        do {
          try buffers.save(p, root: root)
        } catch {
          let e = CommandError(.preconditionFailed, tr("保存できません: %@", error.localizedDescription))
          lastError = e; return .failure(e)
        }
        buffers.language.save(root + "/" + p, root: root)
        // A language server formats asynchronously: save what it returns as a second write.
        if formatting, !builtin { formatWithServer(p, root: root, thenSave: true) }
      }
      // A terminal Claude Code without hooks never reports its session: take it from its process so ⌘⇧T can resume it.
      if id == "pane.close", let live = claudeSessions[NotificationLog.paneKey(state.project, state.tree.focused)] {
        let pane = state.tree.focused
        if state.launches[pane] != nil { state.launches[pane]?.session = live.session }
        else { state.detectedLaunches[state.project]?[pane]?.session = live.session }
      }
      let closing =
        id == "pane.close" ? Self.terminalKey(root: activeRoot ?? state.project, pane: state.tree.focused)
        : { () -> String? in
          if id == "agent.close", case .string(let key)? = input["key"] { return key }
          if id == "todo.update", input["archived"] == .bool(true), case .string(let path)? = input["path"] { return state.archivedAgent(path: path) }
          return nil
        }()
      // Nobody reports the exit of a shell no pane shows: end that pane here, or the card's agent reads as still open.
      if id == "todo.run", case .string(let path)? = input["path"], let key = state.archivedAgent(path: path),
        !launching(key), ClairDaemonLauncher.shellIsGone(key: key) { closeTerminal(key) }
      let launchedBefore = Set(launchCommands().keys)
      let r: Result<CommandResult, CommandError>
      if id == "project.open", input.count == 1, case .string(let raw)? = input["path"],
        let path = WorkbenchProject.normalized(raw)
      {
        state.openProject(
          WorkbenchProject(name: URL(fileURLWithPath: path).lastPathComponent, path: path),
          scanFiles: false)
        r = .success(.ok)
      } else {
        r = registry.execute(id, input, confirmed: confirmed, state: &state)
      }
      switch r {
      case .failure(let e) where e.code == .confirmationRequired: pending = (id, input)
      // ponytail: kept for inspection only; no canvas error surface yet (U05/U07).
      case .failure(let e): lastError = e
      case .success:
        if previousEditor.0 != state.project || previousEditor.1 != state.active { state.editorContext = nil }
        lastError = nil
        if id == "pane.focus", case .int(let pane)? = input["id"] {
          state.notices.markRead(project: state.project, pane: pane)
        }
        if id == "agent.report" { agentReported(input) }
        // Opening an ignored folder (`data/`), unread until then, lists it on a rescan.
        if id == "explorer.toggle", case .string(let p)? = input["path"], state.expanded.contains(p), let root = activeRoot,
          WorkbenchFiles.cappedFolders(root: root, folders: state.projects.first { $0.path == root }?.folders ?? []).contains(p)
        { refreshProjectFiles() }
        if id == "settings.choose", case .string("filesExclude")? = input["key"] { refreshProjectFiles() }
        // A launch (todo.run, scheduled, CLI) into a pane that is not on screen would otherwise wait for its surface.
        for (key, l) in launchCommands() where !launchedBefore.contains(key) {
          launchedAt[key] = .now
          ClairDaemonLauncher.startHeadless(key: key, cwd: l.cwd, command: l.command)
        }
        if id == "notice.post", let n = state.notices.items.first, n.kind == .posted, !n.read { announce(n, true) }
        if id == "notice.toggle", state.noticesOpen { noticeStack = [] }
        // No activate on file.open / file.preview / tool.*: an agent's open must not pull Clair in front of what the user
        // is doing (2026-12-07 owner request). Finder / Dock opens are brought forward by macOS itself.
        // Disk wins on reopen: a clean buffer that no longer matches the file is read again. The watcher never sees a file
        // outside the Project (`../`) or in a hidden folder, and a closed tab stays cached, so its first read stuck forever.
        if id == "file.open", let p = state.active, let root = activeRoot, !state.dirty.contains(p),
          case .ready(let m)? = buffers.peek(p), let disk = FileManager.default.contents(atPath: root + "/" + p),
          disk != Data(m.buffer.snapshot.string().utf8)
        {
          buffers.drop([p]); state.editorContext = nil
        }
        if id == "file.open", conciergeShown, let p = state.active, let root = activeRoot {
          let f = ConciergeFile(project: state.project, root: root, path: p)
          if tabsBefore[state.project]?.contains(p) != true { conciergeOwned.insert(f) }
          // A Mate's file switched to the editor stays its own tab.
          putConciergeInFront(conciergeItems.values.first { $0.editing && isActive($0) } ?? f)
        }
        if id == "file.open", case .int(let line)? = input["line"], let p = state.active {
          let column: Int = if case .int(let c)? = input["column"] { c } else { 0 }
          buffers.reveal(p, line: line, column: column)
        }
        if id == "editor.definition" || id == "editor.references" { navigate(references: id == "editor.references") }
        if id == "editor.navigateBack" || id == "editor.navigateForward", let to = state.navigation.current, let p = state.active {
          buffers.reveal(p, line: to.line, column: to.column)
        }
        if id.hasPrefix("debug.") { runDebugCommand(id, input) }
        if ["cli.install", "skill.install", "cli.uninstall", "skill.uninstall", "claudeEditor.install", "claudeEditor.uninstall", "claudePlugin.install", "claudePlugin.uninstall"].contains(id) {
          Self.install(String(id.prefix { $0 != "." }), remove: id.hasSuffix("uninstall"))
        }
        if let view = state.active.flatMap(buffers.view) {
          switch id {
          case "editor.fold": view.foldAtCaret()
          case "editor.unfold": view.unfoldAtCaret()
          case "editor.foldAll": view.foldAll()
          case "editor.unfoldAll": view.unfoldAll()
          default: break
          }
        }
        if id == "editor.language", let p = state.active {
          EditorLanguageID.overrides = state.languageOverrides  // before the rebuild below re-detects
          languageNotice = nil
          buffers.relanguage(p)
        }
        if id == "settings.languageServer", case .string(let name)? = input["language"], let lang = EditorLanguageID.named(name) {
          let old = lang.languageServer?.executable  // still the previous override: the static is pushed just below
          EditorLanguageID.serverOverrides = state.languageServers
          restartLanguageServer(lang, replacing: old)
        }
        if id == "editor.format", let p = state.active {
          if !formatBuffer(p, explicit: true), let root = activeRoot { formatWithServer(p, root: root, thenSave: false) }
        }
        if let p = state.active, let features = buffers.features(p) {
          switch id {
          case "editor.hover": features.hoverAtCaret()
          case "editor.rename": features.rename()
          case "editor.codeAction": features.codeActions()
          default: break
          }
        }
        if (id == "palette.find" && state.findTargetsFocusedPane) || id == "editor.replace" {
          let pane = state.tree.focused
          if state.tree.leaves.first(where: { $0.id == pane })?.kind == .terminal {
            PaneFind.shared.show(pane: pane, seed: ClairGhosttySurfaceView.selectedText(inPane: pane))
          } else if state.tree.leaves.first(where: { $0.id == pane })?.kind == .preview || (id == "palette.find" && state.showsRendered(state.active)) {
            if state.findTargetsFocusedPane { PaneFind.shared.show(pane: pane, seed: nil) }
          } else if let p = state.active {
            buffers.showFind(p, replace: id == "editor.replace")
          }
        }
        if id == "editor.fileSymbols" { showFileSymbols() }
        if id == "editor.problems" { showProblems() }
        if id == "project.choose" { chooseProject() }
        // ⌘N, or the New File that closing the last tab opens: an empty buffer, never a read of a file that is not there.
        buffers.drop(untitledBefore.subtracting(state.untitled))  // closed ⌘N buffers are discarded
        if let p = state.active, state.untitled.contains(p) { buffers.openEmpty(p) }
        // ADR-0035: `agent.chat` was approved by the registry; the process starts here, in the Project root.
        if id == "agent.chat", case .success(.text(let chat)) = r, let root = activeRoot {
          var fork: String?
          if case .string(let f)? = input["fork"] { fork = f }
          var resume: String?
          if case .string(let id)? = input["resume"] { resume = id }
          if let cwd = resume.map({ resumeDir($0, root: root) }) ?? root { chats.open(chat, cwd: cwd, resume: resume != nil, fork: fork) }
        }
        // ADR-0036: a chat is read once the person has had its pane focused.
        let nowChat = state.chats[state.tree.focused]
        for c in [focusedChat, nowChat].compactMap({ $0 }) { chats.sessions[c]?.unread = false }
        focusedChat = nowChat
        // ADR-0036: a chat lives as long as some Project's pane shows it; closing the pane (or the Project) ends its process.
        if !chats.sessions.isEmpty {
          let shown = Set(state.chats.values).union(state.layouts.values.flatMap { $0.chats.values })
          for chat in chats.sessions.keys where !shown.contains(chat) { chats.close(chat) }
        }
        if id == "agent.mention" { mentionSelectionToClaude() }
        if id == "agent.ask" { askAgentAboutSelection() }
        if id == "terminal.askAgent" { askAgentAboutTerminalSelection() }
        // Closing a proposal's tab answers Claude Code's waiting openDiff as rejected (ADR-0022).
        if id == "diff.close", case .string(let proposal)? = input["proposal"], proposals[proposal] != nil { closeProposal(proposal) }
        if id.hasPrefix("project.") { refreshClaudeLock() }
        if let closing { ClairDaemonLauncher.closeSession(key: closing); ClairGhosttySurfaceView.discard(key: closing) }  // T09: closing a pane ends its shell; closing a window does not
        if id == "agent.launch" || closing != nil
          || (id == "settings.set" && input["key"] == .string("preventSleepOnBattery"))
        { refreshSleepAssertion() }
        if id == "window.restart" { windowGeneration += 1 }
        if id == "app.restart" { restartApp() }
        if id == "app.investigateCrash" { investigateCrash() }
        watchProject()
        persistState()
      }
      // Agent-context commands: the registry validated the call; the answer comes from the GUI's live state.
      if case .success = r, let answer = answerAgentContext(id, input) {
        if case .failure(let e) = answer { lastError = e }
        return answer
      }
      return r
    }

    /// Collects the crash/anomaly report off main, then hands it to the default agent in a new pane.
    private func investigateCrash() {
      languageNotice = tr("クラッシュ情報を集めています…")
      Task {
        let path = await Task.detached(priority: .userInitiated) { () -> String? in
          let url = ClairChannel.current.dataURL.appending(path: "crash-investigation.md")
          return (try? ClairCrashInvestigation.report().write(to: url, atomically: true, encoding: .utf8)) == nil ? nil : url.path
        }.value
        guard let path else { languageNotice = tr("クラッシュ情報を書き出せませんでした"); return }
        languageNotice = nil
        let profile = AgentProfile.named(state.choices["defaultAgent"] ?? "")?.id ?? "claude"
        // The palette pick is the user's approval, as with review launches.
        if case .failure(let e) = run(
          "agent.launch", ["profile": .string(profile), "prompt": .string(ClairCrashInvestigation.prompt(report: path))], confirmed: true)
        { languageNotice = e.message }
      }
    }

    /// ADR-0036: a resumed chat runs where its conversation ran (Claude Code records the folder). When that folder is
    /// gone (a removed worktree), the person chooses whether to open it at the Project root instead; nil = not now.
    func resumeDir(_ session: String, root: String) -> String? {
      guard let dir = AgentHistoryReader.claudeCwd(session: session), dir != root else { return root }
      var isDir: ObjCBool = false
      if FileManager.default.fileExists(atPath: dir, isDirectory: &isDir), isDir.boolValue { return dir }
      let alert = NSAlert()
      alert.messageText = tr("元の場所がありません")
      alert.informativeText = tr("%@ はもうありません。Project のルートで開きますか？", (dir as NSString).abbreviatingWithTildeInPath)
      alert.addButton(withTitle: tr("Project のルートで開く")); alert.addButton(withTitle: tr("キャンセル"))
      return alert.runModal() == .alertFirstButtonReturn ? root : nil
    }

    private func restartApp() {
      guard state.dirty.isEmpty, state.layouts.values.allSatisfy({ $0.dirty.isEmpty }) else {
        let alert = NSAlert()
        alert.messageText = tr("未保存の変更があります")
        alert.informativeText = tr("変更を保存してからアプリを再起動してください。")
        alert.runModal()
        return
      }
      guard let executable = Bundle.main.executableURL else { return }
      let launch: [String]
      if ProcessInfo.processInfo.environment["CLAIR_DEV_SUPERVISED"] != nil {
        launch = [executable.path]
      } else if Bundle.main.bundleURL.pathExtension == "app" {
        launch = ["/usr/bin/open", "-n", "-a", Bundle.main.bundleURL.path]
      } else {
        launch = [executable.path]
      }
      persistenceTask?.cancel()
      do {
        if let persistURL { try state.save(to: persistURL) }
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/bin/sh")
        helper.arguments = ["-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.1; done; shift; exec \"$@\"", "clair-restart", String(ProcessInfo.processInfo.processIdentifier)] + launch
        helper.standardInput = FileHandle.nullDevice
        helper.standardOutput = FileHandle.nullDevice
        helper.standardError = FileHandle.nullDevice
        try helper.run()
        if let handoff = ProcessInfo.processInfo.environment["CLAIR_DEV_RESTART_PID_FILE"] {
          do {
            try String(helper.processIdentifier).write(toFile: handoff, atomically: true, encoding: .utf8)
          } catch {
            helper.terminate()
            throw error
          }
        }
        ClairDaemonLauncher.keepsSessionsOnQuit = true
        NSApp.terminate(nil)
      } catch {
        let alert = NSAlert()
        alert.messageText = tr("アプリを再起動できませんでした")
        alert.informativeText = error.localizedDescription
        alert.runModal()
      }
    }

    /// ⌘K install rows: the result is an alert because the palette has already closed (the settings rows show it inline).
    private static func install(_ kind: String, remove: Bool) {
      Task.detached {
        let what = kind == "cli" ? tr("clair コマンド") : kind == "skill" ? "Agent skill" : kind == "claudePlugin" ? tr("Claude Code の plugin") : tr("Ctrl+G の editor 設定")
        let verb = remove ? tr("アンインストール") : tr("インストール")
        let message: String
        do {
          switch (kind, remove) {
          case ("cli", false): try ClairDaemonLauncher.installCommand()
          case ("cli", true): try ClairDaemonLauncher.uninstallCommand()
          case ("skill", false): try ClairSkills.install()
          case ("skill", true): try ClairSkills.uninstall()
          case ("claudePlugin", false): try ClairClaudePlugin.install(claude: ClairLoginCommand.claude)
          case ("claudePlugin", true): try ClairClaudePlugin.uninstall(claude: ClairLoginCommand.claude)
          case (_, false): try ClairClaudeEditor.install()
          case (_, true): try ClairClaudeEditor.uninstall()
          }
          message = tr("%@を%@しました。", what, verb)
        } catch { message = tr("%@を%@できません: %@", what, verb, error.localizedDescription) }
        await MainActor.run {
          let alert = NSAlert()
          alert.messageText = message
          alert.runModal()
        }
      }
    }

    private func runDebugCommand(_ id: String, _ input: CommandInput) {
      guard let session = debugger() else { return }
      switch id {
      case "debug.launch":
        guard case .string(let program)? = input["program"] else { return }
        let mode: String = if case .string(let value)? = input["mode"] { value } else { "debug" }
        Task { await session.start(.launch(program: program, mode: mode)) }
      case "debug.attach":
        guard case .int(let pid)? = input["pid"] else { return }
        Task { await session.start(.attach(pid: pid)) }
      case "debug.breakpoint":
        guard case .string(let path)? = input["path"], case .int(let line)? = input["line"] else { return }
        session.toggleBreakpoint(path: URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath().path, line: line)
      case "debug.selectThread":
        if case .int(let id)? = input["id"] { session.selectThread(id) }
      case "debug.selectFrame":
        if case .int(let id)? = input["id"] { session.selectFrame(id) }
      case "debug.expandVariable":
        if case .string(let id)? = input["id"], let variable = session.variables.first(where: { $0.id == id }) { session.expandVariable(variable) }
      case "debug.continue", "debug.pause", "debug.stepOver", "debug.stepInto", "debug.stepOut":
        let request = ["debug.stepOver": "next", "debug.stepInto": "stepIn", "debug.stepOut": "stepOut"][id] ?? String(id.dropFirst(6))
        Task { await session.control(request) }
      case "debug.restart": Task { await session.restart() }
      case "debug.stop": Task { await session.stop() }
      default: break
      }
    }

    // MARK: - E12 language-server navigation

    /// Rows of the symbols / references palette (filled from the language server, not the registry).
    private(set) var languageItems: [PaletteItem] = []
    /// A one-line result of the last navigation ("定義が見つかりません" …), shown in the status bar.
    var languageNotice: String?

    private func item(_ l: LanguageServerLocation, root: String) -> PaletteItem {
      let shown = l.path.hasPrefix(root + "/") ? String(l.path.dropFirst(root.count + 1)) : l.path
      return PaletteItem(
        title: l.title, hint: "\(shown):\(l.line + 1)", id: "file.open",
        input: ["path": .string(l.path), "line": .int(l.line + 1), "column": .int(l.character)])
    }

    /// Definition jumps straight to the (first) target; references open as a palette list.
    private func navigate(references: Bool) {
      guard let rel = state.active, let root = activeRoot, case .ready(let m)? = buffers.peek(rel),
        let caret = m.selection.selections.last?.head
      else { return }
      let path = root + "/" + rel
      let at = try? m.buffer.snapshot.position(at: caret, columnUnit: UTF16Unit.self, rounding: .down)
      let from = EditorLocation(path: path, line: (at?.line.value ?? 0) + 1, column: at?.column.value ?? 0)
      guard EditorLanguageID.detect(path: path)?.languageServer != nil else {
        languageNotice = tr("このファイルの言語サーバーはありません")
        return
      }
      languageNotice = nil
      Task {
        let found =
          references
          ? await buffers.language.references(path, root: root, at: caret)
          : await buffers.language.definition(path, root: root, at: caret)
        guard activeRoot == root, state.active == rel else { return }
        guard let found, !found.isEmpty else {
          languageNotice =
            found == nil
            ? tr("言語サーバーが応答しません") : (references ? tr("参照が見つかりません") : tr("定義が見つかりません"))
          return
        }
        // E17: several definitions are listed like references; the history records direct jumps only.
        // ponytail: a definition picked from that list is not added to ⌃- history; record it in file.open if missed.
        if references || found.count > 1 {
          languageItems = found.map { item($0, root: root) }
          run("palette.references")
        } else {
          let target = found[0]
          state.navigation.jump(from: from, to: EditorLocation(path: target.path, line: target.line + 1, column: target.character))
          run("file.open", ["path": .string(target.path), "line": .int(target.line + 1), "column": .int(target.character)])
        }
      }
    }

    /// `workspace/symbol` for the ⌘T palette, across the active Project's running servers.
    func searchSymbols(_ query: String) async {
      guard let root = activeRoot else { languageItems = []; return }
      let found = await buffers.language.symbols(root: root, matching: query)
      // `.task(id: query)` cancels the previous search; servers may answer out of order, so an older
      // query's late reply must not replace the newer one.
      guard !Task.isCancelled, activeRoot == root, state.palette == .symbols else { return }
      languageItems = found.prefix(200).map { item($0, root: root) }
    }

    /// Reloads the focused pane when it is an HTML preview; false otherwise.
    func reloadFocusedHTMLPreview() -> Bool {
      guard !conciergeShown, case .success = run("preview.reload") else { return false }
      return true
    }

    /// Menu/palette entry point. Saving may materialise and write a 10 MiB snapshot, so the native
    /// UI acknowledges the shortcut immediately and completes the durable write off-main.
    public func performFromUI(_ id: String, _ input: CommandInput = [:]) {
      // The concierge screen owns ⌘W (its editor column / chat); the IDE rewrites below would close a Project tab.
      if id == "pane.close", conciergeShown { _ = run("pane.close"); return }
      // Nothing but the empty editor (or the home screen) left: ⌘W quits like ⌘Q, confirmation included.
      // The editor showing a diff: ⌘W closes that diff tab (the command does it), never the file tab behind it.
      if id == "pane.close", state.tree.focused == state.diffPane { _ = run("pane.close"); return }
      if id == "pane.close", state.panesClosed || (state.active == nil && state.tree.leaves.map(\.kind) == [.editor]) {
        NSApp.terminate(nil); return
      }
      // ⌘⇧T is the person's own action, like a restored chat pane's start button: a reopened chat resumes right away.
      // Not in `run`: an agent's `tab.reopenClosed` must not start a `claude` process without the agent.chat approval.
      if id == "tab.reopenClosed" {
        _ = run(id)
        if let chat = state.chats[state.tree.focused], chats.sessions[chat] == nil, let root = activeRoot,
          let dir = resumeDir(chat, root: root) { chats.open(chat, cwd: dir, resume: true) }
        return
      }
      guard id == "file.save" else { _ = run(id, input, confirmed: ["app.restart", "app.investigateCrash", "agent.chat"].contains(id)); return }
      Task { await saveActiveFile() }
    }

    /// Runs Git commands through the same typed registry as CLI/MCP without blocking SwiftUI.
    /// A click on an explicitly labelled Pull/Push control is the native confirmation for its
    /// external risk; non-UI callers still have to pass the registry confirmation gate.
    func performGitFromUI(_ commands: [(String, CommandInput)], confirmed: Bool = false) async -> String? {
      guard let root = activeRoot else { return tr("Git Project ではありません。") }
      let project = state.project
      let snapshot = state
      let registry = registry
      let changesWorkingTree = commands.contains { $0.0 == "git.switch" || $0.0 == "git.pull" || $0.0 == "git.discard" }
      if changesWorkingTree { beginGitFilesystemMutation(root: root) }
      let result = await Task.detached(priority: .userInitiated) {
        var detached = snapshot
        for (id, input) in commands {
          switch registry.execute(id, input, confirmed: confirmed, state: &detached) {
          case .failure(let error): return (error.message as String?, detached)
          case .success(.text(let message)): return (message as String?, detached)
          case .success: continue
          }
        }
        return (nil as String?, detached)
      }.value
      if changesWorkingTree { endGitFilesystemMutation(root: root) }
      guard state.project == project, activeRoot == root else { return result.0 }
      if changesWorkingTree {
        buffers.dropAll(except: state.dirty.union(state.untitled))
      }
      if result.0 == nil {
        state.files = result.1.files
        if let updated = result.1.projects.first(where: { $0.name == project }),
          let index = state.projects.firstIndex(where: { $0.name == project })
        {
          state.projects[index].branch = updated.branch
        }
        if changesWorkingTree {
          let existing = Set(state.files.map(\.path))
          let currentTabs = state.tabs
          let dirty = state.dirty
          state.tabs = currentTabs.filter { existing.contains($0) || dirty.contains($0) }
          if state.active.map(state.tabs.contains) != true { state.active = state.tabs.last }
        }
        persistState()
      }
      return result.0
    }

    private func saveActiveFile() async {
      guard let path = state.active else { _ = run("file.save"); return }
      if state.untitled.contains(path) { nameRequest = path; return }
      _ = await saveFile(path)
    }

    /// Save the file shown in a diff editor, which may differ from the active tab.
    func saveFile(_ path: String) async -> Bool {
      guard let root = activeRoot, case .ready(let manager)? = buffers.peek(path) else {
        lastError = CommandError(.preconditionFailed, tr("保存できません: ファイルを開けません。"))
        return false
      }
      let project = state.project
      let snapshot = manager.buffer.snapshot
      let result = await Task.detached(priority: .userInitiated) {
        Result<Void, Error> {
          try snapshot.string().write(toFile: root + "/" + path, atomically: true, encoding: .utf8)
        }
      }.value
      switch result {
      case .success:
        // An edit made while the snapshot was being written is still unsaved.
        if manager.buffer.snapshot.revision == snapshot.revision {
          if state.project == project { state.dirty.remove(path) }
          else { state.layouts[project]?.dirty.remove(path) }
        }
        lastError = nil; persistState()
        return true
      case .failure(let error):
        lastError = CommandError(.preconditionFailed, tr("保存できません: %@", error.localizedDescription))
        return false
      }
    }

    /// Names the daemon shell behind one terminal pane. Keyed on the project path, not its name, so two
    /// projects with the same folder name never share a shell.
    static func terminalKey(root: String, pane: Int) -> String { "\(root)#\(pane)" }

    /// Every agent pane's daemon key in every open Project, with what it runs.
    func launchCommands() -> [String: (cwd: String, command: String)] {
      var out: [String: (cwd: String, command: String)] = [:]
      for p in state.projects {
        let launches = p.name == state.project ? state.launches : state.layouts[p.name]?.launches ?? [:]
        for (pane, l) in launches where !l.command.isEmpty { out[Self.terminalKey(root: p.path, pane: pane)] = (l.cwd, l.command) }
      }
      return out
    }

    var activeRoot: String? { let project = read(\.project); return read(\.projects).first { $0.name == project }?.path }

    /// U05: called by the editor surface on every committed edit.
    func edited(_ path: String) {
      // Every keystroke lands here: only the first one of a clean file is a visible change.
      if !state.dirty.contains(path) { state.dirty.insert(path) }
      if state.active == path, state.editorContext != nil { setUnobserved { $0.editorContext = nil } }
    }  // the GUI owns dirty; never persisted (principle 8)

    /// `editor.format`, and ⌘S when 保存時に整形 is on. Reformats the buffer outside the live view's
    /// own edit path, the way `ClairMarkdownPreview`'s table commit does: `buffers.refresh` rebuilds
    /// the on-screen surface from the buffer afterward. No-op for an unsupported format, or one already
    /// formatted (so it never manufactures a no-op undo step or a spurious dirty mark).
    /// Paths whose server-formatted text is being saved, so that save does not format again.
    private var savingFormatted: Set<String> = []

    /// `textDocument/formatting` into the buffer as one undo unit (through the view when it is live, so the server and
    /// highlighting see it like typing). With `thenSave` (format on save) a changed buffer is saved again.
    private func formatWithServer(_ path: String, root: String, thenSave: Bool) {
      guard EditorLanguageID.detect(path: root + "/" + path)?.languageServer != nil else {
        if !thenSave { languageNotice = tr("このファイルの言語サーバーはありません") }
        return
      }
      let tab = Int(state.choices["tabWidth"] ?? "") ?? 4
      Task {
        guard let (edits, snapshot) = await buffers.language.format(root + "/" + path, root: root, tabSize: tab, insertSpaces: true) else {
          if !thenSave { languageNotice = tr("言語サーバーはこのファイルを整形できません") }
          return
        }
        guard !edits.isEmpty, activeRoot == root, case .ready(let m)? = buffers.peek(path), m.buffer.snapshot.revision == snapshot.revision
        else { return }
        commit(edits, to: path, manager: m, label: tr("ドキュメントの整形"))
        guard thenSave, state.active == path else { return }
        savingFormatted.insert(path)
        _ = run("file.save")
        savingFormatted.remove(path)
      }
    }

    /// One transaction on an open buffer: through its live view (undo, server, highlight, split mirrors), else straight
    /// into the buffer with the surface rebuilt from it.
    private func commit(_ edits: [TextEdit], to path: String, manager m: EditorTransactionManager, label: String? = nil) {
      if let view = buffers.view(path), view.snapshot.revision == m.buffer.snapshot.revision, let typed = view.onCommitEdits {
        typed(edits)
        return
      }
      guard (try? m.apply(edits, label: label)) != nil else { return }
      buffers.refresh(path)
      edited(path)
    }

    /// Applies a language server's workspace edit (rename, a code action): open buffers of the active Project take it
    /// as an unsaved transaction; every other file is rewritten on disk (the watcher then refreshes the tree).
    /// All-or-nothing per file; false when any file could not take its edits.
    func applyWorkspaceEdit(_ edit: LanguageServerWorkspaceEdit) -> Bool {
      guard !edit.unsupported else { return false }
      var ok = true
      for (absolute, changes) in edit.files where !changes.isEmpty {
        if let root = activeRoot, absolute.hasPrefix(root + "/") {
          let rel = String(absolute.dropFirst(root.count + 1))
          if case .ready(let m)? = buffers.peek(rel) {
            guard let edits = LanguageServerTextEdit.editorEdits(changes, in: m.buffer.snapshot) else { ok = false; continue }
            commit(edits, to: rel, manager: m)
            continue
          }
        }
        guard let text = try? String(contentsOfFile: absolute, encoding: .utf8),
          let updated = LanguageServerTextEdit.apply(changes, to: text),
          (try? updated.write(toFile: absolute, atomically: true, encoding: .utf8)) != nil
        else { ok = false; continue }
      }
      return ok
    }

    /// Restarts `language`'s server in the active Project: re-resolves its executable and reopens the buffers it serves.
    /// `old` is the executable it used before a changed override, so that server stops too.
    func restartLanguageServer(_ language: EditorLanguageID, replacing old: String? = nil) {
      guard let root = activeRoot else { return }
      let executables = Set([old, language.languageServer?.executable].compactMap { $0 })
      Task {
        await buffers.language.restart(root: root, executables: executables)
        buffers.relanguageServed(by: executables)
      }
    }

    /// Runs `command` in a new terminal pane in the active Project root, typed and submitted so the user sees it run.
    /// ponytail: polls for the new pane's surface (it mounts after the layout change); gives up after ~5 s.
    func runInNewTerminal(_ command: String) {
      guard case .success(.pane(let pane)) = run("terminal.new") else { return }
      Task {
        for _ in 0..<50 {
          if ClairGhosttySurfaceView.send(command, toPane: pane) {
            try? await Task.sleep(for: .milliseconds(150))
            ClairGhosttySurfaceView.pressReturn(inPane: pane)
            return
          }
          try? await Task.sleep(for: .milliseconds(100))
        }
      }
    }

    /// Types `text` into this Project's running agent terminal and focuses it. No Return: the user reviews and sends.
    /// Without a running agent the request goes to the clipboard instead.
    func askAgent(_ text: String, exceptPane: Int? = nil) {
      let agents = state.agentSessions.filter { $0.project == state.project && !$0.status.isExited }
      guard let agent = agents.first(where: { $0.pane != exceptPane }) ?? agents.first,
        ClairGhosttySurfaceView.send(text, toPane: agent.pane)
      else {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        languageNotice = tr("実行中の Agent がありません。依頼文をコピーしました")
        return
      }
      languageNotice = nil
      run("pane.focus", ["id": .int(agent.pane)])
    }

    /// `agent.ask`: the editor selection as an `@file#Lstart-end` reference (the whole file without a selection).
    private func askAgentAboutSelection() {
      guard let rel = state.active else { return }
      guard let c = state.editorContext, c.selectedText != nil else { return askAgent("@\(rel) ") }
      askAgent(c.startLine == c.endLine ? "@\(rel)#L\(c.startLine) " : "@\(rel)#L\(c.startLine)-\(c.endLine) ")
    }

    /// `terminal.askAgent`: the focused terminal's selected output, pasted (bracketed) into another agent.
    private func askAgentAboutTerminalSelection() {
      let pane = state.tree.focused
      guard let text = ClairGhosttySurfaceView.selectedText(inPane: pane) else {
        languageNotice = tr("ターミナルで範囲を選択してください")
        return
      }
      askAgent("\u{1b}[200~" + tr("次のターミナル出力について調べてください:") + "\n" + text + "\u{1b}[201~", exceptPane: pane)
    }

    /// ⌘⇧O: the active file's symbols in the list palette.
    private func showFileSymbols() {
      guard let rel = state.active, let root = activeRoot else { return }
      guard EditorLanguageID.detect(path: root + "/" + rel)?.languageServer != nil else {
        languageNotice = tr("このファイルの言語サーバーはありません")
        return
      }
      Task {
        let symbols = await buffers.language.documentSymbols(root + "/" + rel, root: root)
        guard activeRoot == root, state.active == rel else { return }
        guard !symbols.isEmpty else { languageNotice = tr("シンボルが見つかりません"); return }
        languageNotice = nil
        languageItems = symbols.map {
          PaletteItem(
            title: String(repeating: "  ", count: min($0.depth, 6)) + $0.name, hint: "\(rel):\($0.line + 1)", id: "file.open",
            input: ["path": .string(root + "/" + rel), "line": .int($0.line + 1), "column": .int($0.character)], detail: $0.detail ?? "")
        }
        run("palette.references")
      }
    }

    /// ⌘⇧N / the titlebar "+": pick any folder and open it as a Project.
    private func chooseProject() {
      let panel = NSOpenPanel()
      panel.canChooseFiles = false; panel.canChooseDirectories = true
      if panel.runModal() == .OK, let url = panel.url { run("project.open", ["path": .string(url.path)]) }
    }

    /// ⌘⇧M: every diagnostic of the active Project's open documents, errors first.
    private func showProblems() {
      guard let root = activeRoot else { return }
      let order = ["error": 0, "warning": 1, "information": 2, "hint": 3]
      let all = agentDiagnostics(in: root, path: nil).sorted {
        (order[$0.severity] ?? 4, $0.path, $0.line) < (order[$1.severity] ?? 4, $1.path, $1.line)
      }
      guard !all.isEmpty else { languageNotice = tr("問題はありません"); return }
      languageNotice = nil
      let mark = ["error": "✕", "warning": "⚠︎", "information": "ⓘ", "hint": "·"]
      languageItems = all.prefix(500).map { d in
        let rel = d.path.hasPrefix(root + "/") ? String(d.path.dropFirst(root.count + 1)) : d.path
        return PaletteItem(
          title: "\(mark[d.severity] ?? "·") \(d.message.split(separator: "\n").first.map(String.init) ?? d.message)",
          hint: "\(rel):\(d.line)", id: "file.open",
          input: ["path": .string(d.path), "line": .int(d.line), "column": .int(d.column)])
      }
      run("palette.references")
    }

    /// false when no built-in formatter (JSON/SQL) handles `path`'s language, so its language server should be asked.
    private func formatBuffer(_ path: String, explicit: Bool) -> Bool {
      guard let root = activeRoot, case .ready(let m)? = buffers.peek(path) else { return false }
      let language = EditorLanguageID.detect(path: root + "/" + path)?.rawValue
      guard DocumentFormatter.isBuiltin(language) else { return false }
      let text = m.buffer.snapshot.string()
      guard let formatted = DocumentFormatter.format(language: language, text) else {
        if explicit { languageNotice = tr("構文エラーのため整形できません") }
        return true
      }
      guard formatted != text else { return true }
      // Only the changed lines, through the live view: rebuilding the surface lost the scroll position.
      let change = DocumentFormatter.changedLines(from: text, to: formatted)
      let range = TextUTF8Range(UTF8Offset(change.range.lowerBound), UTF8Offset(change.range.upperBound))
      commit([TextEdit(range: range, replacement: change.replacement)], to: path, manager: m, label: tr("ドキュメントの整形"))
      return true
    }

    /// Workspace commands must never synchronously encode and replace the persistence file on the
    /// main actor. Coalescing also keeps resize/focus bursts from queueing obsolete snapshots.
    private func persistState() {
      guard let persistURL else { return }
      let snapshot = state
      persistenceTask?.cancel()
      persistenceTask = Task.detached(priority: .utility) {
        try? await Task.sleep(for: .milliseconds(100))
        guard !Task.isCancelled else { return }
        try? snapshot.save(to: persistURL)
      }
    }

    /// V05: agent/external disk changes refresh the tree and drop unsaved markers (principle 8).
    private var watcher: FileWatcher?
    private var watched = ""
    private var scanGeneration = 0
    private var gitFilesystemMutationRoot: String?
    private var gitFilesystemMutationGeneration = 0

    private func beginGitFilesystemMutation(root: String) {
      gitFilesystemMutationGeneration += 1
      gitFilesystemMutationRoot = root
    }

    private func endGitFilesystemMutation(root: String) {
      let generation = gitFilesystemMutationGeneration
      Task { [weak self] in
        try? await Task.sleep(for: .milliseconds(500))
        guard let self, generation == self.gitFilesystemMutationGeneration,
          self.gitFilesystemMutationRoot == root
        else { return }
        self.gitFilesystemMutationRoot = nil
        guard let pending = self.pendingScan, pending.root == root else { return }
        self.pendingScan = nil
        self.diskChanged(
          pending.paths, root: pending.root, generation: pending.generation,
          preserveDirty: true)
      }
    }

    private func watchProject(refresh: Bool = false) {
      let project = state.projects.first { $0.name == state.project }
      let folders = project?.folders ?? []
      let key = ([state.project] + folders).joined(separator: "\0")  // adding/removing a folder re-watches
      guard watched != key else { return }
      let first = watched.isEmpty
      watched = key
      scanGeneration += 1
      let generation = scanGeneration
      if let gap = scanCooldown { gap.perform(); gap.cancel() }  // the switched-to Project scans now, not after the gap
      guard let root = project?.path else { watcher = nil; return }
      watcher = FileWatcher(root: root, folders: folders) { [weak self] paths in
        // Scan (directory walk + `git status`) off the main thread; only the state swap runs on it.
        // One scan at a time: events arriving meanwhile are merged and rescanned once.
        DispatchQueue.main.async { self?.diskChanged(paths, root: root, generation: generation) }
      }
      if refresh || !first { diskChanged([], root: root, generation: generation) }
    }

    func refreshProjectFiles() {
      guard let root = activeRoot else { return }
      diskChanged([], root: root, generation: scanGeneration)
    }

    private(set) var scanning = false
    /// The gap after a scan; run early when the shown Project changes.
    @ObservationIgnored private var scanCooldown: DispatchWorkItem?
    /// Bumped when a watched `.git/` file changes, so the Git view reloads even when the file list is unchanged (a branch switch).
    private(set) var gitRevision = 0
    private var pendingScan: (
      paths: Set<String>, root: String, generation: Int, preserveDirty: Bool
    )?

    private func diskChanged(
      _ paths: Set<String>, root: String, generation: Int, preserveDirty: Bool = false
    ) {
      guard generation == scanGeneration, root == activeRoot else { return }
      if gitFilesystemMutationRoot == root {
        if var pending = pendingScan, pending.generation == generation {
          pending.paths.formUnion(paths)
          pending.preserveDirty = pending.preserveDirty || preserveDirty
          pendingScan = pending
        } else { pendingScan = (paths, root, generation, preserveDirty) }
        return
      }
      guard !scanning else {
        if var pending = pendingScan, pending.generation == generation {
          pending.paths.formUnion(paths)
          pending.preserveDirty = pending.preserveDirty || preserveDirty
          pendingScan = pending
        } else { pendingScan = (paths, root, generation, preserveDirty) }
        return
      }
      scanning = true
      let folders = state.projects.first { $0.path == root }?.folders ?? []
      WorkbenchFiles.setOpened(state.expanded, root: root, folders: folders)
      DispatchQueue.global(qos: .utility).async { [weak self] in
        let files = (self?.scanFiles(root) ?? []) + WorkbenchFiles.scanFolders(folders, from: root)
        DispatchQueue.main.async {
          guard let self else { return }
          if generation == self.scanGeneration, root == self.activeRoot,
            self.gitFilesystemMutationRoot != root
          {
            // Our own ⌘S comes back as a watcher event; a buffer already equal to the disk is kept, so the
            // editor does not blank and reload. ponytail: reads each changed open file on main; hash off-main if slow.
            let changed = (preserveDirty ? paths.subtracting(self.state.dirty) : paths).filter {
              guard case .ready(let m)? = self.buffers.peek($0), !self.state.dirty.contains($0) else { return true }
              return FileManager.default.contents(atPath: root + "/" + $0) != Data(m.buffer.snapshot.string().utf8)
            }
            // Any `state` write re-renders the whole shell, so a rescan that found the same tree writes nothing.
            if files != self.state.files || !self.state.dirty.isDisjoint(with: changed) || self.state.files.isEmpty {
              self.state.applyDiskChange(changed, files: files)
            }
            if paths.contains(where: { FileWatcher.isGitState($0) }) { self.gitRevision += 1 }
            self.buffers.drop(changed)
            if let active = self.state.active, changed.contains(active) { self.state.editorContext = nil }
          } else if generation == self.scanGeneration, self.gitFilesystemMutationRoot == root {
            if var pending = self.pendingScan, pending.generation == generation {
              pending.paths.formUnion(paths)
              pending.preserveDirty = pending.preserveDirty || preserveDirty
              self.pendingScan = pending
            } else { self.pendingScan = (paths, root, generation, preserveDirty) }
          }
          // Agents writing nonstop would otherwise rescan back to back (a full core, 3 git spawns per scan, and a
          // shell re-render plus 4 Git-panel spawns per changed tree). Always, not only when an event arrived mid-scan:
          // an agent saving every 300 ms lands between scans and rescanned 3 times a second. The first change of a quiet
          // project still scans at once, and a Project switch ends the gap (`watchProject`).
          // ponytail: fixed 1 s gap; scale it with the scan's own duration if huge trees still saturate.
          let resume = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.scanCooldown = nil
            self.scanning = false
            if let pending = self.pendingScan {
              self.pendingScan = nil
              self.diskChanged(
                pending.paths, root: pending.root, generation: pending.generation,
                preserveDirty: pending.preserveDirty)
            }
          }
          self.scanCooldown = resume
          // A scan of a Project switched away from leaves no gap before the new one's.
          if generation == self.scanGeneration { DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: resume) } else { resume.perform() }
        }
      }
    }

    /// A working agent animates its title (Claude Code's spinner mark) several times a second, and each `state` write
    /// re-renders the whole shell: titles are applied together at most every 0.5 s.
    @ObservationIgnored private var pendingTitles: [String: String] = [:]
    @ObservationIgnored private var titleFlush: Task<Void, Never>?
    /// `project`: the pane's own, captured when its view was built. A Project switched away from keeps its terminals
    /// (and their title callbacks); keyed by the shown Project they wrote over that Project's pane of the same id.
    public func title(project: String, pane: Int, _ title: String) {
      pendingTitles[NotificationLog.paneKey(project, pane)] = title
      guard titleFlush == nil else { return }
      titleFlush = Task { [weak self] in
        try? await Task.sleep(for: .milliseconds(500))
        self?.flushTitles()
      }
    }

    private func flushTitles() {
      titleFlush?.cancel(); titleFlush = nil
      let changed = pendingTitles.filter { state.paneTitles[$0.key] != $0.value }
      pendingTitles = [:]
      if !changed.isEmpty { state.paneTitles.merge(changed) { $1 } }
    }

    /// Only facts from an agent running in a Clair terminal can produce a macOS notification.
    private var lastAgentNotification: (key: String, body: String, at: Date)?

    public func facts(pane: Int, bells: Int, exit: Int?, notification: (title: String, body: String)?) {
      guard state.agentLaunch(in: state.project, pane: pane) != nil else { return }
      // Agents may emit the same desktop notification over both OSC 9 and OSC 777.
      if exit == nil, let notification {
        let key = NotificationLog.paneKey(state.project, pane)
        if let last = lastAgentNotification, last.key == key, last.body == notification.body, Date().timeIntervalSince(last.at) < 2 { return }
        lastAgentNotification = (key, notification.body, Date())
      }
      let sessionTitle = noticeSource(state.project, pane).session
      // Only this GUI writes notices (from terminal facts, or an `agent.report` the registry tied to its terminal),
      // so an agent cannot fabricate one for another pane. History and badges always record; the toggles only gate the alert.
      // An unread "done" already says the agent waits; its idle bell a minute later would only repeat it.
      if bells > 0, !state.notices.hasUnreadDone(project: state.project, pane: pane),
        let n = state.notices.record(project: state.project, pane: pane, kind: .bell, sourceTitle: notification?.title, sourceBody: notification?.body, sessionTitle: sessionTitle)
      { announce(n, state.toggles["notifyOnBell"] != false) }
      if let exit, let n = state.notices.record(project: state.project, pane: pane, kind: .exited, exitCode: exit, sessionTitle: sessionTitle) { announce(n, state.toggles["notifyOnExit"] != false) }
      refreshSleepAssertion()
    }

    /// `agent.report` from a Clair terminal (the registry checked the caller): a finished turn becomes a "done"
    /// notice carrying the reply that ended it; working again makes that notice stale.
    private func agentReported(_ input: CommandInput) {
      guard case .string(let parent)? = input["parent"], let t = state.terminal(parent) else { return }
      switch input["state"] {
      case .string("done")?:
        let body: String? = if case .string(let m)? = input["message"] { m.trimmingCharacters(in: .whitespacesAndNewlines) } else { nil }
        if let n = state.notices.record(project: t.project, pane: t.pane, kind: .done, sourceBody: body?.isEmpty == false ? body : nil, sessionTitle: noticeSource(t.project, t.pane).session) {
          announce(n, state.toggles["notifyOnBell"] != false)
        }
      case .string("working")?: state.notices.markDoneRead(project: t.project, pane: t.pane)
      default: break
      }
    }

    /// Esc stops a Claude Code turn without its Stop hook, so a `working` report would stay forever:
    /// a running agent whose transcript ends in the interrupt line is settled as seen-done (idle).
    func settleInterruptedAgents() async {
      let running = state.agentSessions.filter { $0.status == .running }.compactMap { s -> (String, String)? in
        guard let l = state.agentLaunch(in: s.project, pane: s.pane), let id = l.session,
              state.agentReports[s.id]?.state == .working else { return nil }
        return (s.id, id)
      }
      guard !running.isEmpty else { return }
      let stopped = await Task.detached {
        running.filter { AgentHistoryReader.claudeTranscript(session: $0.1).map(AgentHistoryReader.endsInterrupted) == true }.map(\.0)
      }.value
      for key in stopped where state.agentReports[key]?.state == .working {
        state.agentReports[key]?.state = .done
        state.agentReports[key]?.seen = true
      }
    }

    /// Presses Esc in agent terminal `key` (the Mate's 止める) and settles its `working` report at once: a turn stopped
    /// before its first reply leaves no interrupt line for `settleInterruptedAgents`, so it read 作業中 until the next words.
    @discardableResult func interruptAgent(_ key: String) -> Bool {
      guard ClairGhosttySurfaceView.pressEscape(key: key) || ClairDaemonLauncher.pressEscape(key: key) else { return false }
      guard let t = state.terminal(key) else { return true }
      let pane = NotificationLog.paneKey(t.project, t.pane)
      if state.agentReports[pane]?.state == .working {
        state.agentReports[pane]?.state = .done
        state.agentReports[pane]?.seen = true
      }
      return true
    }

    /// When each pane's shell was asked for: it is not up at once, and must not be taken for gone meanwhile.
    @ObservationIgnored private var launchedAt: [String: Date] = [:]
    private func launching(_ key: String) -> Bool { launchedAt[key].map { Date.now.timeIntervalSince($0) < 10 } ?? false }

    /// The owner's words sent into each Mate thread (by card), followed until its transcript has them.
    /// ponytail: in memory, so words still unread when Clair itself quits are not sent again; save them if that bites.
    private(set) var mateSent: [String: [Mate.Sent]] = [:]
    @ObservationIgnored private var mateRelays: [String: Task<Void, Never>] = [:]

    /// Hands `text` to the Mate of `card`: typed into its terminal, or its conversation called back with it when that is
    /// gone, now or before the Mate has read it. `settled` runs when it was called back, with why when it could not be.
    func sendToMate(_ card: String, _ text: String, settled: @escaping @MainActor (String?) -> Void) {
      mateSent[card, default: []].append(Mate.Sent(text: text, at: .now))
      mateRelays[card]?.cancel()  // starts over at once: the new words do not wait for the poll
      mateRelays[card] = Task { [weak self] in
        while !Task.isCancelled, await self?.relayToMate(card, settled) == true { try? await Task.sleep(for: .seconds(2)) }
      }
    }

    /// One look at `card`'s unread words; false when there is nothing left to follow.
    private func relayToMate(_ card: String, _ settled: @MainActor (String?) -> Void) async -> Bool {
      func unread() -> [Mate.Sent] { mateSent[card, default: []].filter { !$0.read } }
      func mark(_ words: [Mate.Sent], _ change: (inout Mate.Sent) -> Void) {
        for i in mateSent[card, default: []].indices where words.contains(where: { $0.at == mateSent[card]![i].at }) { change(&mateSent[card]![i]) }
      }
      guard let file = try? String(contentsOfFile: card, encoding: .utf8), case let todo = ClairTodo.parse(path: card, text: file), !todo.archived else {
        mateSent[card] = nil  // put away or deleted with its thread
        return false
      }
      let key = state.archivedAgent(path: card, text: file), starting = key.map(launching) ?? false
      let typed = unread().filter(\.typed), session = todo.session
      // The shell first, then the transcript: what a Claude Code read just before it ended counts as read.
      let (gone, read) = await Task.detached {
        let gone = key.map { !starting && ClairDaemonLauncher.shellIsGone(key: $0) } ?? true
        guard !typed.isEmpty, let log = session.flatMap({ AgentHistoryReader.claudeTranscript(session: $0) }) else { return (gone, [Mate.Sent]()) }
        return (gone, typed.filter { w in AgentHistoryReader.prompts(file: log, since: w.at).contains(where: w.isIn) })
      }.value
      guard !Task.isCancelled else { return false }
      mark(read) { $0.read = true }
      let words = unread()
      switch Mate.relay(words, gone: gone) {
      case .wait: return !words.isEmpty
      case .type:
        guard let key, let t = state.terminal(key) else { return true }
        // The owner's word comes first, like typing into the terminal: a Mate mid-turn (writing, running a tool, or asking
        // to run one) stops there (Esc) and reads this at once instead of after the turn (owner, 2026-12-16).
        let status = state.agentSessions.first { $0.project == t.project && $0.pane == t.pane }?.status
        if let status, ![.idle, .done].contains(status), !status.isExited {
          interruptAgent(key)
          // Pasted in the same breath, the paste's own escape sequence followed the Esc and the words did not arrive.
          try? await Task.sleep(for: .milliseconds(400))
          guard !Task.isCancelled else { return false }
        }
        let new = words.filter { !$0.typed }
        if case .success = run("agent.send", ["key": .string(key), "text": .string(new.map(\.text).joined(separator: "\n\n"))]) {
          mark(new) { $0.typed = true }
          if todo.done { _ = run("todo.update", ["path": .string(card), "done": .bool(false)]) }  // asked for more: not 完了 any longer
        }
        return true
      case .callBack:
        // The card keeps the owner's words; the resumed conversation gets them as its next message.
        let kept = words.filter { !$0.recalled }.map(\.text).joined(separator: "\n\n")
        _ = run("todo.update", ["path": .string(card), "appendBody": .string("\n\(kept)\n")])
        mark(words) { $0.typed = true; $0.recalled = true }
        let message = words.map(\.text).joined(separator: "\n\n")
        let r = run("todo.run", MateModel.input.merging(["path": .string(card), "message": .string(message)]) { $1 })
        guard case .failure(let e) = r else { settled(nil); return true }
        mateSent[card] = nil
        settled(e.message)
        return false
      case .giveUp:
        mateSent[card] = nil
        settled(tr("Mate が読む前にターミナルが終了しました。"))
        return false
      }
    }

    /// The agent's name and the terminal's own title (OSC 0/2, e.g. Claude Code's "✳ topic") for a notice.
    private func noticeSource(_ project: String, _ pane: Int) -> (agent: String, session: String) {
      if !pendingTitles.isEmpty { flushTitles() }  // a notice names the title the agent set just before it
      let agent = state.agentLaunch(in: project, pane: pane)
      let name = agent.map { AgentProfile.named($0.profile)?.title ?? $0.profile } ?? "Claude Code"
      let osc = state.paneTitles[NotificationLog.paneKey(project, pane)]
      let session = osc.flatMap { $0.isEmpty || $0 == agent.map({ ($0.cwd as NSString).lastPathComponent }) ? nil : $0 } ?? tr("%@ · ターミナル %@", name, pane)
      return (name, session)
    }

    /// Notices shown as bottom-right cards, oldest first. Only while Clair is frontmost; in the background the
    /// macOS notification does that job. A card leaves after 10 s, on × or a swipe right, or when its notice is
    /// read; leaving the stack does not mark it read (owner, 2026-11-11).
    public var noticeStack: [Int] = []

    private func announce(_ n: WorkbenchNotice, _ kindEnabled: Bool) {
      guard kindEnabled, state.toggles["notifyEnabled"] != false else { return }
      if NSApp.isActive, !state.noticesOpen {
        let unread = Set(state.notices.items.lazy.filter { !$0.read }.map(\.id))
        noticeStack = noticeStack.filter(unread.contains) + [n.id]
        Task { [weak self] in
          try? await Task.sleep(for: .seconds(10))
          self?.noticeStack.removeAll { $0 == n.id }
        }
      }
      guard !NSApp.isActive || state.toggles["notifyWhenActive"] == true else { return }
      if let m = noticeMate(n.project, n.pane) {
        // A Mate's request pane speaks as the Mate (owner, 2026-12-16): its name, the request, the message, and its face.
        let face: Mate.Face = n.kind == .bell ? .ask : n.kind == .done || n.exitCode == 0 ? .done : n.kind == .exited ? .fail : .idle
        let body = n.sourceBody.flatMap { $0.isEmpty ? nil : $0 } ?? n.title
        deliverNotification(title: Mate.name(m.project), subtitle: m.project.isEmpty ? m.title : tr("%@ · %@", m.project, m.title), body: body,
                            id: "clair-\(n.id)", image: mateFacePNG(m.project, face)) { _ in }
        return
      }
      let agent = noticeSource(n.project, n.pane).agent
      let subtitle = n.kind == .posted ? tr("%@ · %@", n.project, n.title) : tr("%@ · %@ · ターミナル %@ · %@", n.project, agent, n.pane, n.title)
      deliverNotification(title: n.sessionTitle ?? agent, subtitle: subtitle, body: n.sourceBody ?? "", id: "clair-\(n.id)") { _ in }
    }

    /// The Mate whose request runs in this pane (`todo.run` gave it a card), with the request's title; nil for any other pane.
    private func noticeMate(_ project: String, _ pane: Int) -> (project: String, title: String)? {
      guard let card = state.agentLaunch(in: project, pane: pane)?.card, let text = try? String(contentsOfFile: card, encoding: .utf8) else { return nil }
      let t = ClairTodo.parse(path: card, text: text)
      let p = t.project ?? project
      return (p == ClairTodo.noProject ? "" : p, t.title)
    }

    /// The Mate's face as a PNG for the macOS notification's picture; nil if it cannot be written.
    private func mateFacePNG(_ project: String, _ face: Mate.Face) -> URL? {
      let r = ImageRenderer(content: MateFace(project: project, color: ClairAppShell.mateColors(state.projects)[project], face: face, size: 80))
      r.scale = 2
      guard let tiff = r.nsImage?.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return nil }
      // UNNotificationAttachment moves the file into its own store, so each notice gets its own copy.
      let url = FileManager.default.temporaryDirectory.appending(path: "clair-mate-\(UUID().uuidString).png")
      return (try? png.write(to: url)) == nil ? nil : url
    }

    /// Settings → 通知 → テスト. Ignores the enable/foreground toggles so the path can always be checked; `done(false)` = not allowed or not an app bundle.
    public func sendTestNotification(done: @escaping @MainActor (Bool) -> Void) {
      deliverNotification(title: "Clair", subtitle: tr("テスト通知"), body: tr("通知は正しく届いています。"), id: "clair-test-\(UUID().uuidString)", done: done)
    }

    private func deliverNotification(title: String, subtitle: String, body: String, id: String, image: URL? = nil, done: @escaping @MainActor (Bool) -> Void) {
      guard Bundle.main.bundleURL.pathExtension == "app", Bundle.main.bundleIdentifier != nil  // UNUserNotificationCenter traps outside an app bundle (swift run / XCTest)
      else { done(false); return }
      let sound = state.toggles["notifySound"] == true
      let c = UNUserNotificationCenter.current()
      c.delegate = ClairNotificationPresenter.shared  // without it a foreground app shows nothing
      c.requestAuthorization(options: [.alert, .sound]) { granted, _ in
        guard granted else { DispatchQueue.main.async { MainActor.assumeIsolated { done(false) } }; return }
        let m = UNMutableNotificationContent()
        m.title = title; m.subtitle = subtitle; m.body = body
        if sound { m.sound = .default }
        if let image, let a = try? UNNotificationAttachment(identifier: "mate", url: image) { m.attachments = [a] }
        c.add(UNNotificationRequest(identifier: id, content: m, trigger: nil)) { err in
          DispatchQueue.main.async { MainActor.assumeIsolated { done(err == nil) } }
        }
      }
    }

    /// V03: an AI call at write-or-above risk waits here (IPC thread, never main) for a native
    /// approval. No answer within `timeout` is a denial.
    public var mcpApproval: (id: String, input: CommandInput, risk: CommandRisk)?
    public private(set) var mcpApprovalDeadline = Date()
    private var mcpDecision: DispatchSemaphore?
    private var mcpApproved = false

    /// V16: approving an agent.launch from a terminal lets that same terminal fan out more agents for 10 minutes,
    /// so "3 parallel children" is one card, not three.
    // ponytail: the card does not say so yet; show the grant on the card when U07 reworks approval UI.
    private var fanOutGrants: [String: Date] = [:]
    nonisolated func approve(_ id: String, _ input: CommandInput, _ risk: CommandRisk, caller: String?) -> Bool {
      if DispatchQueue.main.sync(execute: { MainActor.assumeIsolated { state.autoApproves(id, risk: risk, caller: caller) } }) { return true }
      let fanOut = id == "agent.launch" ? caller : nil
      if let fanOut, DispatchQueue.main.sync(execute: { MainActor.assumeIsolated { fanOutGrants[fanOut].map { $0 > Date() } ?? false } }) {
        return true
      }
      let ok = requestMCPApproval(id, input, risk)
      if ok, let fanOut { DispatchQueue.main.sync { MainActor.assumeIsolated { fanOutGrants[fanOut] = Date().addingTimeInterval(600) } } }
      return ok
    }

    /// One card at a time: a concurrent request waits its turn (its 60 s starts when its card shows) instead of overwriting the visible card.
    private nonisolated let mcpSlot = DispatchSemaphore(value: 1)

    nonisolated func requestMCPApproval(_ id: String, _ input: CommandInput, _ risk: CommandRisk, timeout: TimeInterval = 60) -> Bool {
      mcpSlot.wait()
      defer { mcpSlot.signal() }
      let sem = DispatchSemaphore(value: 0)
      DispatchQueue.main.sync {
        MainActor.assumeIsolated { mcpApproval = (id, input, risk); mcpApprovalDeadline = Date().addingTimeInterval(timeout); mcpDecision = sem; mcpApproved = false }
      }
      _ = sem.wait(timeout: .now() + timeout)
      return DispatchQueue.main.sync {
        MainActor.assumeIsolated {
          defer { mcpApproval = nil; mcpDecision = nil }  // timeout: nobody answered
          return mcpApproved
        }
      }
    }

    public func resolveMCPApproval(_ approved: Bool) {
      // First answer wins: dismissing the dialog after "許可" must not turn it into a denial.
      guard let sem = mcpDecision else { return }
      mcpDecision = nil
      mcpApproved = approved
      sem.signal()
    }

    public func confirm() {
      guard let p = pending else { return }
      pending = nil
      run(p.id, p.input, confirmed: true)
    }
  }

  private struct StoreKey: FocusedValueKey { typealias Value = ClairWorkbenchStore }
  extension FocusedValues {
    var clairWorkbench: ClairWorkbenchStore? {
      get { self[StoreKey.self] }
      set { self[StoreKey.self] = newValue }
    }
  }

  /// Menu bar projection of the registry; default shortcuts live here, so the
  /// hidden-button shortcut layer is gone.
  public struct ClairCommandMenu: Commands {
    @FocusedValue(\.clairWorkbench) private var store
    public init() {}

    public var body: some Commands {
      CommandGroup(replacing: .appSettings) { items(.settings) }
      CommandGroup(replacing: .newItem) { items(.file) }  // drops SwiftUI's New Window (⌘N); ⌘N is file.new
      CommandGroup(after: .textEditing) { items(.edit) }
      CommandGroup(after: .toolbar) { items(.view) }
      CommandMenu(tr("Pane")) {
        items(.go)
        // Ctrl-Tab is the conventional tab cycle; unclaimed, AppKit only walks the focus ring over the tab buttons.
        Button(tr("Next Tab")) { store?.performFromUI("tab.next") }
          .keyboardShortcut(.tab, modifiers: .control).disabled(store == nil)
        Button(tr("Previous Tab")) { store?.performFromUI("tab.previous") }
          .keyboardShortcut(.tab, modifiers: [.control, .shift]).disabled(store == nil)
        // ADR-0036: the next pane waiting on you (a permission card or question), across Projects.
        Button(tr("Next Waiting Agent")) { store?.focusNextWaiting() }
          .keyboardShortcut(.tab, modifiers: .option).disabled(store == nil)
      }
    }

    enum Menu { case settings, file, edit, view, go }

    /// Which standard menu a registry command lives in; anything unlisted falls into View.
    static func menu(_ id: String) -> Menu {
      if id == "settings.open" { return .settings }
      if id.hasPrefix("file.") || id.hasPrefix("project.")
        || ["window.restart", "app.restart", "app.investigateCrash", "tab.reopenClosed", "tab.close", "pane.close", "palette.recent", "palette.compare", "agent.chat"].contains(id) { return .file }
      if id.hasPrefix("editor.fold") || id.hasPrefix("editor.unfold")
        || ["palette.find", "editor.replace", "palette.search", "editor.format", "editor.codeAction", "editor.rename"].contains(id) { return .edit }
      if id.hasPrefix("editor.navigate") || id.hasPrefix("pane.focus")
        || ["editor.definition", "editor.references", "palette.files", "palette.symbols", "palette.references", "editor.fileSymbols", "editor.problems",
            "tab.next", "tab.previous", "tab.activate"].contains(id) { return .go }
      return .view
    }

    /// Menu-bar titles follow macOS English menus; the palette keeps the registry's titles.
    static let titles: [String: String] = [
      "settings.open": "Settings…", "file.new": "New File", "agent.chat": "New Chat", "file.save": "Save", "tab.reopenClosed": "Reopen Closed Tab",
      "project.choose": "Open Project…", "pane.close": "Close Tab or Pane", "palette.recent": "Open Recent…", "palette.compare": "Compare With…",
      "window.restart": "Restart Window", "editor.zoomIn": "Zoom In", "editor.zoomInAlt": "Zoom In", "editor.zoomOut": "Zoom Out", "editor.zoomReset": "Actual Size", "app.restart": "Restart App", "app.investigateCrash": "Investigate Last Crash",
      "palette.find": "Find", "editor.replace": "Replace", "palette.search": "Find in Project", "editor.format": "Format Document",
      "editor.fold": "Fold", "editor.unfold": "Unfold", "editor.foldAll": "Fold All", "editor.unfoldAll": "Unfold All",
      "sidebar.toggle": "Toggle Sidebar", "palette.commands": "Command Palette", "palette.commandsAlt": "Command Palette",
      "pane.splitRight": "Split Right", "pane.splitDown": "Split Down", "pane.maximize": "Maximize Pane",
      "pane.equalize": "Equalize Panes", "terminal.show": "Show Terminal", "editor.toggleWrap": "Toggle Word Wrap",
      "editor.markdownPreview": "Open Preview", "editor.definition": "Go to Definition",
      "editor.references": "Find References", "editor.navigateBack": "Go Back", "editor.navigateForward": "Go Forward",
      "palette.files": "Go to File…", "palette.symbols": "Go to Symbol…", "palette.languages": "Change Language Mode…", "palette.references": "Find References…",
      "editor.codeAction": "Quick Fix…", "editor.rename": "Rename Symbol", "editor.fileSymbols": "Go to Symbol in File…",
      "editor.problems": "Show Problems", "editor.hover": "Show Hover", "agent.mention": "Send Selection to Claude Code",
      "tab.next": "Next Tab", "tab.previous": "Previous Tab", "pane.focusNext": "Focus Next Pane",
      "pane.focusPrevious": "Focus Previous Pane", "finder.open": "Open File Browser", "board.toggle": "Toggle Board",
    ]

    @ViewBuilder private func items(_ m: Menu) -> some View {
      // Only `menuKeys`, never `store.state`: the menu bar is rebuilt whenever a value it read changes.
      let state = store.map { var s = WorkbenchState(); s.shortcuts = $0.menuKeys.shortcuts; return s } ?? WorkbenchState()
      ForEach(CommandRegistry.workbench.commands.filter { Self.menu($0.id) == m && state.shortcut(for: $0) != nil }, id: \.id) { d in
        Button(tr(Self.titles[d.id] ?? d.title)) {
          // The Restart Window key on a focused HTML preview reloads only that page; the menu click and palette still restart.
          if d.id == "window.restart", NSApp.currentEvent?.type == .keyDown, store?.reloadFocusedHTMLPreview() == true { return }
          store?.performFromUI(d.id)
        }
          .keyboardShortcut(Self.shortcut(state.shortcut(for: d)!))
          .disabled(store == nil)
      }
    }

    /// `⌃⌘⇧D` → modifiers from the symbols, key from the last character.
    static func shortcut(_ s: String) -> KeyboardShortcut {
      var m: EventModifiers = []
      for (sym, mod) in [("⌘", EventModifiers.command), ("⌃", .control), ("⇧", .shift), ("⌥", .option)] where s.contains(sym) {
        m.insert(mod)
      }
      let k = s.last!
      let arrows: [Character: KeyEquivalent] = ["→": .rightArrow, "←": .leftArrow, "↑": .upArrow, "↓": .downArrow]
      return KeyboardShortcut(arrows[k] ?? KeyEquivalent(Character(k.lowercased())), modifiers: m)
    }
  }

  /// Keep the workbench owner alive while SwiftUI rebuilds this window's views.
  public struct ClairWindowRoot: View {
    /// A closed window's store. The next window takes it back, so a window close keeps unsaved buffers,
    /// preview bindings and the IPC socket the way `window.restart` does (spec §7).
    @MainActor private static var parked: ClairWorkbenchStore?
    /// `@State` evaluates its initial value on every `ClairWindowRoot()` (each pass of the App's body) and keeps only the
    /// first. A store built there each time restored the workspace and rescanned the Project nonstop (#82: most of an idle
    /// Clair's CPU), so the throwaways are empty boxes and only the kept one ever builds its store.
    @MainActor private final class StoreBox {
      nonisolated init() {}
      private var made: ClairWorkbenchStore?
      var store: ClairWorkbenchStore {
        if let made { return made }
        defer { ClairWindowRoot.parked = nil }
        let s = ClairWindowRoot.parked ?? ClairWorkbenchStore()
        made = s
        return s
      }
    }
    @State private var box = StoreBox()
    private var store: ClairWorkbenchStore { box.store }

    public init() {}

    public var body: some View {
      ClairAppShell(store: store).id(store.windowGeneration)
        .onAppear { if Self.parked === store { Self.parked = nil } }  // `window.restart` disappears and reappears
        .onDisappear { Self.parked = store }
    }
  }

  /// U04: AppShell chrome (checklist §3) — titlebar 48 + sidebar 286 + main +
  /// status 26. Built once; only sidebar panel and main are swapped. Pane
  /// contents other than the terminal are placeholders owned by U05/U06.
  public struct ClairAppShell: View {
    /// The shell's own view state. Observable rather than `@State`, so a region of the shell that reads one of
    /// these re-renders on its change while the rest of the shell stays as it is.
    @MainActor @Observable final class UI {
      var draggingPane: Int?
      /// The concierge column's pane whose header is being dragged (its own ids, apart from the IDE's).
      var conciergeDragging: Int?
      /// File tab being dragged from the titlebar; editor panes show edge drop zones meanwhile (`tab.split`).
      var draggingTab: String?
      var integrationNotes: [String: String] = [:]  // V16: last install result per row
      var schedules: [ClairSchedule] = []  // 設定 › スケジュール, read from the file when the section opens
      var query = ""
      var selection = 0
      /// The palette highlight's visual row, driven separately from `selection`
      /// so each input — keys, pointer, a fresh query — gets its own motion
      /// (arc's command palette: 70ms slide, spring, snap respectively).
      var paletteHighlight = 0
      /// Measured height of the palette's list; the frame follows it on a
      /// spring instead of snapping while filtering.
      var paletteContentHeight: CGFloat = 322
      var paletteMeasured = false
      var sidebarMode = "folder"
      var tabColumnPeek = false
      var tabColumnPeekTask: Task<Void, Never>?
      var debugMode = "debug"
      var debugPID = ""
      var associationRows: [AssociationDraft] = []
      var serverLanguage = EditorLanguageID.go.rawValue
      var serverCommand = ""
      var notificationTestResult: String?
      var settingsQuery = ""
      /// The workbench part a pointed-at settings row changes (`SettingsInspectOutline`).
      var settingsInspect: SettingsInspect?
      var quota: [ProviderQuota] = []
      /// Status-bar hover popovers; `headInfo` is read when the branch or sync popover opens.
      var footerHover: String?
      var headInfo: WorkbenchGit.HeadInfo?
      var groupDropTarget: String?
      var hoveredGroup: String?
      var hoveredAgentTab: String?
      /// Origin Projects whose managed worktrees are unfolded into sub-groups (GUI-local; folded by default).
      var openWorktrees: Set<String> = []
      var noticeDrag: (id: Int, x: CGFloat)?
      var rootFolded = false
      var changes: [GitChange] = []
      /// nil until the first `git status` for the active root lands; false when it failed.
      var changesLoaded: Bool?
      var branch: String?
      var branches: [String] = []
      var sync: (behind: Int, ahead: Int)?
      var changesTask: Task<Void, Never>?
      var gitOperation: String?
      var gitMessage: String?
      var gitFailed = false
      var reviewError: String?
      /// The user's own review (spec §6): the files it covers and the one shown. GUI-local, gone on restart.
      var review: ReviewSession?
      var reviewFile: ReviewFile?
      var sendFrame: CGRect = .zero
      /// The window's size, so a screen laid over the workbench draws the window's wallpaper without a seam.
      var windowSize: CGSize = .zero
      var diff: DiffTarget?
      /// History chats opened as editor tabs, by id; a restored tab looks its chat up on first show.
      var historyTabs: [String: AgentHistory] = [:]
      fileprivate var loadedDiff: LoadedDiff?
      /// Left side of a two-file compare, picked from a file menu ("比較対象として選択").
      var compareBase: String?
      var diffTask: Task<Void, Never>?
      var explorerRows: [ExplorerRow] = []
      var visibleExplorerRows: [ExplorerRow] = []
      /// `changeRanks` cached per files/dirty change, not recomputed on every body render.
      var explorerRanks: [String: Int] = [:]
      var explorerTask: Task<Void, Never>?
      var explorerVisibilityTask: Task<Void, Never>?
      /// ⌘-click / ⇧-click / ⇧↑↓ multi-selection (row ids), its range anchor, and the keyboard cursor. GUI-local.
      var explorerSel: Set<String> = []
      var explorerAnchor: String?
      var explorerCursor: String?
      var searchQuery = ""
      var replaceText = ""
      var searchRegex = false
      var searchCase = false
      var hits: [SearchHit] = []
      var searchMessage = ""
      var searching = false
      var replacing = false
      var searchSelection = 0
      var searchGeneration = 0
      var searchTask: Task<Void, Never>?
      var replaceTask: Task<Void, Never>?
      var boardSelected: String?
      var boardFlash: String?
      /// The blocked card ⌥⌘Y is about to answer, with its screen as read when the key was first pressed.
      var approvalPreview: (path: String, title: String, project: String, screen: String)?
      /// ADR-0044: the ⌘⇧I bar, open on a Mate ("" = none chosen yet), and the request it just sent.
      var mateAsk: String?
      var mateSent: (project: String, title: String, path: String)?
      var todos: [ClairTodo] = []
      /// Bumped by every poll: `todos` alone is Equatable, so an unchanged list notifies nobody, yet the board also
      /// reads files outside the cards (decision sheets, artifacts, the card's mtime) that change on their own.
      var todosPolled = 0
      /// Bumped by `reloadTodos`, so a poll already reading then is not shown over it.
      @ObservationIgnored var todosReloads = 0
    }
    @State private var ui = UI()
    @State private var paneScroll = PaneAreaScroll()
    private var bind: Bindable<UI> { Bindable(ui) }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var store: ClairWorkbenchStore
    private var st: ClairStateReader { ClairStateReader(store: store) }
    @FocusState private var paletteFocused: Bool
    // U05: sidebar mode + source-control view. GUI-local (no command); the stage buttons go through git.stage/unstage.
    /// The concierge screen is the chat beside the board; the board's TODOs are polled while it is up.
    private var conciergeBoard: Bool { ui.sidebarMode == "concierge" }
    /// The sidebar's Mate panel (ADR-0045).
    private static let mateMode = "mate"
    /// The Mate screen, the Mate panel or a conversation pane (ADR-0045) is up: the cards are kept read.
    private var readsMates: Bool { conciergeBoard || st.showsMates || ui.sidebarMode == Self.mateMode && !st.sidebarHidden }
    /// An agent somewhere waits on the owner: the amber dot on the way to it.
    private var agentWaits: Bool { st.agentSessions.contains { $0.status == .blocked } || store.chats.waiting }
    @AppStorage("clair.sidebarWidth") private var sidebarWidth = 280.0
    /// タブの配置 = 縦: the tab column's width when open, whether it is folded to its icon rail, and the hover peek.
    @AppStorage("clair.tabColumnWidth") private var tabColumnWidth = 240.0
    @AppStorage("clair.tabColumnCollapsed") private var tabColumnCollapsed = false
    @AppStorage("clair.conciergeEditorWidth") private var conciergeEditorWidth = 560.0

    struct AssociationDraft: Identifiable, Equatable { let id = UUID(); var ext: String; var lang: String }
    @State private var menus = ClairMenuController()
    @FocusState private var explorerFocused: Bool
    // V05: search panel state (GUI-local).
    /// A Project without a picked colour cycles these by position.
    private static let projectColors: [DesignTokens.GroupColor] = [.blue, .green, .amber]

    public init() { _store = State(initialValue: ClairWorkbenchStore()) }
    /// Snapshot tests inject a fixture store.
    /// `sidebarMode`: which sidebar panel shows first — the chrome snapshot test renders each panel through it.
    /// ADR-0028: Clair opens on the concierge, the control plane; a Project workspace is where you drill down.
    init(store: ClairWorkbenchStore, sidebarMode: String = "concierge") {
      _store = State(initialValue: store)
      let ui = UI()
      ui.sidebarMode = sidebarMode
      _ui = State(initialValue: ui)
    }

    @ViewBuilder private var pendingActions: some View {
      if store.pending?.id == "debug.restart" { Button(tr("再起動")) { store.confirm() } }
      else { Button(tr("破棄して続行"), role: .destructive) { store.confirm() } }
    }

    private var pendingTitle: String {
      store.pending?.id == "debug.restart" ? tr("デバッグを再起動しますか？") : tr("未保存の変更を破棄しますか？")
    }

    /// What the regions' content reads that Observation cannot follow: the environment, `@AppStorage`, `@FocusState`,
    /// and the globals `tr` and the design tokens read. A region re-renders when this changes or when a value its own
    /// body read changes (`st` fields, `ui`, `store`); otherwise the shell's re-render skips it.
    private struct RegionKey: Hashable {
      var reduceMotion: Bool, reduceTransparency: Bool, language: String?
      var sidebarWidth: Double, tabColumnWidth: Double, tabColumnCollapsed: Bool, conciergeEditorWidth: Double
      var paletteFocused: Bool, explorerFocused: Bool
    }
    private var regionKey: RegionKey {
      RegionKey(
        reduceMotion: reduceMotion, reduceTransparency: reduceTransparency, language: st.choices["language"],
        sidebarWidth: sidebarWidth, tabColumnWidth: tabColumnWidth, tabColumnCollapsed: tabColumnCollapsed,
        conciergeEditorWidth: conciergeEditorWidth, paletteFocused: paletteFocused, explorerFocused: explorerFocused)
    }
    private func region<Content: View>(@ViewBuilder _ content: @escaping () -> Content) -> some View {
      ShellRegion(key: regionKey, content: content).equatable()
    }

    public var body: some View {
      VStack(spacing: 0) {
        // Settings floats over the workbench (2026-12-05 owner, canvas 「設定 — インスペクター」): the workbench stays
        // mounted and visible (tearing it down destroyed every terminal surface), takes no input, and shows each change live.
        ZStack(alignment: .topTrailing) {
          VStack(spacing: 0) {
            region { titlebar }
            HStack(spacing: 0) {
              // zIndex outside the region: the peek floats over the activity bar and sidebar, which are HStack siblings of the region.
              region { tabColumnSlot }.zIndex(1)
              // On the Mate screen too: the traffic lights then sit on the same column widths as in the IDE (owner, 2026-12-17).
              region { activityBar }
              // The concierge is its own screen (the control plane), not a panel of a Project's workspace. It covers the
              // sidebar's room instead of taking it away: the panes underneath keep their size, where a resize on every
              // switch reflowed each terminal and made every agent's TUI redraw (owner, 2026-12-21: switching was heavy).
              HStack(spacing: 0) {
                if !st.sidebarHidden {
                  if ui.sidebarMode == "concierge" { Color.clear.frame(width: sidebarWidth + 2 * DesignTokens.Glass.inset) }
                  else { region { sidebar } }
                }
                region { main }.readingPanel(tiled: ui.review == nil && !st.panesClosed)
                  .padding(.leading, st.sidebarHidden ? DesignTokens.Glass.inset : 0)
              }
              .overlay { region { mateScreen } }
            }
            // The glass gaps above and between the panels are titlebar too, not only the tab column's and activity bar's tops.
            .background(alignment: .top) { TitlebarArea().frame(height: ChromeBudget.titlebar) }
          }
          .allowsHitTesting(!st.settingsOpen)
          .accessibilityHidden(st.settingsOpen)
          .environment(\.settingsInspect, st.settingsOpen ? ui.settingsInspect : nil)
          if st.settingsOpen {
            // A click on the workbench closes settings, like Esc and ✕.
            Color.black.opacity(0.001).contentShape(Rectangle()).onTapGesture { store.run("settings.close") }
              .accessibilityHidden(true)
            SettingsModeBadge()
              .frame(maxWidth: .infinity)
              .padding(.top, DesignTokens.Glass.inset + 10)
              .padding(.trailing, Self.settingsInspectorWidth + 20)
              .transition(.move(edge: .top).combined(with: .opacity))
              .zIndex(1)
            settingsInspector
              .background(ResignWorkbenchFocus())
              .transition(.move(edge: .trailing).combined(with: .opacity))
              // A ZStack child being removed loses its place on top, so closing played behind the workbench (unseen).
              .zIndex(1)
          }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: Motion.overlayDuration), value: st.settingsOpen)
        region { statusBar }
      }
      .background { GlassWallpaper() }
      .onGeometryChange(for: CGSize.self, of: { $0.size }) { ui.windowSize = $0 }
      .frame(minWidth: 900, minHeight: 560)
      .clairMenuHost(menus)
      .environment(menus)  // pane headers below take their menu from here
      .overlay {
        if st.palette == .search { region { searchOverlay } }
        else if let p = st.palette { region { paletteView(p) } }
        else if let preset = ui.mateAsk { region { mateAskOverlay(preset) } }
      }
      .animation(.easeOut(duration: 0.09), value: st.palette == nil)
      // The notice panel slides in from the trailing edge between the titlebar and the status bar (owner, 2026-11-05).
      .overlay(alignment: .trailing) {
        if st.noticesOpen { region { noticePanel }.padding(.top, ChromeBudget.titlebar).padding(.bottom, ChromeBudget.statusBar) }
      }
      .animation(reduceMotion ? nil : .easeOut(duration: Motion.overlayDuration), value: st.noticesOpen)
      // Agent notices, approval cards and the update toast share the bottom-right corner (owner, 2026-11-06).
      .overlay(alignment: .bottomTrailing) {
        VStack(alignment: .trailing, spacing: 8) {
          noticeStackView
          if let p = ui.approvalPreview {
            AgentApprovalPreview(title: p.title, project: p.project, screen: p.screen,
              dismiss: { withAnimation(reduceMotion ? nil : .easeOut(duration: Motion.overlayDuration)) { ui.approvalPreview = nil } })
              .id(p.path)
              .transition(.move(edge: .trailing).combined(with: .opacity))
          }
          if let a = store.mcpApproval {
            ApprovalCard(id: a.id, input: a.input, risk: a.risk, deadline: store.mcpApprovalDeadline, decide: store.resolveMCPApproval)
              .transition(.move(edge: .trailing).combined(with: .opacity))
          }
          if let sent = ui.mateSent {
            MateSentToast(project: sent.project, title: sent.title, color: mateColors[sent.project],
              show: { ui.mateSent = nil; showMateThread(sent.path) },
              undo: { undoMateAsk(sent.path) })
              .transition(.move(edge: .trailing).combined(with: .opacity))
          }
          updateToast
        }.onChange(of: store.nameRequest) { nameUntitled() }.padding(.trailing, 16).padding(.bottom, ChromeBudget.statusBar + 12) }
      .animation(reduceMotion ? nil : .easeOut(duration: Motion.overlayDuration), value: stackedNotices.map(\.id))
      .animation(reduceMotion ? nil : .easeOut(duration: Motion.overlayDuration), value: store.update)
      // The glass wallpaper is black, so Clair always draws in the dark scheme.
      .onAppear { ColorSchemeChoice.dark.apply() }
      .onChange(of: st.fileAssociations, initial: true) { _, v in EditorLanguageID.associations = v }
      .onChange(of: st.languageOverrides, initial: true) { _, v in EditorLanguageID.overrides = v }
      .onChange(of: terminalStyle, initial: true) { _, v in ClairGhosttySurfaceView.style = v }
      .onChange(of: st.fontZoom, initial: true) { _, v in ClairGhosttySurfaceView.fontZoom = v }
      .onChange(of: st.palette) {
        ui.query = ""; ui.selection = 0; ui.paletteHighlight = 0; ui.paletteMeasured = false
        if st.palette == .search { ui.searchSelection = 0; runSearch() }
      }
      .onChange(of: st.debugNavigationGeneration) { ui.sidebarMode = "ladybug" }
      .onChange(of: store.debugSession?.frames.first) { _, frame in
        if ui.sidebarMode == "ladybug", let frame { openDebugFrame(frame) }
      }
      .onChange(of: st.project) {
        ui.review = nil
        ui.diff = st.activeDiff.map { DiffTarget(path: $0.path, staged: $0.staged, untracked: $0.untracked, against: $0.against, proposal: $0.proposal) }
        ui.loadedDiff = nil; ui.gitMessage = nil; ui.gitFailed = false
        rebuildExplorer(); reloadChanges()
      }
      .onChange(of: st.files) { rebuildExplorer(); reloadChanges() }
      .onChange(of: st.expanded) { rebuildVisibleExplorer() }
      .onChange(of: st.activeDiff) {
        ui.diff = st.activeDiff.map { DiffTarget(path: $0.path, staged: $0.staged, untracked: $0.untracked, against: $0.against, proposal: $0.proposal) }
      }
      .onChange(of: ui.diff) { loadDiff() }
      .onAppear {
        ui.diff = st.activeDiff.map { DiffTarget(path: $0.path, staged: $0.staged, untracked: $0.untracked, against: $0.against, proposal: $0.proposal) }
        rebuildExplorer(); reloadChanges()
      }
      .task {
        while !Task.isCancelled {
          await store.refreshDetectedAgents()
          await store.settleInterruptedAgents()
          try? await Task.sleep(for: .seconds(2))
        }
      }
      .onReceive(NotificationCenter.default.publisher(for: Notification.Name("ClairCloseFocusedPaneShortcut"))) { _ in
        store.performFromUI("pane.close")
      }
      .focusedSceneValue(\.clairWorkbench, store)
      .confirmationDialog(
        Text(pendingTitle), isPresented: Binding(get: { store.pending != nil }, set: { if !$0 { store.pending = nil } })
      ) { pendingActions }
      .animation(.easeOut(duration: 0.18), value: store.mcpApproval?.id)
    }

    /// No titlebar strip: the tabs live in the column at the window's left edge (owner, 2026-12-15, vertical tabs
    /// only). This zero-height view stays because the screen's tasks and observers below hang off it.
    private var titlebar: some View {
      Color.clear.frame(height: 0)
      // #78: here, not on the body's chain (at the type checker's limit). The titlebar stays mounted on both screens.
      // Also #78. A file opened while the concierge chat covers the panes would land hidden behind it.
      .onChange(of: ui.sidebarMode, initial: true) { _, mode in store.conciergeShown = mode == "concierge" }
      .onChange(of: ui.boardSelected, initial: true) { _, card in store.conciergeCard = card }
      .onChange(of: st.shellRequests) { answerShellRequests($0, $1) }
      .onChange(of: st.active) {
        if !store.conciergeHoldsActive { leaveConciergeOverlay() }
      }
      .task(id: readsMates) {
        // Card agents rewrite the TODO files while the board is open: read on each change to the folder, and every 2 s
        // for what tells nobody (a time, a terminal's screen, an event missed). One read at a time, the newest wish kept.
        guard readsMates else { return }
        let (wishes, wish) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
        let watcher = FileWatcher(root: ClairTodo.dir().path) { _ in wish.yield() }
        let tick = Task { while !Task.isCancelled { wish.yield(); try? await Task.sleep(for: .seconds(2)) } }
        defer { tick.cancel(); withExtendedLifetime(watcher) {} }
        for await _ in wishes {
          let reloads = ui.todosReloads
          let (todos, files) = await Task.detached(priority: .userInitiated) {
            let todos = ClairTodo.list()
            return (todos, ClairWorkbenchStore.readCardFiles(todos))
          }.value
          // Not `readsMates` too: false only for a moment, it ended the reads for good, as `id` never saw it change.
          guard !Task.isCancelled else { break }
          // The owner archived, answered or asked meanwhile: this read may predate it and would put the old list back.
          guard reloads == ui.todosReloads else { wish.yield(); continue }
          store.cardFilesRead(files)
          ui.todos = todos
          ui.todosPolled &+= 1
        }
      }
      .task(id: "pr-\(readsMates)") {
        // ADR-0042: what the cards' PRs and CI say, read with the user's `gh`; the loop above shows what changed.
        while readsMates, !Task.isCancelled {
          let removed = await Task.detached(priority: .utility) { ClairPRCheck.refresh(ClairTodo.list()) }.value
          // A swept worktree's Project points at nothing now; project.close refuses unsaved buffers and the last Project.
          for path in removed { if let p = st.projects.first(where: { $0.path == path }) { store.run("project.close", ["name": .string(p.name)]) } }
          try? await Task.sleep(for: .seconds(60))
        }
      }
      .background { region {
        // `board` reads every card's files: once per render, not twice. ⌥⌘Y/N answer off the board too.
        let blocked = ui.todos.isEmpty ? [] : store.board(ui.todos).cards.filter { $0.state == .blocked && !$0.todo.archived }.map(\.todo.path)
        BoardApprovalKeys(
          blocked: blocked,
          onBoard: conciergeBoard, selected: bind.boardSelected, answer: answerApproval)
          .onChange(of: blocked) { _, blocked in
            // The agent moved on (answered in its own terminal, or exited): the preview no longer describes a question.
            if let p = ui.approvalPreview, !blocked.contains(p.path) { ui.approvalPreview = nil }
          }
      } }
    }

    /// A Finder folder dropped on the tab column opens as a Project, a file in the editor (owner, 2026-12-01).
    private func openDropped(_ urls: [URL]) -> Bool {
      let paths = urls.filter(\.isFileURL).map(\.path)
      store.open(paths: paths)
      return !paths.isEmpty
    }

    /// Top-level tab groups with their colour key. A managed worktree of an open Project nests inside its origin's
    /// group (canvas Main), not as a group of its own.
    private var tabGroups: [(WorkbenchProject, String)] { Self.tabGroups(st.projects) }

    static func tabGroups(_ projects: [WorkbenchProject]) -> [(WorkbenchProject, String)] {
      projects.filter { !isNestedWorktree($0, projects) }.enumerated().map { i, p in
        (p, p.color.flatMap { DesignTokens.GroupColor.resolve($0) == nil ? nil : $0 } ?? projectColors[i % projectColors.count].rawValue)
      }
    }

    /// ADR-0044: each Project's Mate wears its tab-group colour; a gray group has none, so the Mate wears its name's.
    /// Each Mate's Project folder, where its repository's skills are read for `/` (owner, 2026-12-16).
    /// Specialists (owner, 2026-12-17) work in their own `dir`.
    private var mateRoots: [String: String] {
      Dictionary(st.projects.filter { $0.origin == nil }.map { ($0.name, $0.path) } + Mate.Specialist.all().map { ($0.key, $0.dir) }) { a, _ in a }
    }

    /// The Mate screen's 「Project を追加」 (owner, 2026-12-18): the folder opens as a Project — a new Mate — and the active
    /// Project stays, as ⌘⇧N would have switched it.
    private func addMateProject(_ path: String?) -> String? {
      let picked: String? = path ?? { () -> String? in
        let panel = NSOpenPanel()
        panel.canChooseFiles = false; panel.canChooseDirectories = true; panel.prompt = tr("追加")
        return panel.runModal() == .OK ? panel.url?.path : nil
      }()
      guard let path = picked.flatMap(WorkbenchProject.normalized) else { return nil }
      if let open = st.projects.first(where: { $0.path == path }) { return open.name }
      let here = st.project
      store.run("project.open", ["path": .string(path)])
      guard let added = st.projects.first(where: { $0.path == path }) else { return nil }
      if !here.isEmpty { store.run("project.switch", ["name": .string(here)]) }
      return added.name
    }

    /// Every Mate to ask: the open Projects', most recent first, then the specialists the owner wrote.
    /// ponytail: reads ~/.clair/specialists on each render (a few small files); cache with the TODO reload if it shows.
    private var mateProjects: [String] {
      Array(st.projects.filter { $0.origin == nil }.map(\.name).reversed()) + Mate.Specialist.all().map(\.key)
    }

    private var mateColors: [String: Color] { Self.mateColors(st.projects) }

    static func mateColors(_ projects: [WorkbenchProject]) -> [String: Color] {
      Dictionary(tabGroups(projects).compactMap { p, key in DesignTokens.GroupColor(rawValue: key) == .gray ? nil : DesignTokens.GroupColor.resolve(key).map { (p.name, $0) } }) { a, _ in a }
    }

    private var openFolderButton: some View {
      Button { store.run("project.choose") } label: { Image(systemName: "plus").font(Typography.font(Typography.sidebar)).foregroundStyle(C.chromeInk).frame(width: RowHeight.control, height: RowHeight.control) }
        .buttonStyle(.hoverWash).help(tr("フォルダを開く"))
    }

    /// `compact`: the folded tab column's icon button. One view either way, so the hover peek grows it into the
    /// field (the well widens, the label fades in) the way `ScreenSwitch` grows, instead of swapping views.
    private func searchField(compact: Bool = false) -> some View {
      Button { store.run("palette.search") } label: {
        HStack(spacing: 4) {
          Image(systemName: "magnifyingglass").font(Typography.font(compact ? Typography.sidebar : Typography.chrome)).foregroundStyle(C.textMuted)
          if !compact {
            Text(tr("ファイル、シンボル")).font(Typography.font(Typography.chrome)).foregroundStyle(C.textTertiary).lineLimit(1)
            Spacer(minLength: 0)
            Text("⌘⇧F").font(Typography.font(Typography.chrome)).foregroundStyle(C.textMuted)
          }
        }
        .padding(.horizontal, compact ? 0 : 12).frame(maxWidth: compact ? RowHeight.control : .infinity).frame(height: RowHeight.control)
        .background(compact ? DesignTokens.Glass.capsuleFill : DesignTokens.Glass.wellFill, in: Capsule())
        .overlay(Capsule().stroke(compact ? .clear : DesignTokens.Glass.wellEdge))
      }.buttonStyle(HoverWashStyle(radius: Radius.pill)).help(tr("検索"))
    }

    /// Board ⇄ IDE. Vertical tabs carry it in the column; folded, it shows only the current screen.
    private func screenSwitch(compact: Bool) -> some View {
      ScreenSwitch(concierge: conciergeBoard, waiting: agentWaits, compact: compact,
        shortcut: boardShortcut, toggle: toggleBoard)
    }

    private var boardShortcut: String? {
      var keys = WorkbenchState(); keys.shortcuts = st.shortcuts  // only the shortcuts, like `homeShortcuts`
      return CommandRegistry.workbench.commands.first { $0.id == "board.toggle" }.flatMap { keys.shortcut(for: $0) }
    }

    /// `board.toggle` and the panel commands (`WorkbenchState.shellRequests`): each name whose count moved.
    private func answerShellRequests(_ old: [String: Int], _ new: [String: Int]) {
      let panels = ["explorer": "folder", "tools": HTMLToolsSidebar.mode, "changes": "shield", "chats": Self.mateMode]
      for (name, n) in new where old[name] != n {
        if name == "board" { withAnimation(reduceMotion ? nil : .spring(duration: Motion.screenDuration, bounce: 0.25)) { toggleBoard() } }
        else if name == "mate" { openMateAsk(nil) }
        else if let icon = panels[name] { showPanel(icon) }
      }
    }

    /// The screen switch and `board.toggle` (⌃⌘0).
    private func toggleBoard() {
      ui.sidebarMode = conciergeBoard ? "folder" : "concierge"
      if !conciergeBoard, st.sidebarHidden { store.run("sidebar.toggle") }
    }

    @ViewBuilder private var titlebarActions: some View {
      titlebarAction("command", tr("コマンドパレット"), on: st.palette == .commands) { store.run("palette.commands") }
      titlebarAction("gearshape", tr("設定"), on: st.settingsOpen) { store.run(st.settingsOpen ? "settings.close" : "settings.open") }
    }

    /// The tab column (owner, 2026-11-24/25; Chrome's vertical tabs; the only layout since 2026-12-15): Project tab groups stack at the
    /// window's left edge, left of the activity bar — search on top, fold / command palette / settings stacked at the
    /// bottom. The column is resizable; folded it is an icon rail as wide as the activity bar, and hovering the rail
    /// floats the full column over the workbench until the pointer leaves.
    private var tabColumnSlot: some View {
      let open = !tabColumnCollapsed || ui.tabColumnPeek
      return Color.clear.frame(width: tabColumnCollapsed ? ChromeBudget.activityBarWidth : tabColumnWidth)
        .overlay(alignment: .leading) {
          tabColumn(compact: !open).frame(width: open ? tabColumnWidth : ChromeBudget.activityBarWidth)
            .background {
              // The peek floats over the activity bar and sidebar, so it needs a ground of its own.
              if tabColumnCollapsed && ui.tabColumnPeek {
                GlassWallpaper()
                  .shadow(color: .black.opacity(0.35), radius: 12, x: 4)
              }
            }
            .onHover { inside in
              ui.tabColumnPeekTask?.cancel()
              guard tabColumnCollapsed else { ui.tabColumnPeek = false; return }
              // A short dwell so sweeping the pointer past the rail does not flash the column open.
              ui.tabColumnPeekTask = Task { @MainActor in
                if inside { try? await Task.sleep(for: .milliseconds(60)) }
                guard !Task.isCancelled else { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: Motion.overlayDuration)) { ui.tabColumnPeek = inside }
              }
            }
        }
        .overlay(alignment: .trailing) {
          if !tabColumnCollapsed {
            SplitHandle(horizontal: true, ratio: tabColumnWidth, total: 1, limits: 140...480, onRatio: { tabColumnWidth = $0 })
              .frame(width: 6).offset(x: 3)
          }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: Motion.screenDuration), value: tabColumnCollapsed)
    }

    private func tabColumn(compact: Bool) -> some View {
      VStack(spacing: 8) {
        searchField(compact: compact).padding(.horizontal, 8)
        ScrollView(.vertical, showsIndicators: false) {
          // Folded or open, every row keeps its height and its leading x, so folding only changes the width.
          VStack(alignment: .leading, spacing: 12) {
            ForEach(tabGroups, id: \.0.name) { p, key in projectGroup(p, colorKey: key, compact: compact) }
            openFolderButton
          }.frame(maxWidth: .infinity, alignment: .leading)
          // Inside the scroll view, so a folded group's colour line in the gutter is not clipped away.
          .padding(.horizontal, 8)
        }.clairScroller()
        VStack(alignment: .leading, spacing: 4) {
          screenSwitch(compact: compact)
          titlebarAction("sidebar.left", tabColumnCollapsed ? tr("タブ列を広げる") : tr("タブ列をたたむ"), on: false) {
            ui.tabColumnPeekTask?.cancel(); ui.tabColumnPeek = false
            tabColumnCollapsed.toggle()
          }
          titlebarActions
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8)
      }
      // 8 + 32 + 8 = the 48pt rail, so folded every control sits centred in it.
      .padding(.vertical, 8)
      .padding(.top, ChromeBudget.titlebar)
      .background(alignment: .top) { TitlebarArea().frame(height: ChromeBudget.titlebar) }
      .frame(maxHeight: .infinity)
      .environment(\.clairTabWidth, compact ? .icon : .fill)
      .clipped()
      .dropDestination(for: URL.self) { urls, _ in openDropped(urls) }
    }

    private func titlebarAction(_ icon: String, _ help: String, on: Bool, _ action: @escaping () -> Void) -> some View {
      Button(action: action) {
        Image(systemName: icon).font(Typography.font(Typography.sidebar)).foregroundStyle(on ? C.chromeInk : C.textMuted)
          .frame(width: RowHeight.control, height: RowHeight.control).controlFill(on: on)
      }.buttonStyle(HoverWashStyle(radius: Radius.pill)).help(help)
    }

    private static func groupHelp(_ name: String, switches: Bool, folded: Bool) -> String {
      guard !switches else { return tr("%@ に切り替え", name) }
      return folded ? tr("%@ タブグループを展開", name) : tr("%@ タブグループを折りたたむ", name)
    }

    /// A chip toggles its group's tab strip (GUI-local), active or not — opening one of its tabs switches Project.
    /// An inactive group with no tabs has nothing to fold, so its chip switches to that Project instead.
    private func projectGroup(_ p: WorkbenchProject, colorKey: String, compact: Bool = false) -> some View {
      let color = DesignTokens.GroupColor.resolve(colorKey) ?? DesignTokens.GroupColor.gray.color
      let active = st.project == p.name
      let tabs = active ? st.titlebarTabs : (st.layouts[p.name]?.titlebarTabs ?? [])
      let orderedTabs = tabs
      let selectedTab = active ? st.selectedTitlebarTab : nil
      let dirty = active ? st.dirty : (st.layouts[p.name]?.dirty ?? [])
      let folded = st.collapsedGroups.contains(p.name)
      let switches = !active && tabs.isEmpty
      let activate = {
        if switches { store.state.collapsedGroups.remove(p.name); store.run("project.switch", ["name": .string(p.name)]) }
        else {
          // Folding sucks the tabs back into the chip; unfolding pours them out of it.
          withAnimation(reduceMotion ? nil : .easeOut(duration: Motion.screenDuration)) {
            if folded { store.state.collapsedGroups.remove(p.name) } else { store.state.collapsedGroups.insert(p.name) }
          }
        }
      }
      return VStack(alignment: .leading, spacing: 4) {
        // Not a Button: a Button's press tracking swallows the drag, so the chip taps like a file tab does.
        Group {
          // Chrome's vertical tabs: a coloured label (its own fill/border, active groups stronger) and a coloured line
          // down the tabs. The name truncates to the column ("…"); the icon rail shows its first letter.
          Text(compact ? String(p.displayName.prefix(1)) : p.displayName)
            .font(Typography.font(Typography.chromeStrong)).foregroundStyle(active ? C.textPrimary : C.textSecondary)
            .lineLimit(1).truncationMode(.tail)
            .padding(.horizontal, compact ? 0 : 10).frame(width: compact ? RowHeight.control : nil).frame(height: RowHeight.default)
            .background(color.opacity(active ? 0.22 : 0.1), in: RoundedRectangle(cornerRadius: Radius.card))
            .overlay(RoundedRectangle(cornerRadius: Radius.card).stroke(color.opacity(active ? 0.55 : 0.28)))
          .overlay(alignment: .topTrailing) {
            // Only agents waiting for input badge the chip; plain bells / exits stay in the notification popover.
            let waiting = st.agentSessions.filter { $0.project == p.name && $0.status == .attention }.count
            if waiting > 0 {
              Text("\(waiting)").font(.system(size: Typography.chromeSize(9), weight: .semibold)).foregroundStyle(C.textPrimary)
                .padding(.horizontal, 4).background(color, in: Capsule()).offset(x: 2, y: -4)
            }
          }
        }
        .overlay(ui.hoveredGroup == p.name ? DesignTokens.Wash.selected : .clear, in: RoundedRectangle(cornerRadius: Radius.pill))
        .contentShape(Rectangle())
        .onHover { ui.hoveredGroup = $0 ? p.name : ui.hoveredGroup == p.name ? nil : ui.hoveredGroup }
        .onTapGesture(perform: activate)
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityAction(.default, activate)
        .help(Self.groupHelp(p.displayName, switches: switches, folded: folded))
        .background(NoWindowDrag())
        // Dropping a chip on another moves that Project's group into its place; the ring marks the drop target like a tab's.
        .overlay(RoundedRectangle(cornerRadius: Radius.pill).stroke(ui.groupDropTarget == p.name ? L.ring : .clear, lineWidth: 1))
        .onDrag { NSItemProvider(object: NSString(string: Self.groupDragPrefix + p.name)) }
        .onDrop(of: [.text], isTargeted: Binding(
          get: { ui.groupDropTarget == p.name },
          set: { ui.groupDropTarget = $0 ? p.name : ui.groupDropTarget == p.name ? nil : ui.groupDropTarget })) { providers in
          guard let provider = providers.first else { return false }
          provider.loadObject(ofClass: NSString.self) { object, _ in
            guard let id = (object as? NSString).map({ $0 as String }), id.hasPrefix(Self.groupDragPrefix) else { return }
            Task { @MainActor in moveProject(String(id.dropFirst(Self.groupDragPrefix.count)), onto: p.name) }
          }
          return true
        }
        .clairContextMenu(menus) { projectMenu(p, colorKey: colorKey, folded: folded) }
        if !folded {
          VStack(spacing: 4) {
            ForEach(Array(orderedTabs.enumerated()), id: \.element) { i, tab in
              switch tab {
              case .file(let path):
                fileTab(path, projectActive: active, project: p.name,
                  selected: selectedTab == tab, dirty: dirty.contains(path))
              case .terminal(let id), .graph(let id), .preview(let id), .mate(let id):
                let title = tab == .graph(id) ? tr("コミットグラフ") : tab == .mate(id) ? mateTitle(mateCard(p.name, id))
                  : tab == .preview(id) ? previewTabTitle(p.name, id) : terminalTabTitle(p.name, id)
                let agent = st.agentSessions.first { $0.project == p.name && $0.pane == id && !$0.status.isExited }
                let focus = {
                  leaveConciergeOverlay()
                  if !active { store.run("project.switch", ["name": .string(p.name)]) }
                  store.run("pane.focus", ["id": .int(id)])
                }
                FileTabButton(
                  path: tab.dragID, name: title, selected: selectedTab == tab, dirty: false,
                  onActivate: focus,
                  onClose: {
                    if !active { store.run("project.switch", ["name": .string(p.name)]) }
                    store.run("pane.focus", ["id": .int(id)]); store.run("pane.close")
                  }, icon: tab == .graph(id) ? "point.3.connected.trianglepath.dotted" : tab == .mate(id) ? "bubble.left.and.bubble.right" : tab == .preview(id) ? previewIcon(p.name, id) : "terminal",
                  providerIcon: tab == .terminal(id) ? agent?.title : nil,
                  onMove: active ? { from in store.run("tab.reorder", ["source": .string(from), "target": .string(tab.dragID)]) } : nil)
                .help(title)
                .modifier(agentTabScreen(tab == .terminal(id) ? agent.map { a in
                  (session: a, title: title, key: ClairWorkbenchStore.terminalKey(root: p.path, pane: id)) } : nil,
                  compact: compact, selected: selectedTab == tab, activate: focus))
                .clairContextMenu(tab == .terminal(id) ? .terminal(title, key: ClairWorkbenchStore.terminalKey(root: p.path, pane: id)) : nil)
              case .chat(let id):
                // ADR-0036: a chat pane's tab; the dot marks a permission card waiting for the person.
                let session = chatSession(p.name, id)
                let title = chatTitle(session)
                FileTabButton(
                  path: tab.dragID, name: title, selected: selectedTab == tab, dirty: session?.transcript.pending.isEmpty == false,
                  onActivate: {
                    leaveConciergeOverlay()
                    if !active { store.run("project.switch", ["name": .string(p.name)]) }
                    store.run("pane.focus", ["id": .int(id)])
                  },
                  onClose: {
                    if !active { store.run("project.switch", ["name": .string(p.name)]) }
                    store.run("pane.focus", ["id": .int(id)]); store.run("pane.close")
                  }, icon: "bubble.left.and.bubble.right", providerIcon: AgentHistory.Provider.claude.rawValue,
                  onMove: active ? { from in store.run("tab.reorder", ["source": .string(from), "target": .string(tab.dragID)]) } : nil)
                .help(title)
              case .diff(let target):
                FileTabButton(
                  path: tab.dragID,
                  name: target.proposal != nil ? tr("提案: %@", name(target.path))
                    : target.against.map { tr("比較: %@ ↔ %@", name($0), name(target.path)) } ?? tr("差分: %@", name(target.path)),
                  selected: selectedTab == tab, dirty: false,
                  onActivate: {
                    leaveConciergeOverlay()
                    if !active { store.run("project.switch", ["name": .string(p.name)]) }
                    store.run("diff.activate", diffInput(target))
                  },
                  onClose: {
                    if !active { store.run("project.switch", ["name": .string(p.name)]) }
                    store.run("diff.close", diffInput(target))
                  }, icon: "square.split.2x1",
                  onMove: active ? { from in store.run("tab.reorder", ["source": .string(from), "target": .string(tab.dragID)]) } : nil)
                .help(target.path)
              }
            }
          }.padding(.leading, compact ? 0 : 8)
          .overlay(alignment: .leading) { Capsule().fill(color.opacity(0.6)).frame(width: 2).offset(x: compact ? -5 : 0) }
          .transition(reduceMotion ? .opacity : .scale(scale: 0.05, anchor: .top).combined(with: .opacity))
          worktreeChip(p, colorKey: colorKey, color: color, compact: compact)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func isNestedWorktree(_ p: WorkbenchProject) -> Bool { Self.isNestedWorktree(p, st.projects) }

    private static func isNestedWorktree(_ p: WorkbenchProject, _ projects: [WorkbenchProject]) -> Bool {
      p.origin.map { o in projects.contains { $0.origin == nil && $0.path == o } } ?? false
    }

    /// The origin's managed worktrees: one folded chip (branch glyph + count) that unfolds them into sub-groups.
    /// A worktree that is the active Project is always shown, so the user never loses where they are.
    @ViewBuilder private func worktreeChip(_ p: WorkbenchProject, colorKey: String, color: Color, compact: Bool = false) -> some View {
      let worktrees = p.origin == nil ? st.projects.filter { $0.origin == p.path } : []
      if !worktrees.isEmpty {
        let open = ui.openWorktrees.contains(p.name) || worktrees.contains { $0.name == st.project }
        let toggle = {
          withAnimation(reduceMotion ? nil : .easeOut(duration: Motion.screenDuration)) {
            if ui.openWorktrees.contains(p.name) { ui.openWorktrees.remove(p.name) } else { ui.openWorktrees.insert(p.name) }
          }
        }
        HStack(spacing: 4) {
          Image(systemName: "arrow.triangle.branch").font(.system(size: Typography.chromeSize(10)))
          if !compact { Text("\(worktrees.count)").font(Typography.font(Typography.chrome)) }
        }
        .foregroundStyle(C.textMuted).padding(.horizontal, compact ? 0 : 7).frame(width: compact ? RowHeight.control : nil, height: 20)
        .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: Radius.control))
        .overlay(RoundedRectangle(cornerRadius: Radius.control).stroke(color.opacity(0.28)))
        .contentShape(Rectangle()).onTapGesture(perform: toggle)
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityAction(.default, toggle)
        .help(tr("worktree %d 件: %@", worktrees.count, worktrees.compactMap(\.branch).joined(separator: ", ")))
        .padding(.leading, compact ? 0 : 6)
        if open {
          ForEach(worktrees, id: \.name) { wt in AnyView(projectGroup(wt, colorKey: colorKey, compact: compact)).padding(.leading, compact ? 0 : 4) }
        }
      }
    }

    /// Tabs drag their `dragID`; a group chip drags this prefix plus its Project name, so neither drop target takes the other.
    static let groupDragPrefix = "project-group:"

    /// Walks `project.move` one neighbour at a time until `name` sits where `target` was.
    private func moveProject(_ name: String, onto target: String) {
      guard let from = st.projects.firstIndex(where: { $0.name == name }),
        let to = st.projects.firstIndex(where: { $0.name == target }) else { return }
      for _ in 0..<abs(to - from) { store.run("project.move", ["name": .string(name), "offset": .int(to > from ? 1 : -1)]) }
    }

    private func diffInput(_ target: WorkbenchDiffTab) -> CommandInput {
      var input: CommandInput = ["path": .string(target.path), "staged": .bool(target.staged), "untracked": .bool(target.untracked)]
      if let against = target.against { input["against"] = .string(against) }
      if let proposal = target.proposal { input["proposal"] = .string(proposal) }
      return input
    }

    private func openDiff(_ target: DiffTarget) {
      store.run("diff.open", diffInput(WorkbenchDiffTab(path: target.path, staged: target.staged, untracked: target.untracked, against: target.against)))
    }

    private func closeDiff() {
      guard let target = st.activeDiff else { return }
      store.run("diff.close", diffInput(target))
    }

    /// The shell's OSC title; an agent whose title is just its folder name (Codex) shows its profile name instead.
    private func previewTabTitle(_ project: String, _ pane: Int) -> String {
      let path = previewPath(project, pane)
      // An HTML tool's pane (ADR-0033) is named after the tool, like a file's tab.
      if let path, HTMLTools.isTool(path) { return (path as NSString).lastPathComponent }
      return path.map { tr("プレビュー: %@", ($0 as NSString).lastPathComponent) } ?? tr("プレビュー")
    }

    private func previewIcon(_ project: String, _ pane: Int) -> String {
      previewPath(project, pane).map { HTMLTools.isTool($0) } == true ? HTMLToolsSidebar.mode : "eye"
    }

    private func previewPath(_ project: String, _ pane: Int) -> String? {
      project == st.project ? st.previews[pane] : st.layouts[project]?.previews[pane]
    }

    /// The chat (hub key) a chat pane shows, in the active Project or a saved layout.
    private func chatSession(_ project: String, _ pane: Int) -> ClaudeChatSession? {
      (project == st.project ? st.chats[pane] : st.layouts[project]?.chats[pane]).flatMap { store.chats.sessions[$0] }
    }

    /// A chat is named after its first request, like a conversation in the history list.
    private func chatTitle(_ session: ClaudeChatSession?) -> String {
      for item in session?.transcript.items ?? [] {
        if case .user(let text, _) = item.kind, !text.isEmpty { return String(text.prefix(40)) }
      }
      return "Clair Agent"
    }

    /// The tab column's agent tab shows the end of its screen: below the tab always, or beside it on hover.
    private func agentTabScreen(_ agent: BoardAgent?, compact: Bool, selected: Bool, activate: @escaping () -> Void) -> AgentTabScreen {
      let mode = st.choices["agentTabPreview"] ?? "ホバーで表示"
      let key = agent?.key
      return AgentTabScreen(agent: mode == "表示しない" ? nil : agent, always: mode == "常に表示", compact: compact, selected: selected,
        hovered: key != nil && ui.hoveredAgentTab == key, activate: activate,
        onHover: { inside in ui.hoveredAgentTab = inside ? key : ui.hoveredAgentTab == key ? nil : ui.hoveredAgentTab })
    }

    private func terminalTabTitle(_ project: String, _ pane: Int) -> String {
      let osc = st.paneTitles[NotificationLog.paneKey(project, pane)].flatMap { $0.isEmpty ? nil : $0 }
      guard let agent = st.agentSessions.first(where: { $0.project == project && $0.pane == pane }) else { return osc ?? "Terminal" }
      return osc.flatMap { $0 == (agent.cwd as NSString).lastPathComponent ? nil : $0 } ?? agent.title
    }

    private func fileTab(_ path: String, projectActive: Bool, project: String, selected: Bool, dirty: Bool) -> some View {
      let historyID = AgentHistory.id(tab: path)
      let chat = historyID.flatMap { ui.historyTabs[$0] }
      // ADR-0025: a browser tab is named after the folder its columns start from; a proposal stays marked until answered.
      let browser = FileBrowser.root(tab: path) != nil ? store.browser(path) : nil
      let proposal = FileProposal.id(tab: path).flatMap { st.fileProposals[$0] }
      let gallery = path == HTMLTools.galleryTab, usage = path == WorkbenchState.usageTab
      let label = usage ? tr("使用状況") : gallery ? tr("HTML ツール") : browser.map { ($0.root as NSString).lastPathComponent }
        ?? (FileProposal.id(tab: path) != nil ? tr("整理の提案") : historyID == nil ? name(path) : chat?.title ?? tr("チャット履歴"))
      let icon: String? = usage ? "chart.bar" : gallery ? HTMLToolsSidebar.mode : browser != nil ? Self.browserMode : FileProposal.id(tab: path) != nil ? "sparkles" : historyID == nil ? nil : "bubble.left.and.bubble.right"
      return FileTabButton(
        path: WorkbenchTab.file(path).dragID, name: label, selected: selected, dirty: dirty || proposal?.state == .pending,
        onActivate: {
          leaveConciergeOverlay()
          if !projectActive { store.run("project.switch", ["name": .string(project)]) }
          store.run("tab.activate", ["path": .string(path)])
        },
        onClose: { store.run("tab.close", ["path": .string(path)]) },
        // Reorder within the active group only; other groups' tabs live in saved layouts.
        icon: icon, providerIcon: chat?.provider.rawValue,
        onMove: projectActive ? { from in store.run("tab.reorder", ["source": .string(from), "target": .string(WorkbenchTab.file(path).dragID)]) } : nil,
        fileURL: tabFileURL(path, project: project),
        onDragStart: projectActive && !FileBrowser.isVirtualTab(path) ? { ui.draggingTab = path } : nil
      )
      .clairContextMenu(menus) { projectActive && !FileBrowser.isVirtualTab(path) ? fileMenu(path, tab: true) : ClairMenuSpec(entries: []) }
    }

    /// Mock `projectMenu`: colour in place, switch/fold/rename, order, mute, close.
    private func projectMenu(_ p: WorkbenchProject, colorKey: String, folded: Bool) -> ClairMenuSpec {
      let name = CommandArg.string(p.name)
      let index = st.projects.firstIndex(of: p) ?? 0
      let muted = st.notices.mutedProjects.contains(p.name)
      return ClairMenuSpec(title: p.displayName, sub: p.path, entries: [
        .swatches(colorKey) { store.run("project.setColor", ["name": name, "color": .string($0)]) },
        .separator,
        .item(tr("このProjectに切り替え"), disabled: st.project == p.name) { store.run("project.switch", ["name": name]) },
        .item(folded ? tr("グループを展開") : tr("グループを折りたたむ")) {
          if folded { store.state.collapsedGroups.remove(p.name) } else { store.state.collapsedGroups.insert(p.name) }
        },
        .item(tr("フォルダを追加…")) { addFolder(to: p.name) },
        .item(tr("Project名を変更…")) {
          menus.ask(ClairDialog(title: tr("Project名を変更"), message: tr("空にするとフォルダ名に戻ります。"), initial: p.displayName) {
            store.run("project.rename", ["name": name, "label": .string($0)])
          })
        },
        .separator,
        .item(tr("左へ移動"), disabled: index == 0) { store.run("project.move", ["name": name, "offset": .int(-1)]) },
        .item(tr("右へ移動"), disabled: index >= st.projects.count - 1) { store.run("project.move", ["name": name, "offset": .int(1)]) },
        .separator,
        .item(muted ? tr("通知のミュートを解除") : tr("通知をミュート")) {
          store.run("notice.muteProject", ["name": name, "muted": .bool(!muted)])
        },
        .item(tr("Projectを閉じる"), disabled: st.projects.count < 2, destructive: true) {
          if case .failure(let e) = store.run("project.close", ["name": name]) {
            menus.ask(ClairDialog(title: tr("閉じられませんでした"), message: e.message) { _ in })
          }
        },
      ])
    }

    private var currentProject: WorkbenchProject? { st.projects.first { $0.name == st.project } }

    /// The absolute folder behind an explorer row that is an added folder's top row.
    private func addedFolder(_ id: String) -> String? {
      guard let p = currentProject, let i = p.folderPrefixes.firstIndex(of: id) else { return nil }
      return p.folders?[i]
    }

    private func addFolder(to project: String) {
      let panel = NSOpenPanel()
      panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.allowsMultipleSelection = false
      panel.prompt = tr("追加")
      guard panel.runModal() == .OK, let url = panel.url else { return }
      if case .failure(let e) = store.run("project.addFolder", ["name": .string(project), "path": .string(url.path)]) {
        menus.ask(ClairDialog(title: tr("追加できませんでした"), message: e.message) { _ in })
      } else if project == st.project {
        store.refreshProjectFiles()
      }
    }

    // MARK: activity bar + sidebar

    /// Left vertical nav strip, full-height, outside the sidebar panel.
    /// Was a horizontal row nested at the top of `sidebar` (see checklist
    /// §2.4, 2026-09-20 amendment): hover and selected now share one
    /// `washSelected` tint instead of the old `surfaceHover`/`surfaceActive`
    /// pair, and icons are bigger now that they own a whole column.
    private var activityBar: some View {
      VStack(spacing: 0) {
        // The icons sit in a floating capsule only as tall as they are; the column keeps its 48pt cell.
        VStack(spacing: 4) {
          ForEach([Self.mateMode, "folder", Self.browserMode, HTMLToolsSidebar.mode, "shield", "ladybug"], id: \.self) { icon in
            activityBarButton(icon)
          }
        }
        .padding(.vertical, 4).frame(width: DesignTokens.Glass.railWidth)
        .glassPanel(radius: DesignTokens.Glass.railWidth / 2, inset: 0)
        // ponytail: no overflow "…" menu — the Workbench shows it only when nav items overflow; four always fit here.
        Spacer(minLength: 0)
      }
      .padding(.vertical, DesignTokens.Glass.inset)
      // The traffic lights reach over the activity bar: there is no titlebar strip.
      .padding(.top, ChromeBudget.titlebar)
      .background(alignment: .top) { TitlebarArea().frame(height: ChromeBudget.titlebar) }
      .frame(width: ChromeBudget.activityBarWidth).frame(maxHeight: .infinity)
      // ⌥⌘B shows the browser's panel. Here, not on the body's modifier chain (already at the type checker's limit);
      // the activity bar is on screen even while ⌘B hides the sidebar.
      .onChange(of: st.browserNavigationGeneration) {
        ui.sidebarMode = Self.browserMode
        if st.sidebarHidden { store.run("sidebar.toggle") }
      }
    }

    private func activityBarButton(_ icon: String) -> some View {
      ActivityBarButton(icon: icon, on: ui.sidebarMode == icon && !st.settingsOpen, enabled: true,
                        dot: icon == Self.mateMode && ui.sidebarMode != icon && agentWaits) { showPanel(icon) }
    }

    /// An activity-bar click, or a command asking for that panel (`explorer.show`, `git.showChanges`, … via `shellRequests`).
    private func showPanel(_ icon: String) {
      ui.sidebarMode = icon
      if st.sidebarHidden { store.run("sidebar.toggle") }  // any activity-bar click brings the ⌘B-hidden sidebar back
      if icon == "folder", st.activeDiff != nil, let path = st.active {
        store.run("tab.activate", ["path": .string(path)])
      }
      if icon == "shield" { reloadChanges() }
      if icon == "ladybug" { store.run("debug.open") }
    }

    private var sidebar: some View {
      VStack(spacing: 0) {
        if ui.sidebarMode == Self.mateMode {
          mateSidebar
        } else if ui.sidebarMode == HTMLToolsSidebar.mode {
          HTMLToolsSidebar(
            current: st.tree.leaves.first { $0.id == st.tree.focused && $0.kind == .preview }.flatMap { st.previews[$0.id] },
            open: { store.run("tool.open", ["name": .string($0)]) },
            gallery: { store.run("tool.gallery") },
            add: addTools,
            menus: menus)
        } else {
        // Lazy: a Project can list thousands of files, and an eager tree makes accessibility traversal (and layout) block the main thread.
        ScrollView { LazyVStack(alignment: .leading, spacing: 0) { ui.sidebarMode == "shield" ? AnyView(changesList) : ui.sidebarMode == "ladybug" ? AnyView(debugPanel) : ui.sidebarMode == Self.browserMode ? AnyView(browserSidebar) : AnyView(explorer) }.clairScroller() }
        Spacer(minLength: 0)
        if ui.sidebarMode == "shield", st.isRepo {
          // Same filled control as the commit button, so it reads as a button and the whole box is the hit target.
          Button { store.run("git.graph") } label: {
            Label(tr("コミットグラフを開く"), systemImage: "point.3.connected.trianglepath.dotted")
              .foregroundStyle(C.textPrimary)
              .frame(maxWidth: .infinity).frame(height: RowHeight.default)
              .controlFill()
          }
            .buttonStyle(HoverWashStyle(radius: Radius.pill))
            .sidebarFoot()
        }
        }
      }
      .frame(width: sidebarWidth)
      .font(Typography.font(Typography.sidebar))
      .clipped()
      .glassPanel()
      // total 1 turns SplitHandle's ratio into a width in points. Dragged under 20pt it closes like ⌘B.
      .overlay(alignment: .trailing) {
        SplitHandle(horizontal: true, ratio: sidebarWidth, total: 1, limits: 0...600, onRatio: { w in
          if w < 20 { store.run("sidebar.toggle") } else { sidebarWidth = w }
        })
          .frame(width: 6).offset(x: 3)
      }
    }

    /// Settings only covers the workbench, whose editor/terminal kept first responder: Esc (the ✕ button's
    /// cancelAction) and typing went to the hidden pane. Mounting this with settings takes the keyboard away.
    private struct ResignWorkbenchFocus: NSViewRepresentable {
      final class Probe: NSView {
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); window?.makeFirstResponder(nil) }
      }
      func makeNSView(context: Context) -> NSView { Probe() }
      func updateNSView(_ nsView: NSView, context: Context) {}
    }

    /// 400, not ADR-0040's 330: the notes ran four lines deep and a three-option segmented did not fit (owner, 2026-12-07).
    private static let settingsInspectorWidth: CGFloat = 400

    /// The sections as System Settings groups them; together they are `WorkbenchState.sections`.
    private static let settingsGroups = [["一般", "エディタ", "ターミナル"], ["AIプロバイダー", "通知", "スケジュール", "モバイル"], ["使用状況", "アップデート"]]

    /// ⌘, opens this on the section list; a section's rows replace it, ‹ goes back. The search is the palette's
    /// settings index (spec §9), so a result row does what the palette row does.
    private var settingsInspector: some View {
      let section = st.section
      let query = ui.settingsQuery.trimmingCharacters(in: .whitespaces)
      return VStack(spacing: 0) {
        HStack(spacing: 8) {
          if !section.isEmpty && query.isEmpty {
            Button { store.run("settings.open") } label: {
              Image(systemName: "chevron.left").font(.system(size: 12, weight: .semibold)).foregroundStyle(C.textTertiary).frame(width: 22, height: 22)
            }.buttonStyle(.hoverWash).help(tr("戻る")).accessibilityLabel(tr("戻る"))
            SettingsSectionIcon(section: section, size: 20)
          }
          Text(query.isEmpty && !section.isEmpty ? tr(section) : tr("設定")).font(Typography.font(Typography.title)).foregroundStyle(C.textPrimary)
          Spacer(minLength: 0)
          Button { store.run("settings.close") } label: {
            Image(systemName: "xmark").font(.system(size: Typography.chromeSize(13), weight: .medium)).foregroundStyle(C.textMuted)
              .frame(width: RowHeight.default, height: RowHeight.default)
          }.buttonStyle(.hoverWash).keyboardShortcut(.cancelAction).help(tr("設定を閉じる"))
        }
        .padding(.leading, 14).padding(.trailing, 8).frame(height: 44)
        HStack(spacing: 8) {
          Image(systemName: "magnifyingglass").font(.system(size: 11)).foregroundStyle(C.textMuted)
          TextField(tr("設定を検索"), text: bind.settingsQuery).textFieldStyle(.plain).font(Typography.font(Typography.chrome))
        }
        .padding(.horizontal, 12).frame(height: 30).fieldWell(radius: Radius.pill)
        .padding(.horizontal, 12).padding(.bottom, 6)
        ScrollView {
          VStack(alignment: .leading, spacing: 14) {
            if !query.isEmpty {
              settingsSearchResults(query)
            } else if section.isEmpty {
              ForEach(Self.settingsGroups, id: \.self) { group in
                VStack(spacing: 0) {
                  ForEach(Array(group.enumerated()), id: \.element) { i, name in
                    Button { store.run("settings.open", ["section": .string(name)]) } label: {
                      HStack(spacing: 10) {
                        SettingsSectionIcon(section: name)
                        Text(tr(name)).font(Typography.font(Typography.sidebar)).foregroundStyle(C.textPrimary)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(C.textMuted)
                      }
                      .padding(.horizontal, 12).frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.hoverWash)
                    .overlay(alignment: .top) { if i > 0 { DesignTokens.Glass.guide.frame(height: 1).padding(.horizontal, 12) } }
                  }
                }
                .background(DesignTokens.Glass.cardFill, in: RoundedRectangle(cornerRadius: DesignTokens.Glass.cardRadius, style: .continuous))
              }
            } else {
              settingsSection
            }
          }
          .font(Typography.font(Typography.sidebar))
          .padding(.horizontal, 12).padding(.top, 4).padding(.bottom, 14)
          // Into a section and back: a short push on the screen token; reduce motion swaps instantly.
          .id(query.isEmpty ? section : "search")
          .transition(reduceMotion ? .identity : .push(from: section.isEmpty ? .leading : .trailing))
        }
        .animation(reduceMotion ? nil : .easeOut(duration: Motion.screenDuration), value: section)
        .environment(\.settingsInspectHover) { ui.settingsInspect = $0 }
      }
      .frame(width: Self.settingsInspectorWidth)
      .sheetSurface(palette: true)
      .overlayShadow()
      .padding(.top, DesignTokens.Glass.inset)
      .padding(.trailing, 20).padding(.bottom, DesignTokens.Glass.inset)
      .onChange(of: st.settingsOpen) { _, open in if !open { ui.settingsQuery = ""; ui.settingsInspect = nil } }
    }

    /// The palette's settings rows (`settings.set` / `settings.choose` / `settings.open`) that match `query`.
    private func settingsSearchResults(_ query: String) -> some View {
      let rows = store.registry.paletteItems(.commands, query: query, state: st.all).filter { $0.id.hasPrefix("settings.") }
      return VStack(spacing: 0) {
        if rows.isEmpty {
          Text(tr("一致する設定はありません")).font(Typography.font(Typography.chrome)).foregroundStyle(C.textMuted)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 12)
        }
        ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
          Button { store.run(row.id, row.input) } label: {
            Text(row.title).font(Typography.font(Typography.sidebar)).foregroundStyle(C.textPrimary).multilineTextAlignment(.leading)
              .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading).padding(.horizontal, 12).contentShape(Rectangle())
          }
          .buttonStyle(.hoverWash)
          .overlay(alignment: .top) { if i > 0 { DesignTokens.Glass.guide.frame(height: 1).padding(.horizontal, 12) } }
        }
      }
      .background(DesignTokens.Glass.cardFill, in: RoundedRectangle(cornerRadius: DesignTokens.Glass.cardRadius, style: .continuous))
    }

    private var searchPattern: SearchPattern {
      ui.searchRegex ? .regex(ui.searchQuery, caseSensitive: ui.searchCase) : .literal(ui.searchQuery, caseSensitive: ui.searchCase)
    }

    /// Runs off the main thread; a newer query cancels the running one and its result is dropped.
    private func runSearch() {
      ui.searchTask?.cancel()
      ui.searchGeneration += 1
      let generation = ui.searchGeneration
      guard !ui.replacing, let root = store.activeRoot, !ui.searchQuery.isEmpty else {
        if !ui.replacing { ui.hits = []; ui.searchMessage = ""; ui.searching = false }
        return
      }
      let (files, pattern) = (st.files.filter { $0.status != "!" }, searchPattern)
      ui.searching = true; ui.searchMessage = tr("検索中…")
      ui.searchTask = Task {
        // ponytail: 250 ms debounce for typing; the cancel above is what keeps stale results out.
        do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
        // Stream per-file hits so the first matches show while the rest of the Project is still scanned.
        let (batches, sink) = AsyncStream.makeStream(of: [SearchHit].self)
        let worker = Task.detached(priority: .userInitiated) {
          // ponytail: flush every 100 ms so a hit-heavy query doesn't re-render once per file.
          var pending: [SearchHit] = [], last = ContinuousClock.now
          defer { if !pending.isEmpty { sink.yield(pending) }; sink.finish() }
          return Result {
            try ProjectSearch.find(root: root, files: files, pattern) {
              pending += $0
              if last.duration(to: .now) > .milliseconds(100) { sink.yield(pending); pending = []; last = .now }
            }
          }
        }
        ui.hits = []; ui.searchSelection = 0
        await withTaskCancellationHandler(operation: {
          for await batch in batches where generation == ui.searchGeneration {
            ui.hits += batch
            ui.searchMessage = tr("検索中… %@ 件", ui.hits.count)
          }
        }, onCancel: { worker.cancel() })
        let result = await worker.value
        guard !Task.isCancelled, generation == ui.searchGeneration else { return }
        ui.searching = false
        switch result {
        case .success:
          ui.searchMessage = ui.hits.isEmpty ? tr("一致なし") : tr("%@ 件 / %@ ファイル", ui.hits.count, Set(ui.hits.map(\.path)).count)
        case .failure(let error) where error is CancellationError:
          break
        case .failure(let error):
          ui.hits = []
          ui.searchMessage = error is SearchError ? tr("正規表現が不正です") : tr("検索できません: %@", error)
        }
      }
    }

    private func runReplace() {
      guard !ui.replacing, let root = store.activeRoot, !ui.hits.isEmpty else { return }
      let (files, pattern, r) = (st.files.filter { $0.status != "!" }, searchPattern, ui.replaceText)
      ui.searchTask?.cancel(); ui.searching = false; ui.replacing = true; ui.searchMessage = tr("置換中…")
      ui.replaceTask = Task {
        let result = await Task.detached(priority: .userInitiated) { Result { try ProjectSearch.replace(root: root, files: files, pattern, with: r) } }.value
        ui.replacing = false
        switch result {
        case .success(let n): ui.hits = []; ui.searchMessage = tr("%@ 件を置換しました", n); runSearch()
        case .failure(let error): ui.searchMessage = tr("置換できません: %@", error)
        }
      }
    }

    /// ADR-0009: an available release is offered, never applied on its own.
    @ViewBuilder private var updateToast: some View {
      let body: (title: String, note: String?, actions: Bool)? = switch store.update {
      case .available(let u) where store.dismissedUpdate != u.version: (tr("Clair %@ が利用できます", u.version), nil, true)
      case .installing: (tr("更新を適用しています"), tr("完了後に再起動します。"), false)
      default: nil
      }
      if let body {
        VStack(alignment: .leading, spacing: 10) {
          Text(body.title).font(Typography.font(Typography.title)).foregroundStyle(C.textPrimary)
          if let note = body.note { Text(note).font(Typography.font(Typography.sidebar)).foregroundStyle(C.textTertiary) }
          if body.actions, case .available(let u) = store.update {
            HStack(spacing: 8) {
              Button(tr("あとで")) { store.dismissedUpdate = u.version }
              Button(tr("適用して再起動")) { Task { await store.installUpdate() } }
            }
          }
        }
        .padding(12).frame(width: 300, alignment: .leading)
        .sheetSurface()
        .transition(.opacity)
      }
    }

    private func closeSearch() {
      store.run("palette.close")
      ui.searchTask?.cancel(); ui.searching = false; ui.searchGeneration += 1
    }

    private var searchOverlay: some View {
      ZStack {
        Color(red: 8 / 255, green: 10 / 255, blue: 12 / 255).opacity(0.68).onTapGesture(perform: closeSearch)
        // Esc closes even when focus stayed in the terminal/editor (a key equivalent runs before keyDown).
        Button("", action: closeSearch).keyboardShortcut(.cancelAction).opacity(0).frame(width: 0, height: 0)
        SearchPanel(
          query: bind.searchQuery, replacement: bind.replaceText, regex: bind.searchRegex, caseSensitive: bind.searchCase,
          selection: bind.searchSelection, hits: ui.hits, message: ui.searchMessage, searching: ui.searching, replacing: ui.replacing,
          search: runSearch, replaceAll: runReplace, close: closeSearch,
          open: {
            closeSearch(); store.run("tab.open", ["path": .string($0.path)])
            store.buffers.reveal($0.path, line: $0.line)
          })
          .frame(width: 560).sheetSurface(palette: true)
          .transition(.scale(scale: 0.97).combined(with: .opacity))
      }
    }

    // MARK: concierge (ADR-0020)

    /// Leaving the concierge for a pane or file hands the sidebar back to the file tree.
    private func leaveConcierge() { ui.sidebarMode = "folder" }
    /// A tab click must show that tab, which the full-width concierge chat would cover.
    private func leaveConciergeOverlay() { if ui.sidebarMode == "concierge" { leaveConcierge() } }

    /// A pane tile opens the real terminal: leave the concierge and focus that pane in its Project.
    private func focusConciergeChild(_ s: AgentSession) {
      if s.project != st.project { store.run("project.switch", ["name": .string(s.project)]) }
      store.run("pane.focus", ["id": .int(s.pane)])
      leaveConciergeOverlay()
    }

    // MARK: Mate (ADR-0044)

    /// Shows what the owner's own action just wrote, at once.
    private func reloadTodos() {
      ui.todosReloads += 1
      ui.todos = ClairTodo.list()
    }

    private func openMateAsk(_ project: String?) {
      reloadTodos()
      withAnimation(reduceMotion ? nil : .easeOut(duration: Motion.overlayDuration)) { ui.mateAsk = project ?? "" }
    }

    private func closeMateAsk() { withAnimation(reduceMotion ? nil : .easeOut(duration: Motion.overlayDuration)) { ui.mateAsk = nil } }

    /// On the Mate screen its thread opens there; in the IDE it is a pane, without leaving the Project (ADR-0045).
    private func showMateThread(_ path: String) {
      if conciergeBoard { ui.boardSelected = path } else { store.run("mate.open", ["path": .string(path)]) }
    }

    /// The card a Mate pane shows, in the active Project or a saved layout.
    private func mateCard(_ project: String, _ pane: Int) -> String? {
      project == st.project ? st.mates[pane] : st.layouts[project]?.mates[pane]
    }

    private func mateTitle(_ path: String?) -> String { ui.todos.first { $0.path == path }?.title ?? "Mate" }

    /// ADR-0045: a request's conversation as a pane, whichever Project its Mate belongs to.
    private func matePane(_ id: Int, _ path: String) -> AnyView {
      let board = store.board(ui.todos), mine = { (c: TodoBoardCard) in c.todo.path == path }
      return AnyView(MateScreen(
        cards: board.cards.filter(mine), archived: board.archived.filter(mine), agent: boardAgent,
        projects: mateProjects, colors: mateColors, roots: mateRoots,
        run: { store.run($0, $1) }, confirm: { menus.ask($0) }, reload: { reloadTodos() }, interrupt: { store.interruptAgent($0) },
        sent: store.mateSent.filter { $0.key == path }, send: { store.sendToMate($0, $1, settled: $2) },
        openAgent: focusConciergeChild,
        openFile: { store.run("file.open", ["path": .string($0)]) },
        openPreview: { file, _ in store.run("mate.preview", ["path": .string(file)]) },
        previewing: st.tree.leaves.first { $0.kind == .preview && st.previews[$0.id]?.hasPrefix("/") == true }.flatMap { st.previews[$0.id] },
        request: { _, _, _ in nil }, addProject: { _ in nil },
        selected: Binding(get: { path }, set: { now in
          guard now == nil else { return }
          store.run("pane.focus", ["id": .int(id)]); store.run("pane.close")
        }),
        poll: ui.todosPolled,
        // The panes stay mounted under the Mate screen: there none of them has the keyboard.
        pane: .init(focused: id == st.tree.focused && !conciergeBoard && !st.settingsOpen,
                    onFocus: { store.run("pane.focus", ["id": .int(id)]) },
                    drag: { ui.draggingPane = id; return NSItemProvider(object: NSString(string: "\(id)")) }),
        subagents: store.subagents, openSubagent: openSubagent)
        .equatable().id(path))
    }

    private func mateAskOverlay(_ preset: String) -> some View {
      let root = st.projects.first { $0.name == st.project }?.path
      let file = st.active.flatMap { a in root.map { URL(fileURLWithPath: $0).appending(path: a).standardizedFileURL.path } }
      return ZStack(alignment: .top) {
        Color(red: 8 / 255, green: 10 / 255, blue: 12 / 255).opacity(0.5).onTapGesture(perform: closeMateAsk)
        Button("", action: closeMateAsk).keyboardShortcut(.cancelAction).opacity(0).frame(width: 0, height: 0)
        MateAskBar(
          projects: mateProjects, open: st.project, colors: mateColors, roots: mateRoots,
          cards: store.board(ui.todos).cards.filter(\.todo.mate), selection: st.editorContext.flatMap { $0.path == file ? $0 : nil }, file: file,
          preset: preset.isEmpty ? nil : preset, send: sendMateAsk,
          openCard: { closeMateAsk(); showMateThread($0) }, close: closeMateAsk)
          .sheetSurface(palette: true).padding(.top, 72)
          .transition(.scale(scale: 0.97).combined(with: .opacity))
      }
    }

    /// The bar's request: a card in the Mate's Project with the whole request as its body, and its agent started.
    private func sendMateAsk(_ project: String, _ body: String, _ title: String, _ openThread: Bool, _ images: [ClaudeChat.Image]) {
      guard let path = makeMateRequest(project, body, title, images) else { return }
      closeMateAsk()
      let t = (path: path, title: title)
      if openThread { return showMateThread(t.path) }
      withAnimation(reduceMotion ? nil : .easeOut(duration: Motion.overlayDuration)) { ui.mateSent = (project, title, t.path) }
      DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: Motion.overlayDuration)) { if ui.mateSent?.path == t.path { ui.mateSent = nil } }
      }
    }

    /// A request to a Mate: a card in its Project with the whole request as its body, its agent started. The card's path.
    @discardableResult
    private func makeMateRequest(_ project: String, _ body: String, _ title: String, _ images: [ClaudeChat.Image]) -> String? {
      var t = ClairTodo(path: ClairTodo.newPath(title: title), title: title)
      t.project = project
      t.mate = true
      let pics = MateImages.save(images, card: t.path)
      do { try t.save(appendBody: pics.isEmpty ? body : body + "\n\n" + pics) } catch { fileError(error); return nil }
      if case .failure(let e) = store.run("todo.run", MateModel.input.merging(["path": .string(t.path)]) { $1 }) {
        menus.ask(ClairDialog(title: tr("agent を起動できません"), message: e.message) { _ in })
      }
      reloadTodos()
      retitle(t.path, body)
      return t.path
    }

    /// The card keeps the body's first line until `claude -p` (Sonnet) gives a summary title, like a Claude chat's
    /// (owner, 2026-12-17). Any failure leaves the first line; the body goes in on stdin, never on the shell line.
    private func retitle(_ path: String, _ body: String) {
      let p = Process(), stdin = Pipe(), stdout = Pipe()
      p.executableURL = URL(fileURLWithPath: "/bin/zsh")
      p.arguments = ["-l", "-c", "exec claude -p --model sonnet --strict-mcp-config"]
      p.currentDirectoryURL = URL(fileURLWithPath: WorkbenchState.workdir)
      p.standardInput = stdin; p.standardOutput = stdout; p.standardError = FileHandle.nullDevice
      p.terminationHandler = { p in
        let out = String(decoding: stdout.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        guard p.terminationStatus == 0, let title = Mate.summaryTitle(out) else { return }
        Task { @MainActor in
          guard FileManager.default.fileExists(atPath: path) else { return }  // 取り消した依頼
          _ = store.run("todo.update", ["path": .string(path), "title": .string(title)])
          reloadTodos()
        }
      }
      do { try p.run() } catch { return }
      signal(SIGPIPE, SIG_IGN)
      stdin.fileHandleForWriting.write(Data(Mate.summaryPrompt(body).utf8))
      try? stdin.fileHandleForWriting.close()
    }

    /// 取り消す: the request just sent goes away — its agent pane closes and the card goes to the Trash.
    private func undoMateAsk(_ path: String) {
      let t = ClairTodo.list().first { $0.path == path }
      if let key = t?.agent { store.closeTerminal(key) }
      try? FileManager.default.trashItem(at: URL(fileURLWithPath: path), resultingItemURL: nil)
      withAnimation(reduceMotion ? nil : .easeOut(duration: Motion.overlayDuration)) { ui.mateSent = nil }
      reloadTodos()
    }

    /// A card's agent pane: the live terminal its `agent` key names, with the key that reads its screen.
    private func boardAgent(_ card: TodoBoardCard) -> BoardAgent? {
      guard let name = card.project, let pane = card.pane, let project = st.projects.first(where: { $0.name == name }),
            let s = st.agentSessions.first(where: { $0.project == name && $0.pane == pane }) else { return nil }
      return (s, card.todo.title, WorkbenchState.terminalKey(project.path, pane))
    }

    /// ⌥⌘N declines at once (Escape). ⌥⌘Y first shows what the agent asks (`approvalPreview`); only a second ⌥⌘Y on
    /// that same card answers, with "1" — Claude Code's "Yes" whichever option happens to be highlighted.
    private func answerApproval(_ path: String, yes: Bool) {
      guard let card = store.board(ui.todos).cards.first(where: { $0.todo.path == path }), let a = boardAgent(card) else { return }
      if yes, ui.approvalPreview?.path != path {
        withAnimation(reduceMotion ? nil : .easeOut(duration: Motion.overlayDuration)) {
          ui.approvalPreview = (path, card.todo.title, a.session.project, ClairGhosttySurfaceView.screenText(key: a.key) ?? "")
        }
        return
      }
      withAnimation(reduceMotion ? nil : .easeOut(duration: Motion.overlayDuration)) { ui.approvalPreview = nil }
      let sent = yes ? ClairGhosttySurfaceView.pressYes(key: a.key) : ClairGhosttySurfaceView.pressEscape(key: a.key)
      guard sent else { return }
      withAnimation(reduceMotion ? nil : .easeOut(duration: Motion.overlayDuration)) { ui.boardFlash = path }
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: Motion.screenDuration)) { if ui.boardFlash == path { ui.boardFlash = nil } }
      }
    }



    private func saveTodo(_ t: ClairTodo) {
      var t = t
      if t.path.isEmpty { t.path = ClairTodo.newPath(title: t.title) }
      do { try t.save() } catch { fileError(error) }
      reloadTodos()
    }

    private func deleteTodo(_ t: ClairTodo) {
      menus.ask(ClairDialog(title: tr("TODO を削除"), message: tr("「%@」をゴミ箱に入れます。", t.title), confirm: tr("削除"), destructive: true) { _ in
        do { try FileManager.default.trashItem(at: URL(fileURLWithPath: t.path), resultingItemURL: nil) } catch { fileError(error) }
        closeTabs(under: t.path)
        reloadTodos()
      })
    }

    /// ADR-0045: the sidebar's Mate panel. A request opens in the panes without leaving the Project; an agent started by
    /// hand lives in its own Project's pane, so going to it does.
    private var mateSidebar: some View {
      let board = store.board(ui.todos), cards = board.cards.filter(\.todo.mate), archived = board.archived.filter(\.todo.mate)
      let terminals = st.agentSessions.map(store.glanced)
      // Before the cards are read, a request's own agent would show as one started by hand.
      let agents = ui.todosPolled == 0 ? [] : Mate.byHand(terminals + store.chatRows, cards: cards + archived)
      let here = st.tree.focused, key = NotificationLog.paneKey(st.project, here)
      let editing = st.tree.leaves.first { $0.id == here }?.kind == .editor
      let current = agents.contains { $0.id == key } ? key : editing ? st.active.flatMap(AgentHistory.id(tab:)) : nil
      let goTo = { (s: AgentSession) in
        if s.project != st.project { store.run("project.switch", ["name": .string(s.project)]) }
        store.run("pane.focus", ["id": .int(s.pane)])
      }
      let side = MateScreen.Side(
        agents: agents, doing: Dictionary(terminals.compactMap { s in s.sessionID.flatMap { id in s.doing.map { (id, $0) } } }, uniquingKeysWith: { $1 }),
        current: current, keys: st.mates[here] != nil && !st.settingsOpen,
        focus: goTo,
        beside: { s in
          // Another Project's pane cannot sit beside this one: it is just focused there.
          if s.project == st.project, s.pane != st.tree.focused {
            store.run("pane.move", ["id": .int(s.pane), "target": .int(st.tree.focused), "edge": .string("right")])
          }
          goTo(s)
        },
        close: { goTo($0); store.run("pane.close") },
        terminal: { s in goTo(s); if let chat = st.chats[s.pane] { openChatInTerminal(pane: s.pane, chat) } },
        openChat: { ui.historyTabs[$0.id] = $0; store.run("history.open", ["id": .string($0.id)]) },
        ask: { openMateAsk(nil) })
      return MateScreen(
        cards: cards, archived: archived, agent: boardAgent, projects: mateProjects, colors: mateColors, roots: mateRoots,
        run: { store.run($0, $1) }, confirm: { menus.ask($0) }, reload: { reloadTodos() }, interrupt: { store.interruptAgent($0) },
        sent: store.mateSent, send: { store.sendToMate($0, $1, settled: $2) },
        openAgent: focusConciergeChild,
        openFile: { store.run("file.open", ["path": .string($0)]) },
        openPreview: { file, _ in store.run("mate.preview", ["path": .string(file)]) }, previewing: nil,
        request: { _, _, _ in nil }, addProject: { _ in nil },
        selected: Binding(get: { st.mates[here] ?? st.mates.min { $0.key < $1.key }?.value },
                          set: { if let path = $0 { store.run("mate.open", ["path": .string(path)]) } }),
        poll: ui.todosPolled,
        openPane: { store.run("mate.open", ["path": .string($0), "beside": .bool(true)]) },
        side: side, subagents: store.subagents, openSubagent: openSubagent)
        .equatable()
    }

    private var changesList: some View {
      VStack(spacing: 0) {
        SidebarPanelHead(mark: AnyView(GitBranchGlyph().stroke(style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round)).frame(width: 11, height: 11)),
          title: tr("変更"), badge: ui.changes.count) { if st.isRepo, let branch = ui.branch { SidebarChip(branch) } }
        if !st.isRepo { SidebarState(icon: "folder.badge.questionmark", title: tr("Git リポジトリではありません。")) }
        if st.isRepo { ChangesList(
          changes: ui.changes, loaded: ui.changesLoaded, selected: ui.diff, onSelect: { openDiff($0) },
          onToggle: { change, stage in
            runGit(
              [(stage ? "git.stage" : "git.unstage", ["path": .string(change.path)])],
              label: stage ? tr("ステージ") : tr("ステージ解除"))
          },
          onDiscard: discard,
          menus: menus,
          menu: { change, staged in
            ClairMenuSpec(title: (change.path as NSString).lastPathComponent, sub: change.path, entries: [
              .item(tr("変更を確認")) { openDiff(DiffTarget(path: change.path, staged: staged, untracked: change.untracked)) },
              .item(staged ? tr("ステージを取り消す") : tr("ステージに追加")) {
                runGit([(staged ? "git.unstage" : "git.stage", ["path": .string(change.path)])], label: staged ? tr("ステージ解除") : tr("ステージ"))
              },
              .separator,
              .item(change.untracked ? tr("ファイルを削除…") : tr("変更を元に戻す…"), destructive: true) { discard(change, staged) },
            ])
          },
          onBulk: { rows, stage in
            runGit(
              rows.map { (stage ? "git.stage" : "git.unstage", ["path": .string($0.path)]) },
              label: stage ? tr("一括ステージ") : tr("一括ステージ解除"))
          },
          onCommit: { message in
            runGit([("git.commit", ["message": .string(message)])], label: tr("コミット"))
          },
          busy: ui.gitOperation != nil,
          operationMessage: ui.gitOperation.map { tr("%@中…", $0) } ?? ui.gitMessage)
        }
      }
    }

    /// "〜をレビュー": opens the review screen on the target's files; the agent is picked when sending.
    private func reviewMenu(_ title: String, _ target: AgentReviewRequest.Target, disabled: Bool) -> ClairMenuEntry {
      .item(title, disabled: disabled) { openReview(target) }
    }

    private func openReview(_ target: AgentReviewRequest.Target) {
      let all = st.files.filter { $0.status != "!" }
      let files = AgentReviewRequest.files(target, in: all.map(\.path))
      let covered = Set(files)
      // The explorer's own tree (same rows, same order), cut down to the reviewed files.
      let rows = Self.explorerRows(for: all.filter { covered.contains($0.path) }, roots: currentProject?.folderPrefixes ?? [])
      let folders = rows.filter { $0.file == nil }.map(\.id)
      // A small tree opens fully; a large one opens only down to the first file.
      let expanded = folders.count <= 50 ? Set(folders) : Set(folders.filter { files.first?.hasPrefix($0 + "/") == true })
      let name: String = switch target { case .file(let p): p; case .folder(let p): p + "/"; case .project: st.project }
      ui.reviewFile = nil
      // Another review in the same Project keeps the chat already open.
      let (chat, chatKey) = ui.review.map { ($0.chat, $0.chatKey) } ?? launchReviewChat()
      ui.review = ReviewSession(title: name, files: files, rows: rows, expanded: expanded, selected: files.first, chat: chat, chatKey: chatKey)
    }

    /// The review's side chat: the default agent, interactive in the Project root, for questions before the batch send.
    /// Its pane sits in the tree, hidden while the review screen covers the panes, and closes with the review.
    // ponytail: the pane is persisted like any agent pane, so it survives a restart as an ordinary pane.
    private func launchReviewChat() -> (Int?, String?) {
      guard let root = store.activeRoot else { return (nil, nil) }
      let profile = AgentProfile.named(st.choices["defaultAgent"] ?? "")?.id ?? "claude"
      // Opening the review is the user's approval, as with the send button.
      switch store.run("agent.launch", ["profile": .string(profile)], confirmed: true) {
      case .success(.pane(let pane)): return (pane, ClairWorkbenchStore.terminalKey(root: root, pane: pane))
      case .success: return (nil, nil)
      case .failure(let error): ui.reviewError = error.message; return (nil, nil)
      }
    }

    /// A subagent's transcript as a read-only chat tab (ponytail: a restored tab has nothing to find it by, so it stays blank).
    private func openSubagent(_ sub: ClaudeSubagent) {
      Task {
        let file = URL(filePath: sub.path), title = sub.description
        guard let chat = await Task.detached(operation: { AgentHistoryReader.subagentChat(file: file, title: title) }).value else { return }
        ui.historyTabs[chat.id] = chat
        store.run("history.open", ["id": .string(chat.id)])
      }
    }

    private func resume(_ history: AgentHistory, in project: String) {
      guard let profile = AgentProfile.all.first(where: { $0.title == history.provider.rawValue }) else { return }
      // agent.launch runs in the active Project root, so open the chat's Project first.
      if project != st.project { store.run("project.switch", ["name": .string(project)]) }
      launchResume(profile.id, history.sessionID)
    }

    /// The button is the user's approval, as with review launches.
    private func launchResume(_ profile: String, _ session: String) {
      switch store.run("agent.launch", ["profile": .string(profile), "resume": .string(session)], confirmed: true) {
      case .success(.pane(let pane)):
        ui.reviewError = nil; ui.sidebarMode = Self.mateMode
        store.run("pane.focus", ["id": .int(pane)])
      case .success: ui.reviewError = nil; ui.sidebarMode = Self.mateMode
      case .failure(let error): ui.reviewError = error.message
      }
    }

    /// ADR-0035 「チャットで再開」 on a Claude history chat: the same conversation as a chat tab. The button is the user's approval.
    private func resumeChat(_ history: AgentHistory, in project: String) {
      // The Project the conversation ran in, when it is open (a worktree is its own Project).
      let target = st.projects.first { $0.path == history.project }?.name ?? project
      if target != st.project { store.run("project.switch", ["name": .string(target)]) }
      if case .failure(let error) = store.run("agent.chat", ["resume": .string(history.sessionID)], confirmed: true) { ui.reviewError = error.message }
    }

    /// 「ターミナルで開く」: the chat's process ends first (two writers on one conversation would interleave), then the
    /// same session opens in a terminal pane through the ordinary resume path.
    private func openChatInTerminal(pane: Int, _ chat: String) {
      guard let session = store.chats.sessions[chat] else { return }
      let id = session.sessionID
      store.chats.close(chat) {
        store.run("pane.focus", ["id": .int(pane)]); store.run("pane.close")
        launchResume("claude", id)
      }
    }

    /// ADR-0036: the 開く場所 chips of a chat that has not sent anything yet.
    private func chatPlace(_ pane: Int, _ chat: String) -> ChatPlace? {
      guard store.chats.sessions[chat]?.started == false, let current = st.projects.first(where: { $0.name == st.project }) else { return nil }
      let base = current.origin.flatMap { o in st.projects.first { $0.path == o } } ?? current
      return ChatPlace(
        projects: st.projects.filter { $0.origin == nil }, current: current, base: base,
        worktrees: st.projects.filter { $0.origin == base.path }, isRepo: current.origin != nil || st.isRepo,
        move: { _ = moveNewChat(pane, chat, to: $0.name) },
        sendInWorktree: { sendInNewWorktree(pane, chat, branch: $0) },
        chooseFolder: { chooseChatFolder(pane, chat) })
    }

    /// 「フォルダを選ぶ」: the folder opens as a Project (or the open one at that path), and the empty chat moves there.
    private func chooseChatFolder(_ pane: Int, _ chat: String) {
      let panel = NSOpenPanel()
      panel.canChooseFiles = false; panel.canChooseDirectories = true
      guard panel.runModal() == .OK, let url = panel.url, let path = WorkbenchProject.normalized(url.path) else { return }
      if let open = st.projects.first(where: { $0.path == path }) { _ = moveNewChat(pane, chat, to: open.name); return }
      let here = st.project
      store.run("project.open", ["path": .string(path)])
      guard let added = st.projects.first(where: { $0.path == path }) else { return }
      store.run("project.switch", ["name": .string(here)])  // the move starts from the chat's pane
      _ = moveNewChat(pane, chat, to: added.name)
    }

    /// Moves a chat that has sent nothing into another Project (a worktree is one): a new pane there, with the draft.
    private func moveNewChat(_ pane: Int, _ chat: String, to project: String) -> ClaudeChatSession? {
      guard project != st.project, let old = store.chats.sessions[chat], !old.started else { return nil }
      let (draft, images, files) = (old.draft, old.images, old.files)
      store.run("pane.focus", ["id": .int(pane)]); store.run("pane.close")  // ends the old (unstarted) session
      store.run("project.switch", ["name": .string(project)])
      store.performFromUI("agent.chat")
      guard let id = st.chats[st.tree.focused], let s = store.chats.sessions[id] else { return nil }
      s.draft = draft; s.images = images; s.files = files  // mode / model / effort follow as the last-used ones
      return s
    }

    /// The first send of a chat set to open in a new worktree: create it (staying here, so a failure loses nothing),
    /// move the chat into its Project, and send there.
    private func sendInNewWorktree(_ pane: Int, _ chat: String, branch: String) {
      let r = store.run("worktree.create", ["branch": .string(branch), "switch": .bool(false)], confirmed: true)
      guard case .success(.text(let name)) = r, st.projects.contains(where: { $0.name == name }) else {
        if case .success(.text(let message)) = r { ui.reviewError = message }
        if case .failure(let e) = r { ui.reviewError = e.message }
        return
      }
      moveNewChat(pane, chat, to: name)?.sendDraft()
    }

    /// Top right of a chat: its Project (and branch), or the folder it runs in when that is not the Project root.
    private func chatLocation(_ chat: String) -> String {
      let project = st.projects.first { $0.name == st.project }
      if let cwd = store.chats.sessions[chat]?.cwd, cwd != project?.path { return (cwd as NSString).abbreviatingWithTildeInPath }
      return project?.displayName ?? ""
    }

    /// ADR-0036: a chat pane's view. A restored pane has no process; resuming it is the user's own button press.
    private func chatPane(_ pane: Int) -> AnyView {
      if let card = st.mates[pane] { return matePane(pane, card) }
      guard let chat = st.chats[pane] else { return AnyView(C.canvas) }
      return AnyView(ClaudeChatView(
        tabID: chat, session: store.chats.sessions[chat], fontSize: editorStyle(pane: pane).size + 1,  // ⌘= / ⌘- per pane
        place: chatLocation(chat),
        placing: chatPlace(pane, chat), selection: st.editorContext,
        onStart: {
          if let root = store.activeRoot, let dir = store.resumeDir(chat, root: root) { store.chats.open(chat, cwd: dir, resume: true) }
        },
        onOpenInTerminal: { openChatInTerminal(pane: pane, chat) }
      ).id(chat))
    }

    /// The review screen shows and sends only the user's own open comments; agent findings stay in the diff.
    nonisolated static func ownOpen(_ t: ReviewThread) -> Bool { t.state == .open && t.comments.first?.author.kind != .agent }

    /// The user's open threads in the review's files, placed in the files on disk.
    private func reviewThreads(_ r: ReviewSession, _ root: String, placed: Bool) -> [WorkbenchReviewThread] {
      let files = Set(r.files)
      return store.reviews.list(root: root, where: Self.ownOpen) { p in placed ? Self.lines(root + "/" + p) : nil }
        .filter { files.contains($0.path) }
    }

    nonisolated private static func lines(_ path: String) -> [String]? {
      guard var l = (try? String(contentsOfFile: path, encoding: .utf8))?.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
      else { return nil }
      if l.last == "" { l.removeLast() }
      return l
    }

    /// Saves the open comments as JSON in the Project and asks `provider` to address them (spec §6).
    private func sendReview(_ r: ReviewSession, provider: String) {
      guard let root = store.activeRoot, AgentProfile.named(provider) != nil else { return }
      let threads = reviewThreads(r, root, placed: true)
      guard !threads.isEmpty else { return }
      let file: String
      do { file = try AgentReviewRequest.write(threads, root: root) } catch { ui.reviewError = error.localizedDescription; return }
      // Interactive with the request as its first message: the agent stays open in its terminal afterwards.
      let input: CommandInput = ["profile": .string(provider), "opening": .string(AgentReviewRequest.prompt(file: file))]
      // The labelled button is the user's approval for launching this external tool.
      switch store.run("agent.launch", input, confirmed: true) {
      case .success(let result):
        // Handed off: the comments now live in the JSON the agent reads.
        for t in threads { if let id = UUID(uuidString: t.id) { store.reviews.resolve(root: root, path: t.path, id: id) } }
        ui.reviewError = nil; ui.review = nil; ui.sidebarMode = Self.mateMode
        if case .pane(let pane) = result { store.run("pane.focus", ["id": .int(pane)]) }
      case .failure(let error): ui.reviewError = error.message
      }
    }

    @ViewBuilder private func reviewScreen(_ r: ReviewSession, root: String) -> some View {
      let open = reviewThreads(r, root, placed: false)
      VStack(spacing: 0) {
        // The screen's only close: the editor below has no header of its own.
        HStack(spacing: 8) {
          Text(tr("レビュー")).font(Typography.font(Typography.chromeStrong)).foregroundStyle(C.textPrimary)
          Text(r.selected ?? r.title).font(Typography.font(Typography.chrome)).foregroundStyle(C.textSecondary).lineLimit(1).truncationMode(.head)
          Text(tr("%@ 件のコメント", open.count)).font(Typography.font(Typography.chrome)).foregroundStyle(C.textTertiary)
          Spacer()
          Button { ui.review = nil } label: { Image(systemName: "xmark").foregroundStyle(C.chromeInk) }.buttonStyle(.hoverWash)
            .help(tr("レビューを閉じる（コメントは残ります）"))
        }.padding(.horizontal, 16).frame(height: RowHeight.control).background(C.canvas)
          .overlay(alignment: .bottom) { Rectangle().fill(L.hairline).frame(height: 1) }
        HStack(spacing: 0) {
          if r.files.count > 1 {
            reviewTree(r, counts: Dictionary(grouping: open, by: \.path).mapValues(\.count))
              .frame(width: 260).background(C.surface)
            Rectangle().fill(L.hairline).frame(width: 1)
          }
          Group {
            if let path = r.selected, let f = ui.reviewFile, f.path == path {
              if let lines = f.lines {
                let buffer: EditorTransactionManager? = { if case .ready(let m)? = store.buffers.peek(path) { m } else { nil } }()
                CodeReviewView(
                  lines: lines, highlighted: f.highlighted,
                  threads: store.reviews.threads(root: root, path, in: lines).mapValues { $0.filter(Self.ownOpen) }.filter { !$0.value.isEmpty },
                  style: editorStyle,
                  onComment: { n, text, body in
                    if let m = buffer { store.reviews.add(root: root, path: path, line: n, text: text, body: body, snapshot: m.buffer.snapshot) }
                  },
                  onResolve: { store.reviews.resolve(root: root, path: path, id: $0) })
                .id(path)
              } else {
                Text(tr("テキストとして読めないファイルです。")).font(Typography.font(Typography.chrome)).foregroundStyle(C.textTertiary)
                  .frame(maxWidth: .infinity, maxHeight: .infinity)
              }
            } else if r.selected == nil {
              Text(tr("対象のファイルがありません。")).font(Typography.font(Typography.chrome)).foregroundStyle(C.textTertiary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
              ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .overlay(alignment: .bottomTrailing) { sendButton(r, count: open.count).padding(16) }
          .task(id: r.selected) {
            guard let path = r.selected else { return }
            let (lines, highlighted) = await Task.detached(priority: .userInitiated) {
              let lines = Self.lines(root + "/" + path)
              return (lines, lines.map { CodeReviewView.highlight($0, path: path) } ?? [])
            }.value
            // Comments anchor to the editor buffer's snapshot, as in the diff.
            if lines != nil { await store.buffers.prefetch(path, root: root) }
            guard !Task.isCancelled, ui.review?.selected == path else { return }
            ui.reviewFile = ReviewFile(path: path, lines: lines, highlighted: highlighted)
          }
          if let pane = r.chat, let key = r.chatKey {
            Rectangle().fill(L.hairline).frame(width: 1)
            // ponytail: fixed width; a drag handle if people want it wider.
            ClairGhosttySurface(launch: st.launches[pane].map { ($0.command, $0.cwd) }, pane: pane, sessionKey: key)
              .id(key).frame(width: 440).background(C.surface)
          }
        }
      }.background(C.canvas)
    }

    /// The reviewed files as the explorer draws them: folders fold, files show their comment count.
    private func reviewTree(_ r: ReviewSession, counts: [String: Int]) -> some View {
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 0) {
          ForEach(Self.visibleExplorerRows(r.rows, expanded: r.expanded)) { row in
            if let f = row.file {
              let on = r.selected == f.path
              treeRow(depth: row.depth - 1, selected: on, action: { ui.reviewFile = nil; ui.review?.selected = f.path }) {
                Color.clear.frame(width: 10)
                FileIcon.forPath(f.path).image(size: 10, ink: on ? C.textSecondary : C.textTertiary).frame(width: 16)
                Text(row.label).font(Typography.font(on ? Typography.sidebarStrong : Typography.sidebar)).foregroundStyle(on ? C.textPrimary : C.textSecondary).lineLimit(1)
                Spacer(minLength: 0)
                if let n = counts[f.path] {
                  Text("\(n)").font(Typography.font(Typography.chromeStrong)).foregroundStyle(C.textSecondary)
                    .padding(.horizontal, 4).frame(minWidth: 16, minHeight: 16).background(C.surfaceActive, in: Capsule())
                }
              }
            } else {
              let open = r.expanded.contains(row.id)
              treeRow(depth: row.depth - 1, selected: false, action: {
                if open { ui.review?.expanded.remove(row.id) } else { ui.review?.expanded.insert(row.id) }
              }) {
                chevron(open: open)
                FileIcon.folder(open: open).image(size: 11, ink: C.textTertiary).frame(width: 16)
                Text(row.label).font(Typography.font(Typography.sidebar)).foregroundStyle(C.textSecondary).lineLimit(1)
                Spacer(minLength: 0)
              }
            }
          }
        }.padding(.vertical, 4).clairScroller()
      }
    }

    /// Floating, bottom-right: saves the comments as JSON and hands them to the agent picked from its menu.
    private func sendButton(_ r: ReviewSession, count: Int) -> some View {
      Button {
        menus.open(ClairMenuSpec(title: tr("送信先"), entries: st.usedAgents.filter { $0.open != nil }.map { p in .item(p.title) { sendReview(r, provider: p.id) } }),
          at: CGPoint(x: ui.sendFrame.maxX, y: ui.sendFrame.minY - 4))
      } label: {
        HStack(spacing: 6) {
          Image(systemName: "paperplane.fill").font(Typography.font(Typography.chrome))
          Text(tr("送信先")).font(Typography.font(Typography.chromeStrong))
          if count > 0 { Text("\(count)").font(Typography.font(Typography.chromeStrong)).monospacedDigit() }
          Image(systemName: "chevron.up").font(.system(size: Typography.chromeSize(9), weight: .semibold))
        }
        .foregroundStyle(C.canvas).padding(.horizontal, 12).frame(height: RowHeight.control)
        .background(count > 0 ? C.textSecondary : C.textMuted, in: Capsule())
        .overlayShadow()
        .contentShape(Capsule())
      }
      .buttonStyle(.plain).disabled(count == 0)
      .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { ui.sendFrame = $0 }
      .help(count > 0 ? tr("コメントを JSON に保存し、選んだ agent に対応を依頼する") : tr("行をクリックしてコメント"))
    }

    private func discard(_ change: GitChange, _ staged: Bool) {
      let name = (change.path as NSString).lastPathComponent
      menus.ask(ClairDialog(
        title: change.untracked ? tr("%@ を削除しますか？", name) : tr("%@ の変更を破棄しますか？", name),
        message: staged ? tr("ステージ済みと未ステージの変更をすべて HEAD の状態に戻します。取り消せません。") : tr("取り消せません。"),
        confirm: change.untracked ? tr("削除") : tr("破棄"), destructive: true
      ) { _ in
        runGit([("git.discard", ["path": .string(change.path), "staged": .bool(staged)])], label: tr("変更の破棄"), confirmed: true)
      })
    }

    private func runGit(
      _ commands: [(String, CommandInput)], label: String, confirmed: Bool = false
    ) {
      guard ui.gitOperation == nil, !commands.isEmpty else { return }
      let root = store.activeRoot
      ui.gitOperation = label; ui.gitMessage = nil; ui.gitFailed = false
      Task {
        let error = await store.performGitFromUI(commands, confirmed: confirmed)
        ui.gitOperation = nil
        guard store.activeRoot == root else { return }
        ui.gitFailed = error != nil
        ui.gitMessage = error ?? tr("%@が完了しました。", label)
        reloadChanges()
      }
    }

    private func reloadChanges() {
      ui.changesTask?.cancel()
      guard let root = store.activeRoot else {
        ui.changes = []; ui.changesLoaded = nil; ui.branch = nil; ui.branches = []; ui.sync = nil; ui.diff = nil
        return
      }
      ui.changesTask = Task {
        try? await Task.sleep(for: .milliseconds(40))
        guard !Task.isCancelled else { return }
        async let loadedChanges = Task.detached(priority: .utility) { WorkbenchGit.statusChanges(root) }.value
        async let loadedBranch = Task.detached(priority: .utility) { WorkbenchGit.currentBranch(root) }.value
        async let loadedBranches = Task.detached(priority: .utility) { WorkbenchGit.branches(root) }.value
        async let loadedSync = Task.detached(priority: .utility) { WorkbenchGit.aheadBehind(root) }.value
        let snapshot = await (loadedChanges, loadedBranch, loadedBranches, loadedSync)
        guard !Task.isCancelled, store.activeRoot == root else { return }
        ui.changes = snapshot.0 ?? []; ui.changesLoaded = snapshot.0 != nil; ui.branch = snapshot.1; ui.branches = snapshot.2; ui.sync = snapshot.3
        store.buffers.conflictedPaths = Set(ui.changes.filter(\.conflicted).map(\.path))
        // A proposal (ADR-0022) is about a file that need not have changed yet; it stays until answered.
        for target in st.diffTabs where target.proposal == nil && !ui.changes.contains(where: { $0.path == target.path }) {
          store.run("diff.close", diffInput(target))
        }
        if ui.diff != nil { loadDiff() }
      }
    }

    private var sections: some View {
      ForEach(WorkbenchState.sections, id: \.self) { s in
        row(tr(s), depth: 0, selected: st.section == s) { store.run("settings.open", ["section": .string(s)]) }
      }
    }

    /// Rows whose every ancestor folder is expanded. `files` is in tree order, so a folder's descendants follow it contiguously: one pass, no per-row scan of `expanded`.
    struct ExplorerRow: Identifiable, Sendable, Equatable {
      let id: String
      let label: String
      let depth: Int
      let file: WorkbenchFile?
      /// Gitignored: a file with status `!`, or a folder holding nothing else. Drawn dimmed.
      var ignored = false
      /// A workspace folder's top row in a multi-folder Project: the root (`.`) or an added folder.
      var section = false
    }

    nonisolated static func visibleExplorerRows(_ rows: [ExplorerRow], expanded: Set<String>) -> [ExplorerRow] {
      var hidden: String?
      return rows.filter { r in
        if r.section { hidden = nil }
        if let h = hidden { if r.id.hasPrefix(h) { return false }; hidden = nil }
        // `.` has no path prefix: an empty one hides everything up to the next section.
        if r.id == "." { if expanded.contains(".") { hidden = "" } } else if r.file == nil, !expanded.contains(r.id) { hidden = r.id + "/" }
        return true
      }
    }

    /// Change rank per file and folder: 1 added, 2 modified, 3 deleted; a folder takes the highest rank inside it.
    nonisolated static func changeRanks(_ files: [WorkbenchFile], dirty: Set<String>) -> [String: Int] {
      var out: [String: Int] = [:]
      for f in files {
        var rank = switch f.status { case nil, "!": 0; case "A", "U", "?": 1; case "D": 3; default: 2 }
        if dirty.contains(f.path) { rank = max(rank, 2) }
        guard rank > 0 else { continue }
        var path = f.path[...]
        while true {
          out[String(path)] = max(out[String(path)] ?? 0, rank)
          guard let slash = path.lastIndex(of: "/") else { break }
          path = path[..<slash]
        }
      }
      return out
    }

    nonisolated static func changeColor(_ rank: Int?) -> Color? {
      switch rank { case 1: C.success; case 2: C.attention; case 3: C.danger; default: nil }
    }

    /// Folders derived from the file paths; click toggles, files open a tab.
    private var explorer: some View {
      return LazyVStack(alignment: .leading, spacing: 0) {
        // Only the first scan blanks the tree; a rescan (every watcher event) swaps rows in place.
        if store.scanning && st.files.isEmpty {
          SidebarNote(tr("読み込み中…"))
        } else {
          // Project root: the panel head (title size, not the 10pt heading, which read too small for a name — owner,
          // 2026-12-08). A click folds the whole tree (GUI-local).
          SidebarPanelHead(icon: "folder", title: st.project, action: { ui.rootFolded.toggle() }) {
            if let added = currentProject?.folders?.count, added > 0 { SidebarChip(tr("%@ フォルダ", "\(added + 1)")) }
            SidebarChevron(open: !ui.rootFolded)
          }
          .clairContextMenu(menus) {
            ClairMenuSpec(title: st.project, entries: [reviewMenu(tr("この Project をレビュー"), .project, disabled: !st.dirty.isEmpty)])
          }
          if !ui.rootFolded {
            let ranks = ui.explorerRanks
            ForEach(ui.visibleExplorerRows) { r in
              if let f = r.file {
                let on = st.active == f.path && !st.settingsOpen
                treeRow(depth: r.depth, selected: on || ui.explorerSel.contains(r.id), rootGuide: false, action: { explorerClick(r.id) { store.run("tab.open", ["path": .string(f.path)]) } }) {
                  Color.clear.frame(width: 10)  // chevron slot: a file lines up with its sibling folders
                  FileIcon.forPath(f.path).image(size: 10, ink: on ? C.textSecondary : C.textTertiary).frame(width: 16)
                  Text(r.label).font(Typography.font(on ? Typography.sidebarStrong : Typography.sidebar)).foregroundStyle(Self.changeColor(ranks[f.path]) ?? (r.ignored ? C.textMuted : on ? C.textPrimary : C.textSecondary)).lineLimit(1)
                  Spacer(minLength: 0)
                  if let tint = Self.changeColor(ranks[f.path]) {
                    Text(st.dirty.contains(f.path) ? "M" : f.status ?? "M").font(Typography.font(Typography.chromeStrong)).foregroundStyle(tint)
                  }
                }
                .clairContextMenu(menus) { multiMenu(r.id) ?? fileMenu(f.path, tab: false) }
                .onDrag { dragItem(f.path) }
              } else {
                // The root section starts open, so `expanded` records it folded.
                let open = r.id == "." ? !st.expanded.contains(".") : st.expanded.contains(r.id)
                treeRow(depth: r.depth, selected: ui.explorerSel.contains(r.id), rootGuide: false, action: { explorerClick(r.id) { store.run("explorer.toggle", ["path": .string(r.id)]) } }) {
                  chevron(open: open)
                  FileIcon.folder(open: open).image(size: 11, ink: C.textTertiary).frame(width: 16)
                  Text(r.label).font(Typography.font(r.section ? Typography.sidebarStrong : Typography.sidebar)).foregroundStyle(Self.changeColor(ranks[r.id]) ?? (r.section ? C.textPrimary : r.ignored ? C.textMuted : C.textSecondary)).lineLimit(1)
                  Spacer(minLength: 0)
                  if let tint = Self.changeColor(ranks[r.id]) { Circle().fill(tint).frame(width: 6, height: 6) }
                }
                .padding(.top, r.section ? 6 : 0)
                .onDrag { dragItem(addedFolder(r.id) ?? r.id) }
                .clairContextMenu(menus) {
                  if let m = multiMenu(r.id) { m } else if r.id == "." {
                    ClairMenuSpec(title: r.label, sub: currentProject?.path, entries: [
                      .item(open ? tr("折りたたむ") : tr("開く")) { store.run("explorer.toggle", ["path": .string(r.id)]) },
                      reviewMenu(tr("この Project をレビュー"), .project, disabled: !st.dirty.isEmpty),
                    ])
                  } else if let folder = addedFolder(r.id) {
                    ClairMenuSpec(title: r.label, sub: folder, entries: [
                      .item(open ? tr("折りたたむ") : tr("開く")) { store.run("explorer.toggle", ["path": .string(r.id)]) },
                      .separator,
                      .item(tr("Project からフォルダを外す"), destructive: true) {
                        if case .failure(let e) = store.run("project.removeFolder", ["name": .string(st.project), "path": .string(folder)]) {
                          menus.ask(ClairDialog(title: tr("外せませんでした"), message: e.message) { _ in })
                        }
                      },
                    ])
                  } else {
                  ClairMenuSpec(title: r.label, sub: r.id, entries: [
                    .item(open ? tr("折りたたむ") : tr("開く")) { store.run("explorer.toggle", ["path": .string(r.id)]) },
                    reviewMenu(tr("このフォルダをレビュー"), .folder(r.id), disabled: st.dirty.contains(where: { $0.hasPrefix(r.id + "/") })),
                    .item(tr("ファイルブラウザで開く"), shortcut: "⌥⌘B") {
                      if let url = absolute(r.id) { store.run("finder.open", ["path": .string(url.path)]) }
                    },
                    .separator,
                  ] + pathItems(r.id) + [.separator] + fileOps(r.id, dir: true))
                  }
                }
              }
            }
          }
        }
      }.padding(.bottom, 4)  // no top: the panel head sits flush like every other panel's
      .focusable().focusEffectDisabled().focused($explorerFocused)
      .onKeyPress(keys: [.upArrow, .downArrow]) { press in
        explorerStep(press.key == .upArrow ? -1 : 1, extend: press.modifiers.contains(.shift)) ? .handled : .ignored
      }
      .onChange(of: st.active) { ui.explorerSel = [] }
      .onChange(of: st.dirty) { ui.explorerRanks = Self.changeRanks(st.files, dirty: st.dirty) }
      .alert(tr("レビューを開始できませんでした"), isPresented: Binding(get: { ui.reviewError != nil }, set: { if !$0 { ui.reviewError = nil } })) {
        Button("OK") {}
      } message: { Text(ui.reviewError ?? "") }
    }

    /// ⌘-click toggles a row, ⇧-click selects the range from the anchor; a plain click clears it and does `plain`.
    private func explorerClick(_ id: String, plain: () -> Void) {
      explorerFocused = true
      let mods = NSEvent.modifierFlags
      if !mods.contains(.command) && !mods.contains(.shift) { ui.explorerSel = []; ui.explorerAnchor = id; ui.explorerCursor = id; plain(); return }
      (ui.explorerSel, ui.explorerAnchor) = Self.explorerSelect(ui.visibleExplorerRows.map(\.id), sel: ui.explorerSel, anchor: ui.explorerAnchor, target: id, extend: mods.contains(.shift), toggle: mods.contains(.command))
      ui.explorerCursor = id
    }

    private func explorerStep(_ delta: Int, extend: Bool) -> Bool {
      let ids = ui.visibleExplorerRows.map(\.id)
      let from = ui.explorerCursor ?? st.active
      guard !ids.isEmpty else { return false }
      let i = from.flatMap { ids.firstIndex(of: $0) }.map { min(max($0 + delta, 0), ids.count - 1) } ?? 0
      (ui.explorerSel, ui.explorerAnchor) = Self.explorerSelect(ids, sel: ui.explorerSel, anchor: ui.explorerAnchor ?? from, target: ids[i], extend: extend, toggle: false)
      ui.explorerCursor = ids[i]
      return true
    }

    nonisolated static func explorerSelect(_ ids: [String], sel: Set<String>, anchor: String?, target: String, extend: Bool, toggle: Bool) -> (Set<String>, String?) {
      if extend, let a = anchor.flatMap({ ids.firstIndex(of: $0) }), let t = ids.firstIndex(of: target) {
        return (Set(ids[min(a, t)...max(a, t)]), anchor)
      }
      if toggle { return (sel.symmetricDifference([target]), target) }
      return ([target], target)
    }

    /// The menu for a right-click inside a multi-selection: acts on every selected row.
    private func multiMenu(_ id: String) -> ClairMenuSpec? {
      guard ui.explorerSel.count > 1, ui.explorerSel.contains(id) else { return nil }
      let paths = ui.visibleExplorerRows.map(\.id).filter(ui.explorerSel.contains)
      return ClairMenuSpec(title: tr("%@ 項目", "\(paths.count)"), entries: [
        agentItems(paths),
        .item(tr("パスをコピー")) { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(paths.joined(separator: "\n"), forType: .string) },
        .separator,
        .item(tr("選択を解除")) { ui.explorerSel = [] },
      ])
    }

    private func rebuildExplorer() {
      ui.explorerTask?.cancel()
      ui.explorerRanks = Self.changeRanks(st.files, dirty: st.dirty)
      let files = st.files, project = st.project, roots = currentProject?.folderPrefixes ?? []
      let rootName = currentProject.map { ($0.path as NSString).lastPathComponent }
      let capped = currentProject.map { WorkbenchFiles.cappedFolders(root: $0.path, folders: $0.folders ?? []) } ?? []
      ui.explorerTask = Task {
        let rows = await Task.detached(priority: .utility) { Self.explorerRows(for: files, roots: roots, rootName: rootName, capped: capped) }.value
        guard !Task.isCancelled, st.project == project, st.files == files else { return }
        ui.explorerRows = rows
        rebuildVisibleExplorer()
      }
    }

    private func rebuildVisibleExplorer() {
      ui.explorerVisibilityTask?.cancel()
      let rows = ui.explorerRows, expanded = st.expanded
      ui.explorerVisibilityTask = Task {
        let visible = await Task.detached(priority: .utility) { Self.visibleExplorerRows(rows, expanded: expanded) }.value
        guard !Task.isCancelled, ui.explorerRows == rows, st.expanded == expanded else { return }
        ui.visibleExplorerRows = visible
      }
    }

    /// `roots`: added folders' relative prefixes (`../docs`); each is one top-level row named after the folder.
    /// `rootName` (the explorer, with added folders): the root gets a section row `.` as their peer, its files one level in.
    /// `capped`: ignored folders the scan left out whole (`data`); each gets an empty dimmed folder row that loads on open.
    nonisolated static func explorerRows(for files: [WorkbenchFile], roots: [String] = [], rootName: String? = nil, capped: [String] = []) -> [ExplorerRow] {
      var files = files
      for c in capped {  // a `\0` child sorts the folder among its siblings and draws no row of its own
        let p = c + "/\u{0}"
        files.insert(WorkbenchFile(path: p, status: "!"), at: files.firstIndex { !WorkbenchFiles.treeOrder($0.path, p) } ?? files.count)
      }
      var out: [ExplorerRow] = []
      let sections = rootName != nil && !roots.isEmpty
      if sections, let rootName { out.append(ExplorerRow(id: ".", label: rootName, depth: 1, file: nil, section: true)) }
      var seen = Set<String>(), live = Set<String>()  // live: folders holding a file that is not ignored
      out.reserveCapacity(files.count * 2)
      for file in files where file.status != "D" {  // deleted files only tint their folders (changeRanks)
        guard !Task.isCancelled else { return [] }
        let root = roots.first { file.path.hasPrefix($0 + "/") }
        let parts = root.map { [$0] + file.path.dropFirst($0.count + 1).split(separator: "/").map(String.init) }
          ?? file.path.split(separator: "/").map(String.init)
        guard let name = parts.last else { continue }
        let indent = sections && root == nil ? 1 : 0
        if parts.count > 1 {
          for depth in 0..<(parts.count - 1) {
            let id = parts[0...depth].joined(separator: "/")
            if seen.insert(id).inserted { out.append(ExplorerRow(id: id, label: (parts[depth] as NSString).lastPathComponent, depth: depth + 1 + indent, file: nil, section: sections && root != nil && depth == 0)) }
            if file.status != "!" { live.insert(id) }
          }
        }
        if name == "\u{0}" { continue }
        out.append(ExplorerRow(id: file.path, label: name, depth: parts.count + indent, file: file, ignored: file.status == "!"))
      }
      for i in out.indices where out[i].file == nil && out[i].id != "." { out[i].ignored = !live.contains(out[i].id) }
      return out
    }

    private func row(_ title: String, depth: Int, selected: Bool, badge: Character? = nil, _ action: @escaping () -> Void) -> some View {
      treeRow(depth: depth, selected: selected, action: action) {
        Text(title).font(Typography.font(Typography.sidebar)).foregroundStyle(selected ? C.textPrimary : C.textSecondary)
        Spacer(minLength: 0)
        if let b = badge { Text(String(b)).font(Typography.font(Typography.sidebarMicro)).foregroundStyle(C.textTertiary) }
      }
    }

    private func chevron(open: Bool) -> some View {
      SidebarChevron(open: open)
    }

    /// Explorer row: an inset, rounded 28px tab with 12px indent per level.
    private func treeRow<Content: View>(depth: Int, selected: Bool, rootGuide: Bool = true, action: @escaping () -> Void, @ViewBuilder _ content: @escaping () -> Content) -> some View {
      SidebarRow(depth: depth, selected: selected, rootGuide: rootGuide, action: action, content: content)
    }

    // MARK: context menus (checklist §3.6), drawn by ClairContextMenu.swift.

    private func fileMenu(_ path: String, tab: Bool) -> ClairMenuSpec {
      var e: [ClairMenuEntry] = tab
        ? [.item(tr("タブを閉じる"), shortcut: "⌘W") { store.run("tab.close", ["path": .string(path)]) },
           .item(tr("分割して開く")) { store.run("tab.activate", ["path": .string(path)]); store.run("pane.splitRight") }]
        : [.item(tr("開く")) { store.run("tab.open", ["path": .string(path)]) }]
      let change = ui.changes.first { $0.path == path }
      e.append(.item(tr("変更を確認"), disabled: change == nil) {
        if let c = change { openDiff(DiffTarget(path: c.path, staged: c.staged && !c.unstaged, untracked: c.untracked)) }
      })
      e.append(.item(tr("比較対象として選択")) { ui.compareBase = path })
      if let base = ui.compareBase, base != path {
        e.append(.item(tr("%@ と比較", name(base))) { openDiff(DiffTarget(path: path, staged: false, untracked: false, against: base)) })
      }
      e.append(reviewMenu(tr("このファイルをレビュー"), .file(path), disabled: st.dirty.contains(path)))
      e.append(.separator)
      e.append(agentItems(path))
      e += pathItems(path)
      if !tab { e += [.separator] + fileOps(path, dir: false) }
      return ClairMenuSpec(title: (path as NSString).lastPathComponent, sub: path, entries: e)
    }

    /// VS Code-style explorer file operations. The FSEvents watcher rescans the tree afterwards.
    private func fileOps(_ path: String, dir: Bool) -> [ClairMenuEntry] {
      let parent = dir ? path : (path as NSString).deletingLastPathComponent
      // The root's own .gitignore only: an added folder (`../docs/…`) is outside it.
      let ignorable = st.isRepo && !path.hasPrefix("../") && ui.explorerRows.first { $0.id == path }?.ignored != true
      return [
        .item(tr("新しいファイル…")) { createItem(in: parent, folder: false) },
        .item(tr("新しいフォルダー…")) { createItem(in: parent, folder: true) },
        .separator,
        .item(tr(".gitignore に追加"), disabled: !ignorable) {
          guard let root = store.activeRoot else { return }
          do { try WorkbenchFiles.addToGitignore(path, dir: dir, root: root) } catch { return fileError(error) }
          store.refreshProjectFiles()
        },
        .item(tr("名前を変更…")) { renameItem(path) },
        .item(tr("削除"), destructive: true) { trashItem(path, dir: dir) },
      ]
    }

    private func absolute(_ path: String) -> URL? {
      store.activeRoot.map { URL(fileURLWithPath: ($0 as NSString).appendingPathComponent(path)) }
    }

    /// Name prompt. Rejects empty names and path separators so an item cannot escape its folder.
    private func promptName(_ title: String, initial: String, _ done: @escaping (String) -> Void) {
      menus.ask(ClairDialog(title: title, initial: initial) { raw in
        let name = raw.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, name != ".", name != "..", !name.contains("/") else { return }
        done(name)
      })
    }

    private func fileError(_ error: Error) {
      menus.ask(ClairDialog(title: tr("操作できませんでした"), message: error.localizedDescription) { _ in })
    }

    private func createItem(in folder: String, folder isFolder: Bool) {
      promptName(isFolder ? tr("新しいフォルダー") : tr("新しいファイル"), initial: "") { name in
        let rel = (folder as NSString).appendingPathComponent(name)
        guard let url = absolute(rel) else { return }
        guard !FileManager.default.fileExists(atPath: url.path) else {
          return fileError(CocoaError(.fileWriteFileExists, userInfo: [NSFilePathErrorKey: url.path]))
        }
        do {
          if isFolder { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false) }
          else { try Data().write(to: url, options: .withoutOverwriting) }
        } catch { return fileError(error) }
        store.refreshProjectFiles()
        if !isFolder { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { store.run("tab.open", ["path": .string(rel)]) } }
      }
    }

    /// First ⌘S of a ⌘N buffer: write it under the chosen name (beside where ⌘N put it) and show that file instead.
    /// Cancel keeps the buffer unsaved, with nothing on disk.
    private func nameUntitled() {
      guard let path = store.nameRequest else { return }
      store.nameRequest = nil
      promptName(tr("名前を付けて保存"), initial: (path as NSString).lastPathComponent) { name in
        let rel = ((path as NSString).deletingLastPathComponent as NSString).appendingPathComponent(name)
        guard let url = absolute(rel), case .ready(let m)? = store.buffers.peek(path) else { return }
        do { try Data(m.buffer.snapshot.string().utf8).write(to: url, options: .withoutOverwriting) } catch { return fileError(error) }
        store.run("tab.close", ["path": .string(path)], confirmed: true)  // also frees `untitled`
        store.refreshProjectFiles()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
          store.run("tab.open", ["path": .string(rel)])
          store.run("tab.activate", ["path": .string(rel)])
        }
      }
    }

    private func renameItem(_ path: String) {
      let old = (path as NSString).lastPathComponent
      promptName(tr("名前を変更"), initial: old) { name in
        let rel = ((path as NSString).deletingLastPathComponent as NSString).appendingPathComponent(name)
        guard name != old, let from = absolute(path), let to = absolute(rel) else { return }
        do { try FileManager.default.moveItem(at: from, to: to) } catch { return fileError(error) }
        closeTabs(under: path)
        store.refreshProjectFiles()
      }
    }

    private func trashItem(_ path: String, dir: Bool) {
      guard let url = absolute(path) else { return }
      menus.ask(ClairDialog(
        title: tr("“%@” を削除しますか?", (path as NSString).lastPathComponent),
        message: dir ? tr("フォルダーとその中身をゴミ箱に移動します。") : tr("ゴミ箱に移動します。"),
        confirm: tr("ゴミ箱に移動"), destructive: true
      ) { _ in
        do { try FileManager.default.trashItem(at: url, resultingItemURL: nil) } catch { return fileError(error) }
        closeTabs(under: path)
        store.refreshProjectFiles()
      })
    }

    /// Tabs under a moved/trashed path would point at nothing; close them (unsaved ones stay for the user).
    private func closeTabs(under path: String) {
      for t in st.tabs where (t == path || t.hasPrefix(path + "/")) && !st.dirty.contains(t) {
        store.run("tab.close", ["path": .string(t)])
      }
    }

    /// "Agent に送る ›": types `@path ` into a running agent terminal of this Project. No Return; the user reviews and sends.
    private func agentItems(_ path: String) -> ClairMenuEntry { agentItems([path]) }

    private func agentItems(_ paths: [String]) -> ClairMenuEntry {
      let agents = st.agentSessions.filter { $0.project == st.project && !$0.status.isExited }
      return .item(tr("Agent に送る"), disabled: agents.isEmpty, submenu: agents.map { a in
        .item("\(a.title) · pane \(a.pane)") {
          if ClairGhosttySurfaceView.send(paths.map { "@\($0) " }.joined(), toPane: a.pane) { store.run("pane.focus", ["id": .int(a.pane)]) }
        }
      })
    }

    /// What a titlebar tab drags out as: its file (a Project path, or an ad-hoc `../` one), or a browser tab's folder.
    /// Chats and proposals stand for no file.
    private func tabFileURL(_ path: String, project: String) -> URL? {
      if FileBrowser.root(tab: path) != nil { return URL(fileURLWithPath: store.browser(path).root) }
      guard !FileBrowser.isVirtualTab(path), let root = st.projects.first(where: { $0.name == project })?.path else { return nil }
      return URL(fileURLWithPath: root).appending(path: path).standardizedFileURL
    }

    /// An explorer row drags out as its file URL: onto a terminal it is typed as an escaped path (ADR-0025),
    /// onto the macOS Finder it copies. `path` is Project-relative, or absolute for an added folder.
    private func dragItem(_ path: String) -> NSItemProvider {
      let url = path.hasPrefix("/") ? URL(fileURLWithPath: path) : absolute(path)
      return url.map { NSItemProvider(object: $0 as NSURL) } ?? NSItemProvider()
    }

    // MARK: file browser (ADR-0025, Finder artboard)

    /// The sidebar mode and activity-bar glyph of the file browser: Finder's column view.
    static let browserMode = "rectangle.split.3x1"

    private var browserSidebar: some View {
      let p = currentProject
      let activeBrowser = st.active.flatMap { FileBrowser.root(tab: $0) != nil ? store.browser($0) : nil }
      return FileBrowserSidebar(
        project: p.map { (name: $0.displayName, path: $0.path, folders: $0.folders ?? []) },
        tabs: st.tabs.filter { FileBrowser.root(tab: $0) != nil }.map { FileBrowserSidebar.OpenTab(tab: $0, root: store.browser($0).root) },
        active: st.settingsOpen ? nil : st.active, activeModel: st.settingsOpen ? nil : activeBrowser,
        openBrowser: { store.run("finder.open", ["path": .string($0)]) },
        activate: { store.run("tab.activate", ["path": .string($0)]) },
        favorites: st.favorites,
        addFavorites: { paths in for p in paths { store.run("finder.addFavorite", ["path": .string(p)]) } },
        removeFavorite: { store.run("finder.removeFavorite", ["path": .string($0)]) },
        openInClair: { store.run("file.open", ["path": .string($0)]) },
        menus: menus)
    }

    private var browserHost: FileBrowserHost {
      FileBrowserHost(
        projectRoot: store.activeRoot,
        agents: st.agentSessions.filter { $0.project == st.project && !$0.status.isExited }.map { (title: $0.title, pane: $0.pane) },
        terminal: st.tree.leaves.first { leaf in
          leaf.kind == .terminal && st.launches[leaf.id] == nil
            && !st.agentSessions.contains { $0.project == st.project && $0.pane == leaf.id }
        }?.id,
        openInClair: { store.run("file.open", ["path": .string($0)]) },
        openBrowser: { store.run("finder.open", ["path": .string($0)]) },
        focusPane: { store.run("pane.focus", ["id": .int($0)]) },
        context: { store.state.browserContext = $0 },
        favorites: st.favorites,
        addFavorites: { paths in for p in paths { store.run("finder.addFavorite", ["path": .string(p)]) } },
        removeFavorite: { store.run("finder.removeFavorite", ["path": .string($0)]) })
    }

    /// Dropped `.html` files into the HTML tools (ADR-0033), from the panel or the gallery tab.
    private func addTools(_ paths: [String]) {
      for p in paths {
        if case .failure(let e) = store.run("tool.add", ["path": .string(p), "open": .bool(false)]) {
          menus.ask(ClairDialog(title: tr("追加できませんでした"), message: e.message) { _ in })
        }
      }
    }

    /// Tabs that are not files: a browser's columns, or an agent's file-operation proposal.
    private func customTab(_ path: String) -> AnyView? {
      if path == WorkbenchState.usageTab {
        return AnyView(ScrollView {
          AgentUsageView(projects: st.projects, activeProject: st.project) { history in
            guard let project = st.projects.first(where: { $0.path == history.project }) else { return }
            resume(history, in: project.name)
          }
          .padding(24).frame(maxWidth: 880, alignment: .leading).frame(maxWidth: .infinity, alignment: .leading)
        }.background(C.canvas))
      }
      if path == HTMLTools.galleryTab {
        return AnyView(HTMLToolsGallery(open: { store.run("tool.open", ["name": .string($0)]) }, add: addTools, menus: menus))
      }
      if FileBrowser.root(tab: path) != nil {
        return AnyView(FileBrowserView(model: store.browser(path), tab: path, reveal: st.browserReveal, menus: menus, host: browserHost).id(path))
      }
      guard let id = FileProposal.id(tab: path) else { return nil }
      guard let p = st.fileProposals[id] else {
        return AnyView(Text(tr("この提案は Clair の再起動で失われました")).font(Typography.font(Typography.chrome)).foregroundStyle(C.textTertiary)
          .frame(maxWidth: .infinity, maxHeight: .infinity).background(C.canvas))
      }
      return AnyView(FileProposalView(
        proposal: p,
        apply: { picked in
          // The 適用 button is the user's approval, so a trash step (destructive) runs confirmed.
          let r = store.run("finder.applyProposal", ["id": .string(id), "picked": .string(picked.map(String.init).joined(separator: ","))], confirmed: true)
          if case .failure(let e) = r { menus.ask(ClairDialog(title: tr("操作できませんでした"), message: e.message) { _ in }) }
        },
        reject: { store.run("finder.rejectProposal", ["id": .string(id)]) },
        reveal: { store.run("finder.open", ["path": .string(p.folder)]) }
      ).id("\(id)#\(p.state.rawValue)"))
    }

    private func pathItems(_ path: String) -> [ClairMenuEntry] {
      let full = store.activeRoot.map { ($0 as NSString).appendingPathComponent(path) }
      return [
        .item(tr("パスをコピー")) { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(path, forType: .string) },
        .item(tr("Finder で表示"), disabled: full == nil) {
          full.map { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: $0)]) }
        },
        // Images, HTML, PDF etc. go to the default browser rather than each type's default app.
        .item(tr("ブラウザで開く"), disabled: full == nil) {
          guard let full, let browser = NSWorkspace.shared.urlForApplication(toOpen: URL(string: "https:")!) else { return }
          NSWorkspace.shared.open([URL(fileURLWithPath: full)], withApplicationAt: browser, configuration: NSWorkspace.OpenConfiguration())
        },
      ]
    }
    // MARK: V13 Debug (Workbench Debug screen, with VS Code style run configuration)

    private var debugPanel: some View {
      let session = store.debugSession
      let live = debugControlsVisible
      let breakpointCount = session?.breakpoints.values.reduce(0) { $0 + $1.count } ?? 0
      return VStack(alignment: .leading, spacing: 0) {
        SidebarPanelHead(icon: "play.circle", title: tr("実行とデバッグ"))
        HStack(spacing: 6) {
          Button { startDebugFromUI() } label: {
            Image(systemName: "play.fill")
              .font(Typography.font(Typography.chrome))
              .foregroundStyle(C.debugBlueText)
              .frame(width: SidebarStyle.rowHeight, height: SidebarStyle.rowHeight)
              .background(C.debugBlue.opacity(0.16), in: RoundedRectangle(cornerRadius: Radius.control))
          }
          .buttonStyle(.hoverWash).help(tr("デバッグを開始"))
          .disabled(live || (ui.debugMode == "attach" ? (Int(ui.debugPID) ?? 0) <= 0 : !(st.active?.hasSuffix(".go") ?? false)))
          Menu {
            Button(tr("Go: 現在のファイル")) { ui.debugMode = "debug" }
            Button(tr("Go: 現在の package をテスト")) { ui.debugMode = "test" }
            Button(tr("プロセスに attach")) { ui.debugMode = "attach" }
          } label: {
            HStack(spacing: 6) {
              Text(ui.debugMode == "test" ? tr("Go: package テスト") : ui.debugMode == "attach" ? tr("プロセスに attach") : tr("Go: 現在のファイル"))
                .lineLimit(1)
              Spacer(minLength: 0)
              Image(systemName: "chevron.up.chevron.down").font(.system(size: Typography.chromeSize(9), weight: .semibold)).foregroundStyle(C.textMuted)
            }
            .font(SidebarStyle.title)
            .foregroundStyle(C.textSecondary)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: SidebarStyle.rowHeight, alignment: .leading)
            .fieldWell(radius: Radius.control)
            .contentShape(Rectangle())
          }
          // The label draws its own chevron; the borderless style would add a second one.
          .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
          .accessibilityLabel(tr("デバッグ構成"))
        }.padding(.horizontal, SidebarStyle.inset)
        if ui.debugMode == "attach" {
          TextField(tr("プロセス ID (PID)"), text: bind.debugPID)
            .textFieldStyle(.plain)
            .font(Typography.font(Typography.sidebar, family: .mono))
            .foregroundStyle(C.textPrimary)
            .padding(.horizontal, 8).frame(height: SidebarStyle.rowHeight)
            .sidebarField().padding(.top, 6)
        }
        if let phase = session?.phase, phase != .idle { debugStatus } else { debugIdle }
        // Canvas Debug board order: variables, call stack, breakpoints. The first two exist only while stopped.
        if session?.phase == .stopped, let session {
          SidebarHeading(tr("変数"), count: session.variables.count)
          if session.variables.isEmpty { SidebarNote(tr("変数はありません")) }
          ForEach(session.variables) { variable in
            SidebarRow(depth: variable.depth, height: nil, action: { _ = store.run("debug.expandVariable", ["id": .string(variable.id)]) }) {
              if variable.reference > 0 { SidebarChevron(open: false) } else { Color.clear.frame(width: 10) }
              VStack(alignment: .leading, spacing: 2) {
                Text(variable.name).font(Typography.font(Typography.chrome, family: .mono)).foregroundStyle(C.codeFunc).lineLimit(1)
                Text(variable.value).font(Typography.font(Typography.micro, family: .mono)).foregroundStyle(C.textMuted).lineLimit(2)
              }
              Spacer(minLength: 0)
            }.disabled(variable.reference == 0)
          }
          SidebarHeading(tr("コールスタック"))
          if session.threads.count > 1 {
            ForEach(session.threads) { thread in
              let on = session.selectedThread == thread.id
              SidebarRow(selected: on, action: { _ = store.run("debug.selectThread", ["id": .int(thread.id)]) }) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(Typography.font(Typography.chrome)).foregroundStyle(on ? C.debugBlueText : C.textMuted).frame(width: 16)
                Text(thread.name).foregroundStyle(on ? C.textPrimary : C.textSecondary).lineLimit(1)
                Spacer(minLength: 0)
              }
            }
          }
          if session.frames.isEmpty { SidebarNote(tr("フレームはありません")) }
          ForEach(session.frames) { frame in
            SidebarRow(selected: session.selectedFrame == frame.id, height: nil, action: { _ = store.run("debug.selectFrame", ["id": .int(frame.id)]); openDebugFrame(frame) }) {
              VStack(alignment: .leading, spacing: 2) {
                Text(frame.name).foregroundStyle(session.selectedFrame == frame.id ? C.textPrimary : C.textSecondary).lineLimit(1)
                Text(frame.path.map { "\(URL(fileURLWithPath: $0).lastPathComponent):\(frame.line)" } ?? tr("場所不明"))
                  .font(Typography.font(Typography.micro, family: .mono)).foregroundStyle(C.textMuted)
              }
              Spacer(minLength: 0)
            }
            // The current frame keeps its debug-blue marker on top of the shared selection fill.
            .overlay(alignment: .leading) {
              if session.selectedFrame == frame.id { C.debugBlue.frame(width: 2).padding(.vertical, 4).padding(.leading, SidebarStyle.inset) }
            }
          }
        }
        SidebarHeading(tr("ブレークポイント"), count: breakpointCount)
        if let session, breakpointCount > 0 {
          ForEach(session.breakpoints.keys.sorted(), id: \.self) { path in
            ForEach((session.breakpoints[path] ?? []).sorted(), id: \.self) { line in
              let status = session.breakpointStatus[path]?[line]
              // The red dot removes the breakpoint; the rest of the row jumps to its line.
              SidebarRow(action: {
                let target = status?.line ?? line
                _ = store.run("file.open", ["path": .string(path), "line": .int(target)])
                if let rel = store.state.active { store.buffers.reveal(rel, line: target, column: -1) }  // select the line
              }) {
                Button { _ = store.run("debug.breakpoint", ["path": .string(path), "line": .int(line)]) } label: {
                  Circle().fill(status?.verified == false ? C.textMuted : C.danger).frame(width: 8, height: 8)
                    .frame(width: 16, height: SidebarStyle.rowHeight).contentShape(Rectangle())
                }.buttonStyle(.plain).help(tr("ブレークポイントを削除")).accessibilityLabel(tr("ブレークポイントを削除"))
                Text("\(URL(fileURLWithPath: path).lastPathComponent):\(status?.line ?? line)")
                  .font(Typography.font(Typography.chrome, family: .mono))
                  .foregroundStyle(status?.verified == false ? C.attention : C.textSecondary).lineLimit(1)
                Spacer(minLength: 0)
              }.help(status?.message ?? (status == nil ? tr("未検証") : tr("検証済み")))
            }
          }
        } else {
          SidebarState(icon: "smallcircle.filled.circle", tint: C.danger, title: tr("ブレークポイントはありません"),
            detail: tr("エディタの行番号の左をクリックすると追加されます"))
        }
        if let session, !session.console.isEmpty {
          SidebarHeading(tr("デバッグコンソール"))
          VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(session.console.suffix(200).enumerated()), id: \.offset) { _, line in
              Text(line).font(Typography.font(Typography.micro, family: .mono)).foregroundStyle(C.textTertiary)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
          }
          .textSelection(.enabled)
          .padding(8).fieldWell(radius: Radius.card)
          .padding(.horizontal, SidebarStyle.inset).padding(.bottom, 8)
        }
      }.frame(maxWidth: .infinity, alignment: .leading)
    }

    /// No session yet: one state card (tile, title, one line of help) instead of a column of empty sections.
    private var debugIdle: some View {
      SidebarState(icon: "ladybug", title: tr("デバッグは実行されていません"), detail: debugSetupMessage).padding(.top, 6)
    }

    /// A live, ended or failed session: one status line with its phase colour (debug meaning colours, checklist §5).
    private var debugStatus: some View {
      let phase = store.debugSession?.phase
      let tint: Color = switch phase {
      case .running: C.success
      case .stopped, .failed: C.danger
      default: C.textMuted
      }
      return HStack(alignment: .firstTextBaseline, spacing: 8) {
        Circle().fill(tint).frame(width: 7, height: 7).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
        Text(debugSetupMessage).font(SidebarStyle.detail).foregroundStyle(phase == .stopped ? C.textPrimary : C.textSecondary)
          .fixedSize(horizontal: false, vertical: true)
        Spacer(minLength: 0)
      }
      .padding(.horizontal, SidebarStyle.lead).padding(.top, 10).padding(.bottom, 2)
    }

    private var debugSetupMessage: String {
      guard let session = store.debugSession, session.phase != .idle else { return tr("Go ファイルを開いて ▶ で開始します。Delve (dlv) が必要です。") }
      switch session.phase {
      case .idle: return ""
      case .starting: return tr("Delve に接続中…")
      case .configuring: return tr("ブレークポイントを設定中…")
      case .running: return tr("実行中 · %@", session.project.name)
      case .stopped: return tr("停止: %@", session.stoppedReason ?? tr("一時停止"))
      case .ended: return tr("デバッグセッションは終了しました")
      case .failed(let error): return error
      }
    }

    private func startDebugFromUI() {
      if ui.debugMode == "attach" {
        guard let pid = Int(ui.debugPID), pid > 0 else { return }
        _ = store.run("debug.attach", ["pid": .int(pid)], confirmed: true)
      } else {
        guard let rel = st.active, rel.hasSuffix(".go"), let root = store.activeRoot else { return }
        let program = ui.debugMode == "test" ? URL(fileURLWithPath: root + "/" + rel).deletingLastPathComponent().path : root + "/" + rel
        _ = store.run("debug.launch", ["program": .string(program), "mode": .string(ui.debugMode)], confirmed: true)
      }
    }

    private func openDebugFrame(_ frame: ClairDebugSession.Frame) {
      guard let path = frame.path, let root = store.activeRoot, path.hasPrefix(root + "/") else { return }
      _ = store.run("file.open", ["path": .string(path), "line": .int(frame.line)])
    }

    private var debugControlsVisible: Bool {
      guard let phase = store.debugSession?.phase else { return false }
      switch phase {
      case .starting, .configuring, .running, .stopped: return true
      case .idle, .ended, .failed: return false
      }
    }

    private var debugToolbar: some View {
        HStack(spacing: 2) {
          Image(systemName: "line.3.horizontal")
            .font(Typography.font(Typography.chrome)).foregroundStyle(C.textMuted)
            .frame(width: 14, height: 20)
          Rectangle().fill(L.strong).frame(width: 1, height: 18).padding(.horizontal, 4)
          debugAction("play.fill", tr("続行"), "debug.continue", enabled: store.debugSession?.phase == .stopped)
          debugAction("pause.fill", tr("一時停止"), "debug.pause", enabled: store.debugSession?.phase == .running)
          debugAction("arrow.turn.down.right", tr("ステップオーバー"), "debug.stepOver", enabled: store.debugSession?.phase == .stopped)
          debugAction("arrow.down.right", tr("ステップイン"), "debug.stepInto", enabled: store.debugSession?.phase == .stopped)
          debugAction("arrow.up.right", tr("ステップアウト"), "debug.stepOut", enabled: store.debugSession?.phase == .stopped)
          Rectangle().fill(L.strong).frame(width: 1, height: 18).padding(.horizontal, 4)
          debugAction("arrow.clockwise", tr("再起動"), "debug.restart", enabled: store.debugSession != nil)
          debugAction("stop.fill", tr("終了"), "debug.stop", enabled: store.debugSession != nil)
        }
        .padding(.horizontal, 4).frame(height: RowHeight.control)
        .background(C.chromeRaised, in: RoundedRectangle(cornerRadius: Radius.card))
        .overlay(RoundedRectangle(cornerRadius: Radius.card).stroke(L.strong))
        .overlayShadow()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(tr("デバッグ操作"))
    }

    private func debugAction(_ symbol: String, _ title: String, _ command: String, enabled: Bool) -> some View {
      Button { _ = store.run(command, confirmed: command == "debug.restart") } label: {
        Image(systemName: symbol).font(Typography.font(Typography.chrome)).foregroundStyle(command == "debug.stop" ? C.danger : command == "debug.continue" ? C.debugBlueText : C.textSecondary)
          .frame(width: RowHeight.default, height: RowHeight.default)
          .background(command == "debug.continue" && enabled ? C.debugBlue.opacity(0.16) : Color.clear,
            in: RoundedRectangle(cornerRadius: Radius.control))
      }.buttonStyle(.hoverWash).help(title).disabled(!enabled)
    }

    // MARK: main

    private func name(_ path: String) -> String { String(path.split(separator: "/").last ?? "") }

    fileprivate struct LoadedDiff {
      let target: DiffTarget
      let root: String
      let model: DiffView.Model
      let fileLines: [String]?
    }

    struct ReviewSession: Equatable {
      /// What is reviewed: the file, `folder/`, or the Project name.
      let title: String
      let files: [String]
      /// Explorer-style tree of `files`; `expanded` is its own fold state, apart from the explorer's.
      let rows: [ExplorerRow]
      var expanded: Set<String>
      var selected: String?
      /// The side chat's terminal pane (`launchReviewChat`).
      var chat: Int?
      /// Its terminal key, fixed at open: it still names the pane after a Project switch.
      var chatKey: String?
    }

    struct ReviewFile: Equatable {
      let path: String
      /// nil: not readable as UTF-8 text.
      let lines: [String]?
      let highlighted: [AttributedString]
    }

    private func loadDiff(clear: Bool = true) {
      ui.diffTask?.cancel(); if clear { ui.loadedDiff = nil }
      guard let target = ui.diff, let root = store.activeRoot else { return }
      ui.diffTask = Task {
        async let rendered = Task.detached(priority: .userInitiated) {
          DiffView.model(
            target.proposal.map { WorkbenchGit.proposalDiff(root, target.path, proposal: $0) }
              ?? WorkbenchGit.diff(root, target.path, staged: target.staged, untracked: target.untracked, against: target.against, fullContext: true))
        }.value
        async let lines = Task.detached(priority: .utility) {
          (try? String(contentsOfFile: root + "/" + target.path, encoding: .utf8))?
            .split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        }.value
        async let prefetched: Void = store.buffers.prefetch(target.path, root: root)
        let snapshot = await (rendered, lines, prefetched)
        guard !Task.isCancelled, ui.diff == target, store.activeRoot == root else { return }
        // Syntax colours are a second pass (a 5,000-line diff takes about a second): a first open shows the
        // plain diff at once, a refresh keeps the old coloured one until the new colours are ready.
        if clear { ui.loadedDiff = LoadedDiff(target: target, root: root, model: snapshot.0, fileLines: snapshot.1) }
        let rows = snapshot.0.rows
        let colours = await Task.detached(priority: .userInitiated) { DiffView.highlight(rows, path: target.path) }.value
        guard !Task.isCancelled, ui.diff == target, store.activeRoot == root else { return }
        var model = snapshot.0
        model.highlighted = colours
        ui.loadedDiff = LoadedDiff(target: target, root: root, model: model, fileLines: snapshot.1)
      }
    }

    /// The active diff tab, drawn by the editor pane that hosts it (`WorkbenchState.diffPane`).
    @ViewBuilder private var diffContent: some View {
        if let d = ui.diff, let root = store.activeRoot, let loaded = ui.loadedDiff,
          loaded.target == d, loaded.root == root
        {
          let fileLines = loaded.fileLines
          let buffer: EditorTransactionManager? = { if case .ready(let m)? = store.buffers.peek(d.path) { m } else { nil } }()
          if let proposal = d.proposal {
            ProposalBar(
              path: d.path, onAccept: { store.resolveProposal(proposal, accept: true) },
              onReject: { store.resolveProposal(proposal, accept: false) })
            DiffView(
              target: d, model: loaded.model, threads: [:], suggestions: [], onComment: { _, _, _ in }, onSuggest: { _, _ in },
              onResolve: { _ in }, onApply: { _ in nil }, onReject: { _ in }, onSend: nil, onClose: { closeDiff() }, editor: nil,
              onSave: nil, isDirty: false, label: tr("Claude の提案"), commentable: false, keys: st.tree.focused == st.diffPane)
            .id(d)
          } else {
          DiffView(
            target: d, model: loaded.model,
            threads: store.reviews.threads(root: root, d.path, in: fileLines),
            suggestions: store.reviews.suggestions(root: root, d.path, current: buffer?.buffer.snapshot.revision),
            onComment: { n, text, body in
              if let m = buffer { store.reviews.add(root: root, path: d.path, line: n, text: text, body: body, snapshot: m.buffer.snapshot) }
            },
            onSuggest: { n, replacement in
              if let m = buffer { store.reviews.suggest(root: root, path: d.path, line: n, replacement: replacement, snapshot: m.buffer.snapshot) }
            },
            onResolve: { store.reviews.resolve(root: root, path: d.path, id: $0) },
            onApply: { id in
              guard let m = buffer else { return tr("ファイルを開けません。") }
              let e = store.reviews.apply(root: root, path: d.path, id: id, in: m)
              if e == nil { store.buffers.refresh(d.path); store.edited(d.path) }
              return e
            },
            onReject: { store.reviews.reject(root: root, path: d.path, id: $0) },
            onSend: store.reviews.prompt(root: root, path: d.path, in: fileLines).map { text in
              {
                NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string)
                // Paste is left to the user: a review comment must not run as an agent command unseen.
                if let a = st.agentSessions.first(where: { $0.project == st.project && !$0.status.isExited }) { store.run("pane.focus", ["id": .int(a.pane)]) }
              }
            },
            onClose: { closeDiff() },
            editor: d.staged ? nil : EditorPane(
              buffers: store.buffers, root: root, path: d.path, focused: !st.settingsOpen && st.tree.focused == st.diffPane,
              softWrap: st.toggles["softWrap"] == true, style: editorStyle(pane: st.diffPane),
              onEdit: { store.edited($0) },
              onCaret: { store.editorSelectionChanged($0, $1, in: $2) }),
            onSave: d.staged ? nil : {
              Task { if await store.saveFile(d.path) { loadDiff(clear: false) } }
            },
            isDirty: st.dirty.contains(d.path), keys: st.tree.focused == st.diffPane,
            onStageBlock: d.untracked || d.against != nil ? nil : { patch, reverse in
              if case .success(.text(let message)) = store.run("git.stagePatch", ["patch": .string(patch), "reverse": .bool(reverse)]) {
                store.languageNotice = message
              }
              reloadChanges()
            })
          .id(d)
          }
        } else {
          ProgressView { Text(tr("差分を読み込み中…")) }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var main: some View {
      VStack(spacing: 0) {
        if let r = ui.review, let root = store.activeRoot {
          reviewScreen(r, root: root)
        } else if st.panesClosed {
          HomeView(shortcuts: homeShortcuts())
        } else {
        let node = st.tree.maximized.flatMap(st.tree.frame(of:)) ?? st.tree.root
        // Too narrow for every pane side by side: the panes keep a usable width and the area scrolls sideways (owner,
        // 2026-12-04). Squeezed below that, a pane drew as an empty card. Always a ScrollView, so the panes' identity
        // (terminal surfaces) does not change when the window crosses the threshold.
        // The scroller is hidden: a sideways swipe scrolls it, and PaneMinimap (top-right edge) shows where you are.
        GeometryReader { g in
          let cols = CGFloat(PaneTree.columns(node))
          let need = cols * Self.minPaneWidth + (cols - 1) * DesignTokens.Glass.inset
          // Scrolling: the ratios give way so no pane drops under 280pt (⌘D's halving left 12.5% panes, owner 2026-12-11).
          let shown = need > g.size.width
            ? PaneTree.scrolling(node, width: need, pane: Self.minPaneWidth, gap: DesignTokens.Glass.inset) : node
          ScrollView(.horizontal) {
            PaneView(
            node: shown,
            // No pane is focused under settings, so a rebuilt editor/terminal cannot take the keyboard back; closing refocuses it.
            focused: st.settingsOpen ? -1 : st.tree.focused, launches: st.launches, project: store.activeRoot ?? st.project, onFocus: { store.run("pane.focus", ["id": .int($0)]) },
            onFacts: { store.facts(pane: $0, bells: $1, exit: $2, notification: $3) },
            onTitle: { [project = st.project] in store.title(project: project, pane: $0, $1) },
            title: { st.mates[$0] != nil ? mateTitle(st.mates[$0]) : st.chats[$0] != nil ? chatTitle(chatSession(st.project, $0)) : terminalTabTitle(st.project, $0) },
            provider: { id in st.agentSessions.first { $0.project == st.project && $0.pane == id && !$0.status.isExited }?.title },
            mate: { id in
              // ponytail: the title comes from the last Mate screen / ⌘⇧I read of the cards; until then the terminal's title shows.
              (st.mates[id] ?? st.launches[id]?.card).map { path in
                let card = ui.todos.first { $0.path == path }
                let p = card?.project ?? st.project
                return PaneMate(project: p == ClairTodo.noProject ? "" : p, color: mateColors[p], title: card?.title)
              }
            },
            onRatio: { store.run("pane.setRatio", ["id": .int($0), "ratio": .double($1)]) },
            editor: activeEditor(),
            diff: ui.diff == nil ? nil : st.diffPane.map { ($0, AnyView(VStack(spacing: 0) { diffContent })) },
            chat: chatPane,
            run: { _ = store.run($0, $1) }, dragging: bind.draggingPane, draggingTab: bind.draggingTab)
            // A drag dropped outside every pane (or on the tab bar) never reaches a zone: clear it once the mouse is up.
            // ponytail: polls the button while a drag is live; an NSDraggingSource end hook would be exact.
            .task(id: ui.draggingTab ?? ui.draggingPane.map(String.init)) {
              guard ui.draggingTab != nil || ui.draggingPane != nil else { return }
              while NSEvent.pressedMouseButtons & 1 != 0 { try? await Task.sleep(for: .milliseconds(100)) }
              try? await Task.sleep(for: .milliseconds(300))  // let the drop on a zone land first
              if !Task.isCancelled { ui.draggingTab = nil; ui.draggingPane = nil }
            }
            .frame(width: max(g.size.width, need), height: g.size.height)
            .background(PaneAreaScrollProbe(scroll: paneScroll))
          }
          .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
          .scrollIndicators(.never)
          .overlay(alignment: .topTrailing) { PaneMinimap(scroll: paneScroll, node: shown, focused: st.tree.focused) }
        }
        }
      }
      .overlay(alignment: .top) {
        if debugControlsVisible { debugToolbar.padding(.top, 12) }
      }
      // However the review goes away (close, send, Project switch), its chat goes with it.
      .onChange(of: ui.review?.chatKey) { old, new in
        if let old, old != new { store.closeTerminal(old) }
      }
    }

    /// The board screen (2026-11-24 owner request): the board, plus an editor column for the files opened from it.
    /// Over the sidebar's room and the panes, inset like the panes' card.
    private var mateScreen: some View {
      // Talking to agents happens in the IDE's own terminals; a card's "頼む" / "PR を作る" is typed into the focused one.
      // A persistent ZStack so the screen recedes and emerges (Motion `depth`) instead of popping.
      ZStack {
      if ui.sidebarMode == "concierge" {
        GeometryReader { g in
        HStack(spacing: 0) {
          // ADR-0044: the Mate screen in the board's place — the list of requests and the open one's thread.
          let board = store.board(ui.todos)
          MateScreen(
            cards: board.cards.filter(\.todo.mate), archived: board.archived.filter(\.todo.mate), agent: boardAgent,
            projects: mateProjects, colors: mateColors, roots: mateRoots,
            run: { store.run($0, $1) }, confirm: { menus.ask($0) }, reload: { reloadTodos() }, interrupt: { store.interruptAgent($0) },
            sent: store.mateSent, send: { store.sendToMate($0, $1, settled: $2) },
            openAgent: focusConciergeChild,
            openFile: { path in store.run("file.open", ["path": .string(path)]) },
            openPreview: { store.openConciergePreview($0, card: $1) }, previewing: store.conciergeFile.flatMap { $0.card != nil ? $0.path : nil },
            request: { makeMateRequest($0, $1, Mate.title($1), $2) },
            addProject: addMateProject,
            selected: bind.boardSelected, poll: ui.todosPolled,
            openPane: { store.run("mate.open", ["path": .string($0)]); leaveConciergeOverlay() })
            .equatable()
          if let t = store.conciergeShownTree {
            conciergeGap
            // A narrow window narrows the files column (to 320pt) before the Mate screen drops under 480pt.
            conciergeEditorColumn(t, room: g.size.width - DesignTokens.Glass.inset - 480).modifier(Arrive(x: 20))
          }
        }
        }
        .frame(maxHeight: .infinity)
        // Opaque: the panes stay mounted underneath, and the translucent divider let their terminal text show through.
        // Each column is its own card (like the workbench panes) with the wallpaper between them.
        .background { GlassWallpaper(window: ui.windowSize) }
        .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.98)))
      }
      }
      .animation(reduceMotion ? nil : .easeOut(duration: Motion.screenDuration), value: ui.sidebarMode == "concierge")
      .padding(DesignTokens.Glass.inset)
    }

    static let scratchKey = "concierge-scratch"

    /// The narrowest a pane gets before the pane area scrolls sideways instead (ponytail: not on the canvas yet).
    private static let minPaneWidth: CGFloat = 280

    /// Between the concierge screen's columns: a wallpaper gap between glass cards.
    private var conciergeGap: some View { Color.clear.frame(width: DesignTokens.Glass.inset) }

    /// Right of the board: the concierge screen's column, split and stacked like the IDE's panes (owner, 2026-12-21) —
    /// a file in the real editor, a preview or a shell in each — under the IDE panes' own headers.
    private func conciergeEditorColumn(_ t: PaneTree, room: CGFloat) -> some View {
      let width = max(min(conciergeEditorWidth, room), 320)
      // The focused pane's edge lights only once there is more than one to tell apart.
      return conciergeNode(t.root, focused: t.focused, marks: PaneTree.frames(t.root).count > 1)
        .frame(width: width)
        .overlay(alignment: .leading) {
          // The whole gap left of the column grabs; dragged under 200pt it hides the column, a double-click resets it.
          SplitHandle(horizontal: true, ratio: -width, total: 1, limits: -max(min(room, 1400), 320)...0,
                      onRatio: { if -$0 < 200 { store.conciergeHidden = true } else { conciergeEditorWidth = max(-$0, 320) } },
                      onDoubleClick: { conciergeEditorWidth = 560 })
            .frame(width: DesignTokens.Glass.inset + 4).offset(x: -DesignTokens.Glass.inset)
        }
        // A header dropped outside every pane never reaches a zone: clear the drag once the mouse is up (as the IDE's).
        .task(id: ui.conciergeDragging) {
          guard ui.conciergeDragging != nil else { return }
          while NSEvent.pressedMouseButtons & 1 != 0 { try? await Task.sleep(for: .milliseconds(100)) }
          try? await Task.sleep(for: .milliseconds(300))
          if !Task.isCancelled { ui.conciergeDragging = nil }
        }
    }

    /// The pane just before a divider names it (`PaneTree.setRatio`).
    private static func lastLeaf(_ n: PaneTree.Node) -> Int {
      switch n {
      case .leaf(let id, _): id
      case .split(_, _, _, let b): lastLeaf(b)
      case .stack(_, let panes): lastLeaf(panes.last!)
      }
    }

    private func conciergeNode(_ n: PaneTree.Node, focused: Int, marks: Bool) -> AnyView {
      switch n {
      case .leaf(let id, _): return AnyView(conciergePane(id, stack: nil, focused: focused, marks: marks))
      case .stack(let selected, let panes):
        let ids = panes.compactMap { p -> Int? in if case .leaf(let i, _) = p { i } else { nil } }
        return AnyView(conciergePane(selected, stack: ids, focused: focused, marks: marks))
      case .split(let axis, let ratio, let a, let b):
        // The IDE's split: the wallpaper between the cards, the handle drawn over both panes' views.
        return AnyView(GeometryReader { g in
          let h = axis == .horizontal, gap = DesignTokens.Glass.inset
          let total = h ? g.size.width : g.size.height
          let parts = Group {
            conciergeNode(a, focused: focused, marks: marks).frame(width: h ? total * ratio : nil, height: h ? nil : total * ratio)
            Color.clear.frame(width: h ? gap : nil, height: h ? nil : gap)
            conciergeNode(b, focused: focused, marks: marks)
          }
          ZStack(alignment: .topLeading) {
            if h { HStack(spacing: 0) { parts } } else { VStack(spacing: 0) { parts } }
            SplitHandle(horizontal: h, ratio: ratio, total: total,
                        onRatio: { store.conciergeTree?.setRatio(splitContaining: Self.lastLeaf(a), $0) },
                        onDoubleClick: { store.conciergeTree?.equalize() })
              .frame(width: h ? 7 : g.size.width, height: h ? g.size.height : 7)
              .position(x: h ? total * ratio + 0.5 : g.size.width / 2, y: h ? g.size.height / 2 : total * ratio + 0.5)
          }
        })
      }
    }

    /// One pane card of the column; a stack's header is its tab row (only `id`, the selected one, is drawn).
    @ViewBuilder private func conciergePane(_ id: Int, stack: [Int]?, focused: Int, marks: Bool) -> some View {
      let items = store.conciergeItems
      if let f = items[id] {
        let tab = { (i: Int, s: ClairWorkbenchStore.ConciergeFile) in
          PaneStackHeader.Tab(id: i, label: s.shell ? tr("ターミナル") : name(s.path), symbol: s.shell ? "terminal" : nil, path: s.shell ? nil : s.path)
        }
        // One pane alone keeps the look it had before the column split (a quiet header, a lit tab row).
        let lit = marks ? id == focused : stack != nil
        VStack(spacing: 0) {
          if let stack {
            PaneStackHeader(
              tabs: stack.compactMap { i in items[i].map { tab(i, $0) } }, selected: id, focused: lit,
              onSelect: { store.focusConcierge($0) },
              onSwap: { store.swapConcierge($0, $1) }, onReorder: { store.moveConcierge($0, to: $1, nil) },
              onDragStart: { ui.conciergeDragging = $0 }, onDragEnd: { ui.conciergeDragging = nil },
              onClose: { if let f = items[$0] { store.closeConciergeFile(f) } })
          } else {
            let t = tab(id, f)
            PaneHeaderView(
              id: id, label: t.label, symbol: t.symbol, path: t.path, focused: lit, terminalKey: f.shell ? f.path : nil,
              onSwap: { store.swapConcierge($0, $1) },
              onDragStart: { ui.conciergeDragging = id }, onDragEnd: { ui.conciergeDragging = nil },
              onClose: { store.closeConciergeFile(f) })
          }
          ZStack {
            C.surface
            if f.shell {
              // Unmounted when hidden; the shell lives on in the daemon under its key, so it reattaches with its scrollback.
              // A plain shell in ~: the command stays empty, since `ClairGhosttySurface` wraps it in `clair attach` itself.
              ClairGhosttySurface(launch: ("", NSHomeDirectory()), sessionKey: f.path, focused: id == focused,
                                  onFocus: { if id != focused { store.focusConcierge(id) } }).id(f.path)
            } else if f.preview {
              MateArtifactView(path: f.path, openInEditor: { store.showMatePreview(f.path, card: f.card ?? "", editing: true) }).id(f.path)
            } else if f.editing {
              // A Mate's file switched to the editor; the eye switches it back in the same pane.
              conciergeEditor(f, id: id).overlay(alignment: .topTrailing) {
                Button { store.showMatePreview(f.path, card: f.card ?? "", editing: false) } label: { Image(systemName: "eye").frame(width: 26, height: 26) }
                  .buttonStyle(HoverWashStyle(radius: 13)).foregroundStyle(C.textSecondary).padding(8)
                  .help(tr("プレビューを表示")).accessibilityLabel(tr("プレビューを表示"))
              }
            } else {
              conciergeEditor(f, id: id)
            }
            // While a header is dragged, the other panes offer their edges (beside) and centre (stacked), as the IDE's.
            let mate = stack.flatMap { s in s.contains { $0 == ui.conciergeDragging } ? s.first { $0 != ui.conciergeDragging } : nil }
            if let from = ui.conciergeDragging, from != id || mate != nil {
              PaneDropZones(
                onMove: { edge in store.moveConcierge(from, to: mate ?? id, edge); ui.conciergeDragging = nil },
                onCancel: { ui.conciergeDragging = nil },
                onStack: mate != nil ? nil : { store.moveConcierge(from, to: id, nil); ui.conciergeDragging = nil })
            }
          }
        }
        .paneCard(focused: marks && id == focused)
        .simultaneousGesture(TapGesture().onEnded { if id != focused { store.focusConcierge(id) } })
      }
    }

    /// A file pane of the column: the real editor. The active file is the Project's own editor; another shown beside it
    /// reads the same buffers, and a click makes it the active one before it takes keys.
    private func conciergeEditor(_ f: ClairWorkbenchStore.ConciergeFile, id: Int) -> EditorPane {
      var e = activeEditor()
      // Markdown switches between rendered and code in this column; a CSV / HTML preview pane sits hidden under it.
      // A Mate's file in the editor is code: the eye shows it as it reads.
      e.alwaysShowsPreview = !f.editing
      if !store.isActive(f) {
        // A Mate's file is an absolute path: its folder stands in for the Project root.
        let (root, path) = f.editing ? ((f.path as NSString).deletingLastPathComponent, (f.path as NSString).lastPathComponent) : (f.root, f.path)
        e.root = root; e.path = path; e.debugLine = nil; e.debugBreakpoints = []
        e.onFocus = { store.focusConcierge(id) }
      }
      return e
    }

    /// A history chat tab in the editor; a restored tab finds its chat before showing it.
    @ViewBuilder private func historyTab(_ id: String) -> some View {
      if let chat = ui.historyTabs[id] {
        AgentChatView(history: chat, fontSize: editorStyle.size + 1,
          onResume: st.projects.first(where: { $0.path == chat.project }).map { p in { resume(chat, in: p.name) } },
          onResumeChat: chat.provider == .claude ? st.projects.first(where: { $0.path == chat.project }).map { p in { resumeChat(chat, in: p.name) } } : nil)
          .id(chat.id)
      } else {
        ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).background(C.canvas)
          .task(id: id) { if let found = await AgentHistoryStore.shared.find(id) { ui.historyTabs[id] = found } }
      }
    }

    /// The active Project's editor pane; its own property keeps the `PaneView` call within the type checker's budget.
    private func activeEditor() -> EditorPane {
      EditorPane(buffers: store.buffers, root: store.activeRoot, path: st.active,
        softWrap: st.toggles["softWrap"] == true, style: editorStyle,
        previewFontSize: Double(st.choices["previewFontSize"] ?? "") ?? 13,
        debugLine: store.debugSession?.frames.first(where: { $0.id == store.debugSession?.selectedFrame }).flatMap {
          $0.path == store.activeRoot.map { $0 + "/" + (st.active ?? "") } ? $0.line : nil
        },
        // Requested breakpoints show before a session starts; the adapter's line wins once it answers.
        debugBreakpoints: activeBreakpoints,
        onToggleDebugBreakpoint: { line in
          guard let root = store.activeRoot, let path = st.active else { return }
          _ = store.run("debug.breakpoint", ["path": .string(root + "/" + path), "line": .int(line)])
        },
        onDefinition: { store.run("editor.definition") },
        onPreview: { store.run("editor.markdownPreview") }, markdownSource: st.markdownSource,
        onEdit: { store.edited($0) }, onCaret: { store.editorSelectionChanged($0, $1, in: $2) }, previews: st.previews, previewReloads: st.previewReloads, editorFiles: st.editorFiles,
        paneFontSizes: paneFontSizes,
        home: homeShortcuts(), history: { AnyView(historyTab($0)) }, custom: { customTab($0) })
    }

    /// Requested breakpoints of the active file; the adapter's line wins once it answers.
    private var activeBreakpoints: Set<Int> {
      guard let s = store.debugSession else { return [] }
      let key = (store.activeRoot ?? "") + "/" + (st.active ?? "")
      return Set((s.breakpoints[key] ?? []).map { s.breakpointStatus[key]?[$0]?.line ?? $0 })
    }

    /// Home screen rows (new Project, or every pane closed): commands with a bound key, in this order.
    private func homeShortcuts() -> [HomeView.Row] {
      var keys = WorkbenchState(); keys.shortcuts = st.shortcuts  // only the shortcuts: `st.all` depends on every field
      return ["terminal.show", "palette.files", "palette.commands", "sidebar.toggle", "pane.splitRight"].compactMap { id in
        CommandRegistry.workbench.commands.first { $0.id == id }.flatMap { d in
          keys.shortcut(for: d).map { (tr(d.title), $0, { [store] in store.performFromUI(id) }) }
        }
      }
    }

    /// The open section's rows, in the inspector.
    @ViewBuilder private var settingsSection: some View {
          switch st.section {
          case "一般":
            SettingsCard(title: tr("ワークスペース")) {
              switchRow(tr("前回のレイアウトを復元"), "restoreLayout", note: tr("Projectごとのファイル、ターミナル、分割位置を再開します。"))
              choiceRow(tr("新しい Project のレイアウト"), "projectLayout", note: tr("おすすめはファイルツリーとエディタの右に、その Project のターミナルを開きます。空はホーム画面だけで始めます。"))
              switchRow(tr("閉じる前に確認"), "confirmClose", note: tr("実行中のターミナルや未保存のエディタを閉じる前に確認します。"))
              switchRow(tr("ペインを均等に再配置"), "autoEqualize", note: tr("分割（⌘D / ⌘⇧D）や閉じたあと、ペインを等分の大きさに並べ直します。"))
              switchRow(tr("フォーカスしたペインを拡大"), "focusExpand", note: tr("フォーカスを移したペインを大きくし、同じ向きに並ぶ他のペインを細くします。境界線をダブルクリックすると等分に戻ります。"))
              choiceRow(tr("拡大したペインの割合"), "focusExpandRatio")
              SettingsRow(title: tr("除外するファイル"), note: tr("この名前のファイルとフォルダはファイルツリー・検索・クイックオープンに出しません。カンマ区切りで * も使えます。.gitignore の対象は暗く表示します。")) {
                CommitTextField(title: tr("除外するファイル"), value: st.choices["filesExclude"] ?? WorkbenchFiles.defaultExclude) {
                  store.run("settings.choose", ["key": .string("filesExclude"), "value": .string($0)])
                }
                .padding(.horizontal, 8).frame(width: 160, height: RowHeight.default)
                .background(RoundedRectangle(cornerRadius: Radius.control).fill(C.surfaceActive))
              }
            }
            SettingsCard(title: tr("インターフェース")) {
              choiceRow(tr("エージェントタブの画面"), "agentTabPreview", note: tr("タブ列で、エージェントのタブにその画面の最後の数行を出します。"))
              choiceRow(tr("言語"), "language")
              switchRow(tr("ステータスバーの利用枠を隠す"), "hideQuota")
            }
          case "通知":
            SettingsCard(title: tr("macOS 通知")) {
              switchRow(tr("通知を有効にする"), "notifyEnabled", note: tr("Clair の terminal で動く agent の通知要求と終了を macOS に送ります。"))
              switchRow(tr("入力待ち・通知要求で通知"), "notifyOnBell")
              switchRow(tr("終了で通知"), "notifyOnExit", note: tr("正常終了・異常終了のどちらも対象です。"))
              switchRow(tr("Clair が前面のときも通知"), "notifyWhenActive", note: tr("オフのときは他のアプリを使っている間だけ通知します。"))
              switchRow(tr("サウンドを鳴らす"), "notifySound")
            }
            SettingsCard(title: tr("テスト")) {
              SettingsRow(title: tr("テスト通知を送る"), note: ui.notificationTestResult ?? tr("macOS の通知許可と表示を確認します。")) {
                Button(tr("送信")) {
                  store.sendTestNotification { ui.notificationTestResult = $0 ? tr("送信しました。表示されない場合は システム設定 → 通知 → Clair を確認してください。") : tr("送信できませんでした。システム設定 → 通知 → Clair で許可してください（アプリ bundle 以外では動きません）。") }
                }
              }
            }
          case "AIプロバイダー":
            SettingsCard(title: "Agent") {
              defaultAgentRow
              choiceRow(tr("承認ポリシー"), "approvalPolicy", note: tr("ターミナル・Agent会話での変更提案を、どこまで自動で通すか。"))
            }
            SettingsCard(title: tr("使うAgent")) {
              ForEach(AgentProfile.all, id: \.id) { profile in
                switchRow(profile.title, WorkbenchState.agentKey(profile.id),
                  note: ProviderQuota.sources.contains(profile.id) ? tr("ステータスバーの利用枠にも表示します。") : nil)
              }
            }
            integrationCard
          case "エディタ":
            SettingsCard(title: tr("表示")) {
              fontRow("editor")
              fontSizeRow("editorFontSize")
              switchRow(tr("行番号を表示"), "lineNumbers")
              switchRow(tr("ミニマップを表示"), "minimap", note: tr("エディタの右端にファイル全体の縮図を出します。クリックやドラッグでスクロールします。"))
            }
            SettingsCard(title: tr("Markdown プレビュー")) {
              choiceRow(tr("文字サイズ"), "previewFontSize", note: tr("本文の大きさ。見出しやコードも同じ比率で変わります。"))
            }
            SettingsCard(title: tr("編集")) {
              switchRow(tr("保存時に整形"), "formatOnSave", note: tr("⌘S のタイミングでフォーマッタを実行します。"))
              choiceRow(tr("タブ幅"), "tabWidth")
              switchRow(tr("空白文字を表示"), "showWhitespace", note: tr("全角スペースに下線を引きます。"))
              switchRow(tr("行の折り返し"), "softWrap", note: tr("長い行をエディタの幅に合わせて折り返します。⌥Z でも切り替えられます。"))
              // Full-width block: the rows sit under the title instead of squeezing into the trailing control slot.
              VStack(alignment: .leading, spacing: 8) {
                SettingsRow(title: tr("拡張子の言語"), note: tr("組み込みの判定より優先されます。開き直したファイルから反映されます。")) { EmptyView() }
                ForEach(bind.associationRows) { $row in
                  HStack(spacing: 8) {
                    TextField("tpl", text: $row.ext).textFieldStyle(.plain)
                      .padding(.horizontal, 8).frame(width: 64, height: RowHeight.default)
                      .background(RoundedRectangle(cornerRadius: Radius.control).fill(C.surfaceActive))
                      .accessibilityLabel(tr("拡張子"))
                    Picker(tr("言語"), selection: $row.lang) {
                      ForEach(EditorLanguageID.allCases, id: \.rawValue) { Text($0.rawValue).tag($0.rawValue) }
                    }
                    .labelsHidden().frame(width: 150)
                    Button { ui.associationRows.removeAll { $0.id == row.id } } label: { Image(systemName: "minus.circle") }
                      .buttonStyle(.plain).foregroundStyle(C.textTertiary).accessibilityLabel(tr("削除"))
                  }
                }
                Button { ui.associationRows.append(AssociationDraft(ext: "", lang: EditorLanguageID.terraform.rawValue)) } label: { Image(systemName: "plus") }
                  .accessibilityLabel(tr("追加"))
              }
              .padding(.bottom, 12)
                .onAppear {
                  ui.associationRows = st.fileAssociations.sorted { $0.key < $1.key }.map { AssociationDraft(ext: $0.key, lang: $0.value) }
                }
                .onChange(of: ui.associationRows) { _, rows in
                  let text = rows.map { "\($0.ext)=\($0.lang)" }.joined(separator: ",")
                  store.run("settings.fileAssociations", ["value": .string(text)])
                }
            }
            SettingsCard(title: tr("言語サーバー")) {
              VStack(alignment: .leading, spacing: 8) {
                SettingsRow(title: tr("言語ごとのサーバー"), note: tr("組み込みの既定より優先されます。実行ファイルと引数を指定します。")) { EmptyView() }
                ForEach(st.languageServers.sorted { $0.key < $1.key }, id: \.key) { lang, command in
                  HStack(spacing: 8) {
                    Text(lang).frame(width: 72, alignment: .leading)
                    Text(command).font(.system(.body, design: .monospaced)).foregroundStyle(C.textMuted)
                      .lineLimit(1).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading)
                    Button { store.run("settings.languageServer", ["language": .string(lang), "value": .string("")]) } label: { Image(systemName: "minus.circle") }
                      .buttonStyle(.plain).foregroundStyle(C.textTertiary).accessibilityLabel(tr("削除"))
                  }
                }
                HStack(spacing: 8) {
                  Picker(tr("言語"), selection: bind.serverLanguage) {
                    ForEach(EditorLanguageID.allCases.filter { $0.defaultLanguageServer != nil }, id: \.rawValue) { Text($0.rawValue).tag($0.rawValue) }
                  }
                  .labelsHidden().frame(width: 96)
                  TextField("gopls -remote=auto", text: bind.serverCommand).textFieldStyle(.plain)
                    .padding(.horizontal, 8).frame(height: RowHeight.default)
                    .background(RoundedRectangle(cornerRadius: Radius.control).fill(C.surfaceActive))
                    .accessibilityLabel(tr("コマンド"))
                    .onSubmit(addServer)
                  Button(tr("追加"), action: addServer).disabled(ui.serverCommand.trimmingCharacters(in: .whitespaces).isEmpty)
                }
              }
              .padding(.bottom, 12)
            }
          case "ターミナル":
            SettingsCard(title: tr("表示")) {
              fontRow("terminal")
              fontSizeRow("terminalFontSize")
              choiceRow(tr("カーソルの形"), "terminalCursorStyle")
              switchRow(tr("カーソルを点滅"), "terminalCursorBlink", note: tr("シェルやアプリが形・点滅を指定したときはそちらが優先されます。"))
            }
            SettingsCard(title: tr("シェルと承認")) {
              choiceRow(tr("デフォルトシェル"), "defaultShell")
              switchRow(tr("コマンド実行前に確認"), "terminalApprovals", note: tr("agentが実行するコマンドの承認プロンプト。"))
              scrollbackRow
            }
            SettingsCard(title: tr("電源")) {
              switchRow(tr("バッテリー駆動中もエージェント実行中はスリープさせない"), "preventSleepOnBattery")
            }
          case "アップデート":
            updateSection
          case "スケジュール":
            scheduleSection
          case "モバイル":
            SettingsCard(title: tr("モバイル")) {
              SettingsRow(title: tr("セッションの確認"), note: tr("同じネットワーク上の端末からセッションを確認します。")) { EmptyView() }
            }
          default:
            EmptyView()
          }
    }

    /// V16: lets agents in Clair terminals drive Clair (`clair agent launch` …) and know how (the clair-agents skill).
    @ViewBuilder private var integrationCard: some View {
      SettingsCard(title: tr("連携")) {
        SettingsRow(
          title: tr("clair コマンドをインストール"),
          note: ui.integrationNotes["command"] ?? (ClairDaemonLauncher.isCommandInstalled
            ? tr("インストール済み(%@)。", ClairDaemonLauncher.commandLink.path)
            : tr("%@ にリンクし、ターミナルやAgentからClairを操作できるようにします。", ClairDaemonLauncher.commandLink.path))
        ) {
          Button(ClairDaemonLauncher.isCommandInstalled ? tr("再インストール") : tr("インストール")) {
            Task.detached {
              let note: String
              do { try ClairDaemonLauncher.installCommand(); note = tr("インストールしました(%@)。", ClairDaemonLauncher.commandLink.path) } catch {
                note = error.localizedDescription
              }
              await MainActor.run { ui.integrationNotes["command"] = note }
            }
          }
        }
        // ADR-0043: Claude Code gets the MCP server, the skills and the hooks as one plugin, rewritten at every launch.
        SettingsRow(
          title: tr("Claude Code に Clair の plugin を入れる"),
          note: ui.integrationNotes["plugin"] ?? (ClairClaudePlugin.isInstalled()
            ? tr("インストール済み(clair@clair)。MCP・skill・hooks は Clair の更新と一緒に届きます。")
            : tr("Clair の MCP・skill・hooks(作業中・入力待ち・完了を Agents 一覧に示し、起動時に Clair のハーネスを渡す)を Claude Code の plugin として入れます。以前に入れた hooks・skill・MCP の登録は外します。"))
        ) {
          let installed = ClairClaudePlugin.isInstalled()
          Button(installed ? tr("アンインストール") : tr("インストール")) {
            ui.integrationNotes["plugin"] = tr("実行しています…")
            Task.detached {
              let note: String
              do {
                if installed { try ClairClaudePlugin.uninstall(claude: ClairLoginCommand.claude) } else { try ClairClaudePlugin.install(claude: ClairLoginCommand.claude) }
                note = installed ? tr("アンインストールしました。") : tr("インストールしました。Claude Code を再起動すると有効になります。")
              } catch { note = tr("インストールできません: %@", error.localizedDescription) }
              await MainActor.run { ui.integrationNotes["plugin"] = note }
            }
          }
        }
        SettingsRow(
          title: tr("Agent skill をインストール(Codex など)"),
          note: ui.integrationNotes["skill"] ?? (ClairSkills.isInstalled()
            ? tr("インストール済み(~/.agents/skills)。")
            : tr("Clair の skill を ~/.agents/skills に置きます。Claude Code は plugin から読みます。"))
        ) {
          Button(ClairSkills.isInstalled() ? tr("再インストール") : tr("インストール")) {
            do { try ClairSkills.install(); ui.integrationNotes["skill"] = tr("インストールしました。") } catch {
              ui.integrationNotes["skill"] = tr("インストールできません: %@", error.localizedDescription)
            }
          }
        }
        SettingsRow(
          title: tr("Claude Code の Ctrl+G で Clair を使う"),
          note: ui.integrationNotes["editor"] ?? (ClairClaudeEditor.isInstalled()
            ? tr("設定済み(~/.claude/settings.json の env.VISUAL)。タブを閉じると Claude に戻ります。")
            : tr("~/.claude/settings.json の env.VISUAL に「%@」を設定します。", ClairClaudeEditor.command))
        ) {
          let installed = ClairClaudeEditor.isInstalled()
          Button(installed ? tr("アンインストール") : tr("インストール")) {
            do {
              if installed { try ClairClaudeEditor.uninstall() } else { try ClairClaudeEditor.install() }
              ui.integrationNotes["editor"] = installed ? tr("アンインストールしました。") : tr("インストールしました。Claude Code を再起動すると有効になります。")
            } catch { ui.integrationNotes["editor"] = tr("インストールできません: %@", error.localizedDescription) }
          }
        }
      }
      // ADR-0027: per-command opt-out of the MCP/CLI approval card, for agents in Clair terminals only.
      SettingsCard(title: tr("エージェントの操作を承認なしで許可")) {
        SettingsRow(
          title: tr("Claude Code の確認なしで Clair のツールを使う"),
          note: ui.integrationNotes["permissions"] ?? (ClairClaudeEditor.allowsClairTools()
            ? tr("設定済み(~/.claude/settings.json の permissions.allow)。書き込み以上の操作は下のスイッチがオフなら Clair が確認します。")
            : tr("~/.claude/settings.json の permissions.allow に「%@」を追加します。書き込み以上の操作は下のスイッチがオフなら Clair が確認します。", ClairClaudeEditor.clairTools))
        ) {
          let on = ClairClaudeEditor.allowsClairTools()
          Button(on ? tr("アンインストール") : tr("インストール")) {
            do {
              try ClairClaudeEditor.setAllowsClairTools(!on)
              ui.integrationNotes["permissions"] = on ? tr("アンインストールしました。") : tr("インストールしました。Claude Code を再起動すると有効になります。")
            } catch { ui.integrationNotes["permissions"] = tr("インストールできません: %@", error.localizedDescription) }
          }
        }
        ForEach(WorkbenchState.autoApproveCommands.sorted { $0.key < $1.key }, id: \.key) { id, title in
          switchRow(tr(title), WorkbenchState.autoApproveKey(id), note: id)
        }
      }
    }

    /// #72: `~/.clair/schedules.json` as a list with delete; adding stays `clair schedule add` (no form yet).
    @ViewBuilder private var scheduleSection: some View {
      SettingsCard(title: tr("スケジュール")) {
        if ui.schedules.isEmpty {
          SettingsRow(title: tr("スケジュールはありません"), note: tr("ターミナルで clair schedule add time=09:00 days=weekdays project=… profile=claude prompt=… で追加します。")) { EmptyView() }
        }
        ForEach(ui.schedules, id: \.id) { s in
          let days = s.days.isEmpty ? tr("毎日") : s.days == [2, 3, 4, 5, 6] ? tr("平日") : s.days.map { AgentUsageView.weekdays[$0 - 1] }.joined(separator: ",")
          let target = s.profile.map { tr("新しいペイン(%@)", $0) } ?? tr("ペイン %@ に送る", s.key ?? "")
          let approval = s.isApproved ? "" : " · " + tr("初回の実行前に承認を求めます")
          SettingsRow(title: String(format: "%@ %02d:%02d · %@", days, s.hour, s.minute, s.project), note: "\(target)\(approval)\n\(s.prompt)") {
            Button(tr("削除")) { _ = store.run("schedule.remove", ["id": .string(s.id)]); ui.schedules = ClairSchedule.load() }
          }
        }
      }
      .onAppear { ui.schedules = ClairSchedule.load() }
    }

    @ViewBuilder private var updateSection: some View {
      let c = store.updateConfig
      SettingsCard(title: tr("バージョン")) {
        SettingsRow(title: tr("現在のバージョン"), note: "\(c.channel.displayName) \(c.currentVersion)") {
          if c.channel == .dev {
            Text(tr("Dev ビルドは更新フィードを持ちません。")).font(Typography.font(Typography.sidebar)).foregroundStyle(C.textMuted)
          } else {
            switch store.update {
            case .idle: Text(tr("最新の状態です。")).font(Typography.font(Typography.sidebar)).foregroundStyle(C.textTertiary)
            case .checking: Text(tr("確認中…")).font(Typography.font(Typography.sidebar)).foregroundStyle(C.textTertiary)
            case .installing: Text(tr("更新を適用しています。完了後に再起動します。")).font(Typography.font(Typography.sidebar)).foregroundStyle(C.textTertiary)
            case .failed(let m): Text(m).font(Typography.font(Typography.sidebar)).foregroundStyle(C.textTertiary)
            case .available(let u):
              HStack(spacing: 8) {
                Text(tr("%@ が利用できます", u.version)).font(Typography.font(Typography.sidebar)).foregroundStyle(C.textSecondary)
                Button(tr("適用して再起動")) { Task { await store.installUpdate() } }
              }
            }
          }
        }
        if c.channel != .dev {
          SettingsRow(title: tr("更新を確認")) { Button(tr("確認")) { Task { await store.checkForUpdate(manual: true) } } }
        }
        SettingsRow(title: tr("チェンジログ"), note: tr("GitHub の CHANGELOG.md をブラウザで開きます。")) {
          Button(tr("ブラウザで開く")) { NSWorkspace.shared.open(ClairUpdateConfiguration.changelogURL) }
        }
      }
    }

    /// What a setting changes on screen, outlined while its row is pointed at; nil = nothing visible.
    private static func inspect(_ key: String) -> SettingsInspect? {
      if key.hasPrefix("terminal") { return .terminal }
      if ["editor", "editorFontSize", "lineNumbers", "minimap", "softWrap", "showWhitespace", "tabWidth"].contains(key) { return .editor }
      return ["autoEqualize", "focusExpand", "focusExpandRatio"].contains(key) ? .panes : nil
    }

    private func switchRow(_ title: String, _ key: String, note: String? = nil) -> some View {
      SettingsRow(title: title, note: note, inspect: Self.inspect(key)) {
        SettingsSwitch(on: st.toggles[key] ?? false) { store.run("settings.set", ["key": .string(key), "value": .bool($0)]) }
      }
    }

    /// Installed fixed-pitch families, read once; the stored family stays listed even if it was uninstalled.
    private static let monospacedFamilies = NSFontManager.shared.availableFontFamilies.filter {
      NSFontManager.shared.font(withFamily: $0, traits: [], weight: 5, size: 12)?.isFixedPitch == true
    }

    private func addServer() {
      let command = ui.serverCommand.trimmingCharacters(in: .whitespaces)
      guard LanguageServerCommand.parse(command) != nil else { return }
      store.run("settings.languageServer", ["language": .string(ui.serverLanguage), "value": .string(command)])
      ui.serverCommand = ""
    }

    private func fontRow(_ key: String) -> some View {
      let current = st.fonts[key] ?? ""
      // The editor takes any installed family; the terminal grid needs fixed pitch.
      let pool = key == "editor" ? NSFontManager.shared.availableFontFamilies : Self.monospacedFamilies
      let families = pool + (current.isEmpty || pool.contains(current) ? [] : [current])
      return SettingsRow(title: tr("フォント"), note: key == "editor"
        ? tr("インストール済みのフォントから選びます。等幅以外では桁が揃いません。") : tr("インストール済みの等幅フォントから選びます。"), inspect: Self.inspect(key)) {
        Picker(tr("フォント"), selection: Binding(get: { current }, set: { store.run("settings.font", ["key": .string(key), "value": .string($0)]) })) {
          Text(tr("システム等幅")).tag("")
          ForEach(families, id: \.self) { Text($0).tag($0) }
        }
        .labelsHidden().frame(width: 140)
      }
    }

    private var editorStyle: EditorStyle {
      EditorStyle(family: st.fonts["editor"] ?? "", size: CGFloat(Double(st.choices["editorFontSize"] ?? "") ?? 12),
        lineNumbers: st.toggles["lineNumbers"] != false, showWhitespace: st.toggles["showWhitespace"] == true,
        minimap: st.toggles["minimap"] != false)
    }

    /// `pane`'s editor style: its own ⌘= / ⌘- size over the settings' one.
    private func editorStyle(pane: Int?) -> EditorStyle {
      var s = editorStyle
      if let pane { s.size = CGFloat(WorkbenchState.fontSize(Double(s.size), zoom: st.fontZoom[pane])) }
      return s
    }
    private var paneFontSizes: [Int: CGFloat] {
      let base = Double(editorStyle.size)
      return st.fontZoom.mapValues { CGFloat(WorkbenchState.fontSize(base, zoom: $0)) }
    }

    private var terminalStyle: ClairGhosttySurfaceView.Style {
      .init(family: st.fonts["terminal"] ?? "", size: Double(st.choices["terminalFontSize"] ?? "") ?? 13,
        cursor: ["バー": "bar", "下線": "underline"][st.choices["terminalCursorStyle"] ?? ""] ?? "block",
        blink: st.toggles["terminalCursorBlink"] != false, scrollback: Int(st.choices["scrollbackLines"] ?? "") ?? 10000)
    }

    /// Any whole number of lines; Return or leaving the field applies it, an invalid entry reverts.
    private var scrollbackRow: some View {
      let r = WorkbenchState.scrollbackRange
      return SettingsRow(title: tr("スクロールバック"), note: tr("遡れる行数です。多いほどメモリを使います。新しく開いたターミナルから反映されます。")) {
        HStack(spacing: 6) {
          TextField(tr("スクロールバック"), value: Binding(get: { Int(st.choices["scrollbackLines"] ?? "") ?? 10000 }, set: { v in
            store.run("settings.choose", ["key": .string("scrollbackLines"), "value": .string(String(min(max(v, r.lowerBound), r.upperBound)))])
          }), format: .number.grouping(.never)).textFieldStyle(.plain).multilineTextAlignment(.trailing)
            .padding(.horizontal, 8).frame(width: 96, height: RowHeight.default)
            .background(RoundedRectangle(cornerRadius: Radius.control).fill(C.surfaceActive))
            .labelsHidden()
          Text(tr("行")).font(Typography.font(Typography.sidebar)).foregroundStyle(C.textTertiary)
        }
      }
    }

    /// Any size in points, fractions included; Return or leaving the field applies it, an invalid entry reverts.
    private func fontSizeRow(_ key: String) -> some View {
      let r = WorkbenchState.fontSizeRange
      return SettingsRow(title: tr("文字サイズ"), note: tr("⌘= / ⌘- はフォーカス中のペインだけを変えます。⌘0 でこの大きさに戻ります。"), inspect: Self.inspect(key)) {
        HStack(spacing: 6) {
          TextField(tr("文字サイズ"), value: Binding(get: { Double(st.choices[key] ?? "") ?? 12 }, set: { v in
            let v = min(max(v, r.lowerBound), r.upperBound)
            store.run("settings.choose", ["key": .string(key), "value": .string(v == v.rounded() ? String(Int(v)) : String(v))])
          }), format: .number.grouping(.never)).textFieldStyle(.plain).multilineTextAlignment(.trailing)
            .padding(.horizontal, 8).frame(width: 72, height: RowHeight.default)
            .background(RoundedRectangle(cornerRadius: Radius.control).fill(C.surfaceActive))
            .labelsHidden()
          Text(verbatim: "pt").font(Typography.font(Typography.sidebar)).foregroundStyle(C.textTertiary)
        }
      }
    }

    private func choiceRow(_ title: String, _ key: String, note: String? = nil) -> some View {
      let options = WorkbenchState.choiceOptions[key] ?? []
      let choose = { (v: String) in _ = store.run("settings.choose", ["key": .string(key), "value": .string(v)]) }
      return SettingsRow(title: title, note: note, inspect: Self.inspect(key)) {
        // The inspector is 400 wide: more than three options do not fit a segmented row, so they become a menu.
        if options.count > 3 {
          Menu { ForEach(options, id: \.self) { o in Button(tr(o)) { choose(o) } } } label: {
            Text(tr(st.choices[key] ?? "")).font(Typography.font(Typography.sidebar)).foregroundStyle(C.textSecondary)
          }.fixedSize()
        } else {
          SettingsSegmented(options: options, value: st.choices[key] ?? "", onChange: choose).fixedSize()
        }
      }
    }

    // agent registry: a Menu, not SettingsSegmented, because the registry can list more agents
    // than a segmented control reads well; same picker idiom as the "〜をレビュー" submenu.
    private var defaultAgentRow: some View {
      SettingsRow(title: tr("既定のAgent"), note: tr("エージェントを追加するときの初期選択。titlebarのタブは個別に選べます。")) {
        Menu {
          ForEach(st.usedAgents, id: \.id) { profile in
            Button(profile.title) { store.run("settings.choose", ["key": .string("defaultAgent"), "value": .string(profile.id)]) }
          }
        } label: {
          Text(AgentProfile.named(st.choices["defaultAgent"] ?? "")?.title ?? "Agent")
            .font(Typography.font(Typography.sidebar)).foregroundStyle(C.textSecondary)
        }
      }
    }

    /// U06/U05: facts only — branch, dirty count, agent state. The changed-file count lives in the Git panel, not here (owner, 2026-09-24).
    /// Mock `AppStatusBar`: branch, ahead/behind, caret, then the session count on the right. 26px, sans, `textTertiary`.
    /// Mock `QuotaMeter` (H11): the tightest window across providers; the tooltip lists every provider, unread ones included.
    private func quotaTint(_ usedPercent: Double) -> Color {
      if usedPercent <= 50 { return C.success }
      if usedPercent <= 90 { return C.attention }
      return C.danger
    }

    /// Vendor logos are fetched from each vendor's own site favicon at runtime rather than
    /// redistributed in this repository; offline or on failure the provider's initial stands in.
    @ViewBuilder private func quotaProviderIcon(_ provider: String, size: CGFloat = 15) -> some View {
      ProviderBrandIcon(provider: provider, size: size)
    }

    /// Agents whose usage the status bar reads: the used ones Clair has a source for, none while the meter is hidden.
    private var quotaAgents: Set<String> {
      st.toggles["hideQuota"] == true ? [] : ProviderQuota.sources.intersection(st.usedAgents.map(\.id))
    }

    private var quotaMeter: some View {
      let now = Date()
      let top = ProviderQuota.tightest(ui.quota)
      let stale = ui.quota.contains { $0.isStale(now: now) }
      return HStack(spacing: 6) {
        if let top {
          let tint = stale ? C.textMuted : quotaTint(top.window.usedPercent)
          quotaProviderIcon(top.provider, size: 17)
          Text("\(top.provider) \(top.window.label)").foregroundStyle(C.textTertiary)
          Capsule().fill(L.strong).frame(width: 48, height: 5)
            .overlay(alignment: .leading) { Capsule().fill(tint).frame(width: 48 * min(max(1 - top.window.usedPercent / 100, 0), 1)) }
          Text(tr("残り%@%", top.window.remainingPercent)).fontWeight(.semibold).foregroundStyle(tint)
        } else {
          Text(ui.quota.isEmpty ? tr("利用枠を取得中…") : tr("利用枠 —")).foregroundStyle(C.textMuted)
        }
      }
      .font(Typography.font(Typography.sidebar)).monospacedDigit()  // one step above the bar's 11pt: the number the owner reads most (2026-10-13)
      .footerItem(pressable: true)
      .footerPopover("quota", bind.footerHover, trailing: true) {
        FooterCard(icon: "gauge.with.dots.needle.33percent", title: tr("利用枠")) {
          if ui.quota.isEmpty { FooterState(icon: "arrow.clockwise", title: tr("利用枠を取得中…")) }
          ForEach(ui.quota, id: \.provider) { provider in
            HStack(spacing: 8) {
              quotaProviderIcon(provider.provider, size: 16)
              Text(provider.provider).font(Typography.font(Typography.chromeStrong)).foregroundStyle(C.textPrimary)
              Spacer(minLength: 8)
              if case .ok = provider.state {
                Text(provider.isStale(now: now) ? tr("古い値 · %@ 取得", provider.fetchedAt.formatted(date: .omitted, time: .shortened)) : tr("%@ 取得", provider.fetchedAt.formatted(date: .omitted, time: .shortened)))
                  .foregroundStyle(C.textMuted)
              }
            }
            .padding(.horizontal, 6).padding(.top, 6).padding(.bottom, 2)
            switch provider.state {
            case .ok(let windows):
              ForEach(windows, id: \.minutes) { window in
                let tint = provider.isStale(now: now) ? C.textMuted : quotaTint(window.usedPercent)
                VStack(spacing: 5) {
                  HStack(spacing: 8) {
                    Text(window.label).foregroundStyle(C.textPrimary)
                    Spacer(minLength: 8)
                    Text(window.resetText(now: now)).foregroundStyle(C.textMuted)
                    Text(tr("残り%@%", window.remainingPercent)).font(Typography.font(Typography.chromeStrong)).foregroundStyle(tint)
                  }
                  GeometryReader { geometry in
                    Capsule().fill(L.strong)
                      .overlay(alignment: .leading) {
                        Capsule().fill(tint).frame(width: geometry.size.width * min(max(1 - window.usedPercent / 100, 0), 1))
                      }
                  }
                  .frame(height: 4)
                  .accessibilityHidden(true)
                }
                .padding(6)
                .accessibilityElement(children: .combine)
              }
            case .unavailable(let reason):
              FooterState(icon: "exclamationmark.triangle", title: tr("取得できません — %@", reason))
            case .unsupported(let reason):
              FooterState(icon: "minus.circle", title: tr("未対応 — %@", reason))
            }
          }
        }
      }
    }

    /// The active file's language server as a menu: state, install (when missing and a recipe is known),
    /// restart, another server, back to the default.
    @ViewBuilder private var serverMenu: some View {
      if let rel = st.active, let root = store.activeRoot, store.buffers.isOpen(rel) {
        let path = root + "/" + rel
        if let lang = EditorLanguageID.detect(path: path), let command = lang.languageServer,
          let server = store.buffers.language.statusText(path, root: root),
          let state = store.buffers.language.stateLabel(path, root: root)
        {
          let recipe = LanguageServerCommand.installRecipes[command.executable]
          let custom = st.languageServers[lang.rawValue]
          Menu {
            Text(state.label)
            if state.missing {
              if let recipe {
                Button(tr("インストール")) { store.runInNewTerminal(recipe) }.help(recipe)
              } else if command.executable == "sourcekit-lsp" {
                Text(tr("Xcode に含まれます"))
              }
            }
            Button(tr("サーバーを再起動")) { store.restartLanguageServer(lang) }
            Button(tr("別のサーバーを指定…")) {
              menus.ask(ClairDialog(title: tr("%@ の言語サーバー", lang.rawValue), message: tr("実行ファイルと引数。例: gopls -remote=auto"), initial: custom ?? "") { raw in
                store.run("settings.languageServer", ["language": .string(lang.rawValue), "value": .string(raw)])
              })
            }
            if custom != nil {
              Button(tr("既定に戻す")) { store.run("settings.languageServer", ["language": .string(lang.rawValue), "value": .string("")]) }
            }
          } label: {
            Text(server.text).foregroundStyle(server.failed ? C.attention : C.textMuted).lineLimit(1).footerItem(pressable: true)
          }
          .menuStyle(.button).buttonStyle(.hoverWash).menuIndicator(.hidden).fixedSize(horizontal: true, vertical: false)
          .help(tr("言語サーバー — クリックで再起動・別のサーバーの指定"))
        }
      }
    }

    /// E12: the active file's diagnostic counts.
    @ViewBuilder private var languageStatus: some View {
      if let rel = st.active, let root = store.activeRoot {
        let path = root + "/" + rel
        if let spans = store.buffers.language.diagnostics[path]?.spans, !spans.isEmpty {
          let errors = spans.filter { $0.severity == .error }.count
          let warnings = spans.filter { $0.severity == .warning }.count
          Text([errors > 0 ? tr("エラー %@", errors) : nil, warnings > 0 ? tr("警告 %@", warnings) : nil].compactMap { $0 }.joined(separator: " · "))
            .foregroundStyle(errors > 0 ? C.attention : C.textTertiary)
        }
        if let notice = store.languageNotice { Text(notice).foregroundStyle(C.textMuted).lineLimit(1) }
      }
    }

    /// V08 history lives in the notice panel (⇧⌘H); the bell opens and closes it.
    private var noticeButton: some View {
      let unread = st.notices.unread()
      return Button { store.run("notice.toggle") } label: {
        HStack(spacing: 4) {
          Image(systemName: unread > 0 ? "bell.badge" : "bell").font(Typography.font(Typography.chrome))
          if unread > 0 { Text("\(unread)").foregroundStyle(C.attention) }
        }.footerItem(pressable: true)
      }
      .buttonStyle(.hoverWash).help(tr("通知") + " (⇧⌘H)").accessibilityLabel(unread > 0 ? tr("通知 未読 %@ 件", unread) : tr("通知"))
    }

    private func openNotice(_ n: WorkbenchNotice) {
      if n.project != st.project { store.run("project.switch", ["name": .string(n.project)]) }
      if n.kind == .posted {
        store.state.notices.markRead(project: n.project, pane: n.pane)
        if let open = n.open, let root = st.projects.first(where: { $0.name == n.project })?.path {
          // An existing file (absolute, or relative to the Project) opens as a file; anything else is a chat history id.
          FileManager.default.fileExists(atPath: open.hasPrefix("/") ? open : root + "/" + open)
            ? store.run("file.open", ["path": .string(open)]) : store.run("history.open", ["id": .string(open)])
        }
      } else {
        store.run("pane.focus", ["id": .int(n.pane)])
      }
      if st.noticesOpen { store.run("notice.toggle") }
    }

    /// One notice: the terminal's title, Project · agent · terminal · fact, then what the agent said.
    private func noticeContent(_ n: WorkbenchNotice, close: (() -> Void)? = nil) -> some View {
      VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 8) {
          Circle().fill(n.read ? Color.clear : n.kind == .exited && n.exitCode != 0 ? C.danger : C.attention).frame(width: 6, height: 6)
          Text(n.sessionTitle ?? tr("ターミナル %@", n.pane)).font(Typography.font(Typography.title)).foregroundStyle(C.textPrimary).lineLimit(1)
          Spacer(minLength: 8)
          Text(n.at.formatted(date: .omitted, time: .shortened)).foregroundStyle(C.textMuted)
          if let close {
            Button(action: close) { Image(systemName: "xmark").font(.system(size: Typography.chromeSize(9), weight: .semibold)).frame(width: 16, height: 16) }
              .buttonStyle(.hoverWash).foregroundStyle(C.textMuted).help(tr("閉じる")).accessibilityLabel(tr("閉じる"))
          }
        }
        Group {
          Text(n.kind == .posted ? tr("%@ · %@", n.project, n.title) : tr("%@ · ターミナル %@ · %@", n.project, n.pane, n.title)).foregroundStyle(n.kind == .exited && n.exitCode != 0 ? C.attention : C.textTertiary).lineLimit(1)
          if let body = n.sourceBody, !body.isEmpty { Text(body).font(Typography.font(Typography.chrome)).foregroundStyle(C.textSecondary).lineLimit(3) }
        }.padding(.leading, 14)
      }
      .font(Typography.font(Typography.chrome)).monospacedDigit()
      .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Bottom-right cards (canvas `NoticeStack`): newest at the bottom, at most 4, the rest folded into a chip.
    /// Laid straight into the corner's VStack so each card slides in and out from the right on its own.
    private var stackedNotices: [WorkbenchNotice] {
      st.noticesOpen ? [] : store.noticeStack.compactMap { id in st.notices.items.first { $0.id == id && !$0.read } }
    }

    @ViewBuilder private var noticeStackView: some View {
      let cards = stackedNotices
      if cards.count > 4 {
        Button { store.run("notice.toggle") } label: {
          Text(tr("ほか %@ 件 · ⇧⌘H で一覧", cards.count - 4)).font(Typography.font(Typography.chrome)).foregroundStyle(C.textTertiary)
            .padding(.horizontal, 10).frame(height: RowHeight.default)
            .background(C.chromeRaised, in: Capsule()).overlay(Capsule().stroke(L.strong))
        }.buttonStyle(.plain)
      }
      ForEach(cards.suffix(4)) { n in
        Button { openNotice(n) } label: {
          noticeContent(n) { store.noticeStack.removeAll { $0 == n.id } }
            .padding(.horizontal, 12).padding(.vertical, 12).frame(width: 340)
            .sheetSurface()
            .contentShape(RoundedRectangle(cornerRadius: Radius.overlay))
        }
        .buttonStyle(.plain)
        .offset(x: ui.noticeDrag?.id == n.id ? ui.noticeDrag!.x : 0)
        .highPriorityGesture(
          DragGesture(minimumDistance: 6)
            .onChanged { ui.noticeDrag = (n.id, max(0, $0.translation.width)) }
            .onEnded { v in
              withAnimation(reduceMotion ? nil : .easeOut(duration: Motion.overlayDuration)) {
                if max(v.translation.width, v.predictedEndTranslation.width) > 100 { store.noticeStack.removeAll { $0 == n.id } }
                ui.noticeDrag = nil
              }
            })
        .transition(.move(edge: .trailing).combined(with: .opacity))
      }
    }

    /// The notice list (canvas `NoticePanel`): every recorded fact across Projects, newest first. A row jumps to its
    /// terminal and marks it read. ⇧⌘H, Esc or the bell closes it.
    private var noticePanel: some View {
      let unread = st.notices.unread()
      return VStack(alignment: .leading, spacing: 0) {
        // Esc closes even when focus stayed in the terminal (a key equivalent runs before keyDown).
        Button("") { store.run("notice.toggle") }.keyboardShortcut(.cancelAction).opacity(0).frame(width: 0, height: 0)
        SidebarPanelHead(icon: "bell", title: tr("通知"), badge: unread) {
          ForEach([("checkmark.circle", tr("すべて既読"), "notice.markRead", unread == 0),
                   ("trash", tr("消去"), "notice.clear", st.notices.items.isEmpty)], id: \.2) { icon, label, command, off in
            Button { store.run(command, [:]) } label: {
              Image(systemName: icon).foregroundStyle(off ? C.textMuted : C.textSecondary).frame(width: RowHeight.compact, height: RowHeight.compact)
            }.buttonStyle(HoverWashStyle(radius: Radius.pill)).disabled(off).help(label).accessibilityLabel(label)
          }
        }
        if st.notices.items.isEmpty {
          SidebarState(icon: "bell.slash", title: tr("通知はありません"))
          Spacer()
        } else {
          ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
              ForEach(st.notices.items) { n in
                Button { openNotice(n) } label: {
                  noticeContent(n).padding(.horizontal, 10).padding(.vertical, 8).contentShape(Rectangle())
                }
                .buttonStyle(.hoverWash).padding(.horizontal, SidebarStyle.inset)
              }
            }.padding(.bottom, 8).clairScroller()
          }
        }
      }
      .frame(width: 360).frame(maxHeight: .infinity, alignment: .top)
      .glassPanel()
      .transition(.move(edge: .trailing).combined(with: .opacity))
    }

    private var changeCounts: String {
      tr("ステージ済み %@ · 未ステージ %@ · 未追跡 %@",
        ui.changes.filter(\.staged).count, ui.changes.filter { $0.unstaged && !$0.untracked }.count, ui.changes.filter(\.untracked).count)
    }

    private func loadHeadInfo() async {
      guard let root = store.activeRoot else { return }
      let info = await Task.detached(priority: .utility) { WorkbenchGit.headInfo(root) }.value
      if store.activeRoot == root { ui.headInfo = info }
    }

    /// `%h %s` → the hash and the rest, for a `FooterRow` lead.
    private static func splitCommit(_ line: String) -> (hash: String?, subject: String) {
      let parts = line.split(separator: " ", maxSplits: 1)
      return parts.count == 2 ? (String(parts[0]), String(parts[1])) : (nil, line)
    }

    @ViewBuilder private func branchHover(_ branch: String) -> some View {
      FooterCard(mark: AnyView(GitBranchGlyph().stroke(style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round)).frame(width: 11, height: 11)),
        title: branch, chip: ui.headInfo?.upstream.map { tr("追跡: %@", $0) } ?? tr("追跡ブランチなし"), hint: tr("ブランチを切り替え / 作成"))
      {
        if let head = ui.headInfo?.head {
          let c = Self.splitCommit(head)
          FooterSection(label: "HEAD")
          FooterRow(lead: c.hash) { Text(c.subject).foregroundStyle(C.textPrimary).lineLimit(2) }
        }
        if st.isRepo {
          FooterTiles(items: [(tr("ステージ済み"), "\(ui.changes.filter(\.staged).count)"),
                              (tr("未ステージ"), "\(ui.changes.filter { $0.unstaged && !$0.untracked }.count)"),
                              (tr("未追跡"), "\(ui.changes.filter(\.untracked).count)")])
        }
      }
      .task { await loadHeadInfo() }
    }

    @ViewBuilder private var syncHover: some View {
      let info = ui.headInfo
      FooterCard(icon: "arrow.triangle.2.circlepath", title: tr("同期"),
        chip: info?.upstream.map { (ui.branch.map { $0 + " ⇄ " } ?? "") + $0 }, hint: tr("Pull → Push"),
        meta: info.map { $0.fetchedAt.map { tr("%@に fetch", $0.formatted(.relative(presentation: .named))) } ?? tr("まだ fetch していません") })
      {
        if let info, let upstream = info.upstream {
          let behind = ui.sync?.behind ?? info.incoming.count, ahead = ui.sync?.ahead ?? info.outgoing.count
          // Nothing to move: one line, not two headings over zero rows (owner, 2026-12-10).
          if behind + ahead == 0 { FooterState(icon: "checkmark", title: tr("同期済み"), detail: tr("%@ と同じです", upstream)) }
          ForEach([("arrow.down.circle", "Pull", info.incoming, behind), ("arrow.up.circle", "Push", info.outgoing, ahead)].filter { $0.3 > 0 }, id: \.1) { icon, label, commits, total in
            FooterSection(icon: icon, label: label, count: total)
            ForEach(commits, id: \.self) { line in
              let c = Self.splitCommit(line)
              FooterRow(lead: c.hash) { Text(c.subject) }
            }
            if total > commits.count { Text(tr("ほか %@ 件", total - commits.count)).foregroundStyle(C.textMuted).padding(.horizontal, 6) }
          }
        } else if info != nil {
          FooterState(icon: "arrow.triangle.2.circlepath", title: tr("追跡ブランチがありません"))
        } else {
          Text(tr("読み込み中…")).foregroundStyle(C.textMuted).padding(6)
        }
      }
      .task { await loadHeadInfo() }
    }

    /// The active file's server and its first diagnostics; a row jumps to its line.
    @ViewBuilder private var languageHover: some View {
      if let rel = st.active, let root = store.activeRoot {
        let path = root + "/" + rel
        let server = store.buffers.language.statusText(path, root: root)
        let state = store.buffers.language.stateLabel(path, root: root)
        let spans = (store.buffers.language.diagnostics[path]?.spans ?? []).sorted { ($0.severity == .error ? 0 : 1) < ($1.severity == .error ? 0 : 1) }
        let snapshot = store.buffers.view(rel)?.snapshot
        FooterCard(icon: "curlybraces",
          title: state?.running == true ? server?.text ?? "" : EditorLanguageID.detect(path: path)?.languageServer?.executable ?? tr("言語サーバー"),
          chip: state?.label, chipDot: state.map { $0.running ? C.success : $0.missing ? C.attention : C.textMuted },
          meta: spans.count > 8 ? tr("ほか %@ 件", spans.count - 8) : spans.isEmpty ? nil : tr("行を押すとその行へ"))
        {
          if let server, server.failed { FooterState(icon: "exclamationmark.triangle", tint: C.attention, title: server.text) }
          if spans.isEmpty {
            FooterState(icon: "checkmark", title: tr("問題はありません"))
          } else {
            FooterSection(label: tr("問題"), count: spans.count)
          }
          ForEach(Array(spans.prefix(8).enumerated()), id: \.offset) { _, span in
            let line = snapshot.flatMap { try? $0.position(at: span.range.lowerBound, columnUnit: GraphemeUnit.self, rounding: .down) }.map { $0.line.value + 1 }
            Button { if let line { ui.footerHover = nil; store.buffers.reveal(rel, line: line) } } label: {
              HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: span.severity == .error ? "xmark.circle.fill" : "exclamationmark.triangle.fill")
                  .foregroundStyle(span.severity == .error ? C.danger : C.attention)
                Text(line.map { "L\($0)" } ?? "").font(.system(size: 11, design: .monospaced)).foregroundStyle(C.textMuted)
                  .frame(minWidth: 34, alignment: .leading)
                Text(span.message).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
              }.padding(.horizontal, 6).padding(.vertical, 4).contentShape(Rectangle())
            }.buttonStyle(HoverWashStyle(radius: Radius.control))
          }
        }
      }
    }

    @ViewBuilder private func sessionsHover(_ agents: [AgentSession]) -> some View {
      FooterCard(icon: "terminal", title: tr("セッション"), badge: agents.count, hint: tr("セッション一覧")) {
        if agents.isEmpty { FooterState(icon: "terminal", title: tr("実行中のセッションはありません")) }
        // Waiting first: those are the ones that need the owner.
        ForEach(agents.sorted { ($0.status == .attention || $0.status == .blocked ? 0 : 1) < ($1.status == .attention || $1.status == .blocked ? 0 : 1) }) { a in
          let (label, tint) = statusLabel(a.status)
          Button { ui.footerHover = nil; store.run("pane.focus", ["id": .int(a.pane)]) } label: {
            HStack(spacing: 8) {
              Circle().fill(tint).frame(width: 6, height: 6)
              VStack(alignment: .leading, spacing: 1) {
                Text(terminalTabTitle(a.project, a.pane)).foregroundStyle(C.textPrimary).lineLimit(1)
                if let activity = a.activity, !activity.isEmpty { Text(activity).foregroundStyle(C.textTertiary).lineLimit(1) }
              }
              Spacer(minLength: 8)
              Text(label).foregroundStyle(tint)
            }.padding(6).contentShape(Rectangle())
          }.buttonStyle(HoverWashStyle(radius: Radius.control))
        }
      }
    }

    @ViewBuilder private var versionHover: some View {
      let c = store.updateConfig
      let available: Bool = { if case .available = store.update { return true } else { return false } }()
      FooterCard(icon: "arrow.down.circle", tint: available ? C.attention : C.textPrimary, title: "\(c.channel.displayName) \(c.currentVersion)") {
        if c.channel.hasUpdateFeed {
          switch store.update {
          case .available(let u): FooterState(icon: "arrow.down.circle", tint: C.attention, title: tr("%@ が利用できます", u.version), detail: "\(c.currentVersion) → \(u.version)")
          case .checking: FooterState(icon: "arrow.clockwise", title: tr("確認中…"))
          case .installing: FooterState(icon: "arrow.down.circle", title: tr("更新を適用しています。完了後に再起動します。"))
          case .failed(let m): FooterState(icon: "exclamationmark.triangle", tint: C.attention, title: m)
          case .idle: FooterState(icon: "checkmark", title: tr("最新の状態です。"))
          }
        } else {
          FooterState(icon: "hammer", title: tr("Dev ビルドは更新フィードを持ちません。"))
        }
      } actions: {
        if c.channel.hasUpdateFeed {
          switch store.update {
          case .available: FooterButton(title: tr("適用して再起動"), primary: true) { Task { await store.installUpdate() } }
          case .idle: FooterButton(title: tr("更新を確認")) { Task { await store.checkForUpdate(manual: true) } }
          default: EmptyView()
          }
        }
        FooterButton(title: tr("チェンジログを開く")) { NSWorkspace.shared.open(ClairUpdateConfiguration.changelogURL) }
      }
    }

    private var statusBar: some View {
      let agents = st.agentSessions.filter { $0.project == st.project && !$0.status.isExited }
      // ADR-0036: everything waiting on you, in every Project and chat; the button goes to the next one like ⌥⇥.
      let waiting = store.waitingPanes.count
      // Items pad themselves (`footerItem`), so 4 + 4 + 4 keeps the old 12pt gap with hover areas almost touching.
      return HStack(spacing: 4) {
        if st.settingsOpen {
          Text(st.section.isEmpty ? tr("設定") : tr("設定 · %@", tr(st.section))).footerItem()
        } else {
          if let branch = ui.branch {
            Button { ui.footerHover = nil; store.run("git.branches") } label: {
              HStack(spacing: 4) {
                GitBranchGlyph().stroke(style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                  .frame(width: 11, height: 11)
                Text(branch)
              }.footerItem(pressable: true)
            }
            .buttonStyle(.hoverWash).fixedSize(horizontal: true, vertical: false).disabled(ui.gitOperation != nil)
            .accessibilityHint(tr("ブランチを切り替え / 作成"))
            .footerPopover("branch", bind.footerHover) { branchHover(branch) }
          }
          if st.isRepo {
            // VS Code-style sync: one button shows ↓behind ↑ahead and runs pull then push.
            Button { runGit([("git.pull", [:]), ("git.push", [:])], label: "Sync", confirmed: true) } label: {
              HStack(spacing: 4) {
                Image(systemName: "arrow.triangle.2.circlepath").font(Typography.font(Typography.chrome))
                if let sync = ui.sync, sync.behind + sync.ahead > 0 { Text("\(sync.behind)↓ \(sync.ahead)↑") }
              }.footerItem(pressable: true)
            }.buttonStyle(.hoverWash).disabled(ui.gitOperation != nil).accessibilityHint(tr("同期 (Pull → Push)"))
            .footerPopover("sync", bind.footerHover) { syncHover }
            if !ui.changes.isEmpty {
              Button { ui.sidebarMode = "shield" } label: {
                HStack(spacing: 4) {
                  Image(systemName: "plusminus").font(Typography.font(Typography.chrome))
                  Text("\(ui.changes.count)")
                }.footerItem(pressable: true)
              }
              .buttonStyle(.hoverWash).help(changeCounts + "\n" + tr("クリックで変更パネルを開く"))
              .accessibilityLabel(tr("未コミットの変更 %@ 件", ui.changes.count))
            }
            if let gitOperation = ui.gitOperation { ProgressView().controlSize(.small).help(tr("%@中", gitOperation)) }
            // Failures only: a success toast is noise here (owner, 2026-09-24); the Git panel still shows it.
            if let gitMessage = ui.gitMessage, ui.gitFailed, ui.gitOperation == nil {
              HStack(spacing: 4) {
                Image(systemName: "exclamationmark.triangle")
                Text(gitMessage).lineLimit(1).truncationMode(.tail)
              }
              .foregroundStyle(C.attention)
              .frame(maxWidth: 260, alignment: .leading)
              .footerItem()
              .footerPopover("gitMessage", bind.footerHover) {
                FooterCard(icon: "exclamationmark.triangle", tint: C.attention, title: tr("Git の操作に失敗しました"), meta: tr("テキストは選択してコピーできます")) {
                  Text(gitMessage).font(.system(size: 11, design: .monospaced)).foregroundStyle(C.textTertiary).lineLimit(12)
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                    .padding(.horizontal, 10).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
                    .fieldWell(radius: Radius.control).padding(4)
                }
              }
            }
          }
          if !st.dirty.isEmpty { Text(tr("未保存 %@", st.dirty.count)).foregroundStyle(C.attention).footerItem() }
          if let path = st.active { CaretStatus(buffers: store.buffers, path: path) }
          if let path = st.active, let ending = store.buffers.lineEnding(path), ending == .lf || ending == .crlf {
            Menu {
              Button("LF") { store.buffers.convertLineEndings(path, to: .lf) }.disabled(ending == .lf)
              Button("CRLF") { store.buffers.convertLineEndings(path, to: .crlf) }.disabled(ending == .crlf)
            } label: { Text(ending == .crlf ? "CRLF" : "LF").footerItem() }
            .menuStyle(.button).buttonStyle(.hoverWash).menuIndicator(.hidden).fixedSize(horizontal: true, vertical: false)
            .help(tr("改行コード — クリックでファイル全体を変換"))
          }
          if st.active.map(store.buffers.isOpen) == true {
            // ponytail: Clair opens UTF-8 only (other encodings are refused at load), so this is a label, not a switch.
            Text("UTF-8").footerItem().help(tr("文字コード — Clair は UTF-8 のファイルだけを開きます"))
          }
          if let rel = st.active, let root = store.activeRoot, store.buffers.isOpen(rel) {
            let path = root + "/" + rel
            Button { store.run("palette.languages") } label: {
              Text(EditorLanguageID.detect(path: path)?.rawValue ?? tr("プレーンテキスト")).footerItem(pressable: true)
            }
            .buttonStyle(.hoverWash).fixedSize(horizontal: true, vertical: false)
            .help(tr("言語モード — クリックでこのファイルの言語を指定"))
          }
          serverMenu
          // One HStack, not a Group: a Group would hang a popover on each of its children.
          HStack(spacing: 10) { languageStatus }.footerItem().footerPopover("language", bind.footerHover) { languageHover }
        }
        Spacer()
        ClairResourceMeter { terminalTabTitle($0, $1) }  // same name as the terminal's tab
        if !quotaAgents.isEmpty { quotaMeter }
        if waiting > 0 {
          Button { store.focusNextWaiting() } label: {
            HStack(spacing: 4) {
              Circle().fill(C.attention).frame(width: 6, height: 6)
              Text(tr("あなた待ち %@", waiting))
            }.foregroundStyle(C.attention).footerItem(pressable: true)
          }.buttonStyle(.hoverWash).help(tr("次のあなた待ちへ (⌥⇥)"))
        }
        Button { showPanel(Self.mateMode) } label: {
          Text(tr("%@ セッション", agents.count)).footerItem(pressable: true)
        }.buttonStyle(.hoverWash)
        .footerPopover("sessions", bind.footerHover, trailing: true) { sessionsHover(agents) }
        noticeButton
        Text("v" + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev")).footerItem()
          .footerPopover("version", bind.footerHover, trailing: true) { versionHover }
      }
      .font(Typography.font(Typography.chrome)).monospacedDigit().foregroundStyle(C.textTertiary)
      // Centred in the strip up to the panels' bottom edge, not pressed against the window's.
      .padding(.horizontal, 8).frame(height: ChromeBudget.statusBar + ChromeBudget.glassReach)
      .background(ClairChannel.current == .dev ? Color.orange.opacity(0.14) : .clear)  // Dev is told apart at a glance (owner, 2026-09-27)
      .padding(.top, -ChromeBudget.glassReach)
      // Here, not on `body`: its modifier chain is at the type-checker's limit. The status bar is always mounted.
      .onChange(of: store.gitRevision) { reloadChanges() }
      .onChange(of: st.languageServers, initial: true) { _, v in EditorLanguageID.serverOverrides = v }
      // Off the main actor, every 5 min while the toggle is on; turning it off cancels the loop.
      .task(id: quotaAgents) {
        let agents = quotaAgents
        guard !agents.isEmpty else { ui.quota = []; return }
        while !Task.isCancelled {
          let previous = ui.quota
          ui.quota = await Task.detached(priority: .utility) { await ProviderQuota.fetchAll(previous: previous, agents: agents) }.value
          try? await Task.sleep(for: .seconds(300))
        }
      }
    }

    // MARK: palette (⌘K commands, ⌘P files)

    private func items(_ p: WorkbenchState.Palette) -> [PaletteItem] { paletteItems(p, query: ui.query) }

    /// `items` with the query as a parameter, so the palette's glide rule can
    /// compare the visible list against what a keystroke *would* show before
    /// the state actually changes.
    private func paletteItems(_ p: WorkbenchState.Palette, query q0: String) -> [PaletteItem] {
      switch p {
      case .symbols: return store.languageItems
      case .branches:
        let q = q0.trimmingCharacters(in: .whitespaces)
        let rows = ui.branches.filter { q.isEmpty || $0.lowercased().contains(q.lowercased()) }.map {
          // The checked-out branch just closes the palette (switching to it would be a no-op that can still fail on dirty buffers).
          $0 == ui.branch ? PaletteItem(title: $0, hint: tr("現在"), id: "palette.close", input: [:])
            : PaletteItem(title: $0, hint: "", id: "git.switch", input: ["name": .string($0)])
        }
        guard !q.isEmpty, !ui.branches.contains(q) else { return rows }
        return rows + [PaletteItem(title: tr("新しいブランチを作成: %@", q), hint: "", id: "git.branchCreate", input: ["name": .string(q)])]
      case .languages: return languageModeItems(query: q0)
      case .references:  // references, file symbols and problems: match the location or the name
        let q = q0.lowercased()
        return store.languageItems.filter { q.isEmpty || $0.hint.lowercased().contains(q) || $0.title.lowercased().contains(q) }
      default: return store.registry.paletteItems(p, query: q0, state: st.all)
      }
    }

    /// The language palette (status bar's language button): "自動検出" while a pick overrides detection, then every
    /// language in one alphabetical list; the current one is marked and just closes the palette.
    private func languageModeItems(query: String) -> [PaletteItem] {
      guard let rel = st.active, let root = store.activeRoot else { return [] }
      let path = root + "/" + rel
      let current = EditorLanguageID.detect(path: path)?.rawValue
      let auto = st.languageOverrides[path] == nil ? [] : [PaletteItem(title: tr("自動検出"), hint: "", id: "editor.language", input: ["language": .string("")])]
      let rows = EditorLanguageID.allCases.map(\.rawValue).sorted().map {
        $0 == current ? PaletteItem(title: $0, hint: tr("現在"), id: "palette.close", input: [:])
          : PaletteItem(title: $0, hint: "", id: "editor.language", input: ["language": .string($0)])
      }
      return (auto + rows).filter { $0.matches(query) }
    }

    private func paletteView(_ p: WorkbenchState.Palette) -> some View {
      let list = items(p)
      return ZStack {
        Color(red: 8 / 255, green: 10 / 255, blue: 12 / 255).opacity(0.68).onTapGesture { store.run("palette.close") }
        // Esc closes even when focus stayed in the terminal/editor (a key equivalent runs before keyDown).
        Button("") { store.run("palette.close") }.keyboardShortcut(.cancelAction).opacity(0).frame(width: 0, height: 0)
        VStack(spacing: 0) {
          HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(Typography.font(Typography.sidebar)).foregroundStyle(C.textMuted)
            TextField("", text: Binding(get: { ui.query }, set: { v in
              // arc's GLIDE_ROWS rule: surviving rows close their gaps with a
              // glide when every one lands within a viewport of its old place;
              // a long jump snaps like a search-result list. Decided before the
              // mutation, so the change carries the right transaction.
              let glide = PaletteGlide.shouldGlide(previous: items(p).map(\.paletteKey), current: paletteItems(p, query: v).map(\.paletteKey))
              withAnimation(reduceMotion ? nil : glide ? .spring(duration: 0.4, bounce: 0) : nil) { ui.query = v }
              // A fresh query snaps the highlight back to the top.
              ui.selection = 0
              ui.paletteHighlight = 0
            }))
              .focused($paletteFocused).task(id: p) { await focusField { paletteFocused = true } }
              .textFieldStyle(.plain).font(Typography.font(Typography.sidebar)).foregroundStyle(C.textPrimary)
              .onSubmit { run(p) }
              .onKeyPress(.downArrow) { moveSelection(min(ui.selection + 1, max(list.count - 1, 0))); return .handled }
              .onKeyPress(.upArrow) { moveSelection(max(ui.selection - 1, 0)); return .handled }
              .onKeyPress(.escape) { store.run("palette.close"); return .handled }
            Text(tr("%@ 件", list.count)).font(Typography.font(Typography.chrome)).foregroundStyle(C.textMuted)
          }
          // ⌘T: ask the language servers as the query changes (debounced; a newer query cancels this one).
          .task(id: p == .symbols ? ui.query : nil) {
            guard p == .symbols else { return }
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            await store.searchSymbols(ui.query)
          }
          .padding(.horizontal, 8).frame(height: RowHeight.control)
          .background(C.chromeRaised, in: RoundedRectangle(cornerRadius: Radius.control))
          .overlay(RoundedRectangle(cornerRadius: Radius.control).stroke(L.hairline))
          .contentShape(Rectangle()).onTapGesture { paletteFocused = true }
          .padding(12)
          ScrollViewReader { proxy in ScrollView {
            ZStack(alignment: .topLeading) {
              // One highlight follows the selection (arc's command palette):
              // it glides behind the pointer, slides in 70ms behind the arrow
              // keys, snaps to the top on a fresh query, and fades out when the
              // list empties. Rows are a fixed 32px, so its place is arithmetic.
              RoundedRectangle(cornerRadius: Radius.control)
                .fill(C.surfaceActive)
                .frame(height: RowHeight.control)
                .padding(.horizontal, 8)
                .offset(y: CGFloat(min(ui.paletteHighlight, max(list.count - 1, 0))) * RowHeight.control)
                .opacity(list.isEmpty ? 0 : 1)
                .animation(reduceMotion ? nil : .easeOut(duration: list.isEmpty ? 0.1 : 0.08), value: list.isEmpty)
              LazyVStack(spacing: 0) {
                ForEach(Array(list.enumerated()), id: \.element.paletteKey) { i, it in
                let on = i == ui.selection
                HStack(spacing: 8) {
                  if p == .files || p == .compare || p == .recent { FileIcon.forPath(it.title).image(size: 11, ink: C.textTertiary).frame(width: 14) }
                  if p == .languages {
                    Group {
                      if it.input["language"] == .string("") { Image(systemName: "wand.and.stars").font(Typography.font(Typography.chrome)).foregroundStyle(C.textTertiary) }
                      else { FileIcon.forLanguage(it.title).image(size: 11, ink: C.textTertiary) }
                    }.frame(width: 14)
                  }
                  if p == .branches {
                    Group {
                      if it.id == "git.branchCreate" { Image(systemName: "plus").font(Typography.font(Typography.chrome)) }
                      else { GitBranchGlyph().stroke(style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round)).frame(width: 11, height: 11) }
                    }.foregroundStyle(C.textTertiary).frame(width: 14)
                  }
                  Text(p == .files || p == .compare || p == .recent ? name(it.title) : it.title).font(Typography.font(Typography.sidebar)).lineLimit(1)
                    .foregroundStyle(on ? C.textPrimary : C.textSecondary)
                  if !it.detail.isEmpty { Text(it.detail).font(Typography.font(Typography.chrome)).lineLimit(1).foregroundStyle(C.textMuted) }
                  Spacer(minLength: 0)
                  if p == .files || p == .compare || p == .recent {
                    Text(it.title).font(Typography.font(Typography.chrome)).lineLimit(1).truncationMode(.head).foregroundStyle(C.textMuted)
                  }
                  // The English handle a Japanese UI can still type (the canvas's muted `hint` slot).
                  if p == .commands {
                    Text(it.slug).font(Typography.font(Typography.chrome)).lineLimit(1).truncationMode(.head).foregroundStyle(C.textMuted)
                  }
                  if p == .symbols || p == .references || p == .branches || p == .languages {
                    Text(it.hint).font(Typography.font(Typography.chrome)).lineLimit(1).truncationMode(.head).foregroundStyle(C.textMuted)
                  } else { HStack(spacing: 2) {
                    ForEach(Array(it.hint), id: \.self) { k in
                      Text(String(k)).font(Typography.font(Typography.chrome)).monospacedDigit().foregroundStyle(on ? C.textSecondary : C.textTertiary)
                        .frame(minWidth: 20, minHeight: 20).padding(.horizontal, 4)
                        .overlay(RoundedRectangle(cornerRadius: Radius.control).stroke(L.hairline))
                    }
                  } }
                }
                .padding(.horizontal, 8).frame(height: RowHeight.control)
                .contentShape(Rectangle())
                .onHover { over in
                  guard over, i != ui.selection else { return }
                  ui.selection = i
                  withAnimation(reduceMotion ? nil : .easeOut(duration: Motion.screenDuration)) { ui.paletteHighlight = i }
                }
                .onTapGesture { ui.selection = i; run(p) }
                }
              }.padding(.horizontal, 8).padding(.bottom, 8)
            }
            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { h in
              // The frame follows the list height on arc's smooth spring, so
              // filtering closes the gap instead of snapping. The first
              // measurement just lands — animating it would fight the 90ms open.
              if ui.paletteMeasured { ui.paletteContentHeight = h }
              else {
                ui.paletteMeasured = true
                var t = Transaction(); t.disablesAnimations = true
                withTransaction(t) { ui.paletteContentHeight = h }
              }
            }
          }.onChange(of: ui.selection) {
            guard list.indices.contains(ui.selection) else { return }
            proxy.scrollTo(list[ui.selection].paletteKey)
          } }
          .frame(height: min(max(ui.paletteContentHeight, 40), 420))
          .animation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0), value: min(max(ui.paletteContentHeight, 40), 420))
          HStack(spacing: 8) {
            ForEach([(tr("コマンド"), WorkbenchState.Palette.commands), (tr("ファイルへ移動"), .files)], id: \.1) { label, mode in
              Button { store.run(mode == .commands ? "palette.commands" : "palette.files") } label: {
                Text(label).font(Typography.font(Typography.chromeStrong))
                  .foregroundStyle(p == mode ? C.textPrimary : C.textTertiary)
                  .padding(.horizontal, 8).frame(height: RowHeight.compact)
                  .background(p == mode ? C.surfaceActive : .clear, in: RoundedRectangle(cornerRadius: Radius.control))
              }.buttonStyle(.hoverWash)
            }
            Spacer()
          }
          .padding(.horizontal, 12).frame(height: RowHeight.control)
          .overlay(alignment: .top) { Rectangle().fill(L.hairline).frame(height: 1) }
        }
        .frame(width: 560).sheetSurface(palette: true)
        .transition(.scale(scale: 0.97).combined(with: .opacity))
      }
    }

    /// Keyboard moves slide the palette highlight to the row in 70ms (arc's
    /// command palette); the pointer's spring lives in the row's `onHover`.
    private func moveSelection(_ next: Int) {
      ui.selection = next
      withAnimation(reduceMotion ? nil : .timingCurve(0.16, 1, 0.3, 1, duration: 0.07)) { ui.paletteHighlight = next }
    }

    /// Reads the list now, not the one captured at the last render: Return right after a keystroke, or an IME commit,
    /// lands in `query` within this event, and the stale list's first row is `pane.splitRight` (an extra pane).
    private func run(_ p: WorkbenchState.Palette) {
      // Return while composing Japanese commits the text; marked text never reaches `query`, so it is not a submit.
      if (NSApp.keyWindow?.firstResponder as? NSTextView)?.hasMarkedText() == true { return }
      let list = items(p)
      guard ui.selection < list.count else { return }
      let it = list[ui.selection]
      store.run("palette.close")
      switch it.id {
      case "git.switch": runGit([(it.id, it.input)], label: tr("ブランチ切替"))
      case "git.branchCreate": runGit([(it.id, it.input)], label: tr("ブランチ作成"))
      default: store.performFromUI(it.id, it.input)
      }
    }
  }

  /// Our SwiftUI titlebar covers AppKit's, so its empty areas re-implement the native titlebar: drag moves the window and
  /// a double-click does what System Settings › Desktop & Dock › "Double-click a window's title bar to" says.
  private struct TitlebarArea: NSViewRepresentable {
    final class Area: NSView {
      // Only this view's mouseDown should move the window; a tab above it owns its own drag.
      override var mouseDownCanMoveWindow: Bool { false }
      override func mouseDown(with event: NSEvent) {
        guard let w = window else { return }
        guard event.clickCount == 2 else { return w.performDrag(with: event) }
        TitlebarArea.doubleClick(w)
      }
    }
    static func doubleClick(_ w: NSWindow) {
      switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
      case "Minimize": w.miniaturize(nil)
      case "None": break
      default: w.zoom(nil)  // "Maximize" / "Fill" / unset
      }
    }
    /// A pane header's double-click: only one in the window's top band stands in for the titlebar, so a lower pane's
    /// header does not zoom the window (2026-12-21 owner request: the top of the window zooms, not only the tab column).
    static func paneHeaderDoubleClick() {
      guard let e = NSApp.currentEvent, let w = e.window, e.locationInWindow.y >= w.frame.height - ChromeBudget.titlebar else { return }
      doubleClick(w)
    }
    func makeNSView(context: Context) -> Area { Area() }
    func updateNSView(_ nsView: Area, context: Context) {}
  }

  /// Sits behind titlebar tabs/group chips so a press on their empty parts reaches the item, not `TitlebarArea`'s
  /// performDrag underneath. The window server's own titlebar drag is stopped by AppDelegate's TitlebarDragShield.
  /// A part of the shell that re-renders on what its own body reads, not whenever the shell does: one `state` write
  /// re-rendered the whole shell (~6 ms in a debug build), and agents write several times a second.
  private struct ShellRegion<Key: Hashable, Content: View>: View, @MainActor Equatable {
    let key: Key
    let content: () -> Content
    static func == (l: Self, r: Self) -> Bool { l.key == r.key }
    var body: some View { content() }
  }

  /// Status bar "Ln, Col (N 文字選択)". Its own view so a caret move re-renders this text, not the whole shell.
  private struct CaretStatus: View {
    let buffers: EditorBuffers
    let path: String
    var body: some View {
      if let caret = buffers.caret[path] {
        let selected = buffers.selected[path]
        Text("Ln \(caret.line), Col \(caret.col)" + (selected.map { $0.lines > 1 ? tr(" (%@ 文字選択, %@ 行)", $0.chars, $0.lines) : tr(" (%@ 文字選択)", $0.chars) } ?? "")).footerItem()
      }
    }
  }

  private struct NoWindowDrag: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { NSView() }
    func updateNSView(_ nsView: NSView, context: Context) {}
  }

  /// A titlebar file tab. Selected and hover used to be two different
  /// treatments — a `surfaceActive`-filled background plus a 1.5px bottom
  /// rule for selected, a bare `.canvas` fill with nothing for hover — and
  /// the rule read as a stray line rather than a state (mock review
  /// feedback). Both now share the `washSelected` tint and there is no
  /// rule; see checklist §2.4, 2026-09-20 amendment.
  /// ADR-0028: the titlebar switch between the board (control plane) and the IDE (a Project workspace).
  /// A lens slides between the two icons; a dot on the board side while an agent waits on you. `board.toggle` (⌃⌘0) flips it.
  // ponytail: matchedGeometryEffect approximates the Liquid Glass morph; use `glassEffect` once the minimum macOS is 26.
  private struct ScreenSwitch: View {
    let concierge: Bool
    let waiting: Bool
    var compact = false
    /// `board.toggle`'s key (⌃⌘0 unless reassigned); the menu bar owns the key itself.
    var shortcut: String?
    let toggle: () -> Void
    @Namespace private var lens
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
      Button { withAnimation(reduceMotion ? nil : .spring(duration: Motion.screenDuration, bounce: 0.25)) { toggle() } } label: {
        HStack(spacing: 0) {
          if !compact || concierge {
            icon("person.crop.rectangle.stack", on: concierge)
              .overlay(alignment: .topTrailing) { if waiting && !concierge { Circle().fill(C.attention).frame(width: 6, height: 6).offset(x: -3, y: 3) } }
          }
          if !compact || !concierge {
            icon("curlybraces", on: !concierge)
              .overlay(alignment: .topTrailing) { if compact && waiting { Circle().fill(C.attention).frame(width: 6, height: 6).offset(x: -3, y: 3) } }
          }
        }
        .padding(2).fieldWell(radius: Radius.pill)
      }
      .buttonStyle(.plain)
      .help((concierge ? tr("IDE に切り替え") : tr("ボードに切り替え")) + (shortcut.map { " (\($0))" } ?? ""))
      .accessibilityLabel(concierge ? tr("IDE に切り替え") : tr("ボードに切り替え"))
    }

    private func icon(_ name: String, on: Bool) -> some View {
      Image(systemName: name).font(.system(size: 13))
        .foregroundStyle(on ? C.chromeInk : C.textMuted)
        .frame(width: 28, height: RowHeight.control - 4)
        .background {
          if on {
            Capsule().fill(DesignTokens.Glass.capsuleSelected).matchedGeometryEffect(id: "lens", in: lens)
          }
        }
    }
  }

  private struct ActivityBarButton: View {
    let icon: String
    let on: Bool
    let enabled: Bool
    var dot = false
    let action: () -> Void

    var body: some View {
      let side = RowHeight.control
      Button(action: action) {
        Group {
          if icon == "concierge" {
            Image(systemName: "brain.head.profile").font(.system(size: 16))
          } else if icon == "shield" {
            GitBranchGlyph().stroke(style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
              .frame(width: 16, height: 16)
          } else {
            // The mode id stays the old symbol name (it is the sidebar's state key); only the glyph changed (2026-11-30 owner request).
            Image(systemName: [
              "mate": "person.crop.rectangle.stack", HTMLToolsSidebar.mode: "hammer", "ladybug": "play.circle",
            ][icon] ?? icon).font(.system(size: 16))
          }
        }
          .foregroundStyle(on ? C.chromeInk : C.textMuted)
          .frame(width: side, height: side)
          .background(on ? DesignTokens.Glass.capsuleSelected : .clear, in: Capsule())
          .overlay(alignment: .topTrailing) { if dot { Circle().fill(C.attention).frame(width: 6, height: 6).offset(x: -3, y: 3).accessibilityLabel(tr("あなた待ち")) } }
          .opacity(enabled ? 1 : 0.35)
      }
      .buttonStyle(HoverWashStyle(radius: Radius.pill)).disabled(!enabled).help(enabled ? "" : tr("準備中"))
    }
  }

  /// Git branch glyph: two nodes and the curved branch joining the stem.
  struct GitBranchGlyph: Shape {
    func path(in rect: CGRect) -> Path {
      let s = min(rect.width, rect.height) / 24
      var p = Path()
      p.move(to: CGPoint(x: 6 * s, y: 3 * s))
      p.addLine(to: CGPoint(x: 6 * s, y: 15 * s))
      p.move(to: CGPoint(x: 9 * s, y: 18 * s))
      p.addArc(center: CGPoint(x: 6 * s, y: 18 * s), radius: 3 * s, startAngle: .degrees(0), endAngle: .degrees(360), clockwise: false)
      p.move(to: CGPoint(x: 18 * s, y: 9 * s))
      p.addCurve(to: CGPoint(x: 9 * s, y: 18 * s), control1: CGPoint(x: 18 * s, y: 14 * s), control2: CGPoint(x: 14 * s, y: 18 * s))
      p.move(to: CGPoint(x: 21 * s, y: 6 * s))
      p.addArc(center: CGPoint(x: 18 * s, y: 6 * s), radius: 3 * s, startAngle: .degrees(0), endAngle: .degrees(360), clockwise: false)
      return p
    }
  }

  /// Shared by the status quota and terminal tabs, with the same offline fallback.
  struct ProviderBrandIcon: View {
    let provider: String
    let size: CGFloat
    // Claude's installed app ships a transparent menu-bar symbol. Read it once;
    // claude.com's transparent icon.svg is the fallback on other Macs (AsyncImage cannot decode SVG, NSImage can).
    @State private var claudeWebSymbol: NSImage?
    private static let claudeSymbol: NSImage? = {
      guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.anthropic.claudefordesktop"),
        let image = NSImage(contentsOf: app.appending(path: "Contents/Resources/TrayIconTemplate@3x.png"))
      else { return nil }
      image.isTemplate = true
      return image
    }()

    var body: some View {
      let domain: String? = switch provider {
      case "Codex": "chatgpt.com"
      case "OpenCode": "opencode.ai"
      default: nil
      }
      if provider == "Claude Code" {
        Group {
          if let symbol = Self.claudeSymbol ?? claudeWebSymbol {
            Image(nsImage: symbol).renderingMode(.template).resizable().scaledToFit()
              .foregroundStyle(Color(red: 217.0 / 255, green: 119.0 / 255, blue: 87.0 / 255))
          } else {
            Text(provider.prefix(1)).font(.system(size: size * 0.7, weight: .semibold))
              .foregroundStyle(C.textTertiary)
          }
        }
        .frame(width: size, height: size).accessibilityHidden(true)
        .task {
          guard Self.claudeSymbol == nil, claudeWebSymbol == nil,
            let (data, _) = try? await URLSession.shared.data(from: URL(string: "https://claude.com/icon.svg")!),
            let image = NSImage(data: data)
          else { return }
          image.isTemplate = true
          claudeWebSymbol = image
        }
      } else if let domain {
        AsyncImage(url: URL(string: "https://www.google.com/s2/favicons?domain=\(domain)&sz=64")) { phase in
          if let image = phase.image {
            image.resizable().scaledToFit()
          } else {
            Text(provider.prefix(1)).font(.system(size: size * 0.7, weight: .semibold))
              .foregroundStyle(C.textTertiary)
          }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
      }
    }
  }

  private struct FileTabButton: View {
    let path: String
    let name: String
    let selected: Bool
    let dirty: Bool
    let onActivate: () -> Void
    let onClose: () -> Void
    var icon: String?
    var providerIcon: String?
    var onMove: (@MainActor @Sendable (String) -> Void)?
    /// The file or folder the tab stands for. The drag carries it beside the reorder id, so a tab dropped on a terminal
    /// is typed there as its path (ADR-0025), like an explorer row.
    var fileURL: URL? = nil
    /// A file tab's drag start: editor panes offer their edges to open it in a split (`tab.split`).
    var onDragStart: (() -> Void)? = nil

    @State private var isHovered = false
    @State private var isDropTarget = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.clairTabWidth) private var width
    @Environment(\.clairTabCardHovered) private var cardHovered

    var body: some View {
      let hovered = cardHovered ?? isHovered
      let tint = selected ? C.chromeInk : C.textTertiary
      let fill = width != .fixed
      HStack(spacing: 4) {
        if width == .icon { Spacer(minLength: 0) }
        tabIcon(tint: tint)
        if width != .icon {
          Text(name).font(Typography.font(selected ? Typography.chromeStrong : Typography.chrome)).foregroundStyle(tint).lineLimit(1).truncationMode(.tail)
          Spacer(minLength: 0)
          if dirty { Circle().fill(selected ? C.textTertiary : C.textMuted).frame(width: 6, height: 6) }
          Button(action: onClose) {
            Image(systemName: "xmark").font(Typography.font(Typography.micro)).foregroundStyle(C.textTertiary)
          }
          .buttonStyle(.hoverWash)
          .help(tr("閉じる"))
          .opacity((selected || hovered) ? 1 : 0)
          .allowsHitTesting(selected || hovered)
        }
        if width == .icon { Spacer(minLength: 0) }
      }
      // A 26pt capsule inside the group's vessel.
      .padding(.horizontal, width == .icon ? 0 : 12).frame(width: width == .icon ? RowHeight.control : fill ? nil : 200, height: RowHeight.default)
      .background(
        selected ? DesignTokens.Glass.capsuleSelected : cardHovered == nil && isHovered ? DesignTokens.Glass.capsuleFill : .clear,
        in: RoundedRectangle(cornerRadius: Radius.pill))
      .background(NoWindowDrag())
      .contentShape(Rectangle())
      // Same feel as the pane header drag: a card-shaped ghost of the tab and a ring on the drop target.
      .overlay(RoundedRectangle(cornerRadius: Radius.pill).stroke(isDropTarget ? L.ring : .clear, lineWidth: 1))
      .onDrag({
        onDragStart?()
        // The reorder id first: a tab bar drop loads the first string it finds.
        let provider = NSItemProvider(object: NSString(string: path))
        if let fileURL { provider.registerObject(fileURL as NSURL, visibility: .all) }
        return provider
      }, preview: {
        HStack(spacing: 4) {
          tabIcon(tint: C.chromeInk)
          Text(name).font(Typography.font(Typography.chromeStrong)).lineLimit(1)
        }
        .foregroundStyle(C.chromeInk).padding(.horizontal, 10).frame(height: RowHeight.control)
        .background(C.surface, in: RoundedRectangle(cornerRadius: Radius.card))
        .overlay(RoundedRectangle(cornerRadius: Radius.card).stroke(L.ring, lineWidth: 1))
        .opacity(0.9)
      })
      .onDrop(of: [.text], isTargeted: $isDropTarget) { providers in
        guard let onMove, let provider = providers.first else { return false }
        provider.loadObject(ofClass: NSString.self) { object, _ in
          guard let from = (object as? NSString).map({ $0 as String }), !from.hasPrefix(ClairAppShell.groupDragPrefix) else { return }
          Task { @MainActor in onMove(from) }
        }
        return true
      }
      .onHover { isHovered = $0 }
      .animation(reduceMotion ? nil : .easeOut(duration: Motion.overlayDuration), value: isHovered)  // short fade, no flicker
      .onTapGesture(perform: onActivate)
      .help(path)
    }

    @ViewBuilder private func tabIcon(tint: Color) -> some View {
      if let providerIcon {
        ProviderBrandIcon(provider: providerIcon, size: 13)
      } else {
        if let icon {
          Image(systemName: icon).font(Typography.font(Typography.chrome)).foregroundStyle(tint)
        } else {
          FileIcon.forPath(path).image(size: 11, ink: tint)
        }
      }
    }
  }

  /// Header for terminal/agent/chat/preview panes (canvas `PaneHeader`): what runs there (icon + title), a drag grip
  /// that fades in on hover (drop another pane's grip here to swap what the two show) and a close button shown on hover
  /// or focus. An editor pane's header names its file; the breadcrumb sits below it (2026-12-07 owner request).
  private struct PaneHeaderView: View {
    let id: Int
    let label: String
    /// A Mate's face, else the agent provider (brand icon), else an SF Symbol, else the file's own icon.
    var mate: PaneMate? = nil
    var provider: String? = nil
    var symbol: String? = nil
    var path: String? = nil
    let focused: Bool
    /// A terminal pane's key (`root#pane`): right-click shows and copies it, so it can be handed to an agent.
    var terminalKey: String? = nil
    let onSwap: (Int, Int) -> Void
    let onDragStart: () -> Void
    var onDragEnd: () -> Void = {}
    let onClose: () -> Void
    /// A button before ✕ (symbol, tooltip, action): the Mate screen's shell moves under / beside the thread with it.
    var action: (symbol: String, help: String, run: () -> Void)? = nil
    @State private var isHovered = false
    @State private var isDropTarget = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
      let ink = focused ? C.textTertiary : C.textMuted
      return HStack(spacing: 7) {
        Group {
          if let mate { MateFace(project: mate.project, color: mate.color, face: .idle, size: 16) }
          else if let provider { ProviderBrandIcon(provider: provider, size: 12) }
          else if let symbol { Image(systemName: symbol).font(Typography.font(Typography.micro)) }
          else if let path { FileIcon.forPath(path).image(size: 11, ink: ink) }
        }.foregroundStyle(ink).frame(width: 14).accessibilityHidden(true)
        Text(label).font(Typography.font(Typography.chrome)).fontWeight(focused ? .medium : .regular)
          .foregroundStyle(focused ? C.textSecondary : C.textMuted)
          .lineLimit(1).truncationMode(.tail).frame(maxWidth: .infinity, alignment: .leading)
        if let action {
          Button(action: action.run) { Image(systemName: action.symbol).font(Typography.font(Typography.micro)).frame(width: 20, height: 20) }
            .buttonStyle(HoverWashStyle(radius: 10)).foregroundStyle(C.textMuted)
            .help(action.help).accessibilityLabel(action.help).opacity((isHovered || focused) ? 1 : 0)
        }
        Button(action: onClose) {
          Image(systemName: "xmark").font(.system(size: Typography.chromeSize(8.5), weight: .bold))
            .frame(width: 20, height: 20)
        }.buttonStyle(HoverWashStyle(radius: 10)).foregroundStyle(C.textMuted)
          .help(tr("パネルを閉じる")).accessibilityLabel(tr("パネルを閉じる")).opacity((isHovered || focused) ? 1 : 0)
      }
      .padding(.leading, 12).padding(.trailing, 6).frame(height: 34).frame(maxWidth: .infinity)
      .overlay(alignment: .top) {
        Capsule().fill(L.strong).frame(width: 28, height: 3).padding(.top, 5).opacity(isHovered ? 1 : 0).accessibilityHidden(true)
      }
      .background(C.canvas)
      .overlay(Rectangle().fill(isDropTarget ? L.ring : L.hairlineFaint).frame(height: 1), alignment: .bottom)
      .contentShape(Rectangle())
      .onTapGesture(count: 2) { TitlebarArea.paneHeaderDoubleClick() }
      .clairContextMenu(terminalKey.map { .terminal(label, key: $0) })
      .onHover { isHovered = $0 }
      .animation(reduceMotion ? nil : .easeOut(duration: Motion.overlayDuration), value: isHovered)
      .onDrag({ onDragStart(); return NSItemProvider(object: NSString(string: "\(id)")) }, preview: { PaneDragPreview(id: id) })
      .onDrop(of: [.text], isTargeted: $isDropTarget) { providers in
        guard let provider = providers.first else { return false }
        provider.loadObject(ofClass: NSString.self) { object, _ in
          guard let fromID = (object as? NSString).flatMap({ Int($0 as String) }) else { return }
          Task { @MainActor in onSwap(fromID, id); onDragEnd() }
        }
        return true
      }
    }
  }

  /// A stack's header (canvas「ペインの重ね」): one 26pt capsule tab per stacked pane in the 34pt header row. The selected tab is
  /// filled (Wash.selected while the frame is focused, Wash.medium otherwise); close shows on the selected or hovered tab.
  /// Each tab is its pane's drag handle; a pane dropped on the row swaps with the selected one, like a single pane's header.
  /// A pane a Mate's request runs in (2026-12-16 owner request): its header and tab wear the Mate's face and name.
  struct PaneMate {
    let project: String
    let color: Color?
    let title: String?
  }

  struct PaneStackHeader: View {
    struct Tab {
      let id: Int
      let label: String
      var mate: PaneMate? = nil
      var provider: String? = nil
      var symbol: String? = nil
      var path: String? = nil
    }
    let tabs: [Tab]
    let selected: Int
    let focused: Bool
    let onSelect: (Int) -> Void
    let onSwap: (Int, Int) -> Void
    /// A tab dropped on another tab of this stack takes its slot (`pane.stack` reorders mates).
    let onReorder: (Int, Int) -> Void
    let onDragStart: (Int) -> Void
    var onDragEnd: () -> Void = {}
    let onClose: (Int) -> Void
    @State private var hovered: Int?
    @State private var isDropTarget = false
    @State private var tabDropTarget: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
      let row = HStack(spacing: 2) {
        ForEach(tabs, id: \.id) { tab($0) }
        Spacer(minLength: 0)
      }.padding(.horizontal, 6)
      // Tabs shrink to 72pt; past that the row scrolls sideways at readable widths. Sized to the pane either way: the
      // row's own minimum used to widen the card over its neighbours in a narrow window (owner, 2026-12-16).
      GeometryReader { g in
        if CGFloat(tabs.count) * 74 + 10 <= g.size.width { row.frame(maxHeight: .infinity) } else {
          HStack(spacing: 0) {
            ScrollViewReader { proxy in
              ScrollView(.horizontal, showsIndicators: false) { row.frame(maxHeight: .infinity) }
                .onChange(of: selected, initial: true) { _, id in proxy.scrollTo(id) }
            }
            allTabs
          }
        }
      }
      .frame(height: 34).frame(minWidth: 0, maxWidth: .infinity).clipped()
      .background { C.canvas.onTapGesture(count: 2) { TitlebarArea.paneHeaderDoubleClick() } }
      .overlay(Rectangle().fill(isDropTarget ? L.ring : L.hairlineFaint).frame(height: 1), alignment: .bottom)
      .animation(reduceMotion ? nil : .easeOut(duration: Motion.overlayDuration), value: hovered)
      .onDrop(of: [.text], isTargeted: $isDropTarget) { providers in
        guard let provider = providers.first else { return false }
        provider.loadObject(ofClass: NSString.self) { object, _ in
          guard let fromID = (object as? NSString).flatMap({ Int($0 as String) }) else { return }
          Task { @MainActor in
            // A mate dropped past the tabs goes last; another pane swaps with the shown one.
            if tabs.contains(where: { $0.id == fromID }) { if let last = tabs.last?.id, last != fromID { onReorder(fromID, last) } }
            else if fromID != selected { onSwap(fromID, selected) }
            onDragEnd()
          }
        }
        return true
      }
    }

    private var allTabs: some View {
      Menu {
        ForEach(tabs, id: \.id) { t in
          Button { onSelect(t.id) } label: {
            if t.id == selected { Label(t.label, systemImage: "checkmark") } else { Text(t.label) }
          }
        }
      } label: {
        Text(verbatim: "\(tabs.count)").font(Typography.font(Typography.chromeStrong)).foregroundStyle(C.textSecondary)
          .padding(.horizontal, 6).frame(minWidth: 22, minHeight: 20).background(W.strong, in: Capsule())
      }
      .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().padding(.horizontal, 6)
      .help(tr("開いているタブ")).accessibilityLabel(tr("開いているタブ")).accessibilityValue("\(tabs.count)")
    }

    private func tab(_ t: Tab) -> some View {
      let on = t.id == selected
      let ink = on && focused ? C.textSecondary : C.textMuted
      return HStack(spacing: 6) {
        Group {
          if let mate = t.mate { MateFace(project: mate.project, color: mate.color, face: .idle, size: 16) }
          else if let provider = t.provider { ProviderBrandIcon(provider: provider, size: 12) }
          else if let symbol = t.symbol { Image(systemName: symbol).font(Typography.font(Typography.micro)) }
          else if let path = t.path { FileIcon.forPath(path).image(size: 11, ink: ink) }
        }.foregroundStyle(ink).frame(width: 14).accessibilityHidden(true)
        Text(t.label).font(Typography.font(Typography.chrome)).fontWeight(on && focused ? .medium : .regular)
          .foregroundStyle(ink).lineLimit(1).truncationMode(.tail).frame(maxWidth: .infinity, alignment: .leading)
        Button { onClose(t.id) } label: {
          Image(systemName: "xmark").font(.system(size: Typography.chromeSize(7.5), weight: .bold)).frame(width: 16, height: 16)
        }.buttonStyle(HoverWashStyle(radius: 8)).foregroundStyle(C.textMuted)
          .help(tr("パネルを閉じる")).accessibilityLabel(tr("パネルを閉じる"))
          .opacity(on || hovered == t.id ? 1 : 0)
      }
      .padding(.leading, 8).padding(.trailing, 3)
      .frame(minWidth: 72, maxWidth: 180).frame(height: 26)
      .background(on ? (focused ? W.selected : W.medium) : hovered == t.id ? W.soft : .clear, in: Capsule())
      .contentShape(Capsule())
      // Same ring as a titlebar tab's reorder target.
      .overlay(Capsule().stroke(tabDropTarget == t.id ? L.ring : .clear, lineWidth: 1))
      .onHover { hovered = $0 ? t.id : hovered == t.id ? nil : hovered }
      .onTapGesture { onSelect(t.id) }
      .onDrag({ onDragStart(t.id); return NSItemProvider(object: NSString(string: "\(t.id)")) }, preview: { PaneDragPreview(id: t.id) })
      .onDrop(of: [.text], isTargeted: Binding(get: { tabDropTarget == t.id }, set: { tabDropTarget = $0 ? t.id : tabDropTarget == t.id ? nil : tabDropTarget })) { providers in
        guard let provider = providers.first else { return false }
        provider.loadObject(ofClass: NSString.self) { object, _ in
          guard let fromID = (object as? NSString).flatMap({ Int($0 as String) }) else { return }
          Task { @MainActor in
            // A mate moves into this slot; any other pane swaps with the shown one, as on the rest of the row.
            if tabs.contains(where: { $0.id == fromID }) { if fromID != t.id { onReorder(fromID, t.id) } }
            else { onSwap(fromID, selected) }
            onDragEnd()
          }
        }
        return true
      }
      .accessibilityElement(children: .contain)
      .accessibilityLabel(t.label)
      .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
      .accessibilityAction { onSelect(t.id) }
    }
  }

  /// `onDrag`'s preview closure runs on every header body update; the window capture (a synchronous
  /// WindowServer round trip) lives in this view's own body so it only runs when a drag renders it.
  private struct PaneDragPreview: View {
    let id: Int

    var body: some View {
        if let shot = ClairGhosttySurfaceView.snapshot(pane: id) {
          let scale = min(1, 360 / max(shot.size.width, 1))
          Image(nsImage: shot).resizable()
            .frame(width: shot.size.width * scale, height: shot.size.height * scale)
            .clipShape(RoundedRectangle(cornerRadius: Radius.card))
            .overlay(RoundedRectangle(cornerRadius: Radius.card).stroke(L.ring, lineWidth: 1))
            .opacity(0.9)
        } else {
        VStack(spacing: 0) {
          Image(systemName: "ellipsis").font(Typography.font(Typography.chrome)).foregroundStyle(C.textMuted)
            .frame(maxWidth: .infinity).frame(height: 24).background(C.canvas)
          Image(systemName: "terminal").font(.system(size: 28, weight: .light)).foregroundStyle(C.textTertiary)
            .frame(maxWidth: .infinity, maxHeight: .infinity).background(C.surface)
        }
        .frame(width: 240, height: 150)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card))
        .overlay(RoundedRectangle(cornerRadius: Radius.card).stroke(L.ring, lineWidth: 1))
        .opacity(0.9)
        }
    }
  }

  /// Drag-time overlay on a pane: highlights the half nearest the cursor where the dragged pane or tab will land,
  /// or, with `onStack`, the whole pane when the cursor is farther than 25% from every edge (stack it here).
  private struct PaneDropZones: View, DropDelegate {
    let onMove: (PaneTree.Edge) -> Void
    let onCancel: () -> Void
    var onStack: (() -> Void)? = nil
    @State private var edge: PaneTree.Edge?
    @State private var center = false
    @State private var size: CGSize = .zero

    var body: some View {
      GeometryReader { g in
        ZStack {
          Color.clear.contentShape(Rectangle()).onTapGesture(perform: onCancel)
          if center {
            RoundedRectangle(cornerRadius: Radius.card)
              .fill(L.ring.opacity(0.18))
              .overlay(RoundedRectangle(cornerRadius: Radius.card).stroke(L.ring, lineWidth: 1.5))
              .overlay {
                Label(tr("重ねる"), systemImage: "square.stack")
                  .font(Typography.font(Typography.chrome)).foregroundStyle(C.textSecondary)
                  .padding(.horizontal, 10).frame(height: 22).background(.regularMaterial, in: Capsule())
              }
              .padding(4)
              .allowsHitTesting(false)
          } else if let edge {
            let side = edge == .left || edge == .right
            RoundedRectangle(cornerRadius: Radius.card)
              .fill(L.ring.opacity(0.18))
              .overlay(RoundedRectangle(cornerRadius: Radius.card).stroke(L.ring, lineWidth: 1.5))
              .padding(4)
              .frame(width: side ? g.size.width / 2 : g.size.width, height: side ? g.size.height : g.size.height / 2)
              .frame(maxWidth: .infinity, maxHeight: .infinity,
                     alignment: [.left: .leading, .right: .trailing, .top: .top, .bottom: .bottom][edge]!)
              .allowsHitTesting(false)
          }
        }
        .onAppear { size = g.size }
        .onChange(of: g.size) { size = $0 }
      }
      .onDrop(of: [.text], delegate: self)
    }

    private func nearest(_ p: CGPoint) -> PaneTree.Edge {
      guard size.width > 0, size.height > 0 else { return .right }
      let x = p.x / size.width, y = p.y / size.height
      return [(PaneTree.Edge.left, x), (.right, 1 - x), (.top, y), (.bottom, 1 - y)].min { $0.1 < $1.1 }!.0
    }

    private func isCenter(_ p: CGPoint) -> Bool {
      guard onStack != nil, size.width > 0, size.height > 0 else { return false }
      let x = p.x / size.width, y = p.y / size.height
      return (0.25...0.75).contains(x) && (0.25...0.75).contains(y)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
      center = isCenter(info.location); edge = nearest(info.location)
      return DropProposal(operation: .move)
    }
    func dropExited(info: DropInfo) { edge = nil; center = false }
    func performDrop(info: DropInfo) -> Bool {
      if isCenter(info.location), let onStack { onStack() } else { onMove(nearest(info.location)) }
      edge = nil; center = false
      return true
    }
  }

  /// AppKit strip over a pane divider: resize cursor, and a drag that keeps going over the panes either side.
  /// The drag only moves a line; the size is applied once, on release (owner, 2026-12-22: laying out a thread, an
  /// editor or a terminal again on every mouse move made the drag heavy).
  struct SplitHandle: NSViewRepresentable {
    let horizontal: Bool
    let ratio: Double
    let total: CGFloat
    /// Where the line stops; `onRatio` never gets a value outside.
    var limits: ClosedRange<Double> = PaneTree.ratioRange
    /// Called once per drag, on release.
    let onRatio: (Double) -> Void
    /// Double-click: pane dividers equalize the layout (undoes `focusExpand` or a manual drag).
    var onDoubleClick: () -> Void = {}

    final class Handle: NSView {
      var parent: SplitHandle!
      private var start: (point: NSPoint, ratio: Double)?
      private var dragged: Double?
      /// On the content view's layer, over the panes' own layers (Metal terminals included), without joining the view tree.
      private(set) var line: CALayer?
      override var mouseDownCanMoveWindow: Bool { false }
      override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
      override func resetCursorRects() { addCursorRect(bounds, cursor: parent.horizontal ? .resizeLeftRight : .resizeUpDown) }
      override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 { start = nil; parent.onDoubleClick(); return }
        start = (event.locationInWindow, parent.ratio)
      }
      override func mouseDragged(with event: NSEvent) {
        guard let start, parent.total > 0 else { return }
        let p = event.locationInWindow
        let delta = parent.horizontal ? p.x - start.point.x : start.point.y - p.y  // window y grows upward
        let ratio = min(max(start.ratio + Double(delta / parent.total), parent.limits.lowerBound), parent.limits.upperBound)
        dragged = ratio
        moveLine(by: CGFloat(ratio - start.ratio) * parent.total)
      }
      override func mouseUp(with event: NSEvent) {
        let ratio = dragged
        endDrag()
        if let ratio { parent.onRatio(ratio) }
      }
      /// The divider went away under the drag (its pane closed): nothing to apply.
      override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil { endDrag() }
      }
      private func endDrag() { start = nil; dragged = nil; line?.removeFromSuperlayer(); line = nil }
      private func moveLine(by offset: CGFloat) {
        guard let content = window?.contentView, let host = content.layer else { return }
        let r = convert(bounds, to: content)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let line = self.line ?? CALayer()
        if self.line == nil {
          line.backgroundColor = NSColor(L.ring).cgColor
          line.zPosition = 1000
          host.addSublayer(line)
          self.line = line
        }
        line.frame = parent.horizontal
          ? CGRect(x: r.midX + offset - 1, y: r.minY, width: 2, height: r.height)
          : CGRect(x: r.minX, y: r.midY + (content.isFlipped ? offset : -offset) - 1, width: r.width, height: 2)
      }
    }

    func makeNSView(context: Context) -> Handle { let v = Handle(); v.parent = self; return v }
    func updateNSView(_ v: Handle, context: Context) {
      let flipped = v.parent?.horizontal != horizontal
      v.parent = self
      if flipped { v.window?.invalidateCursorRects(for: v) }
    }
  }

  /// Every pane closed: a quiet centre with the ways back in.
  private struct PaneView: View {
    let node: PaneTree.Node
    let focused: Int
    let launches: [Int: AgentLaunch]
    let project: String
    let onFocus: (Int) -> Void
    let onFacts: (Int, Int, Int?, (title: String, body: String)?) -> Void
    let onTitle: (Int, String) -> Void
    /// A terminal pane's live title (OSC 0/2, e.g. what `claude` is doing); a chat pane's first request.
    let title: (Int) -> String
    /// The agent running in a terminal pane (its header shows the provider's icon).
    var provider: (Int) -> String? = { _ in nil }
    /// The Mate whose request runs in a terminal pane (`todo.run`): its tab wears the Mate's face and name.
    var mate: (Int) -> PaneMate? = { _ in nil }
    let onRatio: (Int, Double) -> Void
    let editor: EditorPane
    /// The editor pane showing the active diff tab instead of its file, and that diff.
    var diff: (pane: Int, view: AnyView)? = nil
    /// ADR-0036: a chat pane's view, by pane id.
    var chat: (Int) -> AnyView = { _ in AnyView(EmptyView()) }
    let run: (String, CommandInput) -> Void
    /// Pane whose header handle is being dragged; other panes show edge drop zones meanwhile.
    @Binding var dragging: Int?
    /// File tab being dragged from the titlebar; editor panes show edge drop zones meanwhile.
    @Binding var draggingTab: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    /// The pane just before a divider names it (`PaneTree.setRatio`).
    private func lastLeaf(_ n: PaneTree.Node) -> Int {
      switch n {
      case .leaf(let id, _): return id
      case .split(_, _, _, let b): return lastLeaf(b)
      case .stack(_, let panes): return lastLeaf(panes.last!)
      }
    }

    @ViewBuilder
    private func parts(_ axis: PaneTree.Axis, _ total: CGFloat, _ a: PaneTree.Node, _ b: PaneTree.Node, ratio: Double) -> some View {
      let h = axis == .horizontal
      PaneView(node: a, focused: focused, launches: launches, project: project, onFocus: onFocus, onFacts: onFacts, onTitle: onTitle, title: title, provider: provider, mate: mate, onRatio: onRatio, editor: editor, diff: diff, chat: chat, run: run, dragging: $dragging, draggingTab: $draggingTab)
        .frame(width: h ? total * ratio : nil, height: h ? nil : total * ratio)
      // The wallpaper shows between pane cards.
      Color.clear.frame(width: h ? DesignTokens.Glass.inset : nil, height: h ? nil : DesignTokens.Glass.inset)
      PaneView(node: b, focused: focused, launches: launches, project: project, onFocus: onFocus, onFacts: onFacts, onTitle: onTitle, title: title, provider: provider, mate: mate, onRatio: onRatio, editor: editor, diff: diff, chat: chat, run: run, dragging: $dragging, draggingTab: $draggingTab)
    }

    /// What a pane's header or stack tab shows: a title and the identity icon (agent brand, SF Symbol, or file icon).
    private func identity(_ id: Int, _ kind: PaneKind) -> PaneStackHeader.Tab {
      switch kind {
      case .preview:
        let path = editor.previews[id] ?? editor.path
        return .init(id: id, label: path.map { ($0 as NSString).lastPathComponent } ?? title(id), path: path)
      case .terminal:
        if let m = mate(id) { return .init(id: id, label: "\(Mate.name(m.project)) · \(m.title ?? title(id))", mate: m) }
        return .init(id: id, label: title(id), provider: provider(id), symbol: "terminal")
      case .chat: return .init(id: id, label: title(id), provider: AgentHistory.Provider.claude.rawValue, symbol: "bubble.left.and.bubble.right")
      case .editor:
        let path = editor.editorFiles[id] ?? editor.path
        if let path, AgentHistory.id(tab: path) != nil { return .init(id: id, label: tr("チャット履歴"), symbol: "bubble.left.and.bubble.right") }
        return .init(id: id, label: path.map { ($0 as NSString).lastPathComponent } ?? tr("エディタ"), symbol: path == nil ? "doc" : nil, path: path)
      case .graph: return .init(id: id, label: tr("コミットグラフ"), symbol: "arrow.triangle.branch")
      case .mate: return .init(id: id, label: title(id), mate: mate(id))
      }
    }

    private func close(_ id: Int) { run("pane.focus", ["id": .int(id)]); run("pane.close", [:]) }

    var body: some View {
      switch node {
      case .leaf(let id, let kind): card(id, kind, stack: nil)
      case .stack(let selected, let panes):
        let members = panes.compactMap { n -> (id: Int, kind: PaneKind)? in if case .leaf(let i, let k) = n { (i, k) } else { nil } }
        card(selected, members.first { $0.id == selected }?.kind ?? .terminal, stack: members)
      case .split(let axis, let ratio, let a, let b):
        split(axis, ratio, a, b)
      }
    }

    /// One pane card. A stacked pane's header is the stack's tab row (only the selected pane is drawn).
    @ViewBuilder
    private func card(_ id: Int, _ kind: PaneKind, stack: [(id: Int, kind: PaneKind)]?) -> some View {
      // An editor showing a file gets the pane header (file name; its breadcrumb sits below). The home screen, a diff
      // (DiffView has its own header) and virtual tabs (browser, history, proposal) keep their own chrome.
      let file = (editor.editorFiles[id] ?? editor.path).flatMap { FileBrowser.isVirtualTab($0) ? nil : $0 }
      let header = kind == .editor ? file != nil && diff?.pane != id : kind != .graph && kind != .mate  // a conversation's own header names it, drags it and closes it
        VStack(spacing: 0) {
          if let stack {
            PaneStackHeader(
              tabs: stack.map { identity($0.id, $0.kind) }, selected: id, focused: id == focused,
              onSelect: { onFocus($0) },
              onSwap: { run("pane.swap", ["idA": .int($0), "idB": .int($1)]) },
              onReorder: { run("pane.stack", ["id": .int($0), "target": .int($1)]) },
              onDragStart: { dragging = $0 }, onDragEnd: { dragging = nil },
              onClose: close)
          } else if header {
            let tab = identity(id, kind)
            PaneHeaderView(
              id: id, label: tab.label, mate: tab.mate, provider: tab.provider, symbol: tab.symbol, path: tab.path,
              focused: id == focused,
              terminalKey: kind == .terminal ? ClairWorkbenchStore.terminalKey(root: project, pane: id) : nil,
              onSwap: { run("pane.swap", ["idA": .int($0), "idB": .int($1)]) },
              onDragStart: { dragging = id }, onDragEnd: { dragging = nil },
              onClose: { close(id) })
          }
          ZStack {
            C.surface
            if kind == .terminal { ClairGhosttySurface(launch: launches[id].map { ($0.command, $0.cwd) } ?? (project.hasPrefix("/") ? ("", project) : nil), pane: id, sessionKey: ClairWorkbenchStore.terminalKey(root: project, pane: id), focused: id == focused, onFocus: { if id != focused { onFocus(id) } }, onFacts: { onFacts(id, $0, $1, $2) }, onTitle: { onTitle(id, $0) }, onOpenFile: { path, line, column in
              var input: CommandInput = ["path": .string(path)]
              if let line { input["line"] = .int(line) }
              if let column { input["column"] = .int(column) }
              run("file.open", input)
            }).id(ClairWorkbenchStore.terminalKey(root: project, pane: id)) }  // one surface per terminal leaf, attached to the daemon shell keyed by project#pane; .id rebuilds it on a project switch (updateNSView never re-attaches)
            else if kind == .graph { CommitGraphPane(root: project) }
            else if kind == .chat || kind == .mate { chat(id) }
            // A Mate's file (`mate.preview`): drawn as in the thread's own column. An HTML tool is also an absolute path.
            else if kind == .preview, let path = editor.previews[id], path.hasPrefix("/"), !HTMLTools.isTool(path) {
              MateArtifactView(path: path, openInEditor: { run("file.open", ["path": .string(path)]) }).id(path)
            }
            else if kind == .preview, let path = editor.previews[id] ?? editor.path, TableFile.separator(path) != nil { TablePane(buffers: editor.buffers, path: path, onEdit: editor.onEdit, pane: id) }
            else if kind == .preview, let path = editor.previews[id] ?? editor.path, path.lowercased().hasSuffix(".html") || path.lowercased().hasSuffix(".htm") { HTMLPreviewPane(buffers: editor.buffers, root: editor.root, path: path, pane: id, reload: editor.previewReloads[id] ?? 0, onFocus: { if id != focused { onFocus(id) } }) }
            else if kind == .preview { MarkdownPreviewPane(buffers: editor.buffers, root: editor.root, path: editor.previews[id] ?? editor.path,
              fontSize: editor.previewFontSize, pane: id) }
            else if let diff, diff.pane == id { diff.view }
            else { editor.inPane(id, focused: id == focused, onFocus: { if id != focused { onFocus(id) } }) }
            if kind == .terminal { TerminalFindBar(pane: id).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing) }
            // A tab dragged out of this pane's own stack splits it beside its stack mates (no stacking onto itself).
            let mate = stack.flatMap { s in s.contains { $0.id == dragging } ? s.first { $0.id != dragging }?.id : nil }
            if let from = dragging, from != id || mate != nil {
              PaneDropZones(
                onMove: { edge in
                  run("pane.move", ["id": .int(from), "target": .int(mate ?? id), "edge": .string(edge.rawValue)])
                  dragging = nil
                },
                onCancel: { dragging = nil },
                onStack: mate != nil ? nil : {
                  run("pane.stack", ["id": .int(from), "target": .int(id)])
                  dragging = nil
                })
            } else if kind == .editor, let tab = draggingTab {
              // Only editors: a tab dropped on a terminal still types its path there (ADR-0025).
              PaneDropZones { edge in
                run("tab.split", ["path": .string(tab), "target": .int(id), "edge": .string(edge.rawValue)])
                draggingTab = nil
              } onCancel: { draggingTab = nil }
            }
          }
          // Dim an unfocused terminal's body only; its header keeps full strength (owner trial 2026-12-07, may revert).
          // Editor, preview and chat panes stay fully legible even when another pane is focused.
          .opacity(kind == .editor || kind == .preview || kind == .chat || kind == .mate || id == focused ? 1 : 0.75)
        }
        .paneCard(focused: id == focused)
        .overlay { if kind == .editor || kind == .terminal { SettingsInspectOutline(kind: kind == .editor ? .editor : .terminal) } }
        // A split focuses the new pane, so the focused leaf fades in when it appears.
        // ponytail: the tree re-renders on split, so this keys off focus, not "is new".
        .opacity(shown || id != focused || reduceMotion ? 1 : 0)
        .onAppear { withAnimation(.easeOut(duration: Motion.screenDuration)) { shown = true } }
        // Simultaneous, so a click on selectable text or a button inside the pane (a history chat's bubbles) still focuses it.
        .simultaneousGesture(TapGesture().onEnded { if id != focused { onFocus(id) } })
    }

    private func split(_ axis: PaneTree.Axis, _ ratio: Double, _ a: PaneTree.Node, _ b: PaneTree.Node) -> some View {
        GeometryReader { g in
          let h = axis == .horizontal
          let total = h ? g.size.width : g.size.height
          ZStack(alignment: .topLeading) {
            if h {
              HStack(spacing: 0) { parts(axis, total, a, b, ratio: ratio) }
            } else {
              VStack(spacing: 0) { parts(axis, total, a, b, ratio: ratio) }
            }
            // Drawn after both panes so it sits above their terminal/editor NSViews, which otherwise take the drag.
            let at = total * ratio + 0.5
            SplitHandle(horizontal: h, ratio: ratio, total: total, onRatio: { onRatio(lastLeaf(a), $0) }, onDoubleClick: { run("pane.equalize", [:]) })
              .frame(width: h ? 7 : g.size.width, height: h ? g.size.height : 7)
              .position(x: h ? at : g.size.width / 2, y: h ? g.size.height / 2 : at)
          }
        }
    }
  }

  /// Lets banners show while Clair is frontmost (the "Clair が前面のときも通知" toggle and the test button).
  final class ClairNotificationPresenter: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let shared = ClairNotificationPresenter()
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
      done([.banner, .sound])
    }
  }
#endif

/// The board's editor-column tabs are 200pt wide; the tab column fills its width with them, or shows icons only while folded.
enum TabWidth { case fixed, fill, icon }
private struct TabWidthKey: EnvironmentKey { static let defaultValue = TabWidth.fixed }
extension EnvironmentValues {
  var clairTabWidth: TabWidth {
    get { self[TabWidthKey.self] }
    set { self[TabWidthKey.self] = newValue }
  }
  /// Set while a tab sits inside an always-shown agent card: the card owns the hover, so the tab paints no wash of its own.
  @Entry var clairTabCardHovered: Bool? = nil
}
