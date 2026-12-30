#if os(macOS)
  import ClairShared
  import AppKit
  import ClairDesignSystem
  import ClairEditorCore
  import ClairEditorLanguage
  import ClairEditorView
  import ClairWorkspace
  import Observation
  import SwiftUI

  private typealias C = DesignTokens.Color
  private typealias L = DesignTokens.Line

  /// Settings › エディタ › 表示. A change rebuilds the editor view (its font is fixed at init).
  struct EditorStyle: Hashable {
    var family = ""
    var size: CGFloat = 12
    var lineNumbers = true
    var showWhitespace = false
    var minimap = true

    /// An uninstalled family falls back to the system monospaced font.
    var font: NSFont {
      (family.isEmpty ? nil : NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: size))
        ?? .monospacedSystemFont(ofSize: size, weight: .regular)
    }
    /// Mock editor: 12px on 19px rows; other sizes keep that ratio.
    var lineHeight: CGFloat { (size * 19 / 12).rounded() }
    /// Mock: a 54px number column at 12px beside the breakpoint column; hidden numbers leave room for fold markers.
    var gutterWidth: CGFloat { (lineNumbers ? (54 * size / 12).rounded() : 14) + ClairEditorView.breakpointColumnWidth }
  }

  struct EditorBlame: Sendable, Equatable {
    let author: String
    let summary: String
  }

  /// Reads one complete working-tree blame off the UI thread. The result is published atomically.
  private enum EditorBlameLoader {
    static func load(root: String, path: String) -> [EditorBlame]? {
      let process = Process()
      process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
      process.currentDirectoryURL = URL(fileURLWithPath: root)
      process.arguments = ["-c", "core.quotePath=false", "blame", "--line-porcelain", "--", path]
      let pipe = Pipe()
      process.standardOutput = pipe
      process.standardError = FileHandle.nullDevice
      do { try process.run() } catch { return nil }

      var result: [EditorBlame] = []
      var author = ""
      var summary = ""
      var pending = Data()
      while !Task<Never, Never>.isCancelled {
        let chunk = pipe.fileHandleForReading.readData(ofLength: 64 * 1024)
        if chunk.isEmpty { break }
        pending.append(chunk)
        var start = pending.startIndex
        while let newline = pending[start...].firstIndex(of: 10) {
          let line = String(decoding: pending[start..<newline], as: UTF8.self)
          if line.hasPrefix("author ") { author = String(line.dropFirst(7)) }
          else if line.hasPrefix("summary ") { summary = String(line.dropFirst(8)) }
          else if line.hasPrefix("\t") { result.append(EditorBlame(author: author, summary: summary)) }
          start = pending.index(after: newline)
        }
        pending.removeSubrange(..<start)
      }
      if Task<Never, Never>.isCancelled { process.terminate() }
      process.waitUntilExit()
      return process.terminationStatus == 0 && !Task<Never, Never>.isCancelled ? result : nil
    }
  }

  /// E11: one `SyntaxHighlighter` per open file, off the main thread.
  /// `SyntaxHighlighter`/`SyntaxParser` are not `Sendable` (see
  /// `SyntaxParser`'s doc comment — "keep one instance on its owning
  /// actor"), so this actor, not `EditorBuffers` itself, is what actually
  /// owns them; `EditorBuffers` only holds Sendable results and cancellable
  /// `Task` handles. `INV-PERF-005`: every call here either returns fast or
  /// is wrapped by its `EditorBuffers` caller in a `Task` that a file
  /// switch/close cancels (`dropHighlights`); a language with no vendored
  /// grammar (`EditorLanguageID.detect` returns nil) or a query that fails
  /// to compile degrades to empty highlights, never a crash or a stuck
  /// loading state.
  actor SyntaxHighlightActor {
    private var highlighters: [String: SyntaxHighlighter] = [:]

    func drop(_ path: String) { highlighters.removeValue(forKey: path) }

    /// Full parse, for a freshly opened file. `nil`/empty covers both "no
    /// vendored grammar for this extension" and "grammar/query failed to
    /// build" — either way the file still opens, just colorless.
    func reset(_ path: String, language id: EditorLanguageID?, snapshot: TextSnapshot) -> SyntaxResult {
      guard let id, let highlighter = try? SyntaxHighlighter(languageID: id)
      else { return SyntaxResult(spans: [], folds: [], revision: snapshot.revision) }
      highlighters[path] = highlighter
      let spans = (try? highlighter.reset(to: snapshot)) ?? []
      return SyntaxResult(spans: spans + highlighter.bracketSpans, folds: highlighter.foldRanges, revision: snapshot.revision)
    }

    /// Differential reparse (`SyntaxParser.update`, never a from-scratch
    /// reparse on keystroke). Returns `nil` when there is no highlighter yet
    /// for `path` (undetected language, or racing ahead of the first
    /// `reset`) so the caller knows to leave whatever it already has alone.
    func update(
      _ path: String, edits: [TextEdit], oldSnapshot: TextSnapshot, newSnapshot: TextSnapshot
    ) -> SyntaxResult? {
      guard let highlighter = highlighters[path],
        let spans = try? highlighter.update(edits: edits, oldSnapshot: oldSnapshot, newSnapshot: newSnapshot)
      else { return nil }
      return SyntaxResult(spans: spans + highlighter.bracketSpans, folds: highlighter.foldRanges, revision: newSnapshot.revision)
    }
  }

  /// One parse's highlights and E13 fold candidates, tagged with the revision they describe.
  struct SyntaxResult: Sendable {
    let spans: [EditorHighlightSpan]
    let folds: [TextUTF8Range]
    let revision: TextRevision

    /// Paints the result; fold candidates only land on the revision they were computed for
    /// (`INV-REV-004` — a stale one would fold the wrong lines; the view maps the old set meanwhile).
    @MainActor func apply(to view: ClairEditorView?) {
      guard let view else { return }
      view.highlights = spans
      if view.snapshot.revision == revision { view.foldRanges = folds }
    }
  }

  /// U05: open editor buffers. Owned by the workbench store; the store drops a
  /// path when the disk changed under it (principle 8: the unsaved buffer is discarded, not merged).
  /// Keyed by tab path (`WorkbenchState.tabPath`): a file's absolute path, so buffers of several Projects never mix.
  @MainActor @Observable public final class EditorBuffers {
    /// The file behind `path`; a relative one is under `root`.
    nonisolated static func file(_ path: String, _ root: String) -> String { path.hasPrefix("/") ? path : root + "/" + path }

    public enum Load: @unchecked Sendable { case ready(EditorTransactionManager), image(NSImage), failed(String) }

    private var loads: [String: Load] = [:]
    private var revisions: [String: Int] = [:]
    /// ⌘F / ⌥⌘F: the open find bar. `nonce` changes on every request so a repeat ⌘F refocuses the field.
    struct FindRequest: Equatable { let path: String; var seed: String?; var replace: Bool; var nonce: Int }
    var find: FindRequest?
    func showFind(_ path: String, replace: Bool) {
      let seed = view(path).flatMap { v in
        v.selection.selections.first.flatMap { $0.isEmpty ? nil : try? v.snapshot.text(in: $0.range) }
      }.flatMap { $0.contains("\n") ? nil : $0 }
      find = FindRequest(path: path, seed: seed, replace: replace, nonce: (find?.nonce ?? 0) + 1)
    }
    /// 1-based caret of each open file (status bar Ln/Col); grapheme columns.
    private(set) var caret: [String: (line: Int, col: Int)] = [:]
    private(set) var blame: [String: [EditorBlame]] = [:]
    private var blameTasks: [String: Task<Void, Never>] = [:]

    func startBlame(_ path: String, root: String, snapshot: TextSnapshot) {
      guard blame[path] == nil, blameTasks[path] == nil else { return }
      let rev = snapshot.revision
      blameTasks[path] = Task { [weak self] in
        let worker = Task.detached(priority: .utility) { EditorBlameLoader.load(root: root, path: path) }
        let result = await withTaskCancellationHandler(operation: { await worker.value }, onCancel: { worker.cancel() })
        guard let self, !Task.isCancelled else { return }
        self.blameTasks[path] = nil
        // A completed file-wide result only belongs to the exact content revision opened above.
        guard case .ready(let manager) = self.loads[path], manager.buffer.snapshot.revision == rev,
          let result, result.count == snapshot.lineCount || result.count == snapshot.lineCount - 1 else { return }
        self.blame[path] = result
      }
    }

    func dropBlame(_ path: String) {
      blameTasks.removeValue(forKey: path)?.cancel()
      blame[path] = nil
    }

    func setCaret(_ path: String, _ sel: TextSelectionSet, in snapshot: TextSnapshot) {
      guard let head = sel.selections.first?.head,
        let p = try? snapshot.position(at: head, columnUnit: GraphemeUnit.self, rounding: .down)
      else { return }
      caret[path] = (p.line.value + 1, p.column.value + 1)
      // Status bar "N 文字選択": grapheme count and lines spanned, O(log n) per selection.
      var chars = 0, lines = 0
      for s in sel.selections where !s.isEmpty {
        guard let a = try? snapshot.position(at: s.range.lowerBound, columnUnit: GraphemeUnit.self, rounding: .down),
          let b = try? snapshot.position(at: s.range.upperBound, columnUnit: GraphemeUnit.self, rounding: .down),
          let ga = try? snapshot.convert(s.range.lowerBound, to: GraphemeUnit.self, rounding: .down),
          let gb = try? snapshot.convert(s.range.upperBound, to: GraphemeUnit.self, rounding: .down) else { continue }
        chars += gb.value - ga.value
        lines += b.line.value - a.line.value + 1
      }
      selected[path] = chars > 0 ? (chars, lines) : nil
    }
    private(set) var selected: [String: (chars: Int, lines: Int)] = [:]

    /// The file's line ending, judged by its first line break; nil for a single-line file.
    func lineEnding(_ path: String) -> TextLineEnding? {
      guard case .ready(let m) = loads[path] else { return nil }
      return try? m.buffer.snapshot.line(at: TextLineIndex(0)).ending
    }

    /// Rewrites every CRLF / LF break to `target` as one undoable edit through the open view.
    func convertLineEndings(_ path: String, to target: TextLineEnding) {
      guard let view = view(path) else { return }
      let snapshot = view.snapshot
      let replacement = target == .crlf ? "\r\n" : "\n"
      let edits = (0..<snapshot.lineCount).compactMap { i -> TextEdit? in
        guard let line = try? snapshot.line(at: TextLineIndex(i)), let e = line.ending,
          e == .lf || e == .crlf, e != target else { return nil }
        return TextEdit(range: line.terminatorRange, replacement: replacement)
      }
      if !edits.isEmpty { view.onCommitEdits?(edits) }
    }
    /// Search-hit jump target (1-based line, 0-based UTF-16 column, -1 selects the line); `nonce` makes a repeat jump to the same line still fire.
    private(set) var reveal: (path: String, line: Int, column: Int, nonce: Int)?
    /// Above this the file is refused rather than loaded whole (large-file paths are E10's scope).
    /// Spec §5.9: the canonical `10mb` fixture must open, and it is written in whole lines, so it lands a
    /// few bytes past 10 MiB — keep real headroom rather than an exact 10 MiB edge.
    nonisolated static let maxBytes = 16 * 1024 * 1024

    /// E15: bumped on every edit/undo so the Markdown preview re-renders the unsaved buffer.
    private(set) var edits: [String: Int] = [:]
    /// E15: first visible editor line (0-based) per file, for the preview's scroll sync.
    private(set) var topLine: [String: Int] = [:]
    func edited(_ path: String) { edits[path, default: 0] += 1 }
    func scrolled(_ path: String, to line: Int) { if topLine[path] != line { topLine[path] = line } }

    func reveal(_ path: String, line: Int, column: Int = 0) { reveal = (path, line, column, (reveal?.nonce ?? 0) + 1) }

    func isOpen(_ path: String) -> Bool { if case .ready = loads[path] { true } else { false } }

    /// Bumped on drop so the surface rebuilds even when the path is unchanged.
    func revision(_ path: String) -> Int { revisions[path, default: 0] }

    func load(_ path: String, root: String) -> Load {
      if let l = loads[path] { return l }
      let file = Self.file(path, root)
      stamps[path] = Stamp(file)
      let l = Self.read(file)
      loads[path] = l
      return l
    }

    /// ⌘N: an empty buffer with no file behind it yet.
    func openEmpty(_ path: String) {
      guard loads[path] == nil, let buffer = try? TextBuffer() else { return }
      loads[path] = .ready(EditorTransactionManager(buffer: buffer, selection: TextSelectionSet(cursor: UTF8Offset(0))))
    }

    /// Rebuilds the surface from the buffer after it was changed outside the view (a review suggestion applied).
    func refresh(_ path: String) { revisions[path, default: 0] += 1 }

    /// The file's language changed (status bar): re-highlight and reopen it on the new language's server.
    func relanguage(_ path: String) {
      if let open = languagePaths.removeValue(forKey: path) { language.close(open.path, root: open.root) }
      dropHighlights([path])
      refresh(path)
    }

    /// Reopens every buffer whose server is one of `executables` (after a restart or a new override).
    func relanguageServed(by executables: Set<String>) {
      for (rel, open) in languagePaths {
        if let exe = EditorLanguageID.detect(path: open.path)?.languageServer?.executable, executables.contains(exe) { relanguage(rel) }
      }
    }

    func drop(_ paths: Set<String>) {
      for path in paths {
        dropBlame(path)
        let hadLoad = loads.removeValue(forKey: path) != nil
        let pending = loading.removeValue(forKey: path)
        pending?.task.cancel()
        if hadLoad || pending != nil { revisions[path, default: 0] += 1 }
        if let open = languagePaths.removeValue(forKey: path) { language.close(open.path, root: open.root) }
        savedFolds[path] = nil; stamps[path] = nil
      }
      dropHighlights(paths)
    }

    // MARK: - E12 language servers

    let language = LanguageServices()
    /// Buffers open on a language server: relative path → (absolute path, root).
    private var languagePaths: [String: (path: String, root: String)] = [:]

    /// Opens (or resyncs) the buffer on its language server and routes its diagnostics into `view`.
    func attachLanguage(_ path: String, root: String, snapshot: TextSnapshot, view: ClairEditorView) {
      let absolute = Self.file(path, root)
      languagePaths[path] = (absolute, root)
      language.attach(absolute, root: root, snapshot: snapshot) { [weak view] revision, spans in
        // `INV-REV-004`: diagnostics for any other revision are dropped; the view already rebased the old ones.
        guard let view, view.snapshot.revision == revision else { return }
        view.diagnostics = spans
      }
    }

    // MARK: - E11 syntax highlighting

    private let syntax = SyntaxHighlightActor()
    /// Paths whose first (`reset`) highlight parse hasn't finished yet. A
    /// freshly opened file's `ProgressView` overlay (`EditorPane.body`) keys
    /// off this so its first paint doesn't flash from colorless to colored
    /// (dogfood review, 2026-09-22) — only the *initial* parse shows it;
    /// per-keystroke `updateHighlights` never touches this set.
    private(set) var highlightsLoading: Set<String> = []
    private var highlightTasks: [String: Task<Void, Never>] = [:]

    /// Kicks off the background initial parse for a freshly opened file.
    /// Cancellable (`INV-PERF-005`): superseded by a second call for the
    /// same path only if the first was already dropped, and `dropHighlights`
    /// cancels it outright on file switch/close. `onSpans` lands back on the
    /// main actor (this method is itself `@MainActor`-isolated, and `Task {
    /// }` inherits that isolation around its `await`) and only ever assigns
    /// `ClairEditorView.highlights` — an attribute overlay that never calls
    /// through `EditorTransactionManager`, so it cannot advance the content
    /// revision (`INV-REV-002`).
    /// Latest parse per path and every live view of it: split editors show the same file, so a
    /// result (initial or from an edit in either pane) paints all of them, and a new split starts colored.
    private var syntaxResults: [String: SyntaxResult] = [:]
    private var syntaxViews: [String: [WeakView]] = [:]

    private func publish(_ path: String, _ result: SyntaxResult) {
      syntaxResults[path] = result
      syntaxViews[path] = syntaxViews[path]?.filter { $0.view != nil }
      for v in syntaxViews[path] ?? [] { result.apply(to: v.view) }
    }

    /// Replays an edit committed in `source` into the other split views of `path` (they share the buffer).
    func mirror(_ path: String, from source: ClairEditorView, _ edits: [TextEdit], old: TextSnapshot, new: TextSnapshot) {
      let sorted = edits.sorted { $0.range.lowerBound.value < $1.range.lowerBound.value }
      for case let view? in (syntaxViews[path] ?? []).map(\.view) where view !== source && view.snapshot.revision == old.revision {
        view.applyEdits(edits, oldSnapshot: old, newSnapshot: new, selection: view.selection.mapped(through: sorted))
      }
    }

    func startHighlighting(_ path: String, root: String, manager: EditorTransactionManager, view: ClairEditorView) {
      syntaxViews[path, default: []].append(WeakView(view: view))
      if let cached = syntaxResults[path], cached.revision == manager.buffer.snapshot.revision { cached.apply(to: view) }
      guard highlightTasks[path] == nil, syntaxResults[path] == nil else { return }
      highlightsLoading.insert(path)
      let snapshot = manager.buffer.snapshot
      let syntax = self.syntax
      let language = EditorLanguageID.detect(path: path)
      highlightTasks[path] = Task { [weak self] in
        let result = await syntax.reset(path, language: language, snapshot: snapshot)
        guard !Task.isCancelled else { return }
        self?.publish(path, result)
        self?.highlightsLoading.remove(path)
        self?.highlightTasks.removeValue(forKey: path)
      }
    }

    /// Differential reparse after one committed edit. Same attribute-only
    /// guarantee as `startHighlighting`: `onSpans` only ever reaches
    /// `view.highlights`, never `manager`.
    func updateHighlights(_ path: String, edits: [TextEdit], oldSnapshot: TextSnapshot, newSnapshot: TextSnapshot) {
      let syntax = self.syntax
      Task { [weak self] in
        guard let result = await syntax.update(path, edits: edits, oldSnapshot: oldSnapshot, newSnapshot: newSnapshot)
        else { return }
        guard !Task.isCancelled else { return }
        self?.publish(path, result)
      }
    }

    // MARK: - E13 folding

    /// Folds per path with the revision they were last valid at, so a rebuilt view (tab switch) restores them.
    private var savedFolds: [String: (revision: TextRevision, folds: [TextUTF8Range])] = [:]
    private var views: [String: WeakView] = [:]
    private struct WeakView { weak var view: ClairEditorView? }

    /// The live editor view of `path`, for commands that act on its caret (fold/unfold).
    func view(_ path: String) -> ClairEditorView? { views[path]?.view }

    /// The language features (hover, rename, code actions, signature help) of `path`'s live view.
    @ObservationIgnored private var featureControllers: [String: WeakFeatures] = [:]
    private struct WeakFeatures { weak var controller: LanguageFeatures? }
    func attachFeatures(_ path: String, _ controller: LanguageFeatures) { featureControllers[path] = WeakFeatures(controller: controller) }
    /// Types a request into the active Project's agent; set by the workbench store.
    @ObservationIgnored var onAskAgent: ((String) -> Void)?
    /// Files Git reports as unmerged in the active Project; their editors show the conflict bar.
    var conflictedPaths: Set<String> = []
    /// Saves a conflicted file and stages it (`git add`), marking it resolved; set by the workbench store.
    @ObservationIgnored var onMarkResolved: ((String) -> Void)?
    @ObservationIgnored private var conflictCache: [String: (revision: TextRevision, conflicts: [MergeConflict])] = [:]

    /// The conflict blocks of an open conflicted file, parsed once per revision.
    func conflicts(_ path: String) -> [MergeConflict] {
      guard conflictedPaths.contains(path), case .ready(let m)? = loads[path] else { return [] }
      let snapshot = m.buffer.snapshot
      if let cached = conflictCache[path], cached.revision == snapshot.revision { return cached.conflicts }
      let found = MergeConflict.parse(snapshot.string())
      conflictCache[path] = (snapshot.revision, found)
      return found
    }
    func features(_ path: String) -> LanguageFeatures? { featureControllers[path]?.controller }

    func attachFolds(_ path: String, view: ClairEditorView) {
      views[path] = WeakView(view: view)
      if let saved = savedFolds[path], saved.revision == view.snapshot.revision { view.folds = saved.folds }
      view.onFoldsChange = { [weak self, weak view] folds in
        guard let view else { return }
        self?.savedFolds[path] = (view.snapshot.revision, folds)
      }
    }

    private func dropHighlights(_ paths: Set<String>) {
      for path in paths {
        highlightTasks.removeValue(forKey: path)?.cancel()
        highlightsLoading.remove(path)
        syntaxResults[path] = nil
      }
      let syntax = self.syntax
      Task { for path in paths { await syntax.drop(path) } }
    }

    /// Invalidates every clean cached or in-flight file after an operation may have replaced the
    /// working tree. Closed tabs remain cached for fast reopen, so limiting this to visible tabs
    /// would let a branch switch resurrect content from the previous branch.
    func dropAll(except preserved: Set<String>) {
      drop(Set(loads.keys).union(loading.keys).subtracting(preserved))
    }

    /// Which version of a file on disk a buffer was read from or last written to.
    struct Stamp: Equatable {
      let file: String, modified: Date?, size: Int?
      init(_ file: String) {
        let v = try? URL(fileURLWithPath: file).resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
        self.file = file; modified = v?.contentModificationDate; size = v?.fileSize
      }
    }
    @ObservationIgnored private var stamps: [String: Stamp] = [:]

    /// Buffers whose file changed on disk since they were read or saved. The file watcher sees only the folder chosen on
    /// the left, and an agent may be writing in any other one.
    func changedOnDisk(_ paths: [String]? = nil) -> Set<String> {
      Set((paths ?? Array(loads.keys)).filter { path in
        guard let was = stamps[path], case .ready(let m)? = loads[path] else { return false }
        let now = Stamp(was.file)
        guard now != was else { return false }
        if FileManager.default.contents(atPath: was.file) == Data(m.buffer.snapshot.string().utf8) { stamps[path] = now; return false }
        return true
      })
    }

    /// `path` was just written from its buffer.
    func written(_ path: String, root: String) { stamps[path] = Stamp(Self.file(path, root)) }

    private struct PendingLoad {
      let id: Int
      let task: Task<(Load, Stamp)?, Never>
    }
    private var loading: [String: PendingLoad] = [:]
    private var loadID = 0

    /// Already-read buffer, or nil while it still has to be read (see `prefetch`).
    func peek(_ path: String) -> Load? { loads[path] }

    /// Reads and parses off the main thread so a tab switch never blocks on I/O. A drop while the read is in
    /// flight bumps the revision and the stale result is discarded.
    func prefetch(_ path: String, root: String) async {
      while loads[path] == nil, !Task.isCancelled {
        let rev = revision(path)
        let pending: PendingLoad
        if let existing = loading[path] {
          pending = existing
        } else {
          loadID += 1
          let worker = Task.detached(priority: .userInitiated) { () -> (Load, Stamp)? in
            guard !Task.isCancelled else { return nil }
            let file = Self.file(path, root)
            let stamp = Stamp(file)  // before the read, so a write during it counts as a change
            let load = Self.read(file)
            return Task.isCancelled ? nil : (load, stamp)
          }
          pending = PendingLoad(id: loadID, task: worker)
          loading[path] = pending
        }
        let load = await withTaskCancellationHandler(
          operation: { await pending.task.value },
          onCancel: { pending.task.cancel() })
        if loading[path]?.id == pending.id { loading.removeValue(forKey: path) }
        guard !Task.isCancelled else { return }
        guard let load else { continue }
        if revision(path) == rev, loads[path] == nil { loads[path] = load.0; stamps[path] = load.1 }
      }
    }

    func save(_ path: String, root: String) throws {
      guard case .ready(let m) = loads[path] else { return }
      try m.buffer.snapshot.string().write(toFile: Self.file(path, root), atomically: true, encoding: .utf8)
      written(path, root: root)
      dropBlame(path)
      startBlame(path, root: root, snapshot: m.buffer.snapshot)
    }

    nonisolated private static func read(_ full: String) -> Load {
      guard let data = FileManager.default.contents(atPath: full) else { return .failed(tr("ファイルを読み込めません。")) }
      guard data.count <= maxBytes else { return .failed(tr("%@ MiB を超えるファイルは開けません。", maxBytes >> 20)) }
      guard let text = String(data: data, encoding: .utf8), let buffer = try? TextBuffer(text) else {
        // Text wins first, so SVG stays editable; only non-text bytes AppKit can decode show as an image.
        if let image = NSImage(data: data) { return .image(image) }
        return .failed(tr("UTF-8 のテキストではないため開けません。"))
      }
      return .ready(EditorTransactionManager(buffer: buffer, selection: TextSelectionSet(cursor: UTF8Offset(0))))
    }
  }

  /// The editor leaf of the pane tree: the active tab's file, or an explicit empty / error state.
  struct EditorPane: View {
    let buffers: EditorBuffers
    /// The folder a file works in (`WorkbenchState.home`): Git, its language server and the breadcrumb are of that one.
    var folder: (String) -> String?
    /// Its name, first in the breadcrumb, when that is not the folder chosen on the left (ADR-0046).
    var repository: (String) -> String? = { _ in nil }
    var path: String?
    var focused = false
    var onFocus: (() -> Void)? = nil
    var softWrap = false
    var style = EditorStyle()
    /// Settings → Markdown プレビュー, passed through to `MarkdownPreviewPane`.
    var previewFontSize: Double = 13
    var debugLine: Int? = nil
    var debugBreakpoints: Set<Int> = []
    var onToggleDebugBreakpoint: ((Int) -> Void)? = nil
    /// E17: ⌘-click on a definition link / F12. nil (the diff review editor) disables both.
    var onDefinition: (() -> Void)? = nil
    /// ⌘⇧V: switches a Markdown file between rendered and code, else opens the CSV / HTML preview pane. The corner
    /// button shows while this editor is focused (always on a rendered Markdown file).
    var onPreview: (() -> Void)? = nil
    /// Markdown files shown as code (`WorkbenchState.markdownSource`); the rest are drawn rendered.
    var markdownSource: Set<String> = []
    /// The pane this editor fills, for ⌘F in a rendered Markdown file (`PaneFind`).
    var pane: Int? = nil
    let onEdit: (String) -> Void
    let onCaret: (String, TextSelectionSet, TextSnapshot) -> Void
    /// Preview pane id → the file it shows (`WorkbenchState.previews`).
    var previews: [Int: String] = [:]
    /// The previews that show a Mate's file (`WorkbenchState.artifacts`).
    var artifacts: Set<Int> = []
    /// Preview pane id → reload count (`WorkbenchState.previewReloads`).
    var previewReloads: [Int: Int] = [:]
    /// Split editor pane id → the file it keeps showing (`WorkbenchState.editorFiles`); other editors show `path`.
    var editorFiles: [Int: String] = [:]
    /// Pane id → its own font size (⌘= / ⌘- in that pane, `WorkbenchState.fontZoom`); other panes use `style.size`.
    var paneFontSizes: [Int: CGFloat] = [:]
    /// Shortcut rows for the home screen shown while no file is open; empty keeps the plain note.
    var home: [HomeView.Row] = []
    /// Renders a history chat tab (`AgentHistory.tabPath`) by chat id.
    var history: ((String) -> AnyView)? = nil
    /// Renders a tab that is not a file (a file browser, a proposal); nil for a file path.
    var custom: ((String) -> AnyView?)? = nil
    @State private var copiedAt: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
      content.overlay(alignment: .top) { copiedToast }
        .animation(reduceMotion ? nil : .easeOut(duration: Motion.overlayDuration), value: copiedAt)
    }

    @ViewBuilder private var content: some View {
      if let path, let view = custom?(path) {
        view
      } else if let path, let id = AgentHistory.id(tab: path), let history {
        history(id)
      } else if let path, let root = folder(path) {
        switch buffers.peek(path) {
        case nil:
          // Instant feedback while the file is read and roped in the background.
          VStack(spacing: 0) {
            breadcrumb(path, root)
            Text("Loading...").frame(maxWidth: .infinity, maxHeight: .infinity).background(C.canvas)
          }.task(id: path) { await buffers.prefetch(path, root: root) }
        case .ready(let m)?:
          VStack(spacing: 0) {
            breadcrumb(path, root)
            if buffers.conflictedPaths.contains(path) {
              let _ = buffers.edits[path]  // re-read the conflicts after every edit
              ConflictBar(buffers: buffers, path: path, conflicts: buffers.conflicts(path))
            }
            if MarkdownPreview.isMarkdown(path), !markdownSource.contains(path) {
              MarkdownPreviewPane(buffers: buffers, root: root, path: path, fontSize: previewFontSize, pane: pane)
                .overlay(alignment: .topTrailing) {
                  if let onPreview, pane.map({ PaneFind.shared.open[$0] == nil }) ?? true {
                    Button(action: onPreview) { Image(systemName: "chevron.left.forwardslash.chevron.right") }
                      .buttonStyle(.borderless).help(tr("コードを表示 (⌘⇧V)")).accessibilityLabel(tr("コードを表示"))
                      .padding(8)
                  }
                }
            } else {
              ZStack(alignment: .topTrailing) {
                EditorSurface(
                  manager: m, buffers: buffers, root: root, path: path, softWrap: softWrap, style: style, focused: focused,
                  onFocus: onFocus,
                  blame: selectedBlame(path, manager: m),
                  debugLine: debugLine, debugBreakpoints: debugBreakpoints, onToggleDebugBreakpoint: onToggleDebugBreakpoint,
                  onDefinition: onDefinition,
                  onCaret: { onCaret(path, $0, m.buffer.snapshot) },
                  reveal: buffers.reveal?.path == path ? buffers.reveal : nil, onEdit: { onEdit(path) }
                ).id("\(path)#\(buffers.revision(path))#\(style)")
                // E11 dogfood review (2026-09-22): a small corner spinner while
                // the file's *initial* highlight parse is in flight, so a big
                // file doesn't flash from colorless to colored — never shown
                // again after this file's first parse, incremental updates on
                // keystroke are fast enough (BUDGET-OP-100) to need nothing.
                if focused, let request = buffers.find, request.path == path {
                  EditorFindBar(buffers: buffers, path: path, request: request)
                } else if buffers.highlightsLoading.contains(path) {
                  ProgressView().controlSize(.small).padding(8)
                } else if focused, let onPreview, MarkdownPreview.isMarkdown(path) || TableFile.separator(path) != nil || path.lowercased().hasSuffix(".html") || path.lowercased().hasSuffix(".htm") {
                  let md = MarkdownPreview.isMarkdown(path)
                  Button(action: onPreview) { Image(systemName: "eye") }
                    .buttonStyle(.borderless).help(tr(md ? "プレビューを表示 (⌘⇧V)" : "プレビューを開く (⌘⇧V)"))
                    .accessibilityLabel(tr(md ? "プレビューを表示" : "プレビューを開く"))
                    .padding(8)
                }
              }
            }
          }
        case .image(let image)?:
          VStack(spacing: 0) {
            breadcrumb(path, root)
            ImagePreview(image: image, label: path.split(separator: "/").last.map(String.init) ?? path, onFocus: onFocus).id(path)
          }
        case .failed(let message)?: note(message)
        }
      } else if home.isEmpty {
        note(tr("ファイルを選択してください。"))
      } else {
        HomeView(shortcuts: home)
      }
    }

    func inPane(_ id: Int, focused: Bool, onFocus: @escaping () -> Void) -> EditorPane {
      var pane = self
      if let file = editorFiles[id], file != path {
        // The debugger marks belong to the active file.
        pane.path = file; pane.debugLine = nil; pane.debugBreakpoints = []
      }
      if let size = paneFontSizes[id] { pane.style.size = size }
      pane.focused = focused
      pane.onFocus = onFocus
      pane.pane = id
      return pane
    }

    private func selectedBlame(_ path: String, manager: EditorTransactionManager) -> (line: Int, text: String)? {
      guard let lines = buffers.blame[path] else { return nil }
      let initial = manager.selection.selections.first.flatMap {
        try? manager.buffer.snapshot.position(at: $0.head, columnUnit: UTF8Unit.self, rounding: .down).line.value + 1
      }
      guard let line = buffers.caret[path]?.line ?? initial,
        lines.indices.contains(line - 1) else { return nil }
      let info = lines[line - 1]
      return (line - 1, String("\(info.author) · \(info.summary)".prefix(160)))
    }

    /// Mock `PathBreadcrumb`: 24px, directory parts quiet, the file name semibold.
    private func breadcrumb(_ tab: String, _ root: String) -> some View {
      let path = tab.hasPrefix("/") ? WorkbenchFiles.relative(tab, from: root) : tab
      let parts = path.split(separator: "/").map(String.init)
      return HStack(spacing: 4) {
        // Hover washes the path; a click copies it and confirms with a toast.
        Button { copy(path); copiedAt = .now } label: {
          HStack(spacing: 4) {
            if let name = repository(tab) { Text(name).font(Typography.font(Typography.detail)).foregroundStyle(C.textQuiet).lineLimit(1) }
            ForEach(Array(parts.enumerated()), id: \.offset) { i, part in
              if i > 0 || repository(tab) != nil { Text("›").font(Typography.font(Typography.detail)).foregroundStyle(C.textQuiet) }
              Text(part).font(Typography.font(i == parts.count - 1 ? Typography.detailStrong : Typography.detail))
                .foregroundStyle(i == parts.count - 1 ? C.textPrimary : C.textQuiet).lineLimit(1)
            }
          }.padding(.horizontal, 4).padding(.vertical, 2)  // off the scale
        }
        .buttonStyle(.hoverWash).padding(.leading, -4)
        .help(tr("クリックで相対パスをコピー")).accessibilityLabel(tr("相対パスをコピー"))
        Spacer(minLength: 0)
        if let onPreview, TableFile.separator(path) != nil {
          Button(action: onPreview) { Image(systemName: "tablecells").font(Typography.font(Typography.detail)) }
            .buttonStyle(.borderless).foregroundStyle(C.textQuiet)
            .help(tr("表で編集 (⌘⇧V)")).accessibilityLabel(tr("表エディタを開く"))
        }
      }.padding(.horizontal, 12).frame(height: 24).background(C.canvas)
    }

    /// The breadcrumb's "copied" toast, under the 24px row; fades after 1.5s.
    @ViewBuilder private var copiedToast: some View {
      if copiedAt != nil {
        Text(tr("パスをコピーしました")).font(Typography.font(Typography.detail)).foregroundStyle(C.textPrimary)
          .padding(.horizontal, 8).padding(.vertical, 4)
          .sheetSurface()
          .padding(.top, 32).transition(.opacity)
          .task(id: copiedAt) {
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { copiedAt = nil }
          }
      }
    }

    private func copy(_ s: String) {
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString(s, forType: .string)
    }

    private func note(_ s: String) -> some View {
      Text(s).font(Typography.font(Typography.detail)).foregroundStyle(C.textQuiet)
    }
  }

  /// The first screen of a Project with no file open: the Clair mark over its command shortcuts, centred.
  struct HomeView: View {
    /// A clickable command row: clicking runs it, the same as pressing `keys`.
    typealias Row = (title: String, keys: String, run: () -> Void)
    let shortcuts: [Row]
    // The app icon's four rounded squares on a 20×20 grid (x, y, w, h), in its three blues: TL / TR+BL / BR.
    private static let mark: [(CGRect, Color)] = [
      (CGRect(x: 0, y: 0, width: 10, height: 10), Color(red: 0.18, green: 0.62, blue: 1)),
      (CGRect(x: 13, y: 0, width: 7, height: 6), Color(red: 0.05, green: 0.47, blue: 0.85)),
      (CGRect(x: 0, y: 14, width: 7, height: 6), Color(red: 0.05, green: 0.47, blue: 0.85)),
      (CGRect(x: 10, y: 10, width: 10, height: 10), Color(red: 0.41, green: 0.77, blue: 1)),
    ]

    var body: some View {
      VStack(spacing: 24) {
        Canvas { ctx, size in
          let u = size.width / 20
          for (r, color) in Self.mark {
            let rect = CGRect(x: r.minX * u, y: r.minY * u, width: r.width * u, height: r.height * u)
            ctx.fill(Path(roundedRect: rect, cornerRadius: min(rect.width, rect.height) * 0.22, style: .continuous), with: .color(color))
          }
        }
        .frame(width: 88, height: 88).accessibilityHidden(true)
        VStack(spacing: 0) {
          ForEach(shortcuts, id: \.title) { s in
            Button(action: s.run) {
              HStack(spacing: 24) {
                Text(s.title).frame(width: 150, alignment: .trailing)
                Text(s.keys).frame(width: 60, alignment: .leading).foregroundStyle(C.textQuiet)
              }.padding(.horizontal, 12).padding(.vertical, 4)
            }.buttonStyle(.hoverWash)
          }
        }
        .font(Typography.font(Typography.detail)).foregroundStyle(C.textQuiet)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(C.canvas)
    }
  }

  /// U05: overlay scroller with no track; only the knob is drawn, squarer than AppKit's pill, in Clair text tokens.
  /// Shared by the editor and SwiftUI scroll views (`.clairScroller()`).
  final class ClairScroller: NSScroller {
    override class var isCompatibleWithOverlayScrollers: Bool { true }
    // Half of AppKit's thickness, so the hit area matches the thin knob.
    override class func scrollerWidth(for controlSize: NSControl.ControlSize, scrollerStyle: NSScroller.Style) -> CGFloat {
      super.scrollerWidth(for: controlSize, scrollerStyle: scrollerStyle) / 2
    }
    override func drawKnobSlot(in slotRect: NSRect, highlight flag: Bool) {}
    /// Keeps the knob clear of the glass panel's rounded corners (18pt radius), which it otherwise runs under.
    static let endPad: CGFloat = 10
    override func drawKnob() {
      let k = rect(for: .knob), b = bounds, pad = Self.endPad
      // A slim pill held `endPad` off each end: shifted (not clipped) so its length still reads as the proportion.
      // Across the bar it goes by our own width: macOS 27 lays the knob out for AppKit's full one, half outside the bar.
      var r: CGRect
      if k.height > k.width {
        r = CGRect(x: b.minX + 2, y: k.minY, width: b.width - 4, height: k.height)
        r.size.height = min(r.height, b.height - 2 * pad)
        r.origin.y = min(max(r.minY, b.minY + pad), b.maxY - pad - r.height)
      } else {
        r = CGRect(x: k.minX, y: b.minY + 2, width: k.width, height: b.height - 4)
        r.size.width = min(r.width, b.width - 2 * pad)
        r.origin.x = min(max(r.minX, b.minX + pad), b.maxX - pad - r.width)
      }
      guard r.width > 0, r.height > 0 else { return }
      let radius = min(r.width, r.height) / 2
      NSColor(hitPart == .knob ? C.textPrimary : C.textQuiet).withAlphaComponent(hitPart == .knob ? 0.7 : 0.4).setFill()
      NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).fill()
    }
  }

  /// Swaps the enclosing SwiftUI `ScrollView`'s AppKit scrollers for `ClairScroller`.
  private struct ClairScrollerInstaller: NSViewRepresentable {
    final class Probe: NSView {
      private var style: NSKeyValueObservation?
      override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let scroll = enclosingScrollView, !(scroll.verticalScroller is ClairScroller) else { return }
        scroll.scrollerStyle = .overlay; scroll.autohidesScrollers = true
        scroll.verticalScroller = ClairScroller(); scroll.horizontalScroller = ClairScroller()
        // AppKit puts the system's style back when that changes; with a mouse it is the one that never hides.
        style = scroll.observe(\.scrollerStyle) { scroll, _ in
          MainActor.assumeIsolated { if scroll.scrollerStyle != .overlay { scroll.scrollerStyle = .overlay } }
        }
      }
    }
    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ nsView: Probe, context: Context) {}
  }

  extension View {
    /// Apply to the content inside a `ScrollView`; on the `ScrollView` itself it finds nothing and the system's bars stay.
    func clairScroller() -> some View { background(ClairScrollerInstaller()) }
  }

  private struct EditorSurface: NSViewRepresentable {
    let manager: EditorTransactionManager
    let buffers: EditorBuffers
    let root: String
    let path: String
    let softWrap: Bool
    let style: EditorStyle
    let focused: Bool
    let onFocus: (() -> Void)?
    let blame: (line: Int, text: String)?
    let debugLine: Int?
    let debugBreakpoints: Set<Int>
    let onToggleDebugBreakpoint: ((Int) -> Void)?
    let onDefinition: (() -> Void)?
    let onCaret: (TextSelectionSet) -> Void
    let reveal: (path: String, line: Int, column: Int, nonce: Int)?
    let onEdit: () -> Void

    final class Coordinator {
      var nonce = 0
      var completion: CompletionController?
      var features: LanguageFeatures?
      var wasFocused = false
    }
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> EditorMinimapHost {
      let scroll = NSScrollView()
      scroll.hasVerticalScroller = true; scroll.hasHorizontalScroller = true
      scroll.scrollerStyle = .overlay; scroll.autohidesScrollers = true
      scroll.verticalScroller = ClairScroller(); scroll.horizontalScroller = ClairScroller()
      scroll.drawsBackground = true; scroll.backgroundColor = NSColor(C.canvas)
      // Mock editor: One Dark on the canvas colour; font, rows and gutter follow `style` (mock default 12px on 19px rows).
      let view = ClairEditorView(
        snapshot: manager.buffer.snapshot, selection: manager.selection, font: style.font, lineHeight: style.lineHeight)
      view.background = NSColor(C.canvas); view.textColor = NSColor(C.code)
      // Derived colours resolve per draw (NSColor(name:)), so they follow the colour scheme (E18).
      func resolved(_ make: @escaping () -> NSColor) -> NSColor {
        NSColor(name: nil) { a in var c = NSColor.clear; a.performAsCurrentDrawingAppearance { c = make().usingColorSpace(.sRGB) ?? make() }; return c }
      }
      view.caretColor = resolved { NSColor(C.textPrimary).blended(withFraction: 0.9, of: NSColor(C.debugBlue)) ?? NSColor(C.textPrimary) }
      view.selectionColor = resolved { NSColor(C.debugBlue).withAlphaComponent(0.3) }
      view.gutterWidth = style.gutterWidth; view.showsLineNumbers = style.lineNumbers; view.showsWhitespace = style.showWhitespace
      view.lineNumberColor = NSColor(C.lineNumber); view.currentLineNumberColor = NSColor(C.textQuiet)
      view.blameAnnotation = blame; view.blameColor = NSColor(C.textQuiet)
      view.debugStoppedLine = debugLine; view.debugBreakpoints = debugBreakpoints
      view.debugLineColor = NSColor(C.debugBlue).withAlphaComponent(0.14)
      view.debugBreakpointColor = NSColor(C.danger)
      view.onToggleBreakpoint = onToggleDebugBreakpoint
      view.onFocus = onFocus
      let completion = CompletionController(language: buffers.language, path: EditorBuffers.file(path, root), root: root)
      completion.view = view
      context.coordinator.completion = completion
      let features = LanguageFeatures(
        language: buffers.language, path: EditorBuffers.file(path, root), root: root, askAgent: { [buffers] in buffers.onAskAgent?($0) })
      features.view = view
      context.coordinator.features = features
      buffers.attachFeatures(path, features)
      view.keyInterceptor = { [weak completion, weak features] event in
        if features?.handle(event) == true { return true }
        return completion?.handle(event) ?? false
      }
      view.onPointerOffset = { [weak features] in features?.pointer(at: $0) }
      view.onCommitEdits = { [weak view, manager, onEdit, buffers, path, root, weak completion, weak features] edits in
        guard let view else { return }
        let old = manager.buffer.snapshot
        guard let new = try? manager.apply(edits) else { return }
        view.applyEdits(edits, oldSnapshot: old, newSnapshot: new, selection: manager.selection)
        buffers.mirror(path, from: view, edits, old: old, new: new)
        buffers.dropBlame(path)
        buffers.edited(path)
        onEdit()
        // E12: the server sees the same incremental edit, in order, then the list refilters.
        buffers.language.change(EditorBuffers.file(path, root), root: root, edits: edits, old: old, new: new)
        completion?.didEdit(edits)
        features?.didEdit(edits)
        // E11: background differential reparse; never blocks this closure,
        // never touches `manager` (INV-REV-002 — see `updateHighlights`'s
        // doc comment).
        buffers.updateHighlights(path, edits: edits, oldSnapshot: old, newSnapshot: new)
      }
      let replay: (Bool) -> Void = { [weak view, manager, onEdit, onCaret, buffers, path, root, weak completion, weak features] redo in
        guard let view else { return }
        let old = manager.buffer.snapshot
        guard let new = try? (redo ? manager.redo() : manager.undo()) else { return }
        let edits = manager.lastCommittedEdits
        view.applyEdits(edits, oldSnapshot: old, newSnapshot: new, selection: manager.selection)
        buffers.mirror(path, from: view, edits, old: old, new: new)
        buffers.dropBlame(path)
        buffers.edited(path)
        onEdit()
        onCaret(manager.selection)
        buffers.language.change(EditorBuffers.file(path, root), root: root, edits: edits, old: old, new: new)
        completion?.didEdit(edits)
        features?.didEdit(edits)
        buffers.updateHighlights(path, edits: edits, oldSnapshot: old, newSnapshot: new)
      }
      view.onUndo = { replay(false) }
      view.onRedo = { replay(true) }
      view.onSelectionChange = { [weak manager, onCaret, weak completion, weak features] in
        manager?.setSelection($0); onCaret($0); completion?.didMoveCaret(); features?.didMoveCaret()
      }
      if let onDefinition {
        view.onGoToDefinition = onDefinition
        // E17: underline the ⌘-hovered word only once the server confirms it has a definition.
        view.onDefinitionHover = { [weak view, buffers, path, root] word in
          guard let word else { return }
          Task { @MainActor in
            let found = await buffers.language.definition(EditorBuffers.file(path, root), root: root, at: word.lowerBound)
            guard let view, view.definitionHover == word, found?.isEmpty == false else { return }
            view.definitionLink = word
          }
        }
      }
      view.onTopLineChange = { [buffers, path] in buffers.scrolled(path, to: $0) }
      scroll.documentView = view
      // A rebuild (format on save, an external refresh) keeps the scroll position instead of jumping to the top.
      if let top = buffers.topLine[path], top > 0 {
        DispatchQueue.main.async { [weak view] in view?.scroll(toTopLine: top) }
      }
      // E11: kick off this file's initial background highlight parse once,
      // when its `ClairEditorView` is first created.
      buffers.startHighlighting(path, root: root, manager: manager, view: view)
      buffers.startBlame(path, root: root, snapshot: manager.buffer.snapshot)
      view.softWrap = softWrap
      scroll.hasHorizontalScroller = !softWrap
      buffers.attachFolds(path, view: view)
      buffers.attachLanguage(path, root: root, snapshot: manager.buffer.snapshot, view: view)
      context.coordinator.wasFocused = focused
      if focused { DispatchQueue.main.async { [weak view] in
        guard let view, let window = view.window else { return }
        window.makeFirstResponder(view)
      } }
      let host = EditorMinimapHost(scroll: scroll)
      host.showsMinimap = style.minimap
      return host
    }

    func updateNSView(_ host: EditorMinimapHost, context: Context) {
      let scroll = host.scroll
      let becameFocused = focused && !context.coordinator.wasFocused
      context.coordinator.wasFocused = focused
      if becameFocused, let view = scroll.documentView as? ClairEditorView {
        DispatchQueue.main.async { [weak view] in
          guard let view, let window = view.window else { return }
          window.makeFirstResponder(view)
        }
      }
      if let view = scroll.documentView as? ClairEditorView {
        view.onFocus = onFocus
        view.blameAnnotation = blame
        view.debugStoppedLine = debugLine
        view.debugBreakpoints = debugBreakpoints
        view.onToggleBreakpoint = onToggleDebugBreakpoint
      }
      if let view = scroll.documentView as? ClairEditorView, view.softWrap != softWrap {
        view.softWrap = softWrap
        scroll.hasHorizontalScroller = !softWrap
      }
      guard let r = reveal, r.nonce != context.coordinator.nonce, let view = scroll.documentView as? ClairEditorView else { return }
      context.coordinator.nonce = r.nonce
      DispatchQueue.main.async { view.reveal(line: r.line - 1, utf16Column: r.column) }  // after the new view is laid out and in a window
    }
  }

  /// Above a conflicted file's editor: how many conflict blocks remain, a way to step through them, and the choices
  /// for the block at (or after) the caret. Each choice is one undoable edit; "解決済みにする" saves and stages the file.
  struct ConflictBar: View {
    let buffers: EditorBuffers
    let path: String
    let conflicts: [MergeConflict]

    /// The block the caret is in, else the next one below it, else the first.
    private var current: Int? {
      guard !conflicts.isEmpty else { return nil }
      let line = (buffers.caret[path]?.line ?? 1) - 1
      return conflicts.firstIndex { $0.endLine >= line } ?? 0
    }

    var body: some View {
      HStack(spacing: 8) {
        Image(systemName: "arrow.triangle.merge").font(Typography.font(Typography.detail)).foregroundStyle(C.attention)
        if conflicts.isEmpty {
          Text(tr("競合はすべて解決されました")).foregroundStyle(C.textQuiet)
        } else {
          Text(tr("競合 %@ 件", conflicts.count)).foregroundStyle(C.textQuiet)
          ForEach([-1, 1], id: \.self) { d in
            Button { step(d) } label: { Image(systemName: d < 0 ? "chevron.up" : "chevron.down") }
              .buttonStyle(.hoverWash).foregroundStyle(C.textQuiet).help(d < 0 ? tr("前の競合") : tr("次の競合"))
          }
          if let i = current {
            let c = conflicts[i]
            Button(c.oursLabel.isEmpty ? tr("現在の変更") : tr("現在 (%@)", c.oursLabel)) { resolve(c, .ours) }.buttonStyle(.hoverWash)
            Button(c.theirsLabel.isEmpty ? tr("取り込む変更") : tr("取り込み (%@)", c.theirsLabel)) { resolve(c, .theirs) }.buttonStyle(.hoverWash)
            Button(tr("両方")) { resolve(c, .both) }.buttonStyle(.hoverWash)
          }
        }
        Spacer(minLength: 8)
        if !conflicts.isEmpty {
          Button(tr("Agent で解決")) { buffers.onAskAgent?(tr("@%@ の merge conflict を解決してください。", path)) }
            .buttonStyle(.hoverWash).foregroundStyle(C.textQuiet)
        }
        Button(tr("解決済みにする")) { buffers.onMarkResolved?(path) }
          .buttonStyle(.hoverWash).foregroundStyle(conflicts.isEmpty ? C.textPrimary : C.textQuiet)
          .disabled(!conflicts.isEmpty).help(tr("保存して git add します"))
      }
      .font(Typography.font(Typography.detail)).lineLimit(1)
      .padding(.horizontal, 12).frame(height: RowHeight.control)
      .background(C.attention.opacity(0.08))
      .overlay(alignment: .bottom) { Rectangle().fill(DesignTokens.Line.separator).frame(height: 1) }
      .accessibilityElement(children: .contain).accessibilityLabel(tr("マージ競合"))
    }

    private func step(_ d: Int) {
      guard let i = current, let view = buffers.view(path) else { return }
      let line = (buffers.caret[path]?.line ?? 1) - 1
      let inside = conflicts[i].startLine <= line && line <= conflicts[i].endLine
      let next = d > 0 ? (inside ? i + 1 : i) : i - 1
      let target = conflicts[(next % conflicts.count + conflicts.count) % conflicts.count]
      view.reveal(line: target.startLine, utf16Column: 0)
      view.window?.makeFirstResponder(view)
    }

    /// Replaces the block's lines (markers included) with the chosen side; an empty choice also drops the line break.
    private func resolve(_ c: MergeConflict, _ choice: MergeConflict.Choice) {
      guard let view = buffers.view(path), let first = try? view.snapshot.line(at: TextLineIndex(c.startLine)),
        let last = try? view.snapshot.line(at: TextLineIndex(c.endLine))
      else { return }
      let lines = c.resolution(choice)
      let range = lines.isEmpty
        ? TextUTF8Range(first.contentRange.lowerBound, last.terminatorRange.upperBound)
        : TextUTF8Range(first.contentRange.lowerBound, last.contentRange.upperBound)
      view.onCommitEdits?([TextEdit(range: range, replacement: lines.joined(separator: "\n"))])
    }
  }
#endif
