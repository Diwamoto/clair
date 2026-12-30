# SidebarPanel

The sidebar: a glass panel, 288 pt wide by default and resizable, holding one panel chosen in the row of views at its top.

- From `ClairAppShell.swift` `label` and `ClairSidebar.swift`. Every panel (explorer, file browser, HTML tools, changes, agents, debug) opens with a head and builds its content from SidebarHeading, SidebarRow, SidebarState, SidebarNote and SidebarAction, so geometry and type match across panels.
- The head is the Popover's head band (`SidebarPanelHead`): a 24 pt icon tile whose centre sits on the rows' icon column, the panel's name in `label-strong`, its count as a plain number, then a chip (the branch, a folder count) or one control (＋ チャット, 一覧を開く), over a `line-separator` rule. The explorer's head is the Project root and folds the tree.
- `foot` is the Popover's foot band (`sidebarFoot`): `wash-soft` under a `line-separator` rule, for the panel's standing action (the HTML drop zone).
- It is `sidebar-width` wide unless `width` is given; in a styled `x-import` it fills the slot.
- `view` puts the lights and the row of views (`SidebarViews`) over the head; every Mac screen gives it. `folded` makes the panel 80 pt wide.
- Props: `view`, `folded`, `waiting`, `title`, `icon`, `badge`, `chip`, `trailing`, `foot`, `width`, `style`, `children`.
