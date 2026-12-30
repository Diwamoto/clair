import ClairShared
import AppKit
import ClairAppKit
import ClairDesignSystem
import ClairWorkspace
import SwiftUI

/// A bare executable (`make dev`, `swift run`) is not a bundled app, so macOS starts it as a background process:
/// no Dock icon, no key window, and clicks never bring the window forward. Opt in to being a regular app.
@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
  func applicationWillFinishLaunching(_ notification: Notification) {
    Self.recordReportedExceptions()
    // An icon says its name (`.help`) as soon as the pointer rests on it, not after AppKit's 1.5 s (owner, 2026-12-30).
    UserDefaults.standard.register(defaults: ["NSInitialToolTipDelay": 300])
  }

  /// AppKit catches an exception raised while handling an event, logs it as `<private>` and carries on, often
  /// without the window it was drawing, and macOS writes no crash report. Keep it for "前回のクラッシュを調査".
  /// SwiftUI runs its own NSApplication subclass and ignores NSPrincipalClass, so wrap the base implementation.
  private static func recordReportedExceptions() {
    let selector = #selector(NSApplication.reportException(_:))
    guard let method = class_getInstanceMethod(NSApplication.self, selector) else { return }
    typealias Report = @convention(c) (NSApplication, Selector, NSException) -> Void
    let original = unsafeBitCast(method_getImplementation(method), to: Report.self)
    let wrapped: @convention(block) (NSApplication, NSException) -> Void = { app, exception in
      ClairCrashInvestigation.recordException(
        name: exception.name.rawValue, reason: exception.reason, stack: exception.callStackSymbols)
      original(app, selector, exception)
    }
    method_setImplementation(method, imp_implementationWithBlock(wrapped))
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    NSApp.setActivationPolicy(.regular)
    // `make dev` relaunches on every rebuild; CLAIR_NO_ACTIVATE keeps it from stealing focus each time.
    if ProcessInfo.processInfo.environment["CLAIR_NO_ACTIVATE", default: ""].isEmpty { NSApp.activate(ignoringOtherApps: true) }
    ClairStartupTrace.armIfRequested()  // BUDGET-START-HALFBOUNCE; no-op without CLAIR_STARTUP_TRACE
    // Daemon health uses IPC and can wait on a stale socket. The first window never depends on it;
    // terminal attachment already waits for the daemon when a terminal is actually opened.
    Task.detached(priority: .utility) { ClairDaemonLauncher.ensureRunning() }
    // Past chats scan every provider file; warm the shared store so the Agents pane opens instantly.
    Task.detached(priority: .utility) { _ = await AgentHistoryStore.shared.load(.recent) }
    // ADR-0043: Claude Code loads the plugin in place, so rewriting it delivers this version's MCP notes, skills and hooks.
    Task.detached(priority: .utility) { if ClairClaudePlugin.isInstalled() { try? ClairClaudePlugin.write() } }
    // Handle ⌘W before either the system Close menu or the terminal view consumes it.
    NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
      let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
      if event.charactersIgnoringModifiers?.lowercased() == "w", modifiers == .command {
        guard (event.window ?? NSApp.keyWindow)?.title != "Pair a device" else { return event }
        NotificationCenter.default.post(name: Notification.Name("ClairCloseFocusedPaneShortcut"), object: nil)
        return nil
      }
      return event
    }
    // A press on a SwiftUI `.onDrag` view (tabs, pane headers, file rows) in an inactive window delays activation
    // until mouseUp in case it becomes a drag out, and SwiftUI never activates then: the click left Clair in the
    // background (menu bar still the other app's). Finish it here; a drag released over another app stays put.
    NSEvent.addLocalMonitorForEvents(matching: .leftMouseUp) { event in
      if !NSApp.isActive, let w = event.window,
        NSWindow.windowNumber(at: NSEvent.mouseLocation, belowWindowWithWindowNumber: 0) == w.windowNumber {
        NSApp.activate()
        w.makeKeyAndOrderFront(nil)
      }
      return event
    }
    // The native lights are laid out for a 28pt bar; centre them in our ChromeBudget.titlebar-tall chrome.
    // Re-applied because AppKit resets their frames on resize / full screen.
    for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResizeNotification, NSWindow.didExitFullScreenNotification] {
      NotificationCenter.default.addObserver(self, selector: #selector(layoutWindow(_:)), name: name, object: nil)
    }
    // A bundled app's window can already be key before this runs (dev's is not), so the first
    // didBecomeKey is missed; lay out the windows that exist now.
    NSApp.windows.forEach { $0.isRestorable = false; layoutLights($0) }
    ClairCrashReport.offerIfCrashed()
  }

  private var lightsX: [CGFloat]?

  @objc private func layoutWindow(_ notification: Notification) {
    guard let w = notification.object as? NSWindow else { return }
    // Clair owns its own window/session state (workspace.json); macOS's own window-restoration
    // duplicates it and, on a Finder file-open launch, raced against the restored window to
    // produce two windows. Every window Clair ever shows opts out, not just the chrome-bearing ones.
    w.isRestorable = false
    layoutLights(w)
  }

  private func layoutLights(_ w: NSWindow) {
    guard let close = w.standardWindowButton(.closeButton), let bar = close.superview?.superview else { return }
    // The SwiftUI tab strip occupies the hidden titlebar. Let only TitlebarArea's explicit
    // performDrag move the window, so a tab drag cannot also move its window.
    w.isMovableByWindowBackground = false
    // The window server drags from any titlebar point AppKit reports as movable, and it asks only the
    // titlebar's own views: SwiftUI content there (tabs, chips, their NoWindowDrag) never counts. One
    // click-through view makes the whole bar non-movable, leaving TitlebarArea's performDrag the only mover.
    if w.styleMask.contains(.fullSizeContentView), let titlebar = close.superview,
      !titlebar.subviews.contains(where: { $0 is TitlebarDragShield }) {
      let shield = TitlebarDragShield(frame: titlebar.bounds)
      shield.autoresizingMask = [.width, .height]
      titlebar.addSubview(shield, positioned: .below, relativeTo: nil)
    }
    let h = ChromeBudget.titlebar
    bar.setFrameSize(NSSize(width: bar.frame.width, height: h))
    bar.setFrameOrigin(NSPoint(x: 0, y: w.frame.height - h))
    let buttons = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap { w.standardWindowButton($0) }
    if lightsX == nil { lightsX = buttons.map { $0.frame.origin.x - close.frame.origin.x + 2 * DesignTokens.Glass.inset } }  // 10pt inside the sidebar, macOS's own spacing; absolute so re-layout never accumulates
    for (b, x) in zip(buttons, lightsX ?? []) {
      b.setFrameOrigin(NSPoint(x: x, y: h - DesignTokens.Glass.inset - 23 - b.frame.height / 2))  // centred in the sidebar top's first 46pt
    }
  }

  /// Finder "Open With" / default app / `open -a Clair file`: same path as `clair open`.
  func application(_ application: NSApplication, open urls: [URL]) {
    ClairWorkbenchStore.open(files: urls.filter(\.isFileURL).map(\.path))
    // The scene no longer builds a window per open (handlesExternalEvents below). With none open (a Finder launch,
    // or every window closed), SwiftUI's untitled-window path builds one; it takes the parked store or drains the queue.
    if !NSApp.windows.contains(where: { $0.frameAutosaveName == "ClairMainWindow" && ($0.isVisible || $0.isMiniaturized) }) {
      _ = NSApp.delegate?.applicationOpenUntitledFile?(NSApp)
    }
  }

  /// ⌘Q asks first: quitting also stops the daemon's shells. An update relaunch is already confirmed,
  /// and a logout / restart / shutdown (incl. a macOS update) quits at once: a modal there aborts it.
  /// The saved workspace and agent resume bring the window back on the next launch.
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    // The startup benchmark quits itself unattended (CLAIR_STARTUP_TRACE=exit).
    if ClairDaemonLauncher.keepsSessionsOnQuit || ProcessInfo.processInfo.environment["CLAIR_STARTUP_TRACE"] != nil { return .terminateNow }
    // loginwindow's quit event carries a reason (kAEQuitReason); a user ⌘Q has none.
    if NSAppleEventManager.shared().currentAppleEvent?.attributeDescriptor(forKeyword: AEKeyword(kAEQuitReason)) != nil {
      return .terminateNow
    }
    let alert = NSAlert()
    alert.messageText = tr("Clair を終了しますか？")
    alert.informativeText = tr("実行中のターミナルとエージェントも終了します。")
    alert.addButton(withTitle: tr("終了"))
    alert.addButton(withTitle: tr("キャンセル"))
    return alert.runModal() == .alertFirstButtonReturn ? .terminateNow : .terminateCancel
  }

  /// Spec §7: closing a window keeps the daemon; an explicit Clair quit stops it and its shells.
  func applicationWillTerminate(_ notification: Notification) {
    ClairWorkbenchStore.stopClaudeIDE()
    ClairDaemonLauncher.shutdown()
    ClairWorkbenchStore.endAgentRuns()  // #69: the runs end at quit, not at the next launch
  }
}

/// Marks the titlebar non-movable for the window server while every click still reaches the SwiftUI chrome below.
private final class TitlebarDragShield: NSView {
  override var mouseDownCanMoveWindow: Bool { false }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// SwiftUI autosaves a window's frame under a per-window number (`…-AppWindow-N`), so the window it builds after the old
/// one closed (`clair open`, Finder) found no saved frame and came up at the default 900×592. One fixed name restores the
/// last size and position for every main window. Set on the next turn: SwiftUI places the window after the view attaches.
private struct FrameAutosave: NSViewRepresentable {
  final class Probe: NSView {
    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      DispatchQueue.main.async { [weak self] in self?.window?.setFrameAutosaveName("ClairMainWindow") }
    }
  }
  func makeNSView(context: Context) -> Probe { Probe() }
  func updateNSView(_ nsView: Probe, context: Context) {}
}

@main
struct ClairMacApp: App {
  @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

  var body: some Scene {
    WindowGroup(ClairChannel.current.displayName) {
      ClairWindowRoot().ignoresSafeArea(.container, edges: .top)  // content runs under the (hidden) titlebar; no second band above ours
        .background(FrameAutosave())
    }
    // A Finder / `open -a` open is an external event, for which SwiftUI builds a new window by default.
    // application(_:open:) routes it into the open window instead.
    .handlesExternalEvents(matching: [])
    .windowStyle(.hiddenTitleBar)  // U04: one chrome — the app titlebar hosts the real traffic lights
    .commands {
      CommandGroup(replacing: .saveItem) {}  // drops File ▸ Close (⌘W); ⌘W closes the focused pane instead
      ClairCommandMenu()
      CommandGroup(replacing: .help) {
        Link(tr("チェンジログ"), destination: ClairUpdateConfiguration.changelogURL)
      }
    }
    WindowGroup("Pair a device", id: "clair-pairing") {
      ClairPairingBootstrapView()
    }
    .handlesExternalEvents(matching: [])
  }
}
