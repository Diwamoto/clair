#if os(macOS)
  import ClairDaemonKit
  import ClairWorkspace
  import Darwin
  import Foundation

  /// Identifies known CLI agents under shells owned by Clair's daemon. Process names are
  /// advisory UI facts; they never authorize commands or infer approval state. Only the process tree
  /// says which terminal an IPC caller runs in (`terminal(of:)`).
  enum ClairCLIProcessScanner {
    struct ProcessInfo {
      let pid: Int32
      let parent: Int32
      let name: String
      var path = ""
    }

    static func profiles(shells: [String: Int32]) -> [String: String] {
      let processes = snapshot()
      return shells.compactMapValues { profile(shell: $0, processes: processes) }
    }

    /// Every window asks every 2 s about the same terminals: one process snapshot, and one daemon round trip per key,
    /// serve them all for `profileTTL`. Advisory only — `terminal(of:)` (who an IPC caller is) never reads this cache.
    private static let profileLock = NSLock()
    nonisolated(unsafe) private static var profileCache: (at: TimeInterval, shells: [String: Int32], processes: [ProcessInfo])?
    static let profileTTL: TimeInterval = 1.5

    static func profiles(keys: [String]) -> [String: String] {
      let (shells, processes) = cached(keys: keys)
      return shells.compactMapValues { profile(shell: $0, processes: processes) }
    }

    /// Each terminal's running Claude Code: its session id and `idle` / `busy`, from the `~/.claude/sessions/<pid>.json`
    /// Claude Code keeps for every live CLI.
    // ponytail: an undocumented Claude Code file; when it is missing or changes shape the row stays plain 「Claude Code」.
    struct ClaudeLive: Equatable, Sendable {
      let session: String
      let status: String?
    }

    static func claudeSessions(keys: [String], home: URL = .homeDirectory) -> [String: ClaudeLive] {
      let (shells, processes) = cached(keys: keys)
      return shells.compactMapValues { shell in
        guard let agent = agent(shell: shell, processes: processes), agent.profile == "claude",
          let data = try? Data(contentsOf: home.appending(path: ".claude/sessions/\(agent.pid).json")),
          let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let session = o["sessionId"] as? String
        else { return nil }
        return ClaudeLive(session: session, status: o["status"] as? String)
      }
    }

    private static func cached(keys: [String]) -> (shells: [String: Int32], processes: [ProcessInfo]) {
      let now = Foundation.ProcessInfo.processInfo.systemUptime
      return profileLock.withLock {
        var cache = profileCache.flatMap { now - $0.at < profileTTL ? $0 : nil } ?? (at: now, shells: [:], processes: snapshot())
        let missing = keys.filter { cache.shells[$0] == nil }
        if !missing.isEmpty { cache.shells.merge(shells(keys: missing)) { $1 } }
        profileCache = cache
        let wanted = Set(keys)
        return (cache.shells.filter { wanted.contains($0.key) }, cache.processes)
      }
    }

    private static func shells(keys: [String]) -> [String: Int32] {
      let client = ClairDaemonControlClient(paths: ClairDaemonLauncher.paths)
      var shells: [String: Int32] = [:]
      for key in keys {
        if case .processID(let pid)? = try? client.terminal(.processID(key: key)), let pid {
          shells[key] = pid
        }
      }
      return shells
    }

    /// `extra`: callers that are not daemon shells, by their own pid (ADR-0042: chat panes' `claude`).
    static func terminal(of pid: Int32, keys: [String], extra: [String: Int32] = [:]) -> String? {
      terminal(of: pid, shells: shells(keys: keys).merging(extra) { a, _ in a }, processes: snapshot())
    }

    static func terminal(of pid: Int32, shells: [String: Int32], processes: [ProcessInfo]) -> String? {
      let keyByShell = Dictionary(shells.map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
      let parentOf = Dictionary(processes.map { ($0.pid, $0.parent) }, uniquingKeysWith: { a, _ in a })
      var current = pid
      var seen: Set<Int32> = []
      while current > 1, seen.insert(current).inserted {
        if let key = keyByShell[current] { return key }
        guard let next = parentOf[current] else { return nil }
        current = next
      }
      return nil
    }

    static func profile(shell: Int32, processes: [ProcessInfo]) -> String? { agent(shell: shell, processes: processes)?.profile }

    /// The known CLI running under `shell` and its process id.
    static func agent(shell: Int32, processes: [ProcessInfo]) -> (profile: String, pid: Int32)? {
      let byPID = Dictionary(uniqueKeysWithValues: processes.map { ($0.pid, $0) })
      for process in processes {
        // Claude's native installer runs `~/.local/share/claude/versions/<version>`, so its
        // process name is the version; name it by the directory that holds `versions/`.
        let parts = process.path.split(separator: "/")
        let name = parts.count > 2 && parts[parts.count - 2] == "versions"
          ? String(parts[parts.count - 3]) : process.name.lowercased()
        // agent registry: any registered AgentProfile is detectable by its id matching the process name.
        guard let profile = AgentProfile.named(name)?.id else { continue }
        var parent = process.parent
        var seen: Set<Int32> = [process.pid]
        while parent > 1, seen.insert(parent).inserted {
          if parent == shell { return (profile, process.pid) }
          guard let next = byPID[parent] else { break }
          parent = next.parent
        }
        if process.pid == shell { return (profile, process.pid) } // shell replaced itself with the CLI
      }
      return nil
    }

    private static func executablePath(_ pid: Int32) -> String {
      var buffer = [CChar](repeating: 0, count: 4096)  // PROC_PIDPATHINFO_MAXSIZE
      guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return "" }
      return String(cString: buffer)
    }

    private static func snapshot() -> [ProcessInfo] {
      var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0]
      var length = 0
      guard sysctl(&mib, 4, nil, &length, nil, 0) == 0 else { return [] }
      var entries = [kinfo_proc](repeating: kinfo_proc(), count: length / MemoryLayout<kinfo_proc>.stride + 128)
      let result = entries.withUnsafeMutableBufferPointer { buffer in
        sysctl(&mib, 4, buffer.baseAddress, &length, nil, 0)
      }
      guard result == 0 else { return [] }
      return entries.prefix(length / MemoryLayout<kinfo_proc>.stride).map { entry in
        let name = withUnsafeBytes(of: entry.kp_proc.p_comm) { bytes in
          String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
        }
        var info = ProcessInfo(pid: entry.kp_proc.p_pid, parent: entry.kp_eproc.e_ppid, name: name)
        if name.first?.isNumber == true { info.path = executablePath(info.pid) }  // version-named binaries only
        return info
      }
    }
  }
#endif
