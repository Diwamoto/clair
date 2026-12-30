# Pane

One pane of the split: an opaque `canvas` card with a header.

- From `Material.swift` `paneCard` and `ClairAppShell.swift` `PaneView`. Its radius is `radius-panel`. A focused pane is rimmed in `glass-rim`; the others keep `line-edge`. Panes sit 8 apart on the wallpaper.
- Props: `label`, `icon` / `path` / `provider` (what runs there), `focused`, `header` (false for an editor, which shows its breadcrumb instead), `style`, `children`.
