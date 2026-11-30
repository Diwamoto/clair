# Vendored grammar: tree-sitter-cpp

- Source: https://github.com/tree-sitter/tree-sitter-cpp
- Commit: `c009222808634c1014f82438d4883753516a2c24`
- Files: `src/` C sources and headers (parser.c, scanner.c, `tree_sitter/`), `include/tree_sitter_cpp.h` (own C binding header).
- License: see `LICENSE` (unmodified).

Same vendoring rationale as `ClairEditorLanguageFixtures/VENDOR.md`.

Highlight query: `queries/highlights.scm` from the same commit, embedded in
`ClairEditorLanguage/HighlightQueries+More.swift`.

The Clair query is `HighlightQueries.c` followed by this one (upstream `; inherits: c`).
