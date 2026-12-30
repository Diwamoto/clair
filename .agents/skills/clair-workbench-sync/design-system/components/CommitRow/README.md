# CommitRow

A row of the commit graph: lanes, the short hash, refs, the subject, author and date.

- From `ClairCommitGraph.swift`: 32 pt rows, 12 pt per lane. Lane colours cycle through `debug-blue`, `code-string`, `code-keyword`, `code-type`, `code-func`, `code-number` and `danger`. This is the one place the code palette labels something outside the editor. The node is 3.5 pt; HEAD is 4.5 pt, ringed in `text-primary`, with its subject in `detail-strong`.
- The hash is mono `text-quiet`. Refs are `detail-strong` chips on `surface-active` (tags in `code-type`). Author · date is `text-quiet`. Selected is `wash-medium`; clicking opens the commit's files.
- Props: `lanes`, `lane`, `passing`, `merges` (lanes merging into the node; not `from`, which `x-import` reserves), `parents` (lanes leaving it), `first`, `last`, `head`, `hash`, `refs`, `subject`, `author`, `date`, `selected`.
