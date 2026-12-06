import ClairEditorLanguage
import ClairWorkspace
import Foundation

/// ADR-0042: reads each card's open PR with the user's own `gh` and writes its CI to the card (`ClairPRStatus`).
enum ClairPRCheck {
  /// One `gh pr view` per card that still needs it. Blocking: call off the main thread.
  // ponytail: one process per card each round; batch through `gh api graphql` if a board holds many open PRs.
  static func refresh(_ todos: [ClairTodo]) {
    for t in todos where ClairPRStatus.needsCheck(t) {
      guard let pr = t.pr, let data = run(["gh", "pr", "view", pr, "--json", ClairPRStatus.fields]),
        let ci = ClairPRStatus.ci(from: data)
      else { continue }  // no gh, not signed in, or offline: the card keeps what it had
      ClairPRStatus.record(ci, path: t.path)
    }
  }

  private static func run(_ arguments: [String]) -> Data? {
    let process = Process(), output = Pipe()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    process.arguments = arguments
    process.environment = ProcessInfo.processInfo.environment.merging(["PATH": LanguageServerCommand.loginPath]) { $1 }
    process.standardOutput = output
    process.standardError = FileHandle.nullDevice
    guard (try? process.run()) != nil else { return nil }
    let data = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return process.terminationStatus == 0 ? data : nil
  }
}
