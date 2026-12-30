# Dialog

A name prompt or a confirmation, centred over a black 32% scrim.

- From `ClairContextMenu.swift` `DialogLayer`: a 360 pt sheet with 16 pt padding and 12 pt gaps. The title is `title`; the message is `detail` in `text-primary`. The name field is a 24 pt `chrome` box at `radius-control` with a `line-focus` edge when focused (`line-separator` otherwise). Then キャンセル (quiet) and the confirm (`detail-strong` on `controlFill`).
- Return confirms and Esc cancels. Clicking the scrim cancels.
- Props: `title`, `message`, `initial` (shows the field with this text), `confirm`.
