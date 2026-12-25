# Icon

A stand-in for the SF Symbol the app draws, by the same name, in the ink of the text beside it.

- Hand-written from the SF Symbol names in `apps/mac/ClairAppKit` (`Image(systemName:)`). SF Symbols cannot ship outside Apple platforms, so these are stroke placeholders, not new icons, drawn as large as the real symbol is at that point size (a 16 pt folder is 18 wide, so it reaches past its 16 box). `branch` is the app's own `GitBranchGlyph` path.
- Props: `name` (the SF Symbol name), `size` (point size; default 16), `weight` (stroke width), `label` (gives it `role="img"`; without one it is hidden from assistive tech).
- Sizes: 16 in the activity bar, 13–15 in the titlebar, 11–12 in rows and the status bar.
- Don't colour an icon for decoration. It takes `currentColor`.
