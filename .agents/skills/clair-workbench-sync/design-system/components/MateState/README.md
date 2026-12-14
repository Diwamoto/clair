# MateState

A thread's state as a small tag: the board's columns, kept as labels on the thread. Proposal for the Mate screen.

- 18 high, 6 pt sides, radius 5, 11 pt weight 500. 作業中 `success` (with a dot and the elapsed time), 判断待ち `attention`, 未完了 `danger`, each on its own colour at 16%. Inbox and 完了 are `text-tertiary` on `wash-soft`.
- Props: `state` (`inbox`, `running`, `blocked`, `done`, `failed`), `elapsed`.
