# MessageRow

One message in a request's thread.

- From `ClairMateViews.swift` `message`: a 32 column for the face, 12, then the words; 24 at the sides, 16 above, 8 below. A message that goes on from the one above has no `author` and 8 above.
- The head: the name in `label-strong`, the time in `detail` `text-quiet`, and 「15 分の作業 ›」, which unfolds the steps before the message (`steps`, a `line-edge` rule down their left).
- The words are `body` and drawn as Markdown. Nothing is cut short, and no tag says who is a Mate: the face does.
- The owner's face is the first letter on `wash-medium`.
- `children`: what hangs off the words, a MateReport, a MateApproval or MateFile cards.
- Props: `author`, `mate`, `project`, `color`, `state` (the face), `time`, `text`, `worked`, `steps`, `children`.
