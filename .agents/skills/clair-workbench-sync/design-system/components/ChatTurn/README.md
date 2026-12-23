# ChatTurn

One item of a chat transcript: your message, the agent's reply, its tool use, and status lines.

- From `ClairClaudeChatView.swift` `ChatTranscriptView`. The chat sits a step darker on `chat-ground` and fills the pane like an IDE agent panel (Cursor / VS Code): the input box's own 24 pt sides (12 at 440 or narrower), everything left-aligned in one flow, no width cap, nothing centred. Type is the editor size + 4 (16), lines at 1.6.
- `user`: a full-width `chat-card` at `radius-card` (10) with a 1 pt `chat-line` edge, 12 × 16 padding (the text on the input text's line). `assistant`: bubble-less Markdown in `text-primary`, inline code in mono at 0.9 of the text in `code`. `tools`: consecutive tool calls fold into one plain line (no card) with a `success` check or a `danger` mark and a summary, 2 under the text (14); opened, each row shows the tool and its argument in mono. `thinking`: a folded 「途中経過」. `status`: a `chat-island` capsule (`danger` for errors). `working`: ✳ in `attention`, what it is doing, then the elapsed time and 「Esc で止める」.
- Permission requests appear as a PermissionCard.
- Props: `kind`, `text`, `paragraphs`, `summary`, `tools` (`{name, summary, icon, error}`), `open`, `title`, `elapsed`, `error`.
