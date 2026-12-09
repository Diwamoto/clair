# Popover

What a status bar item shows on hover: branch, sync, language server, sessions, decision sheets, usage, CPU / memory, version, a failed Git operation.

- From `ClairFooterHover.swift` `FooterCard`, placed by `ClairAppShell.swift` `FooterPopover`: a sheet (no arrow) 6 pt above the item, 360 wide, opened at 0.97 scale over `duration-overlay`, not animated closed. It stays open while the pointer travels from the item into it (250 ms grace). Items on the bar's right half open it trailing-aligned.
- Three bands. **Head**: the icon in a 24 pt `glass-capsule-fill` tile (radius 7; `tint` colours it), the `title`, an optional count `badge`, and a trailing `chip` (with `chipDot`). **Body**: the content, built from `PopoverSection` (a label with its count) and `PopoverRow` (a muted mono `lead` such as a hash or `L42`, the text on one line, a `trail`). **Foot**: on `wash-faint`, the 「クリック」 key cap and what a click does (`hint`), any `actions` (Buttons), and a muted `meta` on the right.
- Hairlines (`line-hairline-faint`) part the bands. Colour only where it says something: `attention` for 判断待ち and an update, `danger` / `attention` for diagnostics, `success` for a running server.
- An empty state is one row: a tile with the glyph, a strong line and a tertiary line (「同期済み」 / 「origin/main と同じです」), never a list of zeros.
- Props: `title`, `icon`, `provider`, `tint`, `badge`, `chip`, `chipDot`, `hint`, `meta`, `actions`, `children`. `PopoverSection`: `label`, `icon`, `count`. `PopoverRow`: `icon`, `tint`, `lead`, `trail`, `children`.
