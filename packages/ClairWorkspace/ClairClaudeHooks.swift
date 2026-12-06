import Foundation

/// Claude Code's official hooks report an agent's state to Clair (`agent.report`): working on a prompt or
/// after a tool ran, blocked on a permission or question dialog, done when a turn ends. Installed into
/// `~/.claude/settings.json` next to the user's own hooks; outside a Clair terminal the command does nothing.
/// ADR-0042 adds Clair's harness: its rules at session start, and terminal questions redirected to the decision sheet.
public enum ClairClaudeHooks {
  static let marker = "clair agent.report"
  /// The hook's stdin is Claude Code's JSON; its `session_id` lets Clair reopen the conversation after a restart.
  /// `done` also passes the reply that ended the turn (Stop's `last_assistant_message`, read with macOS's plutil)
  /// so the notice says what happened.
  // ponytail: the CLI types a bare number/true/false value, so a reply that is only "42" fails the report; send the message on its own call if that bites.
  static func command(_ state: String) -> String {
    let session = #"$(printf %s "$j" | sed -n 's/.*"session_id" *: *"\([A-Za-z0-9_-]*\)".*/\1/p' | head -n 1)"#
    let message = state == "done" ? #" message="$(printf %s "$j" | plutil -extract last_assistant_message raw -o - - 2>/dev/null | head -c 2000)""# : ""
    return "[ -n \"$CLAIR_TERMINAL_KEY\" ] && command -v clair >/dev/null && { j=$(cat); \(marker) state=\(state) session=\"\(session)\"\(message) >/dev/null 2>&1; }; true"
  }
  /// ADR-0042: hand every agent Clair's rules when a session starts (also after /clear and compaction).
  static let harness = "[ -n \"$CLAIR_TERMINAL_KEY\" ] && command -v clair >/dev/null && clair harness; true"
  /// ADR-0042: a question in the terminal goes to the decision sheet instead; the reason reaches the agent.
  static let askRedirect = #"[ -n "$CLAIR_TERMINAL_KEY" ] && command -v clair >/dev/null && printf '%s' '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"Clair のターミナルでは端末で質問しない。clair ask post の判断シートで聞く(カードが無ければ先に clair todo attach)。書き方は skill clair-card。"}}'; true"#
  /// event → (matcher, command). `Notification` fires for other reasons too (idle, auth); only dialogs block.
  static let events: [(event: String, matcher: String?, command: String)] = [
    ("UserPromptSubmit", nil, command("working")),
    ("PostToolUse", nil, command("working")),
    ("Notification", "permission_prompt|elicitation_dialog", command("blocked")),
    ("Stop", nil, command("done")),
    ("SessionStart", nil, harness),
    ("PreToolUse", "AskUserQuestion", askRedirect),
  ]

  public static func isInstalled(home: URL = .homeDirectory) -> Bool {
    guard let hooks = (try? ClairClaudeEditor.read(home))?["hooks"] as? [String: Any] else { return false }
    // The exact command, so an install from an older Clair reads as not installed and the reinstall picks up the new one.
    return events.allSatisfy { e in
      ((hooks[e.event] as? [[String: Any]]) ?? []).contains { (($0["hooks"] as? [[String: Any]]) ?? []).contains { $0["command"] as? String == e.command } }
    }
  }

  /// Replaces Clair's entries (so a reinstall picks up new ones) and keeps every other hook.
  public static func install(home: URL = .homeDirectory) throws {
    var json = try ClairClaudeEditor.read(home)
    var hooks = removingOurs(json["hooks"] as? [String: Any] ?? [:])
    for e in events {
      var entry: [String: Any] = ["hooks": [["type": "command", "command": e.command]]]
      if let m = e.matcher { entry["matcher"] = m }
      hooks[e.event] = ((hooks[e.event] as? [[String: Any]]) ?? []) + [entry]
    }
    json["hooks"] = hooks
    try ClairClaudeEditor.write(json, home)
  }

  public static func uninstall(home: URL = .homeDirectory) throws {
    var json = try ClairClaudeEditor.read(home)
    guard let hooks = json["hooks"] as? [String: Any] else { return }
    let kept = removingOurs(hooks)
    json["hooks"] = kept.isEmpty ? nil : kept
    try ClairClaudeEditor.write(json, home)
  }

  private static func ours(_ entry: [String: Any]) -> Bool {
    ((entry["hooks"] as? [[String: Any]]) ?? []).contains { ($0["command"] as? String).map { c in [marker, "clair harness", "clair ask post"].contains { c.contains($0) } } == true }
  }

  private static func removingOurs(_ hooks: [String: Any]) -> [String: Any] {
    var out = hooks
    for (event, value) in hooks {
      guard let entries = value as? [[String: Any]] else { continue }
      let kept = entries.filter { !ours($0) }
      out[event] = kept.isEmpty ? nil : kept
    }
    return out
  }
}
