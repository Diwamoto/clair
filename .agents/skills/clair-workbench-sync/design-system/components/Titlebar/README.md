# Titlebar

The 48 pt strip across the window's top: traffic lights, the Project tab groups and `+`, then search, the screen switch, the palette and settings.

- From `ClairAppShell.swift` `titlebarStrip`. 101 pt are kept clear for the native lights; groups sit 8 apart; the right side is 12 pt in from the edge with 4 pt gaps. It centres in the 48 pt strip plus the 10 pt reach down to the panels.
- No rule under it: the panels below float 10 pt clear.
- 48 pt plus the 10 pt glass reach, overlapping what follows by that reach (`ChromeBudget.titlebar + glassReach`, `.padding(.bottom, -glassReach)`), so the tabs centre between the window edge and the panels.
- Props: `groups` (TabGroup props), `board`, `waiting`, `palette`, `settings` (the on state of those buttons).
- With タブの配置 = 縦 there is no titlebar: the groups move to the left column and the panels rise to the window's top.
