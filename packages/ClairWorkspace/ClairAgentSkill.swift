import Foundation

// V16: the `clair-agents` skill, shipped inside the app so Settings can install it for agents outside this repo.
// Kept byte-identical to `.agents/skills/clair-agents/SKILL.md` by `ClairAgentSkillTests`.
public enum ClairAgentSkill {
  public static let name = "clair-agents"
  public static let markdown = #"""
---
name: clair-agents
description: Work through Clair's own panes — launch child agents in split terminal panes, open files/diffs/reviews in the editor for the user to see — with the `clair` CLI and Clair's MCP tools. Use by default whenever you run inside a Clair terminal (`CLAIR_TERMINAL_KEY` is set) — not only for parallel work: any side task (investigation, test run, long build, a second opinion, an isolated fix on its own branch) goes to a child pane, and anything the user should look at is opened in Clair instead of pasted into chat.
---

# Clair agents (fan-out / fan-in)

## Default reflexes — act, don't ask

Inside Clair, use its panes proactively; the user wants this without being asked.

- Side work that doesn't need your context (research, reproduction, test/build runs, a review of
  your own diff, an independent fix) → launch a child pane (§1) and keep going on the main flow.
  Even a single child is fine; don't wait for "parallelizable" work.
- Changes that edit files → give the child `branch=` so it works in its own worktree.
- Files, diffs, or review points the user should see → open them in Clair
  (Clair's MCP tools `file_open`, `diff_open`, `review_comment`) rather than
  quoting them in chat.
- Before starting, look at what the other panes are doing (`clair agent list`, then
  `clair agent output` on the relevant keys) so you don't duplicate or collide with their work.
- To hand an already running agent more work, type into its pane instead of launching a new one:
  `clair agent send key="<key>" text="<message>"` (any Project; presses Return; asks for approval in Clair).
- A pane closes by itself when its process ends, so finished `prompt` children need no cleanup (§3).

Works only inside a Clair terminal: `echo $CLAIR_TERMINAL_KEY` must print `<root>#<pane>`, and `clair`
must be on PATH (Clair → 設定 → AIプロバイダー → `clair` コマンドをインストール).
Add `--compact` to every `clair` call: it prints one line of JSON, `{"ok":true,"result":…}` or `{"ok":false,"error":{"code":…,"message":…}}`
(without it the reply is indented for people). Exit 0 = ok, 1 = command error, 2 = usage, 3 = Clair not running.
Branch on `error.code`: `error.message` follows Clair's language.

## 1. Launch children

```bash
clair agent launch profile=claude prompt="<self-contained task>" [direction=right|down] [branch=<new-branch>] [sandbox=true]
# → {"ok":true,"result":"/path/to/project#7"}   ← the child's key
```

- Children open as panes split from **your** pane; the user's focus does not move.
- `profile`: `claude`, `codex`, or `opencode`. With `prompt` the child runs non-interactively
  (`claude -p` / `codex exec` / `opencode run`) and exits when done. Its pane stays **blank
  until the run finishes** and cannot be talked to; use it only when you collect the result
  with `agent wait` / `agent output`.
- `opening="<first message>"` instead of `prompt` starts the normal interactive TUI with that
  message already sent: the user watches it work live and can keep the conversation going.
  Use it whenever the child is for the user to see or steer. `agent wait` / `agent output`
  do not apply to it (no recorded exit); `agent status` still does.
- `branch=<name>` creates a Clair-managed worktree on a new branch and runs the child there.
  Use it when children edit files, so they cannot collide. The branch must not exist yet.
- The first launch shows an approval card in Clair; after the user approves, further launches
  from the same pane are allowed for 10 minutes. `denied` means the user said no — stop, don't retry.
- A prompt is the child's only context. Write it like a ticket: paths, commands, done criteria.

## 2. Wait and collect

```bash
clair agent wait key="<key>" [timeout=1800]   # exit 0 when that child exited, 1 on timeout
clair agent status key="<key>"                # "running" | "exited <code>"
clair agent output key="<key>" [lines=200]     # last output lines — works on any terminal pane in the
                                               # active Project, not only your children. `clair agent list` finds agents;
                                               # `clair terminal list` finds every terminal pane, plain shells too
                                               # (a dev server, a test run): read a neighbour's output instead of re-running it
```

Launch all children first, then wait on each key in turn.

## 3. Close and continue

```bash
clair agent close key="<key>"                 # only to end a child early (asks for approval in Clair)
```

A child's pane closes by itself when the child exits; `agent wait`, `status` and `output` keep working on
its key afterwards. An `opening=` child stays open until someone quits it. Worktree branches stay; merge or remove them
through the normal Git flow (the user can adopt them from Clair's Git panel).

"""#

  /// Skill roots of the agents Clair launches: Claude Code reads `~/.claude/skills`, Codex/OpenCode the shared `~/.agents/skills`.
  // ponytail: fixed pair; add a root when a profile's agent reads skills elsewhere.
  public static func targets(home: URL = .homeDirectory) -> [URL] {
    [".agents/skills"].map { home.appending(path: $0).appending(path: name).appending(path: "SKILL.md") }
  }

  public static func isInstalled(home: URL = .homeDirectory) -> Bool {
    targets(home: home).allSatisfy { (try? String(contentsOf: $0, encoding: .utf8)) == markdown }
  }

  public static func install(home: URL = .homeDirectory) throws {
    for url in targets(home: home) {
      try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try markdown.write(to: url, atomically: true, encoding: .utf8)
    }
  }

  /// Removes each skill folder Clair installed; a SKILL.md the user edited is left alone.
  public static func uninstall(home: URL = .homeDirectory) throws {
    for url in targets(home: home) where (try? String(contentsOf: url, encoding: .utf8)) == markdown {
      try FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }
  }
}
