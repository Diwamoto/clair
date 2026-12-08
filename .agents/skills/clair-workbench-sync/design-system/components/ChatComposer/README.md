# ChatComposer

Where you write to the agent: a well at the chat's foot with attach, mode, context, model and send.

- From `ClairClaudeChatView.swift`: `chat-well` at radius 12 with a 1 pt `chat-line` edge, 12 / 10 / 8 / 14 padding, as wide as the pane less 24 pt sides (12 when narrow). The input is the chat type (13 pt) and grows to 180. Placeholder: 「何を進めますか？」 (new), 「Clair Agent に頼む」, or 「作業中でも追加で頼めます」 while a turn runs.
- The row (32 pt): + (28 pt `chat-bubble` circle), the mode (毎回聞く / 編集は任せる / 自動 / 計画だけ, ⇧⇥ cycles it), then the context use, the model · effort, and the send circle (`chat-ink` when there is text, `chat-line` otherwise). While a turn runs with nothing typed, send becomes a stop square.
- Return sends, ⇧Return adds a line, Esc or Ctrl+C stops a turn. Attached files and images show as chips above the input.
- Props: `text`, `placeholder`, `mode`, `context`, `model`, `effort`, `running`, `style`.
