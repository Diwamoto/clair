# Vendored grammar: tree-sitter-svelte

- Source: https://github.com/tree-sitter-grammars/tree-sitter-svelte
- Commit: `ae5199db47757f785e43a14b332118a5474de1a2`
- Files: `src/` C sources and headers (parser.c, scanner.c, tag.h, `tree_sitter/`), `include/tree_sitter_svelte.h` (own C binding header).
- License: see `LICENSE` (unmodified).

Same vendoring rationale as `ClairEditorLanguageFixtures/VENDOR.md`.

Highlight query: `queries/highlights.scm` from the same commit, embedded in
`ClairEditorLanguage/HighlightQueries+More.swift`.

The Clair query is `HighlightQueries.html` followed by this one (upstream `; inherits: html`).
