import Foundation

/// A subagent Claude Code spawned, from `<session>/subagents/agent-<id>.meta.json` next to the parent transcript.
/// Only the directory listing and the small meta files are read; the transcript is parsed when the user opens one.
public struct ClaudeSubagent: Sendable, Codable, Equatable, Identifiable {
  public let id: String
  public let type: String
  public let description: String
  public let model: String?
  /// Claude Code writes `finished` when the subagent ends; missing means still running.
  public let finished: Bool
  // Not part of `agent.list`.
  public var depth = 1
  public var start = Date.distantPast
  public var path = ""

  enum CodingKeys: String, CodingKey { case id, type, description, model, finished }
}

public enum ClaudeSubagents {
  /// The subagents of a Claude Code session, oldest first. A missing directory or an unreadable / malformed
  /// meta file yields nothing for that entry.
  public static func list(session: String, home: URL = .homeDirectory) -> [ClaudeSubagent] {
    guard let transcript = AgentHistoryReader.claudeTranscript(session: session, home: home) else { return [] }
    let dir = transcript.deletingPathExtension().appending(path: "subagents")
    let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
    return files.compactMap { meta -> ClaudeSubagent? in
      let name = meta.lastPathComponent
      guard name.hasPrefix("agent-"), name.hasSuffix(".meta.json"),
        let o = (try? Data(contentsOf: meta)).flatMap({ try? JSONSerialization.jsonObject(with: $0) }) as? [String: Any],
        let type = o["agentType"] as? String
      else { return nil }
      let id = String(name.dropFirst("agent-".count).dropLast(".meta.json".count))
      let file = dir.appending(path: "agent-\(id).jsonl")
      // ponytail: the transcript's creation time, not its first line's timestamp (cheaper, same order).
      let start = (try? file.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast
      var s = ClaudeSubagent(id: id, type: type, description: o["description"] as? String ?? type,
        model: o["model"] as? String, finished: o["finished"] as? Bool ?? false)
      s.depth = max(1, (o["spawnDepth"] as? NSNumber)?.intValue ?? 1)
      s.start = start
      s.path = file.path
      return s
    }.sorted { ($0.start, $0.id) < ($1.start, $1.id) }
  }
}
