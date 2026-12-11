# SidebarPanel

The sidebar: a glass panel, 242 pt wide by default and resizable, holding one panel chosen in the activity bar.

- From `ClairAppShell.swift` `sidebar` and `ClairSidebar.swift`. Every panel (explorer, file browser, HTML tools, changes, agents, debug) opens with a head and builds its content from SidebarHeading, SidebarRow, SidebarState, SidebarNote and SidebarAction, so geometry and type match across panels.
- The head is the Popover's head band (`SidebarPanelHead`): a 24 pt icon tile whose centre sits on the rows' icon column, the panel's name in `title`, a count badge, then a chip (the branch, a folder count) or one control (＋ チャット, 一覧を開く), over a `line-hairline-faint` rule. The explorer's head is the Project root and folds the tree.
- `foot` is the Popover's foot band (`sidebarFoot`): wash-faint under a faint rule, for the panel's standing action (コミットグラフを開く, the HTML drop zone).
- Props: `title`, `icon`, `badge`, `chip`, `trailing`, `foot`, `width`, `style`, `children`.
