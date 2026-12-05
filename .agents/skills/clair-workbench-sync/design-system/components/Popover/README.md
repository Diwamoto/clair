# Popover

What a status bar item shows on hover: branch, sync, sessions, version.

- From `ClairAppShell.swift` `FooterPopover`: a native popover with its arrow on top, 240–420 wide, 12 pt padding, `chrome` with tabular digits in `text-secondary`, rows 6 apart. It stays open while the pointer travels from the item into it (250 ms grace).
- The app draws it with the system popover material. This stand-in uses the sheet.
- Props: `title`, `rows` (`{label, value}`), `children`.
