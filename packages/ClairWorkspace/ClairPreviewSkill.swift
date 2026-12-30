import Foundation

/// The installable HTML artifact preview skill. Keep this text identical to `.agents/skills/clair-preview/SKILL.md`.
public enum ClairPreviewSkill {
  public static let name = "clair-preview"
  public static let markdown = #"""
---
name: clair-preview
description: Show locally generated HTML artifacts in Clair as HTML tools (or preview them in place) when running inside a Clair terminal. Use when an agent has made an HTML artifact for the user to view or use.
---

# Clair HTML tools

When `CLAIR_TERMINAL_KEY` is set and `clair` is on PATH, show a generated `.html` or `.htm` artifact as an HTML tool:

```bash
clair tool add path="/absolute/path/to/artifact.html"
```

Clair copies it into the user's HTML tools (`~/.clair/tools`; the same file name overwrites, so run it again after regenerating the file) and opens it in a pane of its own. An approval card may appear in Clair; if the user denies it, stop. Add `open=false` to only add it. `clair tool list --compact` lists the tools (Clair's own ones too) and `clair tool open name=<file name>` shows one again.

To preview a file where it is instead, beside its source in the editor, use `clair preview "/absolute/path/to/artifact.html"`.

Relative `<link>`, `<script>`, `fetch` and module paths load only from the HTML file's own folder (for a tool, `~/.clair/tools`), so prefer one self-contained file. JavaScript and remote resources can use the network.

Use the requested browser when the user explicitly asks for one, or when a running web app needs browser testing. If Clair or its CLI is unavailable, tell the user where the HTML file is instead of claiming it opened.
"""# + "\n"
}

public enum ClairSkills {
  /// Every skill Clair ships, each one `SKILL.md`: what the Claude Code plugin carries (ADR-0043) and what `install`
  /// puts in `~/.agents/skills`.
  static let all: [(name: String, markdown: String)] = [
    (ClairAgentSkill.name, ClairAgentSkill.markdown), (ClairPreviewSkill.name, ClairPreviewSkill.markdown),
    (ClairTodoSkill.name, ClairTodoSkill.markdown), (ClairCardSkill.name, ClairCardSkill.markdown),
    (ClairSweepSkill.name, ClairSweepSkill.markdown),
  ]

  /// ADR-0043: Claude Code now gets the skills from the plugin, so the copies older Clairs put in `~/.claude/skills` would
  /// show up twice. A copy as shipped goes; a differing one (older or edited) becomes SKILL.md.bak, which Claude Code skips.
  static func retireClaudeCopies(home: URL) throws {
    for s in all {
      let url = home.appending(path: ".claude/skills").appending(path: s.name).appending(path: "SKILL.md")
      guard let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
      if text == s.markdown {
        try FileManager.default.removeItem(at: url)
        let dir = url.deletingLastPathComponent()  // a SKILL.md.bak an earlier install kept stays
        if (try? FileManager.default.contentsOfDirectory(atPath: dir.path))?.isEmpty == true { try? FileManager.default.removeItem(at: dir) }
        continue
      }
      let backup = url.appendingPathExtension("bak")
      try? FileManager.default.removeItem(at: backup)
      try FileManager.default.moveItem(at: url, to: backup)
    }
  }

  /// Where the agents Clair launches read skill `name`: Codex and OpenCode share `~/.agents/skills`; Claude Code has the plugin.
  // ponytail: one root; make it a list when a profile's agent reads skills elsewhere.
  static func file(_ name: String, home: URL) -> URL {
    home.appending(path: ".agents/skills").appending(path: name).appending(path: "SKILL.md")
  }

  private static func isShipped(_ markdown: String, at url: URL) -> Bool { (try? String(contentsOf: url, encoding: .utf8)) == markdown }

  public static func isInstalled(home: URL = .homeDirectory) -> Bool {
    all.allSatisfy { isShipped($0.markdown, at: file($0.name, home: home)) }
  }

  public static func install(home: URL = .homeDirectory) throws {
    // An older shipped version and a user edit look the same, so keep any differing file as SKILL.md.bak and update.
    for s in all {
      let url = file(s.name, home: home)
      guard FileManager.default.fileExists(atPath: url.path), !isShipped(s.markdown, at: url) else { continue }
      let backup = url.appendingPathExtension("bak")
      try? FileManager.default.removeItem(at: backup)
      try FileManager.default.moveItem(at: url, to: backup)
    }
    for s in all {
      let url = file(s.name, home: home)
      try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try s.markdown.write(to: url, atomically: true, encoding: .utf8)
    }
  }

  /// Removes each skill folder Clair installed; a SKILL.md the user edited is left alone.
  public static func uninstall(home: URL = .homeDirectory) throws {
    for s in all {
      let url = file(s.name, home: home)
      if isShipped(s.markdown, at: url) { try FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    }
  }
}
