# MateQuestion

A question the owner decides, right above the reply box (ADR-0041). It took the place of the floating DecisionSheet.

- From `ClairMateViews.swift` `decision`: a `line-edge` card at `radius-card`, 16 from the thread's sides and 16 in, 12 between; at most three quarters of the thread, and what is longer scrolls between the head and the buttons.
- The head is the question in `title`, 「1 / 2」 when there are more, and a chevron: a click folds the card to that line, so the thread above can be read. Folded, ⌘↩ decides nothing.
- Then why it is asked, and 「経緯」, in `label` `text-quiet`; 「資料を開く」 opens the material in a pane.
- A choice: a 16 mark, the option in `label-strong` with 「推奨」 in `success`, its detail and the reason in `detail` `text-quiet`. The picked one is `wash-medium`; the rest have no frame. 「自分の答え」 comes last and asks for words below. A choice with a look has a 24 button that opens it in a pane.
- The foot: 「質問する」, 「…」 (任せる・突き返す・見送る) and one filled button, 「これで決める ⌘↩」, at 40% until something is picked or written.
- Props: `prompt`, `of`, `folded`, `kind`, `context`, `impact`, `background`, `material`, `options` (`{label, detail, recommended, picked, look}`), `reason`, `own`, `answer`, `note`, `thread`, `waiting`, `mode` (`consult`, `sendBack`), `draft`, `ready`, `style`.
