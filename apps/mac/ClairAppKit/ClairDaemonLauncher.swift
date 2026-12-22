import ClairShared
import ClairDaemonKit
import ClairWorkspace
import Foundation

#if os(macOS)
  /// T09: the Mac GUI does not own a PTY. It makes sure this channel's daemon is running and points
  /// each terminal surface at `clair attach`, which binds the surface to a daemon-owned shell.
  public enum ClairDaemonLauncher {
    public static var paths: ClairDaemonPaths {
      ClairDaemonPaths(directoryURL: ClairChannel.current.dataURL)
    }
    private static var client: ClairDaemonControlClient { ClairDaemonControlClient(paths: paths) }

    /// `ClairDaemon` and `clair` sit next to the app executable (`swift build` output or
    /// `Contents/MacOS`); `CLAIR_BIN_DIR` overrides for unusual layouts.
    static func binary(_ name: String) -> URL? {
      let dir =
        ProcessInfo.processInfo.environment["CLAIR_BIN_DIR"].map { URL(fileURLWithPath: $0) }
        ?? Bundle.main.executableURL?.deletingLastPathComponent()
      guard let url = dir?.appending(path: name),
        FileManager.default.isExecutableFile(atPath: url.path)
      else { return nil }
      return url
    }

    /// Starts the daemon unless one already answers. The daemon's own lock keeps it single-instance,
    /// so a race between two GUIs is harmless. Returns immediately; `clair attach` waits for it.
    @discardableResult
    public static func ensureRunning() -> Bool {
      if (try? client.health()) != nil { return true }
      guard let daemon = binary("ClairDaemon") else { return false }
      let process = Process()
      process.executableURL = daemon
      // N11: loopback-only remote listener; each channel owns a port so all of them can run.
      // `CLAIR_REMOTE_PORT` (scripts/dev-env.sh) lets a worktree's dev instance stay off Dev's port.
      let remotePort =
        ProcessInfo.processInfo.environment["CLAIR_REMOTE_PORT"]
        ?? ["stable": "47611", "dev": "47612", "rc": "47613"][ClairChannel.current.rawValue]!
      process.arguments = ["--directory", paths.directoryURL.path, "--remote-port", remotePort]
      process.standardInput = FileHandle.nullDevice
      process.standardOutput = FileHandle.nullDevice
      process.standardError = FileHandle.nullDevice
      return (try? process.run()) != nil
    }

    /// Variables the next shells get, prefixed onto `clair attach` with `/usr/bin/env` (the daemon forwards the
    /// attach client's environment). Never `setenv` after `ghostty_init`: libghostty caches `environ` and
    /// crashes reading it once a new key reallocs the array (#63).
    @MainActor public static var shellEnvironment: [String: String] = [:]

    /// The command a Ghostty surface runs for one pane. Fails closed with a visible message when
    /// the daemon binaries are missing, instead of silently falling back to a GUI-owned shell.
    @MainActor public static func attachCommand(key: String, cwd: String, command: String?) -> String {
      guard let clair = binary("clair") else {
        return "echo 'Clair: the clair executable was not found next to the app (set CLAIR_BIN_DIR).'; exit 1"
      }
      // The daemon may have died since launch; without this every new pane fails with
      // `controlSocketMissing` until the app restarts. `clair attach` retries for ~5 s meanwhile.
      Task.detached(priority: .userInitiated) { ensureRunning() }
      var parts = shellEnvironment.isEmpty ? [] : ["/usr/bin/env"] + shellEnvironment.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }
      parts += [
        clair.path, "attach", "--key", key, "--cwd", cwd, "--directory", paths.directoryURL.path,
      ]
      if let command, !command.isEmpty { parts += ["--command", command] }
      return parts.map(shellQuote).joined(separator: " ")
    }

    /// Starts the shell for `key` in the daemon without a surface, so an agent launched into a pane nobody shows
    /// (another Project, the concierge board) runs now. A surface mounted later attaches to it (`open` is idempotent per key).
    // ponytail: 80x24 until a surface attaches and resizes; Ghostty's own TERM/TERMINFO only once one does.
    @MainActor public static func startHeadless(key: String, cwd: String, command: String) {
      var env = shellEnvironment.filter { ClairLocalTerminalHost.forwardedEnvironment.contains($0.key) }
      env["TERM"] = "xterm-256color"; env["COLORTERM"] = "truecolor"
      Task.detached(priority: .userInitiated) {
        ensureRunning()
        for _ in 0..<50 {
          if case .opened? = try? client.terminal(.open(key: key, cwd: cwd, command: command, rows: 24, columns: 80, environment: env)) { return }
          try? await Task.sleep(for: .milliseconds(100))
        }
      }
    }

    /// Whether the daemon still runs a shell for `key`. Without a daemon nothing runs; when the daemon answers
    /// but this query fails, it says yes, so a caller never swaps the command under a live shell.
    static func hasLiveShell(key: String) -> Bool {
      let client = client
      guard (try? client.health()) != nil else { return false }
      guard case .processID(let pid)? = try? client.terminal(.processID(key: key)) else { return true }
      return pid != nil
    }

    /// The daemon answers that no shell runs for `key`, or there is no daemon. A slow daemon is not a gone shell: the
    /// caller ends the pane and starts its agent again.
    static func shellIsGone(key: String) -> Bool {
      do {
        guard case .processID(let pid) = try client.terminal(.processID(key: key)) else { return false }
        return pid == nil
      } catch ClairDaemonError.transportTimedOut { return false } catch { return true }
    }

    /// Which of `keys` have a running shell, and the daemon run that answered; nil unless a healthy daemon answered for all.
    /// Health comes last: a daemon that stopped or restarted in between must not vouch for the shells it took down.
    static func liveShells(keys: [String]) -> (daemon: UUID, live: Set<String>)? {
      let client = client
      var live: Set<String> = []
      for key in keys {
        guard case .processID(let pid)? = try? client.terminal(.processID(key: key)) else { return nil }
        if pid != nil { live.insert(key) }
      }
      guard let health = try? client.health(), health.status == .healthy else { return nil }
      return (health.instanceID, live)
    }

    /// Types `text` and Return into the daemon shell for `key` when no surface shows it (a headless agent in
    /// another Project). Return goes ~0.2 s later in its own write, so a TUI reads it as a key press, not a paste.
    static func submit(_ text: String, key: String) -> Bool {
      let client = client
      guard case .accepted? = try? client.terminal(.inputKey(key: key, bytes: Data(text.utf8))) else { return false }
      Task.detached {
        try? await Task.sleep(for: .milliseconds(200))
        _ = try? client.terminal(.inputKey(key: key, bytes: Data("\r".utf8)))
      }
      return true
    }

    /// Writes `text` raw into the daemon shell for `key`, no Return.
    static func type(_ text: String, key: String) -> Bool {
      if case .accepted? = try? client.terminal(.inputKey(key: key, bytes: Data(text.utf8))) { true } else { false }
    }

    /// Presses Escape in the daemon shell for `key` when no surface shows it: Claude Code stops its running turn.
    static func pressEscape(key: String) -> Bool {
      if case .accepted? = try? client.terminal(.inputKey(key: key, bytes: Data([0x1b]))) { true } else { false }
    }

    /// The user closed the pane: end that shell. Best effort; the daemon may already be gone.
    public static func closeSession(key: String) {
      _ = try? client.terminal(.close(key: key))
    }

    /// V09: set just before an update restart. The daemon and its shells then outlive this process and
    /// the relaunched app's restored panes reattach by the same `project#pane` key (ADR-0009).
    /// ponytail: the old daemon keeps serving until the next explicit quit; a control-protocol change
    /// across versions would need a version handshake before relying on this.
    @MainActor public static var keepsSessionsOnQuit = false

    /// Explicit Clair quit ends the daemon and its shells (spec §7); an update restart does not.
    /// Under `make dev` the script owns the daemon (shared by every dev session), so quitting one
    /// app must not kill the shells of the others.
    @MainActor public static func shutdown() {
      guard !keepsSessionsOnQuit, ProcessInfo.processInfo.environment["CLAIR_DEV_SUPERVISED"] == nil else { return }
      try? client.shutdown()
    }

    /// V16: settings' "install the `clair` command" — a symlink on PATH to the bundled CLI, like VS Code's `code`.
    public static let commandLink = URL(fileURLWithPath: "/usr/local/bin/clair")

    public static var isCommandInstalled: Bool {
      guard let clair = binary("clair") else { return false }
      return (try? FileManager.default.destinationOfSymbolicLink(atPath: commandLink.path)) == clair.path
    }

    /// Links without privileges when `/usr/local/bin` is writable, else asks for an administrator password.
    /// Never replaces a real file someone else put there.
    public static func installCommand() throws {
      guard let clair = binary("clair") else { throw InstallError(tr("clair 実行ファイルがアプリ内に見つかりません。")) }
      let fm = FileManager.default
      if (try? fm.attributesOfItem(atPath: commandLink.path)[.type] as? FileAttributeType) == .typeRegular {
        throw InstallError(tr("%@ に別のファイルがあります。削除してから再試行してください。", commandLink.path))
      }
      if (try? fm.removeItem(at: commandLink)) != nil || !fm.fileExists(atPath: commandLink.path),
        (try? fm.createSymbolicLink(at: commandLink, withDestinationURL: clair)) != nil
      { return }
      try runAsAdmin("mkdir -p /usr/local/bin && ln -sfn \(shellQuote(clair.path)) \(shellQuote(commandLink.path))")
      guard isCommandInstalled else { throw InstallError(tr("インストールを中止しました。")) }
    }

    /// Removes the link only when it points at this app's `clair`; a file or foreign link stays.
    public static func uninstallCommand() throws {
      guard isCommandInstalled else { throw InstallError(tr("%@ はこの Clair のリンクではないため削除しません。", commandLink.path)) }
      if (try? FileManager.default.removeItem(at: commandLink)) != nil { return }
      try runAsAdmin("rm -f \(shellQuote(commandLink.path))")
      guard !isCommandInstalled else { throw InstallError(tr("アンインストールを中止しました。")) }
    }

    private static func runAsAdmin(_ shell: String) throws {
      let apple = "do shell script \"" + shell.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        + "\" with administrator privileges"
      let p = Process()
      p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
      p.arguments = ["-e", apple]
      p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
      try p.run(); p.waitUntilExit()
    }

    public struct InstallError: LocalizedError {
      public let errorDescription: String?
      init(_ message: String) { errorDescription = message }
    }

    static func shellQuote(_ s: String) -> String {
      "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
  }
#endif
