# Button

A capsule you press: primary is white 20%, normal white 8%.

- From `Material.swift` `controlFill` and `ClairAppShell.swift` `HoverWashStyle`. Hover adds `wash-selected`; pressed adds `wash-strongest` and scales to 0.97.
- Props: `variant` is `primary`, `normal` (default), `quiet` (no fill) or `solid` (the decision sheet's white 「まとめて回答」, `radius-control`). `destructive` sets weight 600 (never red). Also `icon` (an Icon name), `disabled`, `onClick` and `children` (the label).
- Height is `row-default` (26). Label it with the verb: 「適用」, 「まとめて回答」.
