import ClairDaemonKit
import ClairTerminal
import ClairWorkspace
import Darwin
import Dispatch
import Foundation

/// `--flag value` pairs; unknown flags fail so a typo never silently falls back to a default.
private func flags(_ args: [String]) -> [String: String]? {
  var result: [String: String] = [:]
  var i = 0
  while i < args.count {
    guard args[i].hasPrefix("--"), i + 1 < args.count else { return nil }
    result[String(args[i].dropFirst(2))] = args[i + 1]
    i += 2
  }
  return result
}

private func daemonClient(_ directory: String?) -> ClairDaemonControlClient {
  let dir = directory.map { URL(fileURLWithPath: $0) } ?? ClairChannel.current.dataURL
  return ClairDaemonControlClient(paths: ClairDaemonPaths(directoryURL: dir))
}

private func fail(_ message: String) -> Int32 {
  FileHandle.standardError.write(Data("clair: \(message)\n".utf8))
  return 1
}

private func windowSize() -> ClairTerminalSize {
  var w = winsize()
  guard ioctl(STDOUT_FILENO, TIOCGWINSZ, &w) == 0, w.ws_row > 0, w.ws_col > 0,
    let size = try? ClairTerminalSize(rows: w.ws_row, columns: w.ws_col)
  else { return try! ClairTerminalSize() }
  return size
}

private func writeAll(_ fd: Int32, _ data: Data) throws {
  var rest = data[...]
  while !rest.isEmpty {
    let n = rest.withUnsafeBytes { Darwin.write(fd, $0.baseAddress, $0.count) }
    if n < 0 && errno == EINTR { continue }
    guard n > 0 else { throw ClairTerminalAttachError.rejected }
    rest = rest.dropFirst(n)
  }
}

/// Bridges this process's terminal (the Ghostty surface's PTY) to a daemon-owned shell.
/// stdin EOF only detaches: the shell keeps running in the daemon.
func runAttach(_ args: [String]) -> Int32 {
  guard let f = flags(args), let key = f["key"], let cwd = f["cwd"],
    Set(f.keys).isSubset(of: ["key", "cwd", "command", "directory"])
  else {
    _ = fail("usage: clair attach --key <key> --cwd <path> [--command <cmd>] [--directory <dir>]")
    return 2
  }
  let client = daemonClient(f["directory"])
  let environment = ProcessInfo.processInfo.environment.filter {
    ClairLocalTerminalHost.forwardedEnvironment.contains($0.key)
  }
  // The GUI starts the daemon just before it starts us, so give it a few seconds to come up.
  var attached: ClairTerminalAttach?
  var lastError: Error?
  for _ in 0..<50 where attached == nil {
    do {
      attached = try ClairTerminalAttach(
        client: client, key: key, cwd: cwd, command: f["command"], size: windowSize(), environment: environment)
    } catch {
      lastError = error
      Thread.sleep(forTimeInterval: 0.1)
    }
  }
  guard let attach = attached else {
    let reason = lastError.map { "\($0)" } ?? "unknown"
    return failAndReport(
      "cannot attach: \(reason)",
      "terminal: cannot attach (\(lastError.map(ClairIssueReporter.kind) ?? "unknown"))")
  }

  var original = termios()
  let isTTY = tcgetattr(STDIN_FILENO, &original) == 0
  if isTTY {
    var raw = original
    cfmakeraw(&raw)
    tcsetattr(STDIN_FILENO, TCSANOW, &raw)
  }
  defer { if isTTY { tcsetattr(STDIN_FILENO, TCSANOW, &original) } }

  signal(SIGWINCH, SIG_IGN)
  let winch = DispatchSource.makeSignalSource(signal: SIGWINCH, queue: .global())
  winch.setEventHandler { let s = windowSize(); try? attach.resize(rows: s.rows, columns: s.columns) }
  winch.resume()

  // Replayed history still holds the queries apps sent the old surface (OSC 4/10/11 colors, DA,
  // XTVERSION…). The new surface answers them into our stdin, and forwarding those answers would
  // type them into the shell. So flush the backlog first and discard whatever the surface replied.
  // ponytail: a 2 s cap on replay and a 100 ms settle; a surface slower than that still leaks replies.
  let replayDeadline = Date().addingTimeInterval(2)
  var open = true
  do {
    var replayed = true
    while open, replayed, Date() < replayDeadline {
      replayed = false
      open = try pumpRetrying(attach, waitMilliseconds: 0) { replayed = true; try writeAll(STDOUT_FILENO, $0) }
    }
  } catch {
    return failAndReport("lost the daemon: \(error)", "terminal: lost the daemon (\(ClairIssueReporter.kind(of: error)))")
  }
  if isTTY {
    Thread.sleep(forTimeInterval: 0.1)
    tcflush(STDIN_FILENO, TCIFLUSH)
  }
  // The 1 MB journal tail of a TUI (Claude Code, vim…) is mostly in-place diffs, which replay onto a
  // fresh surface as a near-blank screen. A size wiggle sends SIGWINCH so the app redraws in full.
  // ponytail: nudge, not a restored screen; a daemon-side VT (libghostty-vt on macOS) would replay exact state.
  func nudge() {
    let s = windowSize()
    if s.columns > 1 {
      try? attach.resize(rows: s.rows, columns: s.columns - 1)
      Thread.sleep(forTimeInterval: 0.05)
    }
    try? attach.resize(rows: s.rows, columns: s.columns)
  }
  if open { nudge() }
  // A command the daemon just started (an agent resumed after a Mac restart) is not running yet when
  // that nudge lands, and its first screen can stay blank until a resize. Nudge once more after its
  // startup output first goes quiet for a second.
  // ponytail: a 1 s quiet heuristic; a program silent longer mid-startup gets nudged early.
  var quietPumps = attach.startedFresh && f["command"] != nil ? 0 : -1
  var sawOutput = false

  let savedTermios = original
  let stdinReader = Thread {
    var buffer = [UInt8](repeating: 0, count: 4096)
    while true {
      let n = Darwin.read(STDIN_FILENO, &buffer, buffer.count)
      if n < 0 && errno == EINTR { continue }
      guard n > 0 else { break }
      do { try attach.send(Data(buffer.prefix(n))) } catch {
        // The daemon refused or missed these bytes (input queue full, a stall, or it is gone): drop
        // them and ring the bell. Only the output loop decides the daemon is lost; exiting here with
        // 0 would end the pane without its reconnect banner while that loop is still retrying.
        try? writeAll(STDOUT_FILENO, Data([0x07]))
      }
    }
    // Surface closed: leave the shell where it is and stop.
    if isTTY {
      var restored = savedTermios
      tcsetattr(STDIN_FILENO, TCSANOW, &restored)
    }
    exit(0)
  }
  stdinReader.start()

  while open {
    do {
      var wrote = false
      open = try pumpRetrying(attach, waitMilliseconds: 500) { wrote = true; try writeAll(STDOUT_FILENO, $0) }
      if quietPumps >= 0 {
        sawOutput = sawOutput || wrote
        quietPumps = wrote || !sawOutput ? 0 : quietPumps + 1
        if quietPumps == 2 { quietPumps = -1; if open { nudge() } }
      }
    } catch {
      return failAndReport("lost the daemon: \(error)", "terminal: lost the daemon (\(ClairIssueReporter.kind(of: error)))")
    }
  }
  return 0
}

/// A dropped control connection (daemon busy, sleep/wake, socket hiccup, a garbled reply) is retried
/// from the same cursor, which loses nothing; only a daemon that stays unreachable, or one that no
/// longer knows the session, ends the pane (the GUI then offers to reconnect). Replay goes through
/// this too: a hiccup right after attaching used to end the pane at once.
// ponytail: a fixed 15 s window; make it adaptive if long sleeps still end panes.
private func pumpRetrying(
  _ attach: ClairTerminalAttach, waitMilliseconds: Int, _ sink: (Data) throws -> Void
) throws -> Bool {
  var lostSince: Date?
  while true {
    do {
      return try attach.pump(waitMilliseconds: waitMilliseconds, sink)
    } catch let error as ClairDaemonError where !isRemoteFailure(error) && Date().timeIntervalSince(lostSince ?? Date()) < 15 {
      if lostSince == nil { lostSince = Date() }
      Thread.sleep(forTimeInterval: 0.5)
    }
  }
}

private func isRemoteFailure(_ error: ClairDaemonError) -> Bool {
  if case .remoteFailure = error { return true }
  return false
}

/// Closing a pane or quitting Clair also cuts the daemon off, but then the surface hangs up and
/// SIGHUP ends this process within the grace period, so only a pane left showing the error reports.
// ponytail: a fixed 3 s grace; a surface slower than that to hang up files a false report (once a day).
private func failAndReport(_ message: String, _ title: String) -> Int32 {
  let status = fail(message)
  Thread.sleep(forTimeInterval: 3)
  ClairIssueReporter.report(title, "`clair attach` ended its pane: \(message)")
  return status
}

func runDaemon(_ args: [String]) -> WorkbenchCLI.Outcome {
  guard let action = args.first, ["stop", "status"].contains(action), let f = flags(Array(args.dropFirst())), Set(f.keys).isSubset(of: ["directory"]) else {
    return WorkbenchCLI.usageFailure("clair daemon stop|status [--directory <dir>]")
  }
  let client = daemonClient(f["directory"])
  if action == "status" { return (try? client.health()) == nil ? WorkbenchCLI.daemonNotRunning : WorkbenchCLI.success(["running": true]) }
  do { try client.shutdown() } catch { return WorkbenchCLI.failure("notRunning", "\(error)", exit: 3) }
  return WorkbenchCLI.success()
}
