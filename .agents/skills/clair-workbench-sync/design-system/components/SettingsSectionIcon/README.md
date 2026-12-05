# SettingsSectionIcon

A settings section's square icon, as in System Settings.

- From `ClairSettingsViews.swift` `SettingsSectionIcon`: a rounded square (corner = size / 4, 24 in the list and 20 in the header) with the glyph at half the size, weight 600. 一般 and ターミナル sit on `surface-active`; エディタ and モバイル `group-blue`, AIプロバイダー `group-purple`, 通知 `group-red`, 使用状況 `group-green`, アップデート `group-amber`. The glyph is white, or `panel-deep` on green and amber.
- Colour is allowed only inside the settings inspector, and only from the group colours (ADR-0040).
- Props: `section`, `size`.
