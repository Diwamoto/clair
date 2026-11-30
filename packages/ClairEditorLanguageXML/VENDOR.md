# Vendored grammar: tree-sitter-xml

- Source: https://github.com/tree-sitter-grammars/tree-sitter-xml
- Commit: `5000ae8f22d11fbe93939b05c1e37cf21117162d`
- Files: `xml/src/` C sources and headers (common_scanner.h (from `common/scanner.h`, include path rewritten), parser.c, scanner.c, `tree_sitter/`), `include/tree_sitter_xml.h` (own C binding header).
- License: see `LICENSE` (unmodified).

Same vendoring rationale as `ClairEditorLanguageFixtures/VENDOR.md`.

Highlight query: `queries/xml/highlights.scm` from the same commit, embedded in
`ClairEditorLanguage/HighlightQueries+More.swift`.
