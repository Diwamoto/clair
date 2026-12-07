# PaneMinimap

The pane area's sideways navigator, for when the panes do not fit the window (spec: each pane keeps 280 pt and the area
scrolls sideways). The bottom scroller is hidden; this replaces it. (Owner request, 2026-12-07.)

- From `ClairAppShell.swift` `main` (the pane area's horizontal `ScrollView`). Only exists while the area overflows.
- `peek`: hidden off the window's right edge. When the pointer reaches the right edge of the pane area's top-right corner
  (the strip just under the titlebar), a glass sheet tab — 30 × `row-control`, pill on its left side, flush with the window
  edge — slides in from the right over `duration-screen` and shows `rectangle.split.3x1` in `text-secondary`.
- `open`: a click on the tab slides in a 240 pt sheet (`radius-overlay`, 10 pt padding) at the same corner. Inside, every
  pane is a `canvas` tile at its real position and size, scaled to 220 pt wide; the focused pane takes the `glass-rim` edge.
  The visible part is a frame in `text-secondary` over `wash-selected`.
- Drag the frame, click a spot, or swipe / wheel over the map to scroll the pane area continuously. When scrolling stops
  (no input for a moment), and also when the pointer leaves it (or never enters it), the sheet slides back out to the
  right. Any wheel axis over the map scrolls sideways, so a plain mouse wheel works there too. Reduced motion: it
  appears and disappears without sliding.
- Props: `state` (`"peek"` | `"open"`), `panes` (`{x, y, w, h, icon, focused}` as fractions of the pane area), `view`
  (`{x, w}` fractions), `ratio` (map height / width), `style`.
