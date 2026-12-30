# Button

A capsule you press: primary is `wash-strong`, normal `wash-soft`.

- From `Material.swift` `controlFill` and `ClairAppShell.swift` `HoverWashStyle`. Hover adds `wash-soft`; pressed adds `wash-strong` and scales to 0.97.
- Props: `variant` is `primary`, `normal` (default), `quiet` (no fill) or `solid` (the one filled button of a surface: `text-primary` with dark words). `destructive` sets weight 600 (never red). Also `icon` (an Icon name), `disabled`, `onClick` and `children` (the label).
- Height is `row-compact` (24), `row-control` (32) for `solid`. `className` `is-tall` makes any button 32 high with `label` words, and `is-strong` sets weight 600: the buttons of a Mate thread. Label it with the verb: 「適用」, 「まとめて回答」.
