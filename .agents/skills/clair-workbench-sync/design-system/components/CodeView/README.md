# CodeView

The editor's text: 12 pt mono on 19 pt rows on `canvas`, in the One Dark syntax colours.

- From `ClairEditorPane.swift` `EditorStyle` and `ClairEditorView`. The gutter is a 16 pt breakpoint column (dots in `danger`) beside a 54 pt number column in `line-number`; the caret's line number is `text-tertiary`. Other sizes keep the 12 : 19 ratio.
- The selection is `debug-blue` at 30%. The debugger's stopped line is `debug-blue` at 14%. The caret is `text-primary` mixed 10% toward `debug-blue`. Diagnostics underline in `danger` (error) and `attention` (warning).
- Tokens: `code` for plain text, plus `code-keyword`, `code-type`, `code-func`, `code-string`, `code-number`, `code-comment` and `code-bright`. The real editor font is the user's setting.
- The minimap (on by default) sits at the right edge and isn't drawn here.
- Props: `lines` (a string, or `[token, text]` segments with token `kw` | `type` | `func` | `string` | `number` | `comment` | `bright`), `start`, `caret`, `caretCol`, `breakpoints`, `debugLine`, `selected` (line numbers), `marks` (`{line: "error" | "warning"}`), `numbers`, `minimap` (the 76 pt `EditorMinimapView` on the right — on by default in the app, so a screen that shows the editor sets it), `visible` (lines the pane shows, for the slider height), `style`.
