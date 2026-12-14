# MateAvatar

A Project's Mate: the face its channel's messages wear. Proposal for the messaging screen (Mate) that replaces the board; no Swift view yet.

- Generated, never uploaded: a robot head in the Project's `group-*` colour (18% fill, 55% edge, the line in the full colour). When the Project has no colour, one of the five is picked from a hash of its name. The same hash picks the head's corners (3.5 or 6.5) and the eyes (round, square or bar), so each Project's Mate looks a little different and always the same.
- The tile is 28% rounded. 32 in a channel, 28 on iPhone, 18 in a sidebar row (SidebarRow `avatar`).
- `person`: the owner. A `surface-active` tile with a `line-strong` edge and the initial in `text-secondary`, weight 600. No colour.
- Persona is the name and this face only; no tone of voice.
- Props: `name`, `color`, `person`, `size`.
