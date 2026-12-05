# Scrim

The dimming behind a centred overlay. Clicking it closes the overlay.

- From `ClairAppShell.swift` `paletteView` / `searchOverlay` (`strong`: rgb(8,10,12) at 68%) and `ClairContextMenu.swift` `DialogLayer` / Quick Look (black at 32%). These two values are written in the views, not tokens.
- Menus, notices, toasts and popovers have no scrim.
- Props: `strong`, `style`, `children` (the overlay, centred).
