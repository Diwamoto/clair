# PermissionCard

A tool permission inside the chat transcript (Claude Code asks before running a tool).

- From `ClairClaudeChatView.swift` `PermissionCard`: 16 pt padding on `surface-hover` at `radius-card`. While pending it has an `attention` edge at 70% and an `attention` hand; once answered, a `divider` edge at 60% and the verdict in `text-muted`.
- The detail is mono in `text-secondary` on a `canvas` box, at most 160 tall. Buttons: 許可 (`success`), 拒否 (`danger`) and このセッションでは常に許可 (`text-tertiary`). Each is 14 pt text in its tint over a 14% wash, 32 high with 14 at its sides. This is one of the few places hue labels an action.
- Type follows the chat font size: title −1, detail −2, verdict −3.
- Props: `tool`, `detail`, `verdict`, `canAlways`.
