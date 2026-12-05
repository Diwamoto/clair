# QuickLook

A pane's live terminal over the board, so you can answer an agent without leaving it.

- From `ClairConciergeViews.swift` `quickLook`: a black 32% scrim, then a `canvas` card at `radius-overlay` with a `line-strong` edge and `shadow-overlay`. The 40 pt header holds the status dot (7 pt, in the agent's state colour), the title (`sidebar`), 「状態 · Project」 in `text-tertiary`, ターミナルを開く and close.
- When the pane's terminal has ended: 「このペインのターミナルはもう動いていません」.
- Opens from 0.97 over `duration-overlay`; closing is not animated.
- Props: `title`, `status`, `project`, `color` (the dot), `live`, `children` (the terminal), `style`.
