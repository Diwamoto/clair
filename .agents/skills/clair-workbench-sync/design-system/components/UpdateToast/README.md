# UpdateToast

The bottom-right offer to update, and its installing state.

- From `ClairAppShell.swift` `updateToast`: a 300 pt sheet with 12 pt padding. 「Clair X が利用できます」 with あとで and 適用して再起動, or 「更新を適用しています」 with 「完了後に再起動します。」 in `text-tertiary`. It fades in and out.
- あとで hides it until the next version.
- Props: `version`, `installing`.
