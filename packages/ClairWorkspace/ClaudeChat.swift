import ClairShared
import Foundation

// ADR-0035: the chat view for Claude Code. The GUI runs the user's own `claude` in headless stream-json mode and
// speaks its stdin/stdout protocol; this file is that protocol (UI-free, so the process wrapper, the view and the tests
// share it). The raw terminal stays canonical: the chat is a second surface on the same conversation (`--resume`).

public enum ClaudeChat {
  /// Tab path of a chat: `claude-chat:<session id>`. The id is also the conversation's Claude Code session id.
  public static let tabPrefix = "claude-chat:"
  public static func tabPath(_ id: String) -> String { tabPrefix + id }
  public static func id(tab path: String) -> String? { path.hasPrefix(tabPrefix) ? String(path.dropFirst(tabPrefix.count)) : nil }

  /// Arguments after `claude`. Permission prompts come to us as `can_use_tool` control requests on stdout and are
  /// answered on stdin; nothing is allowed unless a person answers (`Permission`, spec §8).
  /// `fork`: start `session` as a new branch of that conversation (`--resume <fork> --fork-session --session-id <session>`),
  /// for a conversation a terminal may still be writing; two processes must not append to one session.
  public static func arguments(session: String, resume: Bool, fork: String? = nil) -> [String] {
    let head = ["-p", "--input-format", "stream-json", "--output-format", "stream-json", "--verbose", "--include-partial-messages",
     "--permission-prompt-tool", "stdio"]
    if let fork { return head + ["--resume", fork, "--fork-session", "--session-id", session] }
    return head + [resume ? "--resume" : "--session-id", session]
  }

  // MARK: Input (what we write to stdin, one JSON object per line)

  public struct Image: Sendable, Equatable {
    public let mediaType: String
    public let base64: String
    public init(mediaType: String, base64: String) { self.mediaType = mediaType; self.base64 = base64 }
  }

  static func line(_ object: Any) -> String {
    String(decoding: (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data(), as: UTF8.self)
  }

  /// A user turn: image blocks first, then the text (the Messages API's content-block form).
  public static func userMessage(text: String, images: [Image] = []) -> String {
    var blocks: [[String: Any]] = images.map { ["type": "image", "source": ["type": "base64", "media_type": $0.mediaType, "data": $0.base64]] }
    if !text.isEmpty { blocks.append(["type": "text", "text": text]) }
    return line(["type": "user", "message": ["role": "user", "content": blocks], "parent_tool_use_id": NSNull()])
  }

  public static func interrupt(id: String) -> String {
    line(["type": "control_request", "request_id": id, "request": ["subtype": "interrupt"]])
  }

  public enum Answer: Sendable, Equatable { case allow, allowAlways, deny }

  /// The `control_response` to a `can_use_tool` request. Allow echoes the tool input back unchanged; "always" also
  /// returns the session-scoped permission updates (`Permission.alwaysJSON`); deny carries a message the model reads.
  public static func response(to p: Permission, _ answer: Answer) -> String {
    var body: [String: Any]
    switch answer {
    case .deny: body = ["behavior": "deny", "message": "The user denied this tool use in Clair."]
    case .allow, .allowAlways:
      body = ["behavior": "allow", "updatedInput": p.inputObject]
      if answer == .allowAlways, let updates = p.alwaysObject { body["updatedPermissions"] = updates }
    }
    return line(["type": "control_response", "response": ["subtype": "success", "request_id": p.id, "response": body]])
  }

  // MARK: Output (what we read from stdout)

  /// A `can_use_tool` request. `input` / `always` are kept as JSON text so the value stays Sendable and Equatable.
  public struct Permission: Sendable, Equatable, Identifiable {
    public let id: String
    public let tool: String
    /// One line: the command, the path, or the tool's first string argument.
    public let summary: String
    /// The card body: the whole command, or the edit as a short diff.
    public let detail: String
    let inputJSON: String
    /// Session-scoped rule/directory updates from the request's suggestions, or nil when it offers none.
    let alwaysJSON: String?
    public var canAlways: Bool { alwaysJSON != nil }
    var inputObject: [String: Any] { (try? JSONSerialization.jsonObject(with: Data(inputJSON.utf8))) as? [String: Any] ?? [:] }
    var alwaysObject: [[String: Any]]? { alwaysJSON.flatMap { (try? JSONSerialization.jsonObject(with: Data($0.utf8))) as? [[String: Any]] } }
  }

  public enum Block: Sendable, Equatable {
    case text(String)
    case thinking(String)
    case toolUse(id: String, name: String, summary: String)
  }

  public enum Event: Sendable, Equatable {
    case initialized(session: String, model: String?)
    case textDelta(String)
    case assistant([Block])
    case toolResult(id: String, text: String, isError: Bool)
    case interrupted
    case permission(Permission)
    case cancel(requestID: String)
    case result(isError: Bool, aborted: Bool, message: String?)
    case ignored
  }

  /// One stdout line. Anything that is not a JSON object (a login shell's banner) or not a message we show is `.ignored`.
  public static func decode(_ raw: String) -> Event {
    guard let o = (try? JSONSerialization.jsonObject(with: Data(raw.utf8))) as? [String: Any], let type = o["type"] as? String else { return .ignored }
    // A sub-agent's own stream (`Task`) is its parent's tool row; only the main thread is shown.
    if o["parent_tool_use_id"] is String { return .ignored }
    switch type {
    case "system":
      guard o["subtype"] as? String == "init", let session = o["session_id"] as? String else { return .ignored }
      return .initialized(session: session, model: o["model"] as? String)
    case "stream_event":
      guard let e = o["event"] as? [String: Any], e["type"] as? String == "content_block_delta",
        let d = e["delta"] as? [String: Any], d["type"] as? String == "text_delta", let t = d["text"] as? String
      else { return .ignored }
      return .textDelta(t)
    case "assistant":
      let content = (o["message"] as? [String: Any])?["content"] as? [[String: Any]] ?? []
      return .assistant(content.compactMap { b in
        switch b["type"] as? String {
        case "text": (b["text"] as? String).map(Block.text)
        case "thinking": (b["thinking"] as? String).flatMap { $0.isEmpty ? nil : Block.thinking($0) }
        case "tool_use":
          (b["id"] as? String).flatMap { id in
            (b["name"] as? String).map { .toolUse(id: id, name: $0, summary: describe(tool: $0, input: b["input"] as? [String: Any] ?? [:]).summary) }
          }
        default: nil
        }
      })
    case "user":
      let content = (o["message"] as? [String: Any])?["content"] as? [[String: Any]] ?? []
      if let r = content.first(where: { $0["type"] as? String == "tool_result" }), let id = r["tool_use_id"] as? String {
        return .toolResult(id: id, text: text(of: r["content"]), isError: r["is_error"] as? Bool ?? false)
      }
      return content.contains { ($0["text"] as? String)?.hasPrefix("[Request interrupted") == true } ? .interrupted : .ignored
    case "control_request":
      guard let id = o["request_id"] as? String, let r = o["request"] as? [String: Any], r["subtype"] as? String == "can_use_tool",
        let tool = r["tool_name"] as? String
      else { return .ignored }
      let input = r["input"] as? [String: Any] ?? [:]
      let d = describe(tool: tool, input: input)
      return .permission(Permission(
        id: id, tool: tool, summary: d.summary, detail: d.detail, inputJSON: line(input), alwaysJSON: sessionUpdates(r["permission_suggestions"])))
    case "control_cancel_request":
      return (o["request_id"] as? String).map { .cancel(requestID: $0) } ?? .ignored
    case "result":
      let reason = o["terminal_reason"] as? String ?? ""
      return .result(isError: o["is_error"] as? Bool ?? false, aborted: reason.hasPrefix("aborted"), message: o["result"] as? String)
    default: return .ignored
    }
  }

  /// "Always allow in this session": the suggested rules and directories, rewritten to the session (a suggestion's own
  /// destination may be a settings file, which would outlive it). A suggested mode change is never taken: it widens
  /// what every later tool call may do, not just this one.
  static func sessionUpdates(_ suggestions: Any?) -> String? {
    let kept = (suggestions as? [[String: Any]] ?? []).filter { ["addRules", "addDirectories"].contains($0["type"] as? String) }
      .map { s -> [String: Any] in var s = s; s["destination"] = "session"; return s }
    return kept.isEmpty ? nil : line(kept)
  }

  static func text(of content: Any?) -> String {
    if let s = content as? String { return s }
    return (content as? [[String: Any]] ?? []).compactMap { $0["text"] as? String }.joined(separator: "\n")
  }

  /// What a tool call does, for its row (`summary`, one line) and its permission card (`detail`).
  static func describe(tool: String, input: [String: Any]) -> (summary: String, detail: String) {
    func s(_ k: String) -> String? { input[k] as? String }
    let path = s("file_path") ?? s("notebook_path") ?? s("path")
    if let c = s("command") { return (c.split(whereSeparator: \.isNewline).first.map(String.init) ?? c, c) }
    if let path, let old = s("old_string"), let new = s("new_string") { return (path, "\(path)\n" + diff(old, new)) }
    if let path, let body = s("content") { return (path, "\(path)\n" + body.split(separator: "\n", omittingEmptySubsequences: false).prefix(12).map { "+ " + $0 }.joined(separator: "\n")) }
    if let one = path ?? s("pattern") ?? s("url") ?? s("query") ?? s("description") ?? s("prompt") { return (one, one) }
    let json = line(input)
    return (String(json.prefix(120)), json)
  }

  /// A short, line-based diff of an edit: removed lines then added ones, at most 12 each.
  static func diff(_ old: String, _ new: String) -> String {
    func lines(_ t: String, _ mark: String) -> [String] {
      let all = t.split(separator: "\n", omittingEmptySubsequences: false)
      return all.prefix(12).map { mark + $0 } + (all.count > 12 ? ["\(mark)… (+\(all.count - 12))"] : [])
    }
    return (lines(old, "- ") + lines(new, "+ ")).joined(separator: "\n")
  }

  // MARK: Transcript

  /// The chat as the view shows it. Pure state: feed it `Event`s from stdout and the user's own sends.
  public struct Transcript: Sendable, Equatable {
    public enum Decision: Sendable, Equatable { case allowed, allowedAlways, denied, cancelled }
    public struct ToolUse: Sendable, Equatable {
      public let useID: String
      public let name: String
      public let summary: String
      public var result: String?
      public var isError = false
    }
    public enum Kind: Sendable, Equatable {
      case user(String, images: Int)
      case text(String, streaming: Bool)
      case thinking(String)
      case tool(ToolUse)
      case permission(Permission, Decision?)
      case notice(String, isError: Bool)
    }
    public struct Item: Sendable, Equatable, Identifiable {
      public let id: Int
      public var kind: Kind
    }

    public private(set) var items: [Item] = []
    public private(set) var session: String?
    public private(set) var model: String?
    /// A turn is in flight (sent, no result yet): the stop button shows and Return queues nothing.
    public private(set) var running = false
    private var nextID = 0
    public init() {}

    /// The cards waiting for the person, oldest first.
    public var pending: [Permission] {
      items.compactMap { if case .permission(let p, nil) = $0.kind { p } else { nil } }
    }

    private mutating func add(_ kind: Kind) { items.append(Item(id: nextID, kind: kind)); nextID += 1 }

    public mutating func sent(_ text: String, images: Int = 0) { add(.user(text, images: images)); running = true }

    public mutating func decide(_ id: String, _ decision: Decision) {
      if let i = items.firstIndex(where: { if case .permission(let p, nil) = $0.kind { p.id == id } else { false } }),
        case .permission(let p, _) = items[i].kind { items[i].kind = .permission(p, decision) }
    }

    /// The process is gone: nothing can answer a waiting card any more.
    public mutating func ended(_ message: String?) {
      for p in pending { decide(p.id, .cancelled) }
      finishStreaming()
      running = false
      if let message { add(.notice(message, isError: true)) }
    }

    private mutating func finishStreaming() {
      for i in items.indices { if case .text(let t, true) = items[i].kind { items[i].kind = .text(t, streaming: false) } }
    }

    public mutating func apply(_ event: Event) {
      switch event {
      case .initialized(let s, let m): session = s; model = m
      case .textDelta(let d):
        if let last = items.indices.last, case .text(let t, true) = items[last].kind { items[last].kind = .text(t + d, streaming: true) }
        else { add(.text(d, streaming: true)) }
      case .assistant(let blocks):
        // The finished blocks replace what was streamed.
        while let last = items.last, case .text(_, true) = last.kind { items.removeLast() }
        for b in blocks {
          switch b {
          case .text(let t): if !t.isEmpty { add(.text(t, streaming: false)) }
          case .thinking(let t): add(.thinking(t))
          case .toolUse(let id, let name, let summary): add(.tool(ToolUse(useID: id, name: name, summary: summary)))
          }
        }
      case .toolResult(let id, let text, let isError):
        if let i = items.firstIndex(where: { if case .tool(let t) = $0.kind { t.useID == id } else { false } }), case .tool(var t) = items[i].kind {
          t.result = text; t.isError = isError; items[i].kind = .tool(t)
        }
      case .interrupted: add(.notice(tr("中断しました"), isError: false))
      case .permission(let p): add(.permission(p, nil))
      case .cancel(let id): decide(id, .cancelled)
      case .result(let isError, let aborted, let message):
        finishStreaming(); running = false
        if isError && !aborted { add(.notice(message ?? tr("エラーで終了しました"), isError: true)) }
      case .ignored: break
      }
    }
  }
}
