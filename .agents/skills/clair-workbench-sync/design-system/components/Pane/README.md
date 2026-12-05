# Pane

One pane of the split: an opaque `canvas` card with a header.

- From `Material.swift` `paneCard` and `ClairAppShell.swift` `PaneView`. Its radius is `glass-panel-radius`. A focused pane is rimmed in `glass-rim`; the others keep `glass-edge`. Panes sit 10 apart on the wallpaper.
- Props: `label`, `icon` / `path` / `provider` (what runs there), `focused`, `header` (false for an editor, which shows its breadcrumb instead), `style`, `children`.
