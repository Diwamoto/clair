# ChatTurn

One item of a chat transcript: your message, the agent's reply, its tool use, and status lines.

- From `ClairClaudeChatView.swift` `ChatTranscriptView`. The chat sits a step darker on `chat-ground`, at most 688 wide with 24 pt sides. Type is the editor size + 2 (14).
- `user`: a `chat-bubble` at radius 20, 10 × 16 padding, right-aligned with 80 pt kept on the left. `assistant`: bubble-less Markdown in `text-primary`. `tools`: consecutive tool calls fold into one `chat-card` (radius 16) with a `success` check or a `danger` mark and a summary; opened, each row shows the tool and its argument in mono. `thinking`: a folded 「途中経過」. `status`: a `chat-island` capsule (`danger` for errors). `working`: ✳ in `attention`, what it is doing, then the elapsed time and 「Esc で止める」.
- Permission requests appear as a PermissionCard.
- Props: `kind`, `text`, `paragraphs`, `summary`, `tools` (`{name, summary, icon, error}`), `open`, `title`, `elapsed`, `error`.
