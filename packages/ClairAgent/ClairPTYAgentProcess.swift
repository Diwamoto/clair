import ClairShared
import ClairTerminal
import Dispatch
import Foundation

#if os(macOS)
  import Darwin
#endif

/// Select this factory on a registered provider to launch its unmodified TUI.
/// All three standard descriptors share one controlling terminal; stdout and
/// stderr ordering is the PTY's byte ordering, never a decoded provider event.
public struct ClairPTYAgentProcessFactory: ClairAgentProcessFactory {
  public let terminalLimits: ClairTerminalLimits
  public let initialSize: ClairTerminalSize

  public init(
    terminalLimits: ClairTerminalLimits = .standard,
    initialSize: ClairTerminalSize = try! ClairTerminalSize()
  ) {
    self.terminalLimits = terminalLimits
    self.initialSize = initialSize
  }

  public func makeProcess(
    spec: ClairAgentLaunchSpec,
    onTermination: @escaping ClairAgentTerminationHandler
  ) throws -> any ClairAgentProcess {
    #if os(macOS)
      return try ClairPTYAgentProcess(
        spec: spec, limits: terminalLimits, size: initialSize, onTermination: onTermination)
    #else
      throw ClairAgentError.unsupportedPlatform
    #endif
  }
}

#if os(macOS)
  final class ClairPTYAgentProcess: ClairAgentProcess, ClairTerminalProcess,
    @unchecked Sendable
  {
    private let child: ClairPTYChild
    private let spec: ClairAgentLaunchSpec
    private let cwd: Int32
    private let device: UInt64
    private let inode: UInt64
    private let onTermination: ClairAgentTerminationHandler
    // Guarded by `child.lock`, so they settle in the same step that marks the child stopped.
    private var pendingCleanup = false
    private var cleanupWasIssued = false
    private var exitValue: ClairAgentProcessExit?

    init(
      spec: ClairAgentLaunchSpec, limits: ClairTerminalLimits, size: ClairTerminalSize,
      onTermination: @escaping ClairAgentTerminationHandler
    ) throws {
      self.spec = spec
      self.onTermination = onTermination
      self.child = try ClairPTYChild(limits: limits, size: size)
      let descriptor =
        spec.workingDirectoryDescriptor.map { fcntl($0, F_DUPFD_CLOEXEC, 3) }
        ?? Darwin.open(
          spec.workingDirectoryURL.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
      guard descriptor >= 0 else {
        throw ClairAgentError.workingDirectoryDescriptorUnavailable(spec.workingDirectoryURL)
      }
      var info = stat()
      guard fstat(descriptor, &info) == 0, info.st_mode & mode_t(S_IFMT) == mode_t(S_IFDIR) else {
        Darwin.close(descriptor)
        throw ClairAgentError.workingDirectoryChanged(spec.workingDirectoryURL)
      }
      self.cwd = descriptor
      self.device = spec.workingDirectoryDevice ?? UInt64(info.st_dev)
      self.inode = spec.workingDirectoryInode ?? UInt64(info.st_ino)
    }

    deinit { Darwin.close(cwd) }
    var terminalJournal: ClairTerminalJournal { child.journal }
    var processID: Int32 { child.processID }
    var isRunning: Bool { child.isRunning }
    var hasPendingCleanup: Bool { child.lock.withLock { pendingCleanup } }
    var terminalSize: ClairTerminalSize { child.terminalSize }

    func start() throws -> ClairAgentProcessStartOutcome {
      do {
        try child.start(
          executable: spec.executableURL, arguments: spec.arguments, environment: spec.environment, cwd: cwd,
          check: checkWorkingDirectory,
          settle: { [self] in settle($0, supervisorPID: $1) },
          onExit: { [self] in onTermination(Self.exit($0)) })
      } catch let failure as ClairPTYChild.Failure {
        switch failure {
        case .alreadyStarted: throw ClairAgentError.processAlreadyStarted
        case .outOfMemory: throw ClairAgentError.processCreationFailed
        case .launchFailed: throw ClairAgentError.processLaunchFailed
        }
      }
      return .running
    }

    /// The directory held open since `init` is still the one at the path.
    private func checkWorkingDirectory() throws {
      var held = stat()
      var path = stat()
      guard fstat(cwd, &held) == 0, lstat(spec.workingDirectoryURL.path, &path) == 0,
        held.st_mode & mode_t(S_IFMT) == mode_t(S_IFDIR),
        path.st_mode & mode_t(S_IFMT) == mode_t(S_IFDIR),
        UInt64(held.st_dev) == device, UInt64(held.st_ino) == inode,
        UInt64(path.st_dev) == device, UInt64(path.st_ino) == inode
      else { throw ClairAgentError.workingDirectoryChanged(spec.workingDirectoryURL) }
    }

    private static func exit(_ exit: ClairPTYChild.Exit) -> ClairAgentProcessExit {
      ClairAgentProcessExit(
        status: exit.status, signal: exit.signal,
        wasRequestedByClair: exit.wasRequested, wasForceTerminated: exit.wasForced)
    }

    private func settle(_ exit: ClairPTYChild.Exit, supervisorPID: Int32) {
      // SIGKILL is the supervisor's normal, deliberate group cleanup exit.
      cleanupWasIssued = exit.isReported && (exit.supervisorStatus & 0x7f) == SIGKILL
      pendingCleanup = !cleanupWasIssued
      if !pendingCleanup {
        pendingCleanup = Darwin.kill(-supervisorPID, 0) == 0 || errno != ESRCH
      }
      exitValue = Self.exit(exit)
    }

    func enqueueTerminalInput(_ bytes: Data) -> ClairTerminalCommitOutcome { child.enqueue(bytes) }

    func commitTerminalSignal(_ signal: Int32) -> ClairTerminalCommitOutcome { child.commit(signal: signal) }

    func resizeTerminal(_ newSize: ClairTerminalSize) throws { try child.resize(newSize, whileStopping: false) }

    func send(signal: ClairAgentSignal) async throws {
      guard commitTerminalSignal(signal.rawValue) == .queued else {
        throw ClairAgentError.signalFailed
      }
    }

    func terminate(gracePeriod: TimeInterval) async throws -> ClairAgentProcessExit {
      if let completed = completedExit() { return completed }
      _ = commitTerminalSignal(SIGTERM)
      if let value = await awaitExit(seconds: max(0, min(30, gracePeriod))) { return value }
      return try await forceTerminate()
    }

    func forceTerminate() async throws -> ClairAgentProcessExit {
      if let completed = completedExit() { return completed }
      _ = commitTerminalSignal(SIGKILL)
      if let value = await awaitExit(seconds: 2) { return value }
      throw ClairAgentError.processTerminationFailed
    }

    func rawOutput() async -> ClairAgentRawOutput {
      // Compatibility with H04; the live raw path uses the cursor journal.
      let state = terminalJournal.snapshot()
      let cursor = ClairTerminalCursor(epoch: state.epoch, offset: state.retainedStart)
      let frame = try? terminalJournal.read(from: cursor)
      return ClairAgentRawOutput(
        stdout: frame?.bytes ?? Data(),
        isTruncated: state.historyTruncated || state.endOffset - state.retainedStart > 65_536)
    }

    private func completedExit() -> ClairAgentProcessExit? {
      child.lock.withLock {
        if child.handle == nil { return ClairAgentProcessExit(didLaunch: false) }
        if pendingCleanup, cleanupWasIssued, let handle = child.handle, exitValue != nil, !child.running {
          // Never signal a numeric PGID after reaping its owner. A retry only
          // probes disappearance; an ambiguous result retains the fence.
          if Darwin.kill(-handle.supervisor_pid, 0) < 0 && errno == ESRCH { pendingCleanup = false }
        }
        return pendingCleanup ? nil : exitValue
      }
    }

    private func awaitExit(seconds: TimeInterval) async -> ClairAgentProcessExit? {
      let clock = ContinuousClock()
      let deadline = clock.now.advanced(by: .seconds(seconds))
      repeat {
        if let value = completedExit() { return value }
        // Cleanup must still yield and progress if its caller was cancelled.
        await withCheckedContinuation { continuation in
          DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + .milliseconds(10)) {
            continuation.resume()
          }
        }
      } while clock.now < deadline
      return completedExit()
    }
  }
#endif
