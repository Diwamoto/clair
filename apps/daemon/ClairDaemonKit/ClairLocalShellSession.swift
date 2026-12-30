import ClairAgent
import ClairShared
import ClairTerminal
import Dispatch
import Foundation

#if os(macOS)
  import Darwin

  /// Typed, fail-closed errors for the T03 local shell leg. There is no
  /// fallback terminal engine here either: a launch or write failure is a
  /// distinct reported state, never silently retried against a different
  /// process or discarded.
  public enum ClairLocalShellError: Error, Equatable, Sendable {
    case alreadyStarted
    case notRunning
    case workingDirectoryUnavailable(URL)
    case launchFailed
    case inputRejected
  }

  /// Describes the local shell process a macOS Ghostty surface should spawn.
  /// It shares only the PTY child (`ClairPTYChild`) with `ClairAgent`, not its
  /// launch-spec/session machinery: T03's "local shell" is a plain interactive shell owned by the
  /// Mac app's own trusted surface, not an agent provider session, and does
  /// not need project/workspace/approval semantics to exist.
  public struct ClairLocalShellSpec: Sendable {
    public let executableURL: URL
    public let arguments: [String]
    public let environment: [String: String]
    public let workingDirectoryURL: URL

    public init(
      executableURL: URL,
      arguments: [String],
      environment: [String: String],
      workingDirectoryURL: URL
    ) {
      self.executableURL = executableURL
      self.arguments = arguments
      self.environment = environment
      self.workingDirectoryURL = workingDirectoryURL
    }

    /// Resolves the user's login shell from `$SHELL`, matching what Terminal.app
    /// and every other macOS terminal emulator launches by default. Falls back
    /// to `/bin/zsh` (the macOS default login shell) only when `$SHELL` is
    /// absent or empty; never silently substitutes a different interactive
    /// program.
    public static func loginShell(
      workingDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> ClairLocalShellSpec {
      var environment = ProcessInfo.processInfo.environment
      let shellPath = environment["SHELL"].flatMap { $0.isEmpty ? nil : $0 } ?? "/bin/zsh"
      if environment["TERM"] == nil || environment["TERM"]?.isEmpty == true {
        environment["TERM"] = "xterm-256color"
      }
      return ClairLocalShellSpec(
        executableURL: URL(fileURLWithPath: shellPath),
        arguments: ["-l"],
        environment: environment,
        workingDirectoryURL: workingDirectoryURL
      )
    }
  }

  public typealias ClairLocalShellTerminationHandler = @Sendable (ClairLocalShellExit) -> Void

  public struct ClairLocalShellExit: Equatable, Sendable {
    public let status: Int32?
    public let signal: Int32?
    public let wasRequestedByClair: Bool
    public let didLaunch: Bool

    public init(
      status: Int32? = nil, signal: Int32? = nil, wasRequestedByClair: Bool = false,
      didLaunch: Bool = true
    ) {
      self.status = status
      self.signal = signal
      self.wasRequestedByClair = wasRequestedByClair
      self.didLaunch = didLaunch
    }
  }

  /// A single local, macOS-only PTY-backed shell process for the Mac app's own
  /// trusted Ghostty surface (T03). This is not the daemon-owned remote-attach
  /// path (T02's `ClairTerminalBoundary`/`ClairPTYAgentProcess` own that,
  /// for T04/T06 remote surfaces); both run
  /// their process as a `ClairPTYChild`, so a real PTY, not an emulated one,
  /// backs the surface.
  public final class ClairLocalShellSession: ClairTerminalProcess, @unchecked Sendable {
    private let child: ClairPTYChild
    private let spec: ClairLocalShellSpec
    private let cwd: Int32
    private let onTermination: ClairLocalShellTerminationHandler

    public init(
      spec: ClairLocalShellSpec = .loginShell(),
      limits: ClairTerminalLimits = .standard,
      size: ClairTerminalSize = try! ClairTerminalSize(),
      onTermination: @escaping ClairLocalShellTerminationHandler = { _ in }
    ) throws {
      self.spec = spec
      self.onTermination = onTermination
      self.child = try ClairPTYChild(limits: limits, size: size)
      let descriptor = Darwin.open(
        spec.workingDirectoryURL.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
      guard descriptor >= 0 else {
        throw ClairLocalShellError.workingDirectoryUnavailable(spec.workingDirectoryURL)
      }
      self.cwd = descriptor
    }

    deinit { Darwin.close(cwd) }

    public var terminalJournal: ClairTerminalJournal { child.journal }
    public var processID: Int32 { child.processID }
    public var isRunning: Bool { child.isRunning }
    public var terminalSize: ClairTerminalSize { child.terminalSize }

    public func start() throws {
      do {
        try child.start(
          executable: spec.executableURL, arguments: spec.arguments, environment: spec.environment, cwd: cwd,
          onExit: { [self] in
            onTermination(
              ClairLocalShellExit(status: $0.status, signal: $0.signal, wasRequestedByClair: $0.wasRequested))
          })
      } catch let failure as ClairPTYChild.Failure {
        throw failure == .alreadyStarted ? ClairLocalShellError.alreadyStarted : .launchFailed
      }
    }

    /// Convenience over `enqueueTerminalInput` for surface code that wants a
    /// thrown error instead of inspecting `ClairTerminalCommitOutcome`.
    public func write(_ bytes: Data) throws {
      guard enqueueTerminalInput(bytes) == .queued else {
        throw ClairLocalShellError.inputRejected
      }
    }

    public func enqueueTerminalInput(_ bytes: Data) -> ClairTerminalCommitOutcome { child.enqueue(bytes) }

    public func commitTerminalSignal(_ signal: Int32) -> ClairTerminalCommitOutcome { child.commit(signal: signal) }

    public func resizeTerminal(_ newSize: ClairTerminalSize) throws { try child.resize(newSize, whileStopping: true) }

    /// A reattaching client replays history drawn at whatever size the shell had, and an
    /// unchanged size raises no SIGWINCH, so a full-screen app (claude, vim) would never repaint.
    /// Nudging the height makes the kernel signal the foreground job, which redraws at `newSize`.
    // ponytail: two SIGWINCHs back to back (the master can't name the foreground pgrp on macOS).
    public func resizeAndRedraw(_ newSize: ClairTerminalSize) throws {
      let nudge = newSize.rows > 1 ? newSize.rows - 1 : newSize.rows + 1
      try resizeTerminal(ClairTerminalSize(rows: nudge, columns: newSize.columns))
      try resizeTerminal(newSize)
    }

    /// Hang up like a closed terminal: interactive shells ignore SIGTERM, so a closed pane's shell
    /// (and its pump thread) used to live on forever. SIGKILL follows for anything ignoring SIGHUP.
    public func terminate() {
      _ = commitTerminalSignal(SIGHUP)
      DispatchQueue.global().asyncAfter(deadline: .now() + 2) { [self] in
        _ = commitTerminalSignal(SIGKILL)
      }
    }
  }
#endif
