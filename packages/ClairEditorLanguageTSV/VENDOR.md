# Vendored grammar: tree-sitter-csv (tsv dialect)

- Source: https://github.com/tree-sitter-grammars/tree-sitter-csv (`tsv/`)
- Commit: `f6bf6e35eb0b95fbadea4bb39cb9709507fcb181`
- Files: `tsv/src/parser.c`, `tsv/src/tree_sitter/{parser,alloc,array}.h`,
  `include/tree_sitter_tsv.h` (own C binding header).
- License: MIT, see `LICENSE` (unmodified).

Same vendoring rationale as `ClairEditorLanguageFixtures/VENDOR.md`.

No highlight query: Clair colours CSV/TSV by column (rainbow), walking the
tree's `row` → `field` children in `SyntaxHighlighter.columnSpans`.
