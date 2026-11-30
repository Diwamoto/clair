# Vendored grammar: tree-sitter-vue

- Source: https://github.com/tree-sitter-grammars/tree-sitter-vue
- Commit: `ce8011a414fdf8091f4e4071752efc376f4afb08`
- Files: `src/` C sources and headers (parser.c, scanner.c, tag.h, `tree_sitter/`), `include/tree_sitter_vue.h` (own C binding header).
- License: see `LICENSE` (unmodified).

Same vendoring rationale as `ClairEditorLanguageFixtures/VENDOR.md`.

Highlight query: `queries/html_tags/highlights.scm`, `queries/vue/highlights.scm` from the same commit, embedded in
`ClairEditorLanguage/HighlightQueries+More.swift`.
