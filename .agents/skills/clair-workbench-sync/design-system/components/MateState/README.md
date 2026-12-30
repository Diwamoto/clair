# MateState

A thread's state as a small tag: the board's columns, kept as labels on the thread. Proposal for the Mate screen.

- 24 high, 8 pt sides, `radius-control`, `detail-strong`. 作業中 `success` (with a dot and the elapsed time), 判断待ち `attention`, 未完了 `danger`, each on its own colour at 16%. Inbox and 完了 are `text-quiet` on `wash-soft`.
- Props: `state` (`inbox`, `running`, `blocked`, `done`, `failed`), `elapsed`.
