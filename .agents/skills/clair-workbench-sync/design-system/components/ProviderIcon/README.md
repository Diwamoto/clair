# ProviderIcon

The mark of the agent a tab, pane or row belongs to (`ProviderBrandIcon`).

- Hand-written from `ClairAppShell.swift` `ProviderBrandIcon`. The app draws Claude's own tray symbol in `provider-claude`, and favicons for other providers. Outside the app this falls back to a glyph, as the code does when the symbol is missing.
- Props: `provider` ("Claude Code", "Codex", "OpenCode"), `size` (13 in tabs, 12 in pane headers).
