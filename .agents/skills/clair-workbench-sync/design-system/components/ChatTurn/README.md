# ChatTurn

One item of a chat transcript: your message, the agent's reply, its tool use, and status lines.

- From `ClairClaudeChatView.swift` `ChatTranscriptView`. The chat sits a step darker on `chat-ground` and fills the pane: 44 pt sides (24 at 440 or narrower), the text 20 pt inside the input box. The agent side keeps to the left edge and your bubbles to the right, each at most 720 wide; nothing is centred. Type is the editor size + 2 (14).
- `user`: a `chat-bubble` at radius 20, 10 × 16 padding, right-aligned with 80 pt kept on the left. `assistant`: bubble-less Markdown in `text-primary`, inline code in mono at 0.9 of the text in `code`. `tools`: consecutive tool calls fold into one `chat-card` (radius 16) with a `success` check or a `danger` mark and a summary; opened, each row shows the tool and its argument in mono. `thinking`: a folded 「途中経過」. `status`: a `chat-island` capsule (`danger` for errors). `working`: ✳ in `attention`, what it is doing, then the elapsed time and 「Esc で止める」.
- Permission requests appear as a PermissionCard.
- Props: `kind`, `text`, `paragraphs`, `summary`, `tools` (`{name, summary, icon, error}`), `open`, `title`, `elapsed`, `error`.
