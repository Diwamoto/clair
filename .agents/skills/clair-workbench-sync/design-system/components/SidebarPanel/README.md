# SidebarPanel

The sidebar: a glass panel, 242 pt wide by default and resizable, holding one panel chosen in the activity bar.

- From `ClairAppShell.swift` `sidebar` and `ClairSidebar.swift`. Every panel (explorer, file browser, HTML tools, changes, agents, debug) builds its content from SidebarHeading, SidebarRow, SidebarNote and SidebarAction, so geometry and type match across panels.
- Props: `title` (optional panel title in `title`), `width`, `style`, `children`.
