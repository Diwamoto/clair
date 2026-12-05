# HTMLToolCard

An HTML tool in the gallery: the live page above its name.

- From `ClairHTMLTools.swift` `HTMLToolsGallery`: an adaptive grid (min 240, 16 apart) on `canvas`, under a 52 pt header with the title, count and a 220 pt search. A card shows the page at 150 pt, a `line-hairline-soft` rule, then a 34 pt footer: the mode glyph, the name (`sidebar`) and 標準 / マイツール. It sits on `canvas` at `radius-card` with a `line-strong` edge.
- Dropping an HTML file on the gallery rings it in `line-ring` and adds it as a tool.
- Props: `name`, `builtin`, `children` (the page), `style`.
