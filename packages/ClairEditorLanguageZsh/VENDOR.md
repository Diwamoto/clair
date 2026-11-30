# Vendored grammar: tree-sitter-zsh

- Source: https://github.com/georgeharker/tree-sitter-zsh
- Commit: `77eee01fa3226133e7ae49c2297de558ebb75df0`
- Files: `src/` C sources and headers (parser.c, scanner.c, `tree_sitter/`), `include/tree_sitter_zsh.h` (own C binding header).
- License: see `LICENSE` (unmodified).

Same vendoring rationale as `ClairEditorLanguageFixtures/VENDOR.md`.

Highlight query: nvim-treesitter `runtime/queries/zsh/highlights.scm` at commit
`ff9ed1238a7ddc18bdce65b5ef94e62b441fb5f1` (Apache-2.0; nvim-treesitter pins this grammar
revision to the commit above), embedded in `ClairEditorLanguage/HighlightQueries+More.swift`.
