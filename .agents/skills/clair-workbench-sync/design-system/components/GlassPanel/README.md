# GlassPanel

The four grounds the Mac chrome is made of: a glass panel, an overlay sheet, the palette sheet and the opaque reading pane.

- From `Material.swift`: `glassPanel`, `sheetSurface`, `sheetSurface(palette:)`, `readingPanel` and `paneCard`.
- Props: `variant` is `panel` (sidebar, activity rail), `sheet` (menu, notice, dialog, popover), `palette` (the 560 pt centred overlays), `reading` or `pane` (editor, terminal, diff). `focused` rims a pane in `glass-rim`. Also `style` and `className`.
- Text never sits on see-through glass where it is read for long. Put it in a `pane`.
