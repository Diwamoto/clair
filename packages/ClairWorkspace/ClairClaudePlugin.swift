import Foundation

/// ADR-0043: Clair reaches Claude Code as one plugin, `clair@clair`: its MCP server (whose `initialize` hands every agent
/// the cheat sheet of Clair's operations), its skills and its hooks. The plugin sits in a directory marketplace Clair
/// writes into its own support folder. Claude Code loads a directory plugin in place, so `write` (on install and at every
/// launch) updates every agent at its next session; nothing needs reinstalling when Clair updates.
public enum ClairClaudePlugin {
  public static let id = "clair@clair"
  /// The MCP server's name inside the plugin: Claude Code calls its tools `mcp__plugin_clair_clair__<tool>`.
  public static let tools = "mcp__plugin_clair_clair"
  /// Runs `claude <arguments>`; the app supplies the user's login PATH.
  public typealias Claude = ([String]) -> (ok: Bool, out: String)

  public static func dir(home: URL = .homeDirectory) -> URL { home.appending(path: "Library/Application Support/Clair/claude-plugin") }

  /// Path inside the marketplace → content.
  static var files: [String: String] {
    let about = "Clair のエディタ・ターミナル・看板を agent から使う: MCP、skill、状態通知とハーネスの hooks"
    var files = [
      ".claude-plugin/marketplace.json": json([
        "name": "clair", "owner": ["name": "Clair"], "metadata": ["description": about],
        "plugins": [["name": "clair", "source": "./clair", "description": about]],
      ]),
      "clair/.claude-plugin/plugin.json": json(["name": "clair", "description": about, "author": ["name": "Clair"]]),
      "clair/.mcp.json": json(["mcpServers": ["clair": ["command": "clair", "args": ["mcp", "serve"]]]]),
      "clair/hooks/hooks.json": json(["hooks": ClairClaudeHooks.entries]),
    ]
    for s in ClairSkills.all { files["clair/skills/\(s.name)/SKILL.md"] = s.markdown }
    return files
  }

  /// Rewrites the marketplace from what this Clair ships; a skill it no longer ships goes with the old folder.
  public static func write(home: URL = .homeDirectory) throws {
    let root = dir(home: home)
    try? FileManager.default.removeItem(at: root.appending(path: "clair/skills"))
    for (path, text) in files {
      let url = root.appending(path: path)
      try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try text.write(to: url, atomically: true, encoding: .utf8)
    }
  }

  /// Whether Claude Code lists the plugin as installed (`~/.claude/plugins/installed_plugins.json`).
  public static func isInstalled(home: URL = .homeDirectory) -> Bool {
    guard let data = FileManager.default.contents(atPath: home.appending(path: ".claude/plugins/installed_plugins.json").path),
      let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    else { return false }
    return ((o["plugins"] as? [String: Any])?[id] as? [Any])?.isEmpty == false
  }

  /// Writes the plugin, adds the marketplace and installs it, then removes what older Clairs installed one by one:
  /// the hooks in settings.json, the `~/.claude/skills` copies, the user-scope `clair` MCP server and its permission rule.
  public static func install(home: URL = .homeDirectory, claude: Claude) throws {
    try write(home: home)
    for args in [["plugin", "marketplace", "add", dir(home: home).path], ["plugin", "install", id]] {
      let r = claude(args)
      guard r.ok else { throw failure(r.out) }
    }
    try ClairClaudeHooks.uninstall(home: home)
    try ClairSkills.retireClaudeCopies(home: home)
    if legacyServer(home: home) { _ = claude(["mcp", "remove", "clair", "-s", "user"]) }
    if ClairClaudeEditor.allowsLegacyClairTools(home: home) { try ClairClaudeEditor.setAllowsClairTools(true, home: home) }
  }

  public static func uninstall(home: URL = .homeDirectory, claude: Claude) throws {
    let r = claude(["plugin", "uninstall", id])
    guard r.ok else { throw failure(r.out) }
    _ = claude(["plugin", "marketplace", "remove", "clair"])
    try? FileManager.default.removeItem(at: dir(home: home))
  }

  /// The user-scope server the docs used to have users add by hand (`claude mcp add … clair -- clair mcp serve`).
  static func legacyServer(home: URL) -> Bool {
    guard let data = FileManager.default.contents(atPath: home.appending(path: ".claude.json").path),
      let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let server = (o["mcpServers"] as? [String: Any])?["clair"] as? [String: Any]
    else { return false }
    return server["command"] as? String == "clair" && server["args"] as? [String] == ["mcp", "serve"]
  }

  private static func json(_ object: Any) -> String {
    let data = try! JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    return String(decoding: data, as: UTF8.self) + "\n"
  }

  private static func failure(_ out: String) -> NSError {
    NSError(domain: "ClairClaudePlugin", code: 1, userInfo: [NSLocalizedDescriptionKey: out.isEmpty ? "claude plugin failed" : out])
  }
}
