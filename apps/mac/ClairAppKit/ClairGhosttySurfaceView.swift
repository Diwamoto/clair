import ClairDaemonKit
import ClairDesignSystem
import ClairShared
import ClairGhostty
import ClairTerminal
import ClairWorkspace
import Foundation

#if os(macOS)
  import AppKit
  import SwiftUI

  /// The macOS Ghostty surface (T03): a real `NSView` backed, when
  /// libghostty is vendored (`scripts/ghostty.sh vendor`), by a real
  /// `ghostty_app_t`/`ghostty_surface_t` retained for this view's entire
  /// lifetime (not just one run-loop turn — see `GhosttyAppHandle
  /// .retainSurface`, added by this task specifically because
  /// `withApp`/`withSurface`'s closure scope cannot span a view's
  /// keystrokes-and-resizes-over-time lifetime). That real surface spawns
  /// and owns its own child shell process — it does not use this view's
  /// `ClairLocalShellSession`, which stays only as the pre-vendor/
  /// pre-window fallback local shell (see `ClairGhosttyABI`'s header
  /// comment: libghostty owns the PTY for surfaces it creates, there is no
  /// entry point to feed it externally-produced bytes).
  ///
  /// Keyboard, mouse, selection/copy, paste, scrollback, and font/DPI
  /// resize are all forwarded to the real surface via the `ghostty_surface_
  /// key/text/mouse_*/set_focus/set_content_scale/has_selection/
  /// read_selection` subset this task pinned (`clair_ghostty_abi.h`).
  /// Glyph rendering itself is never implemented here: libghostty attaches
  /// its own Metal-backed layer directly to the `NSView` pointer handed to
  /// `ghostty_surface_new` (confirmed by reading the vendored macOS app's
  /// source — no `CAMetalLayer`/`makeBackingLayer` glue exists on the Swift
  /// side at all), so this view's own `draw(_:)` — the pre-vendor status
  /// placeholder — steps aside entirely once a real surface is live.
  public final class ClairGhosttySurfaceView: NSView {
    /// T09: nil in the product. The GUI never owns a PTY; the daemon does, and the real
    /// surface runs `clair attach`. Only tests and the pre-vendor placeholder inject one.
    public let session: ClairLocalShellSession?
    private var font: NSFont
    private var metrics: ClairGhosttyCellMetrics
    private var selectionRect: CGRect?
    private var scrollbackOffset: UInt64 = 0
    private var lastReportedError: String?
    private var status: ClairGhosttyStatus
    private var ghosttyApp: GhosttyAppHandle?
    private var ghosttySurface: GhosttySurfaceHandle?
    private var pollTimer: Timer?
    private var pollSequence: UInt = 0
    private var markedText = ""
    private var markedSelection = NSRange(location: 0, length: 0)
    private var interpretingKey = false
    private var committedText: String?
    /// Keys whose press the input method consumed (⏎ that commits 「？」): their release is not sent either, or a
    /// kitty-keyboard TUI such as Claude Code reads the lone ⏎ release as Enter.
    private var imeSwallowed: Set<UInt16> = []

    private let launch: (command: String, cwd: String)?

    public init(
      session: ClairLocalShellSession? = nil,
      launch: (command: String, cwd: String)? = nil,
      font: NSFont = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
    ) {
      self.session = session
      self.launch = launch
      self.font = font
      self.metrics = ClairGhosttyCellMetrics.measuring(font: font, contentScale: 1)
      self.status = ClairGhosttyStatus(isVendored: false, activationError: nil)
      super.init(frame: .zero)
      wantsLayer = true
      registerForDraggedTypes([.fileURL])
      Self.live.add(self)
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) {
      fatalError("ClairGhosttySurfaceView does not support coder-based restoration")
    }

    /// Safety net for `teardownGhosttySurface()`: that method only runs
    /// from `viewDidMoveToWindow()` when `window` becomes `nil`, but
    /// AppKit does not guarantee a subview always gets that call before
    /// deallocating — a window can be closed without its subviews being
    /// explicitly `removeFromSuperview()`-ed first. Without this, a real
    /// spawned shell process and a 30Hz repeating `Timer` would outlive
    /// every reference to this view. `isolated deinit`: this class is
    /// implicitly `@MainActor` (it stores `@MainActor` `GhosttyAppHandle`/
    /// `GhosttySurfaceHandle` properties), and a plain `deinit` runs
    /// `nonisolated` regardless, so it cannot touch main-actor-isolated
    /// state directly — `Timer` also is not `Sendable`, so even handing
    /// the properties off to a detached `Task` from a nonisolated deinit
    /// does not type-check. `isolated deinit` instead runs the body itself
    /// on the main actor (hopping there first if deinitialization is
    /// triggered off-actor), so this can call `teardownGhosttySurface()`
    /// exactly as any other main-actor method on this view would.
    isolated deinit {
      teardownGhosttySurface()
    }

    public override var acceptsFirstResponder: Bool { true }
    public override var isFlipped: Bool { true }

    public override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      guard window != nil else {
        // A kept surface stays live off-screen (Project switch), so its drawn screen survives the round trip.
        if let keptKey, Self.kept[keptKey] === self { return }
        teardownGhosttySurface()
        return
      }
      status = ClairGhosttyStatus.current()
      if ghosttySurface == nil, status.isVendored, status.activationError == nil {
        createGhosttySurface()
      }
      // Only start the local-shell fallback PTY when no real surface took
      // over — a real surface spawns and owns its own child process, so
      // starting this one too would leave two live shells for one view.
      if ghosttySurface == nil, let session, !session.isRunning {
        do { try session.start() } catch {
          lastReportedError = String(describing: error)
        }
      }
      recomputeMetrics()
      startPollTimerIfNeeded()
      // Only the store's focused pane takes the keyboard; every surface grabbing it on mount
      // left the last-mounted pane typing while another one looked active.
      if wantsFocus { window?.makeFirstResponder(self) }
    }

    /// U06: the store's focused pane is the one source of truth. A click lands on this NSView
    /// (SwiftUI's tap gesture never sees it), so report it; a store focus change moves the keyboard here.
    public var onFocus: (() -> Void)?
    /// A real Return key from the keyboard (never the shell's `submit` / `pressReturn`, which go straight to the surface):
    /// the owner's own request in a CLI concierge.
    public var onSubmit: (() -> Void)?
    public var wantsFocus = false {
      didSet {
        // A surface revealed with focus (the concierge's hidden terminal docking in) may hold a frame libghostty
        // dropped while it was invisible; an idle TUI never redraws on its own, so it shows blank. Re-render it.
        if wantsFocus, !oldValue { DispatchQueue.main.async { [weak self] in self?.ghosttySurface?.refresh() } }
        guard wantsFocus, !oldValue, let window, window.firstResponder !== self else { return }
        DispatchQueue.main.async { [weak self] in
          guard let self, self.wantsFocus else { return }
          self.window?.makeFirstResponder(self)
        }
      }
    }

    public override func becomeFirstResponder() -> Bool {
      let ok = super.becomeFirstResponder()
      if ok { onFocus?() }
      return ok
    }

    public override func viewDidChangeBackingProperties() {
      super.viewDidChangeBackingProperties()
      recomputeMetrics()
    }

    public override func layout() {
      super.layout()
      recomputeMetrics()
      layoutScrollbar()
    }

    /// Font/DPI + window resize. With a real surface, this is
    /// `ghostty_surface_set_content_scale` + `ghostty_surface_set_size` in
    /// real backing pixels (matching the vendored macOS app's own
    /// `convertToBacking`-based sizing) — libghostty re-renders and resizes
    /// its own child process's PTY from those two calls. Without one (not
    /// vendored, or before a window exists), this keeps the pre-T03
    /// fallback: derive a terminal size from font metrics and resize
    /// `session`'s real PTY directly.
    private func recomputeMetrics() {
      let scale = Double(window?.backingScaleFactor ?? 1)
      metrics = ClairGhosttyCellMetrics.measuring(font: font, contentScale: scale)
      if let ghosttySurface {
        let pixelSize = convertToBacking(bounds.size)
        // libghostty draws `pixelSize` pixels into this layer; without matching `contentsScale` a surface
        // made on a 1x display shows 2x-large on Retina (and tiny the other way). Ghostty's own view does this.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.contentsScale = CGFloat(scale)
        CATransaction.commit()
        do {
          try ghosttySurface.setContentScale(x: scale, y: scale)
          try ghosttySurface.setSize(
            widthPixels: max(1, Int(pixelSize.width)), heightPixels: max(1, Int(pixelSize.height)))
        } catch {
          lastReportedError = String(describing: error)
        }
        // The frame libghostty renders for this resize finishes after AppKit has moved the layer on,
        // so its size check drops it and an idle shell never draws again. Re-render once layout settles.
        DispatchQueue.main.async { [weak self] in self?.ghosttySurface?.refresh() }
        needsDisplay = true
        return
      }
      guard
        let size = try? ClairGhosttySurfaceGeometry.terminalSize(
          forViewSize: bounds.size, metrics: metrics)
      else { return }
      guard let session, size != session.terminalSize else { return }
      do { try session.resizeTerminal(size) } catch {
        lastReportedError = String(describing: error)
      }
      needsDisplay = true
    }

    public func setFont(_ newFont: NSFont) {
      font = newFont
      recomputeMetrics()
    }

    // MARK: - Real surface lifecycle

    /// Allocates a retained `ghostty_app_t` + `ghostty_surface_t` for this
    /// view's own lifetime, backed by this `NSView`'s raw pointer. On any
    /// failure, tears back down to the fallback (no-real-surface) state
    /// rather than leaving a half-created app/surface pair.
    private func createGhosttySurface() {
      // Tracked in a local, not read from `self.ghosttyApp`, so the catch
      // block below closes whatever `retainApp()` actually allocated even
      // when the *next* step (`retainSurface`) is what throws — at that
      // point `self.ghosttyApp` is still nil (only assigned after both
      // steps succeed), so closing it there would silently leak the real
      // `ghostty_app_t` this local variable is the only remaining
      // reference to.
      var app: GhosttyAppHandle?
      do {
        let newApp = try GhosttyRuntime.shared.retainApp { config in
          if let theme = Self.themePaths[isLight] { try config.loadFileAndFinalize(theme) }
        }
        app = newApp
        appliedLight = isLight
        let config = GhosttySurfaceConfig(
          platform: .macOS(Unmanaged.passUnretained(self).toOpaque()),
          scaleFactor: Double(window?.backingScaleFactor ?? 1),
          fontSize: Self.style.size,
          workingDirectory: launch?.cwd ?? FileManager.default.homeDirectoryForCurrentUser.path,
          command: launch?.command,
          waitAfterCommand: launch != nil  // keep the pane so the exit code stays readable
        )
        let surface = try newApp.retainSurface(config)
        ghosttyApp = newApp
        ghosttySurface = surface
        appliedFontZoom = 0
        applyFontZoom()
      } catch {
        lastReportedError = String(describing: error)
        app?.close()
        ghosttyApp = nil
        ghosttySurface = nil
      }
    }

    /// U06: the mock's terminal is the editor's One Dark on the pane surface (`tokens.ts`: canvas, code,
    /// codeString/Type/Func/Keyword, danger, textPrimary), not Ghostty's xterm defaults whose dark
    /// blue/black vanish on #282c34. `minimum-contrast` keeps any app-chosen colour readable.
    /// E18: the light scheme is the same roles in One Light (`Color+Tokens.swift` light values).
    static func theme(light: Bool) -> String {
      let (bg, fg, sel) = light ? ("#fafafa", "#383a42", "#e3e3e5") : ("#282c34", "#abb2bf", "#383d47")
      let ansi = light
        ? ["#383a42", "#c8323f", "#3d8a3c", "#986801", "#3a6ee0", "#a626a4", "#0184bc", "#a0a1a7",
           "#696c77", "#c8323f", "#3d8a3c", "#986801", "#3a6ee0", "#a626a4", "#0184bc", "#fafafa"]
        : ["#3f4451", "#e27b83", "#98c379", "#e5c07b", "#61afef", "#c678dd", "#56b6c2", "#abb2bf",
           "#5c6370", "#e27b83", "#98c379", "#e5c07b", "#61afef", "#c678dd", "#56b6c2", "#f1f2f6"]
      return """
        background = \(bg)
        foreground = \(fg)
        cursor-color = \(fg)
        selection-background = \(sel)
        minimum-contrast = 3
        window-padding-x = 8
        font-codepoint-map = U+3000-U+30FF,U+3400-U+4DBF,U+4E00-U+9FFF,U+F900-U+FAFF,U+FF00-U+FFEF=BIZ UDGothic
        keybind = super+equal=unbind
        keybind = super+plus=unbind
        keybind = super+minus=unbind
        keybind = super+zero=unbind

        """ + ansi.enumerated().map { "palette = \($0.offset)=\($0.element)\n" }.joined() + style.config
    }

    /// Settings › ターミナル › 表示. Setting a new one rewrites the config files and reloads every live terminal.
    struct Style: Equatable {
      var family = ""  // "" keeps Ghostty's default font
      var size = 13.0
      var cursor = "block"  // Ghostty `cursor-style`: block, bar, underline
      var blink = true
      var scrollback = 10000  // lines; Ghostty applies it to surfaces created after the change
      // `family` is validated free of control characters (`WorkbenchState.isValidFontFamily`), so it stays one line.
      // The line count is the only limit: Ghostty's 50 MB byte cap would silently cut a large setting short.
      var config: String {
        (family.isEmpty ? "" : "font-family = \(family)\n")
          + "font-size = \(size)\ncursor-style = \(cursor)\ncursor-style-blink = \(blink)\n"
          + "scrollback-limit-lines = \(scrollback)\nscrollback-limit-bytes = unlimited\n"
      }
    }
    static var style = Style() {
      didSet {
        guard style != oldValue else { return }
        themePaths = writeThemes()
        for v in live.allObjects { v.reloadConfig() }
        // A pane with its own size keeps it through the reload; move it by the same steps from the new base.
        for v in live.allObjects where v.appliedFontZoom != 0 { v.applyFontZoom(force: true) }
      }
    }

    /// Pane id → points over `style.size` (`WorkbenchState.fontZoom`, the visible Project's panes).
    static var fontZoom: [Int: Int] = [:] {
      didSet { for v in byPane.values { v.view?.applyFontZoom() } }
    }
    private var appliedFontZoom = 0
    /// Sizes this surface for its pane with Ghostty's per-surface font size, which a config reload keeps.
    private func applyFontZoom(force: Bool = false) {
      guard let surface = ghosttySurface else { return }
      let zoom = pane.flatMap { Self.fontZoom[$0] } ?? 0
      guard force || zoom != appliedFontZoom else { return }
      appliedFontZoom = zoom
      surface.bindingAction(zoom == 0 ? "reset_font_size" : "set_font_size:\(WorkbenchState.fontSize(Self.style.size, zoom: zoom))")
    }

    /// Every surface, kept or not: a style change must reach unkept panes too.
    nonisolated(unsafe) private static let live = NSHashTable<ClairGhosttySurfaceView>.weakObjects()
    /// libghostty reads config from a file only; rewritten when `style` changes. nil (defaults) if the write fails.
    static var themePaths = writeThemes()
    private static func writeThemes() -> [Bool: String] {
      Dictionary(uniqueKeysWithValues: [false, true].compactMap { light in
        let url = FileManager.default.temporaryDirectory.appending(path: "clair-ghostty-theme-\(light ? "light" : "dark")-\(getpid())")
        return (try? Data(theme(light: light).utf8).write(to: url, options: .atomic)) != nil ? (light, url.path) : nil
      })
    }

    private var isLight: Bool { effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .aqua }
    private var appliedLight: Bool?

    /// E18: the app appearance changed — repaint the live
    /// terminal in the other scheme without restarting its shell.
    public override func viewDidChangeEffectiveAppearance() {
      super.viewDidChangeEffectiveAppearance()
      if appliedLight != isLight { reloadConfig() }
    }

    /// Re-reads the current scheme's config file into the live surface without restarting its shell.
    private func reloadConfig() {
      guard let surface = ghosttySurface, let path = Self.themePaths[isLight] else { return }
      appliedLight = isLight
      try? GhosttyRuntime.shared.withConfig { config in
        try config.loadFileAndFinalize(path)
        try surface.updateConfig(config)
      }
      needsDisplay = true
    }

    private func teardownGhosttySurface() {
      markedText = ""
      committedText = nil
      pollTimer?.invalidate()
      pollTimer = nil
      ghosttySurface?.close()
      ghosttySurface = nil
      ghosttyFocused = nil
      ghosttyApp?.close()
      ghosttyApp = nil
    }

    /// libghostty's runtime callback table (`clair_ghostty_abi.c`) keeps
    /// `wakeup_cb` a fixed no-op (T08's documented scope boundary — see
    /// that file's header comment), so nothing calls back into Clair when
    /// the spawned child process produces output. `app.tick()` has to be
    /// driven by polling instead; `T08`'s own smoke test already
    /// established this exact pattern (poll `tick()` in a loop until
    /// expected output appears) rather than wiring the callback through.
    // ponytail: adaptive polling, not event-driven wakeup. Wire
    // `wakeup_cb` through to a real Swift callback (extending
    // `clair_ghostty_abi.c`'s runtime table, matching T08's own "future
    // task extends this table" invariant) if idle CPU use from this timer
    // ever matters.
    private func startPollTimerIfNeeded() {
      guard ghosttySurface != nil, pollTimer == nil else { return }
      let timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) {
        [weak self] _ in
        // The timer is installed on the main run loop; avoid allocating an unstructured
        // Task 30 times/second for every terminal pane.
        MainActor.assumeIsolated { self?.pollGhosttySurfaceIfNeeded() }
      }
      RunLoop.main.add(timer, forMode: .common)
      pollTimer = timer
    }

    /// V08: facts only — bells since the last poll and, once, the child's exit code.
    public var onFacts: ((_ bells: Int, _ exitCode: Int?, _ notification: (title: String, body: String)?) -> Void)?
    /// The terminal's window title (OSC 0/2), e.g. what Claude Code is working on.
    public var onTitle: ((String) -> Void)?
    /// A cmd-clicked file path: absolute path, 1-based line and 0-based column when the link named them.
    public var onOpenFile: ((_ path: String, _ line: Int?, _ column: Int?) -> Void)?

    /// Resolves a cmd-clicked link (`file://…`, `/abs`, `~/x`, `rel/x.swift:12:3`) to an existing
    /// regular file. Ghostty columns are 1-based; the editor's are 0-based.
    /// ponytail: relative paths resolve against the pane's launch cwd, not the shell's live cwd
    /// after `cd` — track OSC 7 if that bites.
    static func fileTarget(_ link: String, cwd: String) -> (path: String, line: Int?, column: Int?)? {
      var text = link
      // `foo.swift:12` parses as scheme "foo.swift", so only an explicit file:// is a URL here.
      if link.lowercased().hasPrefix("file://") {
        guard let url = URL(string: link) else { return nil }
        text = url.path
      } else if link.range(of: "^[A-Za-z][A-Za-z0-9+.-]*://", options: .regularExpression) != nil {
        return nil
      }
      var numbers: [Int] = []
      while numbers.count < 2, let colon = text.lastIndex(of: ":"), let n = Int(text[text.index(after: colon)...]), n >= 1 {
        numbers.insert(n, at: 0)
        text = String(text[..<colon])
      }
      let expanded = (text as NSString).expandingTildeInPath
      let path = (expanded.hasPrefix("/") ? expanded : (cwd as NSString).appendingPathComponent(expanded) as String)
      let standardized = (path as NSString).standardizingPath
      var isDir: ObjCBool = false
      guard FileManager.default.fileExists(atPath: standardized, isDirectory: &isDir), !isDir.boolValue else { return nil }
      return (standardized, numbers.first, numbers.count > 1 ? numbers[1] - 1 : nil)
    }
    private var exitReported = false
    private var ghosttyFocused: Bool?

    private func pollGhosttySurfaceIfNeeded() {
      pollSequence &+= 1
      let visible = !isHidden && window?.occlusionState.contains(.visible) == true
      let focused = visible && window?.firstResponder === self
      // Only the key window's first responder is focused to Ghostty, so every
      // other pane gets a steady unfocused caret instead of a blinking one.
      // Synced from the poll (≤33 ms after focus moves) rather than from
      // responder/key-window overrides, which would need four hooks.
      let ghosttyFocus = focused && window?.isKeyWindow == true
      if ghosttyFocus != ghosttyFocused, let ghosttySurface {
        ghosttyFocused = ghosttyFocus
        try? ghosttySurface.setFocus(ghosttyFocus)
      }
      // Focused terminal: 30 Hz (33 ms). Background visible panes: 10 Hz (100 ms).
      // Hidden/minimized windows still collect bells/exits, but only at 1 Hz.
      let divisor: UInt = focused ? 1 : visible ? 3 : 30
      guard pollSequence.isMultiple(of: divisor) else { return }
      pollGhosttySurface(redraw: visible)
    }

    private func pollGhosttySurface(redraw: Bool = true) {
      guard let ghosttyApp else { return }
      do { try ghosttyApp.tick() } catch {
        lastReportedError = String(describing: error)
      }
      let e = ghosttyApp.takeEvents()
      let exit = exitReported ? nil : e.exitCode
      if exit != nil { exitReported = true }
      if let exit, exit != 0, launch != nil, session == nil { showDisconnected() }
      if let title = e.title { onTitle?(title) }
      // Web links go to the browser; file paths open in Clair's editor. Nothing else is
      // launched: a cmd-click must not run local files or custom schemes.
      if let s = e.openURL {
        if let url = URL(string: s), ["http", "https"].contains(url.scheme?.lowercased()) {
          NSWorkspace.shared.open(url)
        } else if let t = Self.fileTarget(s, cwd: launch?.cwd ?? FileManager.default.homeDirectoryForCurrentUser.path) {
          onOpenFile?(t.path, t.line, t.column)
        }
      }
      if e.bells > 0 || exit != nil { onFacts?(e.bells, exit, e.notification) }
      if let found = ghosttyApp.takeSearch(), let pane, PaneFind.shared.open[pane] != nil {
        PaneFind.shared.open[pane]?.total = found.total
        PaneFind.shared.open[pane]?.selected = found.selected
      }
      if let bar = ghosttyApp.takeScrollbar() { updateScrollbar(total: bar.total, offset: bar.offset, len: bar.len) }
      hideIdleScrollbar()
      if redraw { needsDisplay = true }
    }

    // MARK: - Keyboard input

    public override func keyDown(with event: NSEvent) {
      // Ghostty prints "Press any key to close" over a lost pane, but closing is not wired to it; make it reconnect.
      if lostDaemon { reconnect(); return }
      if event.keyCode == 36, !event.isARepeat, !hasMarkedText() { onSubmit?() }  // kVK_Return
      if let ghosttySurface {
        let action: GhosttyKeyAction = event.isARepeat ? .repeatKey : .press
        // AppKit's input method owns printable keys while composing. Keep its
        // provisional text on the surface and send only the committed result.
        let wasComposing = hasMarkedText()
        committedText = nil
        interpretingKey = true
        interpretKeyEvents([event])
        interpretingKey = false
        do {
          if let text = committedText, !text.isEmpty, !event.modifierFlags.contains(.command) {
            var key = Self.ghosttyKeyEvent(event, action: action)
            if wasComposing {
              imeSwallowed.insert(event.keyCode)
              key = GhosttyKeyEvent(
                action: action, mods: [], consumedMods: [], keyCode: 0,
                text: text, unshiftedCodepoint: 0)
            } else {
              key = GhosttyKeyEvent(
                action: action, mods: key.mods, consumedMods: key.consumedMods,
                keyCode: key.keyCode, text: text, unshiftedCodepoint: key.unshiftedCodepoint)
            }
            try ghosttySurface.sendKey(key)
          } else if !wasComposing && !hasMarkedText() {
            try ghosttySurface.sendKey(Self.ghosttyKeyEvent(event, action: action))
          } else {
            imeSwallowed.insert(event.keyCode)
          }
        } catch {
          lastReportedError = String(describing: error)
        }
        committedText = nil
        return
      }
      guard let bytes = Self.encode(event) else {
        super.keyDown(with: event)
        return
      }
      do { try session?.write(bytes) } catch {
        lastReportedError = String(describing: error)
      }
    }

    public override func keyUp(with event: NSEvent) {
      guard imeSwallowed.remove(event.keyCode) == nil, let ghosttySurface, !hasMarkedText() else { return }
      do { try ghosttySurface.sendKey(Self.ghosttyKeyEvent(event, action: .release)) } catch {
        lastReportedError = String(describing: error)
      }
    }

    public override func doCommand(by selector: Selector) {
      // keyDown forwards non-text keys after the input method has had a chance to handle them.
    }

    /// Builds a real key event for `ghostty_surface_key`. `keyCode` is the
    /// raw macOS virtual keycode — libghostty translates it internally
    /// (confirmed by reading the vendored `NSEvent+Extension.swift`), so
    /// this never needs `ghostty_input_key_e`'s large enum. `text` mirrors
    /// upstream's `ghosttyCharacters`: control characters are re-derived
    /// without the control modifier (libghostty encodes the control
    /// sequence itself from `mods`) and PUA-range function-key characters
    /// are dropped (letting `keyCode` alone drive them).
    nonisolated static func ghosttyKeyEvent(_ event: NSEvent, action: GhosttyKeyAction)
      -> GhosttyKeyEvent
    {
      let mods = ghosttyMods(event.modifierFlags)
      let consumedMods = ghosttyMods(event.modifierFlags.subtracting([.control, .command]))
      var unshiftedCodepoint: UInt32 = 0
      if event.type == .keyDown || event.type == .keyUp,
        let chars = event.characters(byApplyingModifiers: []),
        let scalar = chars.unicodeScalars.first
      {
        unshiftedCodepoint = scalar.value
      }
      return GhosttyKeyEvent(
        action: action, mods: mods, consumedMods: consumedMods, keyCode: UInt32(event.keyCode),
        // A ⌘ chord no menu claimed is not typing: ⌘F must never write "f" into the shell.
        text: event.modifierFlags.contains(.command) ? nil : ghosttyCharacters(event).flatMap(keyEventText),
        unshiftedCodepoint: unshiftedCodepoint)
    }

    /// Upstream `String.keyEventText`: control-character text (e.g. Shift+Tab's U+0019) must not
    /// reach libghostty, or it is written raw instead of encoded from `keyCode`/`mods` (`ESC [ Z`).
    nonisolated static func keyEventText(_ text: String) -> String? {
      guard let first = text.unicodeScalars.first, first.value >= 0x20, first.value != 0x7F else { return nil }
      return text
    }

    nonisolated private static func ghosttyCharacters(_ event: NSEvent) -> String? {
      guard let characters = event.characters else { return nil }
      if characters.count == 1, let scalar = characters.unicodeScalars.first {
        if scalar.value < 0x20 {
          return event.characters(byApplyingModifiers: event.modifierFlags.subtracting(.control))
        }
        if scalar.value >= 0xF700 && scalar.value <= 0xF8FF { return nil }
      }
      return characters
    }

    nonisolated private static func ghosttyMods(_ flags: NSEvent.ModifierFlags)
      -> GhosttyKeyModifiers
    {
      var mods: GhosttyKeyModifiers = []
      if flags.contains(.shift) { mods.insert(.shift) }
      if flags.contains(.control) { mods.insert(.control) }
      if flags.contains(.option) { mods.insert(.option) }
      if flags.contains(.command) { mods.insert(.command) }
      if flags.contains(.capsLock) { mods.insert(.capsLock) }
      return mods
    }

    /// Translates a key event into the bytes an interactive shell expects
    /// on its input stream. Only used by the fallback (no real surface)
    /// path — this is ordinary terminal keyboard encoding, not the
    /// forbidden "non-Ghostty terminal engine" rendering path.
    nonisolated static func encode(_ event: NSEvent) -> Data? {
      switch event.specialKey {
      case .some(.enter), .some(.newline), .some(.carriageReturn): return Data([0x0d])
      case .some(.delete): return Data([0x7f])
      case .some(.tab): return Data([0x09])
      case .some(.upArrow): return Data("\u{1b}[A".utf8)
      case .some(.downArrow): return Data("\u{1b}[B".utf8)
      case .some(.rightArrow): return Data("\u{1b}[C".utf8)
      case .some(.leftArrow): return Data("\u{1b}[D".utf8)
      default:
        if event.modifierFlags.contains(.control), let characters = event.charactersIgnoringModifiers,
          let scalar = characters.unicodeScalars.first, scalar.isASCII
        {
          let value = scalar.value & 0x1f
          return Data([UInt8(value)])
        }
        guard let characters = event.characters, !characters.isEmpty else { return nil }
        return Data(characters.utf8)
      }
    }

    // MARK: - Mouse / selection

    public override func mouseDown(with event: NSEvent) {
      let point = convert(event.locationInWindow, from: nil)
      guard let ghosttySurface else {
        selectionRect = CGRect(origin: point, size: .zero)
        needsDisplay = true
        return
      }
      let mods = Self.ghosttyMods(event.modifierFlags)
      do {
        try ghosttySurface.sendMousePosition(x: Double(point.x), y: Double(point.y), mods: mods)
        try ghosttySurface.sendMouseButton(.press, button: .left, mods: mods)
      } catch {
        lastReportedError = String(describing: error)
      }
    }

    // Hover tracking so libghostty underlines a link while cmd is held.
    public override func updateTrackingAreas() {
      super.updateTrackingAreas()
      trackingAreas.forEach(removeTrackingArea)
      addTrackingArea(NSTrackingArea(
        rect: .zero, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    public override func mouseMoved(with event: NSEvent) {
      sendHover(event)
      if convert(event.locationInWindow, from: nil).x >= bounds.maxX - scrollbar.frame.width { revealScrollbar() }
    }

    // cmd pressed/released without moving: resend the position so the underline toggles.
    public override func flagsChanged(with event: NSEvent) {
      super.flagsChanged(with: event)
      sendHover(event)
    }

    private func sendHover(_ event: NSEvent) {
      guard let ghosttySurface, let window else { return }
      let point = convert(window.mouseLocationOutsideOfEventStream, from: nil)
      guard bounds.contains(point) else { return }
      try? ghosttySurface.sendMousePosition(
        x: Double(point.x), y: Double(point.y), mods: Self.ghosttyMods(event.modifierFlags))
      needsDisplay = true
    }

    public override func mouseUp(with event: NSEvent) {
      guard let ghosttySurface else { return }
      do {
        try ghosttySurface.sendMouseButton(.release, button: .left, mods: Self.ghosttyMods(event.modifierFlags))
      } catch {
        lastReportedError = String(describing: error)
      }
    }

    public override func mouseDragged(with event: NSEvent) {
      let point = convert(event.locationInWindow, from: nil)
      guard let ghosttySurface else {
        guard let start = selectionRect?.origin else { return }
        selectionRect = CGRect(
          x: min(start.x, point.x), y: min(start.y, point.y),
          width: abs(point.x - start.x), height: abs(point.y - start.y))
        needsDisplay = true
        return
      }
      do {
        try ghosttySurface.sendMousePosition(
          x: Double(point.x), y: Double(point.y), mods: Self.ghosttyMods(event.modifierFlags))
      } catch {
        lastReportedError = String(describing: error)
      }
    }

    public override func rightMouseDown(with event: NSEvent) {
      guard let ghosttySurface else {
        super.rightMouseDown(with: event)
        return
      }
      do {
        _ = try ghosttySurface.sendMouseButton(
          .press, button: .right, mods: Self.ghosttyMods(event.modifierFlags))
      } catch {
        lastReportedError = String(describing: error)
      }
    }

    public override func rightMouseUp(with event: NSEvent) {
      guard let ghosttySurface else {
        super.rightMouseUp(with: event)
        return
      }
      do {
        _ = try ghosttySurface.sendMouseButton(
          .release, button: .right, mods: Self.ghosttyMods(event.modifierFlags))
      } catch {
        lastReportedError = String(describing: error)
      }
    }

    /// `true` when there is real, grid-aware selected text (`ghostty_surface_
    /// has_selection`) or, without a real surface, the pre-vendor rectangle
    /// placeholder has non-trivial extent.
    public var hasSelection: Bool {
      if let ghosttySurface {
        return (try? ghosttySurface.hasSelection()) ?? false
      }
      guard let selectionRect else { return false }
      return selectionRect.width > 1 || selectionRect.height > 1
    }

    public func clearSelection() {
      selectionRect = nil
      needsDisplay = true
    }

    // MARK: - Copy / paste

    /// Copies the current selection. With a real surface, this reads the
    /// actual grid-aware selected text (`ghostty_surface_has_selection` +
    /// `_read_selection` — respecting line wraps/scrollback, unlike a
    /// screen-point rectangle guess) and writes it to the real system
    /// pasteboard directly; it does not go through libghostty's
    /// `"copy_to_clipboard"` binding action, since that depends on the
    /// clipboard write callback `clair_ghostty_abi.c` deliberately keeps
    /// fixed at "silently dropped" (T08's documented scope boundary).
    /// Without a real surface (not vendored, or no window yet), this keeps
    /// the pre-T03 fail-closed contract: no rendering grid exists to copy
    /// from, so nothing is guessed.
    @objc public func copy(_ sender: Any?) {
      if let ghosttySurface {
        guard (try? ghosttySurface.hasSelection()) == true,
          let text = try? ghosttySurface.readSelection(), !text.isEmpty
        else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        return
      }
      guard hasSelection else { return }
      lastReportedError = String(describing: GhosttyError.runtimeUnavailable)
    }

    @objc public func paste(_ sender: Any?) {
      pasteFromPasteboard(.general)
    }

    /// Testable seam for `paste(_:)`. With a real surface, feeds the
    /// pasteboard's text straight into the terminal via `ghostty_surface_
    /// text` — the same entry point libghostty uses for committed IME
    /// text — which, like `copy`, never touches the stubbed-out clipboard
    /// read callback. Without a real surface, writes directly into the
    /// fallback `session`'s real PTY, exactly as before T03.
    public func pasteFromPasteboard(_ pasteboard: NSPasteboard) {
      guard let text = pasteboard.string(forType: .string) else { return }
      sendText(text)
    }

    // ADR-0025: a file or folder dropped on the terminal (the macOS Finder, Clair's explorer or file browser) is typed
    // as its shell-escaped path, Ghostty's own rule, on the paste path. Nothing is sent: the user presses Return.
    public override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
      Self.droppedPaths(sender.draggingPasteboard).isEmpty ? [] : .copy
    }

    public override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
      let paths = Self.droppedPaths(sender.draggingPasteboard)
      guard !paths.isEmpty else { return false }
      window?.makeFirstResponder(self)
      sendText(Self.dropText(paths))
      return true
    }

    static func droppedPaths(_ pasteboard: NSPasteboard) -> [String] {
      (pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL])?.map(\.path) ?? []
    }

    /// Space-separated escaped paths and a trailing space, so the next word (or another drop) starts clean.
    static func dropText(_ paths: [String]) -> String { paths.map(FileBrowser.shellEscape).joined(separator: " ") + " " }

    // MARK: - Lost connection

    /// The daemon command an agent pane launched with; set by `ClairGhosttySurface`.
    var agentCommand = false
    private var disconnectBanner: NSView?
    /// `clair attach` exited with an error (lost the daemon): any key reconnects, like the banner's button.
    private var lostDaemon = false

    /// `clair attach` gave up on the daemon (spec §7): offer to reattach by the same key, which
    /// restores a shell the daemon still runs, or starts the pane's command (e.g. Claude) afresh.
    private func showDisconnected() {
      lostDaemon = true
      guard disconnectBanner == nil else { return }
      let key = keptKey
      Task { @MainActor [weak self] in
        let live = await Task.detached { key.map(ClairDaemonLauncher.hasLiveShell) ?? false }.value
        guard let self, self.disconnectBanner == nil, self.exitReported else { return }
        let label = live ? tr("ターミナルを復元") : self.agentCommand ? tr("エージェントを再起動") : tr("シェルを再起動")
        let banner = NSHostingView(rootView: DisconnectBanner(action: label) { [weak self] in self?.reconnect() })
        banner.translatesAutoresizingMaskIntoConstraints = false
        self.addSubview(banner)
        NSLayoutConstraint.activate([
          banner.topAnchor.constraint(equalTo: self.topAnchor, constant: 8),
          banner.centerXAnchor.constraint(equalTo: self.centerXAnchor),
          banner.widthAnchor.constraint(lessThanOrEqualTo: self.widthAnchor, constant: -16),
        ])
        self.disconnectBanner = banner
      }
    }

    /// Replaces the dead surface with a fresh `clair attach` for the same pane.
    func reconnect() {
      lostDaemon = false
      disconnectBanner?.removeFromSuperview()
      disconnectBanner = nil
      Task.detached(priority: .userInitiated) { _ = ClairDaemonLauncher.ensureRunning() }
      teardownGhosttySurface()
      exitReported = false
      guard window != nil else { return }
      createGhosttySurface()
      recomputeMetrics()
      startPollTimerIfNeeded()
      window?.makeFirstResponder(self)
    }

    /// Surfaces by daemon session key, kept across unmounts so switching Projects doesn't rebuild the
    /// screen from a fresh `clair attach`. Dropped only when the session itself closes.
    // ponytail: hidden surfaces keep their poll timer; pause it off-window if idle CPU with many Projects matters.
    nonisolated(unsafe) private static var kept: [String: ClairGhosttySurfaceView] = [:]
    private var keptKey: String?
    static func reusable(key: String) -> ClairGhosttySurfaceView? {
      guard let v = kept[key] else { return nil }
      // A split/close/move re-makes the pane before SwiftUI drops the old host, so the kept view is
      // still mounted here; take it over instead of starting a fresh `clair attach` (which lost scrollback).
      // A different window showing the same key keeps its view. With Clair in the background there is no key
      // window: take it over, or a concierge launch re-making panes leaves each on a fresh, blank-replaying attach.
      // ponytail: assumes the re-made pane is in the view's own window; pass the host window if two windows split at once.
      if let w = v.window, let key = NSApp.keyWindow, w !== key { return nil }
      v.removeFromSuperview()
      return v
    }
    /// Whether `borrow` has something to show: a kept surface, or a shell the daemon still runs for `key`
    /// (attaching to a dead key would start a bare shell under the agent's key).
    static func canBorrow(key: String) -> Bool { kept[key] != nil || ClairDaemonLauncher.hasLiveShell(key: key) }

    /// Lends `key`'s surface to a temporary host (the concierge's quick look), or attaches a new one if none is kept.
    /// `home` is the pane host it was taken from, for `giveBack`. The PTY follows the borrower's size meanwhile.
    static func borrow(key: String, cwd: String) -> (view: ClairGhosttySurfaceView, home: NSView?) {
      let home = kept[key]?.superview
      if let v = reusable(key: key) { return (v, home) }
      // Attach with the pane's own launch: the daemon replaces a shell whose cwd/command differ, so a bare
      // attach would kill the agent and leave a login shell in its place.
      let l = ClairWorkbenchStore.main?.launchCommands()[key]
      let v = ClairGhosttySurfaceView(launch: (ClairDaemonLauncher.attachCommand(key: key, cwd: l?.cwd ?? cwd, command: l?.command), l?.cwd ?? cwd))
      keep(v, key: key)
      return (v, nil)
    }

    /// Returns a borrowed surface to the pane host it came from, which SwiftUI never re-fills on its own.
    func giveBack(to home: NSView?) {
      removeFromSuperview()
      guard let home, home.window != nil, home.subviews.isEmpty else { return }
      frame = home.bounds; autoresizingMask = [.width, .height]
      home.addSubview(self)
    }

    static func keep(_ v: ClairGhosttySurfaceView, key: String) {
      guard kept[key] == nil else { return }  // another window shows this key; the extra view stays unkept
      v.keptKey = key; kept[key] = v
    }
    public static func discard(key: String) {
      guard let v = kept.removeValue(forKey: key) else { return }
      if v.window == nil { v.teardownGhosttySurface() }
    }

    /// Terminal surfaces by pane id, so the shell can type into an agent pane (no Return — the user confirms).
    /// ponytail: pane ids are per-Project; only the visible Project's tree is mounted, so a flat map is enough.
    nonisolated(unsafe) private static var byPane: [Int: Weak] = [:]
    private struct Weak { weak var view: ClairGhosttySurfaceView? }
    static func register(_ v: ClairGhosttySurfaceView, pane: Int) { byPane[pane] = Weak(view: v); v.pane = pane; v.applyFontZoom() }
    private var pane: Int?

    /// ⌘F: runs a Ghostty search action (`search:<needle>`, `navigate_search:…`, `end_search`) on `pane`'s surface.
    static func searchAction(_ action: String, pane: Int) {
      byPane[pane]?.view?.ghosttySurface?.bindingAction(action)
    }
    static func focus(pane: Int) {
      guard let v = byPane[pane]?.view else { return }
      v.window?.makeFirstResponder(v)
    }
    @discardableResult public static func send(_ text: String, toPane pane: Int) -> Bool {
      guard let v = byPane[pane]?.view else { return false }
      v.sendText(text); return true
    }

    /// Presses Return in `pane`. Text input is Ghostty's paste path, so a "\r" sent as text lands inside the
    /// bracketed paste as a newline; a TUI only reads a submit from a real key event.
    @discardableResult public static func pressReturn(inPane pane: Int) -> Bool { press(36, inPane: pane) }  // kVK_Return
    /// Presses Escape in `pane`: an agent TUI's interrupt (Claude Code stops the running turn and keeps the session).
    @discardableResult public static func pressEscape(inPane pane: Int) -> Bool { press(53, inPane: pane) }  // kVK_Escape
    private static func press(_ keyCode: UInt32, inPane pane: Int) -> Bool { press(keyCode, on: byPane[pane]?.view?.ghosttySurface) }

    /// The kept surface of `key` while its `clair attach` runs: one that ended still takes text, and drops it.
    private static func liveSurface(_ key: String) -> GhosttySurfaceHandle? {
      kept[key].flatMap { $0.exitReported ? nil : $0.ghosttySurface }
    }

    /// Return / Escape on the kept surface of daemon session `key`, mounted or not: the board's approval keys.
    /// Types "1": Claude Code's numbered "Yes" in its permission prompt, independent of the highlighted option.
    @discardableResult static func pressYes(key: String) -> Bool {
      guard let surface = liveSurface(key) else { return false }
      return (try? surface.sendText("1")) != nil
    }
    /// Types `text` and presses Return on the kept surface of daemon session `key`: a line into an unshown concierge.
    /// Return waits 200ms like `ClairDaemonLauncher.submit`: one pressed in the same breath as a long paste (the decision
    /// sheet's send-back line) reached Claude Code while it was still taking the paste in, and it never submitted.
    @discardableResult static func submit(_ text: String, key: String) -> Bool {
      guard let surface = liveSurface(key), (try? surface.sendText(text)) != nil else { return false }
      Task { @MainActor in
        try? await Task.sleep(for: .milliseconds(200))
        _ = press(36, on: liveSurface(key))
      }
      return true
    }
    @discardableResult static func pressEscape(key: String) -> Bool { press(53, on: liveSurface(key)) }
    /// ⌃S on the kept surface of `key`: Claude Code puts what its input holds aside, and back after the next send.
    static func pressStash(key: String) -> Bool {
      guard let surface = liveSurface(key) else { return false }
      for action in [GhosttyKeyAction.press, .release] {
        _ = try? surface.sendKey(GhosttyKeyEvent(action: action, mods: .control, keyCode: 1, unshiftedCodepoint: 0x73))
      }
      return true
    }
    /// Types `!` as a key (Shift-1) on the kept surface of `key`: a pasted `!` does not open Claude Code's bash mode.
    static func typeBang(key: String) -> Bool {
      guard let surface = liveSurface(key) else { return false }
      for action in [GhosttyKeyAction.press, .release] {
        _ = try? surface.sendKey(GhosttyKeyEvent(action: action, mods: .shift, consumedMods: .shift, keyCode: 18, text: action == .press ? "!" : nil, unshiftedCodepoint: 0x31))
      }
      return true
    }

    private static func press(_ keyCode: UInt32, on surface: GhosttySurfaceHandle?) -> Bool {
      guard let surface else { return false }
      for action in [GhosttyKeyAction.press, .release] {
        _ = try? surface.sendKey(GhosttyKeyEvent(action: action, mods: [], keyCode: keyCode, text: nil))
      }
      return true
    }

    /// Everything the terminal in `pane` holds, scrollback included (`agent.output` on a non-delegated pane).
    public static func screenText(inPane pane: Int) -> String? {
      try? byPane[pane]?.view?.ghosttySurface?.readText(.screen)
    }

    /// The screen of the kept surface for daemon session `key`, mounted or not (the concierge's pane grid).
    /// nil until some window has shown that session this run.
    public static func screenText(key: String) -> String? {
      try? kept[key]?.ghosttySurface?.readText(.screen)
    }

    /// The selected text of the terminal in `pane`, nil without a selection.
    public static func selectedText(inPane pane: Int) -> String? {
      guard let v = byPane[pane]?.view, let surface = v.ghosttySurface, (try? surface.hasSelection()) == true,
        let text = try? surface.readSelection(), !text.isEmpty
      else { return nil }
      return text
    }

    /// What the pane shows right now, for the header drag preview. libghostty draws into its own Metal
    /// layer, which `cacheDisplay` can't read, so this grabs the composited pixels of our own window.
    // ponytail: CGWindowListCreateImage is deprecated (macOS 14); move to ScreenCaptureKit when it is removed.
    public static func snapshot(pane: Int) -> NSImage? {
      guard let v = byPane[pane]?.view, let window = v.window, let screenH = NSScreen.screens.first?.frame.height else { return nil }
      let r = window.convertToScreen(v.convert(v.bounds, to: nil))
      let cg = CGRect(x: r.minX, y: screenH - r.maxY, width: r.width, height: r.height)
      guard let image = CGWindowListCreateImage(cg, .optionIncludingWindow, CGWindowID(window.windowNumber), [.boundsIgnoreFraming, .bestResolution])
      else { return nil }
      return NSImage(cgImage: image, size: r.size)
    }

    func sendText(_ text: String) {
      guard !text.isEmpty else { return }
      if let ghosttySurface {
        do { try ghosttySurface.sendText(text) } catch {
          lastReportedError = String(describing: error)
        }
        return
      }
      do { try session?.write(Data(text.utf8)) } catch {
        lastReportedError = String(describing: error)
      }
    }

    // MARK: - Scrollback

    /// With a real surface, forwards the wheel event to `ghostty_surface_
    /// mouse_scroll` and lets libghostty manage its own scrollback/pan
    /// state — the same real scrollback store a real rendered screen reads
    /// from. Without one, keeps the pre-T03 placeholder: moving a read
    /// cursor over the bounded terminal journal (`T02`'s same journal
    /// type), proving the scrollback data path independently of glyph
    /// rendering.
    public override func scrollWheel(with event: NSEvent) {
      guard let ghosttySurface else {
        guard let snapshot = session?.terminalJournal.snapshot() else { return }
        let delta = Int64(event.scrollingDeltaY.rounded())
        let proposed = Int64(scrollbackOffset) - delta
        let clamped = max(Int64(snapshot.retainedStart), min(Int64(snapshot.endOffset), proposed))
        scrollbackOffset = UInt64(max(0, clamped))
        needsDisplay = true
        return
      }
      let mods = GhosttyScrollModifiers(precise: event.hasPreciseScrollingDeltas)
      do {
        try ghosttySurface.sendMouseScroll(
          x: event.scrollingDeltaX, y: event.scrollingDeltaY, mods: mods)
        revealScrollbar()
      } catch {
        lastReportedError = String(describing: error)
      }
    }

    // Libghostty draws no scrollbar, so the editor's overlay scroller sits on top: revealed by scrolling
    // or hovering the right edge, hidden after a second idle (from the poll) and whenever nothing is scrolled off.
    private lazy var scrollbar: ClairScroller = {
      let bar = ClairScroller()
      bar.scrollerStyle = .legacy  // a lone overlay scroller has no scroll view to drive its knob
      bar.isEnabled = true
      bar.isHidden = true
      bar.target = self
      bar.action = #selector(scrollbarMoved)
      addSubview(bar)
      layoutScrollbar(bar)
      return bar
    }()
    private var scrollbarRows: (total: UInt64, len: UInt64) = (0, 0)
    private var scrollbarIdleSince = Date.distantPast

    private func layoutScrollbar(_ bar: ClairScroller? = nil) {
      guard let bar = bar ?? (subviews.first { $0 is ClairScroller } as? ClairScroller) else { return }
      let width = ClairScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy)
      bar.frame = CGRect(x: bounds.maxX - width, y: 0, width: width, height: bounds.height)
    }

    private func updateScrollbar(total: UInt64, offset: UInt64, len: UInt64) {
      scrollbarRows = (total, len)
      guard total > len else { scrollbar.isHidden = true; return }
      scrollbar.knobProportion = CGFloat(len) / CGFloat(total)
      // While the knob is dragged the pointer leads; the echoed row would only make it jitter.
      guard scrollbar.hitPart != .knob || NSEvent.pressedMouseButtons == 0 else { return }
      scrollbar.doubleValue = Double(offset) / Double(total - len)
    }

    private func revealScrollbar() {
      scrollbarIdleSince = Date()
      if scrollbarRows.total > scrollbarRows.len { scrollbar.isHidden = false }
    }

    private func hideIdleScrollbar() {
      guard !scrollbar.isHidden, Date().timeIntervalSince(scrollbarIdleSince) > 1 else { return }
      let pointer = scrollbar.convert(window?.mouseLocationOutsideOfEventStream ?? .zero, from: nil)
      if scrollbar.bounds.contains(pointer) || NSEvent.pressedMouseButtons != 0 { return }
      scrollbar.isHidden = true
    }

    @objc private func scrollbarMoved() {
      revealScrollbar()
      let row = (scrollbar.doubleValue * Double(scrollbarRows.total - scrollbarRows.len)).rounded()
      ghosttySurface?.bindingAction("scroll_to_row:\(Int(row))")
    }

    public var currentScrollbackOffset: UInt64 { scrollbackOffset }

    // MARK: - Drawing

    /// Steps aside entirely once a real surface is live: libghostty's own
    /// layer, attached directly to this `NSView`, owns the pixels then.
    /// This placeholder only ever draws in the pre-vendor / pre-window
    /// fallback state.
    public override func draw(_ dirtyRect: NSRect) {
      guard ghosttySurface == nil else { return }
      NSColor.black.setFill()
      dirtyRect.fill()
      var lines = ["Clair macOS Ghostty surface (T03)", status.summary]
      if let session {
        let snapshot = session.terminalJournal.snapshot()
        lines.append("shell pid=\(session.processID) running=\(session.isRunning)")
        lines.append("size=\(session.terminalSize.rows)x\(session.terminalSize.columns)")
        lines.append("scrollback offset=\(scrollbackOffset) retained=\(snapshot.retainedStart)")
      }
      lines.append(lastReportedError.map { "last surface error: \($0)" } ?? "")
      var origin = CGPoint(x: 8, y: 8)
      let attributes: [NSAttributedString.Key: Any] = [
        .font: font, .foregroundColor: NSColor.green,
      ]
      for line in lines where !line.isEmpty {
        NSString(string: line).draw(at: origin, withAttributes: attributes)
        origin.y += metrics.cellHeight
      }
      if let selectionRect {
        NSColor.selectedTextBackgroundColor.withAlphaComponent(0.3).setFill()
        selectionRect.fill()
      }
    }
  }

  extension ClairGhosttySurfaceView: @preconcurrency NSTextInputClient {
    public func hasMarkedText() -> Bool { !markedText.isEmpty }

    public func markedRange() -> NSRange {
      guard hasMarkedText() else { return NSRange(location: NSNotFound, length: 0) }
      return NSRange(location: 0, length: (markedText as NSString).length)
    }

    public func selectedRange() -> NSRange {
      hasMarkedText() ? markedSelection : NSRange(location: 0, length: 0)
    }

    public func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
      let text = (string as? NSAttributedString)?.string ?? (string as? String) ?? ""
      markedText = text
      let length = (text as NSString).length
      let start = min(max(0, selectedRange.location), length)
      markedSelection = NSRange(
        location: start,
        length: min(max(0, selectedRange.length), length - start))
      do { try ghosttySurface?.setPreedit(text) } catch {
        lastReportedError = String(describing: error)
      }
    }

    public func unmarkText() {
      markedText = ""
      markedSelection = NSRange(location: 0, length: 0)
      do { try ghosttySurface?.setPreedit(nil) } catch {
        lastReportedError = String(describing: error)
      }
    }

    public func insertText(_ string: Any, replacementRange: NSRange) {
      let text = (string as? NSAttributedString)?.string ?? (string as? String) ?? ""
      unmarkText()
      guard !text.isEmpty else { return }
      if interpretingKey {
        committedText = (committedText ?? "") + text
      } else {
        do {
          try ghosttySurface?.sendKey(
            GhosttyKeyEvent(action: .press, mods: [], keyCode: 0, text: text))
        } catch {
          lastReportedError = String(describing: error)
        }
      }
    }

    public func validAttributesForMarkedText() -> [NSAttributedString.Key] { [] }

    public func attributedSubstring(
      forProposedRange range: NSRange, actualRange: NSRangePointer?
    ) -> NSAttributedString? {
      guard hasMarkedText() else { return nil }
      let length = (markedText as NSString).length
      guard range.location <= length else { return nil }
      let safe = NSRange(
        location: range.location, length: min(range.length, length - range.location))
      actualRange?.pointee = safe
      return NSAttributedString(string: (markedText as NSString).substring(with: safe))
    }

    public func characterIndex(for point: NSPoint) -> Int { selectedRange().location }

    public func firstRect(
      forCharacterRange range: NSRange, actualRange: NSRangePointer?
    ) -> NSRect {
      actualRange?.pointee = range
      let point = try? ghosttySurface?.imePoint()
      let rect = NSRect(
        x: point?.minX ?? 0, y: point?.minY ?? 0,
        width: max(1, point?.width ?? 1),
        height: max(1, point?.height ?? CGFloat(metrics.cellHeight)))
      let windowRect = convert(rect, to: nil)
      return window?.convertToScreen(windowRect) ?? windowRect
    }
  }

  /// SwiftUI host for `ClairGhosttySurfaceView`.
  /// Floats over the top of a terminal pane whose `clair attach` lost the daemon.
  private struct DisconnectBanner: View {
    private typealias C = DesignTokens.Color
    let action: String
    let onTap: () -> Void
    var body: some View {
      HStack(spacing: 10) {
        Image(systemName: "bolt.horizontal.circle").foregroundStyle(C.attention)
        Text(tr("ターミナルとの接続が切れました")).foregroundStyle(C.textPrimary)
        Button(action, action: onTap)
      }
      .font(Typography.font(Typography.chrome))
      .padding(.horizontal, 12).padding(.vertical, 8)
      .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Radius.overlay))
      .overlay(RoundedRectangle(cornerRadius: Radius.overlay).stroke(C.divider))
      .accessibilityElement(children: .contain)
    }
  }

  public struct ClairGhosttySurface: NSViewRepresentable {
    let launch: (command: String, cwd: String)?
    let onFacts: ((Int, Int?, (title: String, body: String)?) -> Void)?
    let onTitle: ((String) -> Void)?
    let onOpenFile: ((String, Int?, Int?) -> Void)?
    let pane: Int?
    /// `sessionKey` names the daemon-owned shell this surface attaches to (same key = same session).
    let sessionKey: String
    let focused: Bool
    let onFocus: (() -> Void)?
    let onSubmit: (() -> Void)?
    public init(
      launch: (command: String, cwd: String)? = nil, pane: Int? = nil, sessionKey: String, focused: Bool = false,
      onFocus: (() -> Void)? = nil, onFacts: ((Int, Int?, (title: String, body: String)?) -> Void)? = nil, onTitle: ((String) -> Void)? = nil,
      onOpenFile: ((String, Int?, Int?) -> Void)? = nil, onSubmit: (() -> Void)? = nil
    ) {
      self.onOpenFile = onOpenFile; self.onSubmit = onSubmit
      self.launch = launch; self.pane = pane; self.sessionKey = sessionKey; self.onFacts = onFacts; self.onTitle = onTitle
      self.focused = focused; self.onFocus = onFocus
    }

    public func makeNSView(context: Context) -> ClairGhosttySurfaceView {
      // The real surface's child is `clair attach`; the shell itself lives in the daemon.
      let v = ClairGhosttySurfaceView.reusable(key: sessionKey) ?? {
        let cwd = launch?.cwd ?? FileManager.default.homeDirectoryForCurrentUser.path
        let attach = ClairDaemonLauncher.attachCommand(
          key: sessionKey, cwd: cwd, command: launch.map(\.command).flatMap { $0.isEmpty ? nil : $0 })
        let v = ClairGhosttySurfaceView(launch: (attach, cwd))
        ClairGhosttySurfaceView.keep(v, key: sessionKey)
        return v
      }()
      v.onFacts = onFacts
      v.onTitle = onTitle
      v.onOpenFile = onOpenFile
      v.onFocus = onFocus
      v.onSubmit = onSubmit
      v.wantsFocus = focused
      v.agentCommand = !(launch?.command ?? "").isEmpty
      if let pane { ClairGhosttySurfaceView.register(v, pane: pane) }
      return v
    }

    public func updateNSView(_ nsView: ClairGhosttySurfaceView, context: Context) {
      nsView.onFacts = onFacts
      nsView.onTitle = onTitle
      nsView.onOpenFile = onOpenFile
      nsView.onFocus = onFocus
      nsView.onSubmit = onSubmit
      nsView.wantsFocus = focused
    }
  }

  /// A pane's live terminal lent for a moment (typing and approvals work here), handed back when this view goes:
  /// the Mate's input in its conversation.
  struct BorrowedGhosttySurface: NSViewRepresentable {
    let key: String
    let cwd: String
    /// A plain Return went to the terminal.
    var onSubmit: (() -> Void)? = nil
    final class Coordinator {
      var home: NSView?
      /// The borrower's own host, so a surface the pane already took back is left alone.
      weak var host: NSView?
      var wantedFocus = false
      var onFocus: (() -> Void)?
      var onSubmit: (() -> Void)?
    }
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> ClairGhosttySurfaceView {
      let (v, home) = ClairGhosttySurfaceView.borrow(key: key, cwd: cwd)
      context.coordinator.home = home
      context.coordinator.wantedFocus = v.wantsFocus
      // Its pane's focus callback would focus that pane id in whatever Project is active.
      context.coordinator.onFocus = v.onFocus; v.onFocus = nil
      context.coordinator.onSubmit = v.onSubmit
      v.wantsFocus = false; v.wantsFocus = true  // an edge, so it takes the keyboard even if its pane had it
      return v
    }

    func updateNSView(_ nsView: ClairGhosttySurfaceView, context: Context) {
      context.coordinator.host = nsView.superview
      let home = context.coordinator.onSubmit
      nsView.onSubmit = {
        home?()
        if NSApp.currentEvent?.modifierFlags.isDisjoint(with: [.shift, .option, .control, .command]) != false { onSubmit?() }
      }
    }

    static func dismantleNSView(_ nsView: ClairGhosttySurfaceView, coordinator: Coordinator) {
      // "Open the terminal" switches Project in the same update: the pane may have re-taken it already.
      guard nsView.superview == nil || nsView.superview === coordinator.host else { return }
      nsView.wantsFocus = coordinator.wantedFocus
      nsView.onFocus = coordinator.onFocus; nsView.onSubmit = coordinator.onSubmit
      nsView.giveBack(to: coordinator.home)
    }
  }
#endif
