# DecisionSheet

An agent's questions about a card, one at a time (ADR-0041, which replaces ADR-0030's all-at-once sheet).

- From `ClairDecisionSheet.swift` `DecisionSheetView`: up to 1120 wide (narrower with the window), from under the titlebar to above the status bar, on `canvas` at `radius-card` with a `line-strong` edge and a soft shadow, floating in the window's bottom-right.
- Split in two (owner, 2026-12-06): the wide left side, on `panel`, is the explanation — なぜいま / 変わること / 推奨の理由 in `sidebar` type, the question's material (資料: code, a screen, a diagram; an HTML page 520 tall or an image at its own size) and the picked option's real look (「X」の見た目, 320 tall). The right 400 column is the question itself: header, body, footer. A question with no explanation shows only the right column, 400 wide.
- Header: the dot (`attention` while a question is yours to answer), the title, 「残り N 問」, close, then the queue: one 20 pt chip per question, settled and sent-back ones first. A chip's tag and tint say its state — ✓ / 任せた `success`, 相談中 `attention`, 返事あり `code-func`, 書き直し中 `danger`. The current one has a `line-ring` edge.
- Body: a kicker when the question came back (「相談して戻ってきた問」, 「書き直した問」), the prompt in `title` 600. Options are 8 × 10 rows at `radius-control`: picked is `surface-active` with a `line-ring` edge. 推奨 is a `success` capsule at 16%. Then 補足, and the consult thread (yours on `code-func` 14% at the right, the agent's on `surface-hover`).
- Footer, 52 pt: この問について聞く and 突き返す (hairline buttons), then これで決める (`text-primary` fill, ⌘Return), which sends only this question. Consulting sends the question to the back of the queue (送って次の問へ). Sending back picks a reason chip (前提が違う / 選択肢が足りない / 何を決めたいか分からない / それは任せる) and 突き返して次の問へ fills `danger`.
- When nothing is left it says 回答済み (with the summary) or 「agent が問を書き直しています」.
- Props: `title`, `queue` (`{prompt, status, current}`), `question` (`{prompt, kicker, context, impact, kind, reason, material, options: [{label, detail, recommended, picked, look}], thread: [{owner, text}]}`), `mode` (`consult` | `sendBack`), `reason`, `draft`, `finished` (`answered` | `rewriting`), `summary`.
