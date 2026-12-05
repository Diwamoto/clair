# Switch

On or off for one setting.

- From `ClairSettingsViews.swift` `SettingsSwitch`: a 32 × 19 capsule with a white 15 pt knob and a 1 pt shadow. On is `group-blue` (ADR-0040 lets colour into the settings inspector, and only the group colours); off is `glass-capsule-selected`. The knob slides in 120 ms.
- Props: `on`, `onChange`, `label` (required for assistive tech).
