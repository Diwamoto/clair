import ClairShared
import Foundation

// ADR-0035: the chat view for Claude Code. The GUI runs the user's own `claude` in headless stream-json mode and
// speaks its stdin/stdout protocol; this file is that protocol (UI-free, so the process wrapper, the view and the tests
// share it). The raw terminal stays canonical: the chat is a second surface on the same conversation (`--resume`).

public enum ClaudeChat {
  /// Arguments after `claude`. Permission prompts come to us as `can_use_tool` control requests on stdout and are
  /// answered on stdin; nothing is allowed unless a person answers (`Permission`, spec §8).
  /// `fork`: start `session` as a new branch of that conversation (`--resume <fork> --fork-session --session-id <session>`),
  /// for a conversation a terminal may still be writing; two processes must not append to one session.
  public static func arguments(session: String, resume: Bool, fork: String? = nil, settings: Settings = Settings()) -> [String] {
    let head = ["-p", "--input-format", "stream-json", "--output-format", "stream-json", "--verbose", "--include-partial-messages",
     "--permission-prompt-tool", "stdio"] + settings.arguments
    if let fork { return head + ["--resume", fork, "--fork-session", "--session-id", session] }
    return head + [resume ? "--resume" : "--session-id", session]
  }

  // MARK: Settings (ADR-0036: the composer row)

  /// The permission modes the chat offers, in ⇧⇥ order. `bypassPermissions` / `dontAsk` are deliberately absent:
  /// they would let tools run with no card at all.
  public enum Mode: String, Sendable, CaseIterable {
    case manual, acceptEdits, auto, plan
    public var next: Mode { let all = Mode.allCases; return all[(all.firstIndex(of: self)! + 1) % all.count] }
  }

  public enum Effort: String, Sendable, CaseIterable { case low, medium, high, xhigh, max }

  /// What `claude --model` takes, by family: the alias (always that family's newest), then its versions. nil is the
  /// user's own default.
  /// ponytail: a fixed list, so a new version waits for a Clair release (its alias reaches it at once); read `models`
  /// from Claude Code's `initialize` control response if that lags too often.
  public static let models = [
    "opus", "claude-opus-5-5", "claude-opus-5", "claude-opus-4-8", "claude-opus-4-7", "claude-opus-4-6",
    "sonnet", "claude-sonnet-5-5", "claude-sonnet-5",
    "fable", "claude-fable-5-2", "claude-fable-5-1", "claude-fable-5",
    "haiku", "claude-haiku-5-5", "claude-haiku-4-5",
  ]

  public static func isAlias(_ model: String) -> Bool { !model.hasPrefix("claude-") }

  /// The model to name on the button: the one chosen, or for an alias the version Claude Code says it runs.
  public static func shownModel(chosen: String?, current: String?) -> String? {
    guard let chosen else { return current }
    return isAlias(chosen) && current?.hasPrefix("claude-\(chosen)-") == true ? current : chosen
  }

  /// What a chat starts with. Every value is from a closed list, so nothing free-form reaches the shell line.
  public struct Settings: Sendable, Equatable {
    public var mode: Mode = .manual
    public var model: String?
    public var effort: Effort?
    public init(mode: Mode = .manual, model: String? = nil, effort: Effort? = nil) {
      self.mode = mode; self.model = model.flatMap { ClaudeChat.models.contains($0) ? $0 : nil }; self.effort = effort
    }
    var arguments: [String] {
      ["--permission-mode", mode.rawValue] + (model.map { ["--model", $0] } ?? []) + (effort.map { ["--effort", $0.rawValue] } ?? [])
    }
  }

  /// `claude-opus-5-5[1m]` → `Opus 5.5`; an alias → `Opus`. `short` drops the version for a narrow pane.
  public static func modelName(_ id: String, short: Bool = false) -> String {
    let base = id.split(separator: "[").first.map(String.init) ?? id
    var parts = base.split(separator: "-").map(String.init)
    if parts.first == "claude" { parts.removeFirst() }
    guard let family = parts.first, !family.isEmpty else { return id }
    let name = family.prefix(1).uppercased() + family.dropFirst()
    let version = parts.dropFirst().prefix { $0.allSatisfy(\.isNumber) && $0.count <= 2 }.joined(separator: ".")
    return short || version.isEmpty ? name : name + " " + version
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

  /// A new worktree's branch for a chat, from the request's ASCII words (`chat/fix-ime-return`), or the time when it
  /// has none. The person can rewrite it before sending.
  public static func branchSuggestion(_ text: String, now: Date = .now) -> String {
    let words = text.lowercased().split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }.prefix(4)
    if !words.isEmpty { return "chat/" + words.joined(separator: "-") }
    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "MMdd-HHmm"
    return "chat/" + f.string(from: now)
  }

  /// A run of tool calls in one line: 「2 つ読み、1 つ書き換え、1 回実行」.
  public static func toolSummary(_ names: [String]) -> String {
    var read = 0, wrote = 0, ran = 0, other = 0
    for n in names {
      switch n {
      case "Read", "Grep", "Glob", "LS", "WebFetch", "WebSearch", "NotebookRead": read += 1
      case "Edit", "Write", "MultiEdit", "NotebookEdit": wrote += 1
      case "Bash": ran += 1
      default: other += 1
      }
    }
    return [read > 0 ? tr("%@ つ読み", read) : nil, wrote > 0 ? tr("%@ つ書き換え", wrote) : nil, ran > 0 ? tr("%@ 回実行", ran) : nil,
            other > 0 ? tr("ほか %@ つ", other) : nil].compactMap { $0 }.joined(separator: tr("、"))
  }

  /// A long message's folded head (Claude Code folds long prompts too): its first `lines` lines, at most `chars`
  /// characters, ending in 「…」; nil when it fits and needs no fold.
  public static func folded(_ text: String, lines: Int = 10, chars: Int = 1000) -> String? {
    let all = text.split(separator: "\n", omittingEmptySubsequences: false)
    guard all.count > lines || text.count > chars else { return nil }
    return String(all.prefix(lines).joined(separator: "\n").prefix(chars)).trimmingCharacters(in: .whitespacesAndNewlines) + "…"
  }

  /// Claude Code's paste fold: a long paste sits in the input box as one token (「[貼り付けたテキスト #1 +42 行]」) and
  /// becomes the pasted text again when sent. nil for a paste short enough to stay as it is.
  public static func pasteToken(_ text: String, number: Int) -> String? {
    guard folded(text) != nil else { return nil }
    return tr("[貼り付けたテキスト #%@ +%@ 行]", number, text.split(separator: "\n", omittingEmptySubsequences: false).count)
  }

  /// The input box's text with each paste token still in it replaced by its paste.
  public static func expandingPastes(_ text: String, _ pastes: [String: String]) -> String {
    pastes.reduce(text) { $0.replacingOccurrences(of: $1.key, with: $1.value) }
  }

  /// Files and folders ride along as `@<absolute path>` (quoted when the path has a space), so Claude Code reads them
  /// itself; Clair never reads or sends their content.
  public static func withMentions(_ text: String, _ paths: [String]) -> String {
    let mentions = paths.map { $0.contains(where: \.isWhitespace) ? "@\"\($0)\"" : "@" + $0 }.joined(separator: " ")
    return mentions.isEmpty ? text : text.isEmpty ? mentions : text + "\n\n" + mentions
  }

  public static func interrupt(id: String) -> String {
    line(["type": "control_request", "request_id": id, "request": ["subtype": "interrupt"]])
  }

  public static func setMode(id: String, _ mode: Mode) -> String {
    line(["type": "control_request", "request_id": id, "request": ["subtype": "set_permission_mode", "mode": mode.rawValue]])
  }

  public static func setModel(id: String, _ model: String?) -> String {
    let m: Any = model.flatMap { models.contains($0) ? $0 : nil } ?? NSNull()
    return line(["type": "control_request", "request_id": id, "request": ["subtype": "set_model", "model": m]])
  }

  public static func setEffort(id: String, _ effort: Effort?) -> String {
    line(["type": "control_request", "request_id": id, "request": ["subtype": "apply_flag_settings", "settings": ["effortLevel": effort.map { $0.rawValue as Any } ?? NSNull()]]])
  }

  /// `summary` answers from the last response's usage, without extra token-count calls.
  public static func contextUsage(id: String) -> String {
    line(["type": "control_request", "request_id": id, "request": ["subtype": "get_context_usage", "detail": "summary"]])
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

  /// How full the context window is (`get_context_usage`). `parts` are the rows that occupy it, largest first.
  public struct Context: Sendable, Equatable {
    public let percentage: Int
    public let used: Int
    public let window: Int
    public let parts: [Part]
    public struct Part: Sendable, Equatable { public let name: String; public let tokens: Int }
  }

  public enum Event: Sendable, Equatable {
    case initialized(session: String, model: String?, mode: String?)
    case context(Context)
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
      return .initialized(session: session, model: o["model"] as? String, mode: o["permissionMode"] as? String)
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
    case "control_response":
      // Only the context report is read; the other requests' answers carry nothing the chat shows.
      guard let r = (o["response"] as? [String: Any])?["response"] as? [String: Any], let used = r["totalTokens"] as? Int,
        let window = r["rawMaxTokens"] as? Int ?? r["maxTokens"] as? Int, window > 0
      else { return .ignored }
      let parts = (r["categories"] as? [[String: Any]] ?? []).compactMap { c -> Context.Part? in
        guard c["kind"] as? String == "used", let name = c["name"] as? String, let t = c["tokens"] as? Int, t > 0 else { return nil }
        return Context.Part(name: name, tokens: t)
      }.sorted { $0.tokens > $1.tokens }
      let pct = (r["percentage"] as? NSNumber)?.doubleValue ?? Double(used) * 100 / Double(window)
      return .context(Context(percentage: Int(pct.rounded()), used: used, window: window, parts: parts))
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
    /// The permission mode Claude Code reports at start (`system/init`).
    public private(set) var mode: String?
    public private(set) var context: Context?
    /// A turn is in flight (sent, no result yet): the stop button shows and Return queues nothing.
    public private(set) var running = false
    private var nextID = 0
    public init() {}

    /// Items as the view lays them out: consecutive tool calls in one run, everything else alone.
    public static func runs(_ items: [Item]) -> [[Item]] {
      var runs: [[Item]] = []
      for item in items {
        if case .tool = item.kind, let last = runs.last?.last, case .tool = last.kind { runs[runs.count - 1].append(item) } else { runs.append([item]) }
      }
      return runs
    }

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
      case .initialized(let s, let m, let mode): session = s; model = m; self.mode = mode
      case .context(let c): context = c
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
