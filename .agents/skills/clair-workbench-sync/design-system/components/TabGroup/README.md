# TabGroup

**Not in the app since ADR-0046** (2026-12-25): a Project is a folder and groups nothing. Kept for the older canvas screens.

A Project's tabs: a chip with the Project name, then its tabs, in one tinted capsule vessel.

- From `ClairAppShell.swift` `projectGroup`. The vessel is 36 pt high, `group-*` at 16% fill and 50% edge when active, 7% and 24% otherwise. The chip is bare, in `chrome-strong`. Agents waiting on you badge the chip with a count in the group colour.
- Vertical (タブの配置 = 縦): no vessel. The chip keeps the tint (22% / 55% active, 10% / 28% otherwise), and a 2 pt line in the group colour at 60% runs down its tabs.
- Props: `name`, `color` (`blue`, `green`, `amber`, `red`, `purple`, `gray` or a `#rrggbb`), `active`, `folded`, `waiting`, `vertical`, `tabs` (FileTab props).
- Clicking the chip folds the group. An inactive group with no tabs switches to that Project instead.
