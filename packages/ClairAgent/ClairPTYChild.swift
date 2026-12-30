import ClairTerminal
import Foundation

#if os(macOS)
  import ClairPTY
  import Darwin

  /// One child process on a real PTY: spawn, the input queue, signals, resize, and the pump that journals its output and
  /// reaps it. `ClairPTYAgentProcess` and `ClairLocalShellSession` are both one of these plus their own rules.
  package final class ClairPTYChild: @unchecked Sendable {
    package enum Failure: Error {
      case alreadyStarted
      case outOfMemory
      case launchFailed
    }

    package struct Exit: Sendable {
      package let status: Int32?
      package let signal: Int32?
      package let wasRequested: Bool
      package let wasForced: Bool
      /// The supervisor delivered a valid report. Without one the exit is a guess and ownership is unproven.
      package let isReported: Bool
      package let supervisorStatus: Int32
    }

    package let journal: ClairTerminalJournal
    /// Guards everything below, plus whatever state an owner settles together with the exit (`settle`).
    package let lock = NSLock()
    package private(set) var handle: clair_pty_handle?
    package private(set) var running = false
    private let limits: ClairTerminalLimits
    private var started = false
    private var requested = false
    private var forced = false
    private var input = Data()
    private var inputFailed = false
    private var size: ClairTerminalSize

    package init(limits: ClairTerminalLimits, size: ClairTerminalSize) throws {
      self.limits = limits
      self.size = size
      self.journal = try ClairTerminalJournal(capacity: limits.journalBytes)
    }

    package var processID: Int32 { lock.withLock { handle?.provider_pid ?? 0 } }
    package var isRunning: Bool { lock.withLock { running } }
    package var terminalSize: ClairTerminalSize { lock.withLock { size } }

    /// `check` runs once this child counts as started, right before the spawn. `settle` runs under `lock`, in the same
    /// step that marks the child stopped; `onExit` runs after it, without the lock.
    package func start(
      executable: URL, arguments: [String], environment: [String: String], cwd: Int32,
      check: () throws -> Void = {},
      settle: @escaping @Sendable (Exit, _ supervisorPID: Int32) -> Void = { _, _ in },
      onExit: @escaping @Sendable (Exit) -> Void
    ) throws {
      try lock.withLock {
        guard !started else { throw Failure.alreadyStarted }
        started = true
        try check()
        let argv = try Self.strings([executable.path] + arguments)
        defer { for pointer in argv { free(pointer) } }
        let envp = try Self.strings(environment.keys.sorted().map { "\($0)=\(environment[$0]!)" })
        defer { for pointer in envp { free(pointer) } }
        var argvBuffer = argv + [nil]
        var envpBuffer = envp + [nil]
        var spawned = clair_pty_handle()
        let result = argvBuffer.withUnsafeMutableBufferPointer { a in
          envpBuffer.withUnsafeMutableBufferPointer { e in
            clair_pty_spawn(
              executable.path, a.baseAddress, e.baseAddress, cwd, size.rows, size.columns, &spawned)
          }
        }
        guard result == 0 else {
          journal.finish(inputIsUncertain: false)
          throw Failure.launchFailed
        }
        handle = spawned
        running = true
        let owned = spawned
        // A dedicated thread: this loop lives as long as the child, and parking one per child
        // on GCD's capped pool starved the control socket (clair attach: transportTimedOut).
        let thread = Thread { [self] in pump(owned, settle: settle, onExit: onExit) }
        thread.qualityOfService = .userInitiated  // like the control socket's threads (#81)
        thread.start()
      }
    }

    package func enqueue(_ bytes: Data) -> ClairTerminalCommitOutcome {
      lock.withLock {
        guard running, !inputFailed, !requested, !bytes.isEmpty,
          bytes.count <= ClairTerminalFrame.maximumPayloadBytes,
          bytes.count <= limits.inputBytes - input.count
        else { return .rejected }
        input.append(bytes)
        return .queued
      }
    }

    @discardableResult
    package func commit(signal: Int32) -> ClairTerminalCommitOutcome {
      lock.withLock {
        guard [SIGINT, SIGTERM, SIGHUP, SIGKILL].contains(signal), running,
          let handle, handle.control_fd >= 0
        else { return .rejected }
        var byte = UInt8(signal)
        var result: Int
        repeat {
          result = Darwin.write(handle.control_fd, &byte, 1)
        } while result < 0 && errno == EINTR
        guard result == 1 else { return .rejected }
        if signal == SIGTERM || signal == SIGKILL { requested = true }
        if signal == SIGKILL { forced = true }
        return .queued
      }
    }

    /// `whileStopping`: whether a child already told to stop still takes a new size.
    package func resize(_ newSize: ClairTerminalSize, whileStopping: Bool) throws {
      try lock.withLock {
        guard running, whileStopping || !requested, let handle else { throw ClairTerminalError.closed }
        guard clair_pty_resize(handle.master_fd, newSize.rows, newSize.columns) == 0 else {
          throw ClairTerminalError.ioFailure
        }
        size = newSize
      }
    }

    private func pump(
      _ owned: clair_pty_handle, settle: (Exit, Int32) -> Void, onExit: (Exit) -> Void
    ) {
      var outputFailed = false
      var buffer = [UInt8](repeating: 0, count: 16_384)
      var supervisorStatus: Int32 = 0
      var reaped = false
      while !reaped {
        let wantsWrite = lock.withLock { !input.isEmpty && !inputFailed }
        var pfd = pollfd(
          fd: owned.master_fd, events: Int16(POLLIN | (wantsWrite ? POLLOUT : 0)), revents: 0)
        let polled = Darwin.poll(&pfd, 1, 10)
        if polled < 0 && errno != EINTR {
          outputFailed = true
          commit(signal: SIGKILL)
        }
        if pfd.revents & Int16(POLLIN | POLLHUP) != 0 {
          outputFailed = drain(owned.master_fd, buffer: &buffer) || outputFailed
        }
        if pfd.revents & Int16(POLLOUT) != 0 {
          lock.withLock {
            guard !input.isEmpty, !inputFailed else { return }
            let count = input.withUnsafeBytes { bytes in
              Darwin.write(owned.master_fd, bytes.baseAddress, min(bytes.count, 16_384))
            }
            if count > 0 {
              input.removeFirst(count)
            } else if count < 0 && errno != EINTR && errno != EAGAIN {
              inputFailed = true
            }
          }
        }
        if outputFailed || lock.withLock({ inputFailed }) { commit(signal: SIGKILL) }
        let waited = Darwin.waitpid(owned.supervisor_pid, &supervisorStatus, WNOHANG)
        if waited == owned.supervisor_pid {
          reaped = true
        } else if waited < 0 && errno != EINTR {
          // A stolen/missing wait record cannot establish process ownership.
          onExit(finish(owned, supervisorStatus: 0, report: nil, outputFailed: true, settle: settle))
          return
        }
      }
      outputFailed = drain(owned.master_fd, buffer: &buffer) || outputFailed
      var report = clair_pty_exit()
      let count = Darwin.read(owned.status_fd, &report, MemoryLayout<clair_pty_exit>.size)
      onExit(
        finish(
          owned, supervisorStatus: supervisorStatus,
          report: count == MemoryLayout<clair_pty_exit>.size ? report : nil,
          outputFailed: outputFailed, settle: settle))
    }

    private func finish(
      _ owned: clair_pty_handle, supervisorStatus: Int32, report: clair_pty_exit?,
      outputFailed: Bool, settle: (Exit, Int32) -> Void
    ) -> Exit {
      let isReported = report?.error == 0
      let status = report?.wait_status ?? 0
      let signal = status & 0x7f
      return lock.withLock {
        let exit = Exit(
          status: signal == 0 && isReported ? (status >> 8) & 0xff : nil,
          signal: signal != 0 && isReported ? signal : (isReported ? nil : SIGKILL),
          wasRequested: requested, wasForced: forced, isReported: isReported,
          supervisorStatus: supervisorStatus)
        running = false
        settle(exit, owned.supervisor_pid)
        journal.finish(
          inputIsUncertain: inputFailed || !input.isEmpty,
          outputFailed: outputFailed || !isReported)
        input.removeAll()
        Darwin.close(owned.master_fd)
        Darwin.close(owned.control_fd)
        Darwin.close(owned.status_fd)
        handle?.master_fd = -1
        handle?.control_fd = -1
        handle?.status_fd = -1
        return exit
      }
    }

    private func drain(_ fd: Int32, buffer: inout [UInt8]) -> Bool {
      // A bounded turn prevents an indefinitely noisy child starving input
      // and reaping. On final EOF the same loop drains the finite kernel buffer.
      for _ in 0..<256 {
        let count = Darwin.read(fd, &buffer, buffer.count)
        if count > 0 {
          do { try journal.append(Data(buffer.prefix(count))) } catch { return true }
        } else if count == 0 || (count < 0 && (errno == EAGAIN || errno == EIO)) {
          return false
        } else if errno != EINTR {
          return true
        }
      }
      return false
    }

    private static func strings(_ values: [String]) throws -> [UnsafeMutablePointer<CChar>?] {
      var result: [UnsafeMutablePointer<CChar>?] = []
      for value in values {
        guard let pointer = strdup(value) else {
          for pointer in result { free(pointer) }
          throw Failure.outOfMemory
        }
        result.append(pointer)
      }
      return result
    }
  }
#endif
