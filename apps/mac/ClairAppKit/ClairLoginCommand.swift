import ClairEditorLanguage
import ClairShared
import Foundation

/// A command-line tool the user installed (`gh`, `claude`), run with their login shell's PATH: an app launched from the
/// Dock has only the system PATH. Blocking: call off the main thread.
enum ClairLoginCommand {
  /// `errors`: stderr joins the output, for a message to show; off, the output stays clean JSON.
  static func run(_ arguments: [String], errors: Bool = false) -> (ok: Bool, out: Data) {
    guard let r = ClairCommand.run(
      "/usr/bin/env", arguments, environment: ["PATH": LanguageServerCommand.loginPath], errors: errors)
    else { return (false, Data("\(arguments[0]) が見つかりません".utf8)) }
    return (r.status == 0, r.out)
  }

  /// `claude <arguments>` for `ClairClaudePlugin`, its output as text.
  static func claude(_ arguments: [String]) -> (ok: Bool, out: String) {
    let r = run(["claude"] + arguments, errors: true)
    return (r.ok, String(decoding: r.out, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
  }
}
