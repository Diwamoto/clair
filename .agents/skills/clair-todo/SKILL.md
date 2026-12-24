---
name: clair-todo
description: Clair's TODO list — one Markdown file per TODO in ~/.clair/todo, shown under 「後で見る」 in Clair's Mate panel. Use whenever the user asks to remember, defer, or add something as a TODO ("あとで", "todoに追加", "やること"), asks what is left to do, or asks to work on / finish a TODO.
---

# Clair TODO

Each TODO is one file `~/.clair/todo/<slug>.md` (slug: short, lowercase, `-`-joined). It is a request to a Mate that has not started: Clair shows it under 「後で見る」 in the Mate panel.

```markdown
---
title: Fix login redirect
priority: 1          # 1 high, 2 normal, 3 low
due: 2026-10-30      # optional, YYYY-MM-DD
done: false
---

Free-form context: why, links, the project path, what was tried, next step.
```

Use the commands (`clair todo list` … or Clair's MCP tools `todo_*`) rather than writing the files; they check the values and keep extra keys such as `kr:`. Edit a file by hand only when Clair is not running.

```sh
clair todo list done=false                     # JSON: path, title, priority, due, done, extra keys; priority → due order
clair todo add title="Fix login" priority=1 due=2026-10-30 body="context"   # project=<Project name | none>; your own Project when left out
clair todo update path=<path> done=true appendBody="result: shipped"   # also title / priority / due ("" clears)
clair todo update path=<path> project=<Project name | none>      # the Project a card belongs to ("none" = no Project, "" clears)
clair todo update path=<path> result=ok note="<one line>"       # the card's agent reports when it finishes (result ok|failed)
```

One card is one agent (#82). The owner opens a TODO in the Mate panel and says what to do; Clair starts one interactive agent in the card's Project that takes it from investigation to a verified result and reports `result` and `note`, and the card moves up into the list of requests. A card's states: not started (no agent), running, waiting on the owner (a decision sheet or a permission prompt), done (`result=ok`) and not done (`result=failed`, or the agent stopped without reporting). A TODO marked `done=true` before any agent ran goes to 「過去」. Agents do not start other agents through cards. Other keys: `branch`, `pr`, `agent` (the card's terminal key), `session` (its conversation, resumed when the card is run again).


## Add

When the user asks for a TODO, add it right away — do not ask for confirmation. Default `priority: 2`, omit `due` unless a date was given (resolve "明日", "金曜" to a date). Put everything a later session needs into the body: the current project path, related files, the request in the user's words.

## List

`todo.list done=false` gives the open ones, sorted by priority, then due date.

## Work on one

When asked to do a TODO (or "次のtodo"), pick the requested one or the open one with the best priority / earliest due, read its file for context, `cd` to the project it names, and do the work. Add progress notes with `appendBody` as you go. When finished, `todo.update path=… done=true appendBody="<short result>"`. Do not delete files unless the user asks.
