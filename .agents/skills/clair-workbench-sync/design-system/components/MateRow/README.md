# MateRow

A request in the Mate list.

- From `ClairMateViews.swift` `faceRow`, `row`, `waiting` and `providerRow`: 8 in, at least `row-large` high, `radius-control`, the 32 face 8 from the words. The open one is `wash-medium`, a hovered one `wash-soft`.
- First line: the title in `label`, and how long ago in `detail` `text-quiet`. What the owner has not read is `label-strong` with an 8 pt `text-primary` dot before the time.
- Second line, `detail` `text-quiet`, never wrapped: who, the state's word in its colour, then what it is doing or where.
- `ask`: a row that waits on the owner or stopped. The face stays at the top; the lead (「Sage が質問」, 「止まった」) is 600 in the state's colour, the question follows in `text-primary` up to three lines, and the answers sit under it as 24 pt buttons (a question's first three options, or 「再開する」). Only the open row is filled: a frame, a tint and a mark said the same thing three times.
- `provider`: an agent started by hand, its mark on a 32 tile at 16%. `folded`: the narrow list keeps the face, with an 8 pt dot where something waits or is unread.
- Props: `title`, `time`, `who`, `project`, `color`, `provider`, `state`, `detail`, `ask` (`{lead, text, options}`), `unread`, `selected`, `folded`.
