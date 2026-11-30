# Vendored grammar: tree-sitter-gitignore

- Source: https://github.com/shunsambongi/tree-sitter-gitignore
- Commit: `f4685bf11ac466dd278449bcfe5fd014e94aa504`
- Files: `src/` C sources and headers (parser.c, `tree_sitter/`), `include/tree_sitter_gitignore.h` (own C binding header).
- License: see `LICENSE` (unmodified).

Same vendoring rationale as `ClairEditorLanguageFixtures/VENDOR.md`.

Highlight query: nvim-treesitter `runtime/queries/gitignore/highlights.scm` at commit
`ff9ed1238a7ddc18bdce65b5ef94e62b441fb5f1` (Apache-2.0; upstream ships no query), embedded in `ClairEditorLanguage/HighlightQueries+More.swift`.
