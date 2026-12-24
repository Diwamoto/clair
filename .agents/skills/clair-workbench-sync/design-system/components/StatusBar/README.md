# StatusBar

The 26 pt strip along the window's bottom: Git and the editor's state on the left, agents, notices and the version on the right.

- From `ClairAppShell.swift` `statusBar`. Text is `chrome` 13 with tabular digits, in `text-tertiary`. Items 4 apart; 8 pt from the edges. It centres between the window edge and the panels' bottom (the 10 pt reach).
- What you press is a 22 pt `glass-capsule-fill` capsule (branch, sync, changes, language, waiting, 判断する(N 問) — the decision sheets waiting on you, in `attention`, opening the next one — sessions, notices). What you only read is bare text (caret, line ending, encoding, version). See `StatusItem`.
- 26 pt plus the 10 pt glass reach (`ChromeBudget.statusBar + glassReach`), pulled up by that reach, so the items centre between the window edge and the floating panels.
- ADR-0046 (not shipped yet): the first two capsules are the repository (`folder`) and its branch. They pick what the file tree, search and Git show; panes and tabs stay.
- Props: `left`, `right` (lists of StatusItem props, with `text` for the label).
- No rule above it. The Dev build tints the bar orange at 14% so it reads apart at a glance.
