# MateAvatar

A Project's Mate: the face its messages and requests wear (the Mate screen that replaces the board; canvas round 6, 48 目だけ, owner 2026-12-15).

- Generated, never uploaded: a rounded square (corner 8 at 36, as the `person` tile; owner 2026-12-23) in the Project's `group-*` colour with only eyes, in `chrome-raised` ink. No mouth, no ornament. When the Project has no colour, one of the five is picked from the FNV-1a hash of its name; the same hash picks the open eyes' shape (round, tall, wide), so each Mate looks a little different and always the same.
- The eyes say the state: done `^ ^` with a `danger` blush at 55%, blocked (あなた待ち) open eyes with a highlight, running two lines, failed `×`, idle / inbox closed. A Mate in a list shows the state of its sessions that most needs you (blocked > failed > running > done).
- Motion (the app): running bobs 2 pt over 1.6 s, blocked tilts every 2.4 s; reduced motion stops both.
- 36 in a Mate list row, 5 from the row's edges (owner 2026-12-23), and in a thread, 28 in a MessageRow, 24 in a thread header, 20 in the Mate list, 18 in a sidebar row (SidebarRow `avatar`), 16 in the status bar.
- `person`: the owner. A `surface-active` tile with a `line-strong` edge and the initial in `text-secondary`, weight 600. No colour.
- Persona is the name and this face only; no tone of voice.
- Props: `name`, `color`, `state`, `person`, `size`.
