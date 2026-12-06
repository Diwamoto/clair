import Foundation
import Testing

@testable import ClairWorkspace

/// ADR-0042: the 4-line report lives on the card, and Clair reads the card's PR itself.
@Suite struct ClairPRStatusTests {
  @Test(arguments: [
    (#"{"state":"MERGED","statusCheckRollup":[]}"#, "merged"),
    (#"{"state":"CLOSED","statusCheckRollup":[]}"#, "closed"),
    (#"{"state":"OPEN","statusCheckRollup":[]}"#, "none"),
    (#"{"state":"OPEN","statusCheckRollup":[{"status":"COMPLETED","conclusion":"SUCCESS"},{"state":"SUCCESS"}]}"#, "passing"),
    (#"{"state":"OPEN","statusCheckRollup":[{"status":"IN_PROGRESS","conclusion":""},{"state":"SUCCESS"}]}"#, "pending"),
    (#"{"state":"OPEN","statusCheckRollup":[{"status":"IN_PROGRESS"},{"status":"COMPLETED","conclusion":"FAILURE"}]}"#, "failing"),
    (#"{"state":"OPEN","statusCheckRollup":[{"state":"PENDING"}]}"#, "pending"),
    (#"{"state":"OPEN","statusCheckRollup":[{"state":"ERROR"}]}"#, "failing"),
    ("not json", nil),
  ])
  func readsGhPrView(json: String, want: String?) {
    #expect(ClairPRStatus.ci(from: Data(json.utf8)) == want)
  }

  @Test func checksOnlyOpenGitHubPRs() {
    let t = ClairTodo(path: "/c.md", title: "c")
    #expect(!ClairPRStatus.needsCheck(t))
    #expect(ClairPRStatus.needsCheck(t.with { $0.pr = "https://github.com/o/r/pull/3" }))
    #expect(!ClairPRStatus.needsCheck(t.with { $0.pr = "https://github.com/o/r/pull/3"; $0.ci = "merged" }))
    #expect(!ClairPRStatus.needsCheck(t.with { $0.pr = "https://example.com/x" }))
  }

  @Test func theReportAndCIRoundTripThroughTheFile() throws {
    let path = URL.temporaryDirectory.appending(path: "clair-pr-\(UUID().uuidString).md").path
    try ClairTodo(path: path, title: "c").with {
      $0.note = "直した"; $0.checked = "make test: 通過"; $0.output = "commit 1"; $0.pending = "なし"; $0.pr = "https://github.com/o/r/pull/3"
    }.save()
    #expect(ClairPRStatus.record("passing", path: path))
    #expect(!ClairPRStatus.record("passing", path: path), "nothing to write when it did not change")
    let t = ClairTodo.parse(path: path, text: try String(contentsOfFile: path, encoding: .utf8))
    #expect(t.checked == "make test: 通過" && t.output == "commit 1" && t.pending == "なし" && t.ci == "passing" && t.extra.isEmpty)
  }

  @Test func sweepsADoneCardsCleanWorktreeOnly() throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: "sweep-\(UUID().uuidString)").path
    defer { try? FileManager.default.removeItem(atPath: dir) }
    let repo = dir + "/r", wt = dir + "/w", card = dir + "/c.md"
    try FileManager.default.createDirectory(atPath: repo, withIntermediateDirectories: true)
    for args in [["init", "-q"], ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "--allow-empty", "-m", "a"], ["worktree", "add", "-q", wt, "-b", "fix"]] {
      #expect(WorkbenchGit.run(repo, args).ok)
    }
    let t = ClairTodo(path: card, title: "c").with { $0.worktree = wt; $0.ci = "merged" }
    try t.save()
    #expect(ClairPRStatus.sweep(t.with { $0.ci = "passing" }) == nil, "an open PR keeps its worktree")
    try "x".write(toFile: wt + "/new", atomically: true, encoding: .utf8)
    #expect(ClairPRStatus.sweep(t) == nil, "untracked work stays")
    try FileManager.default.removeItem(atPath: wt + "/new")
    #expect(ClairPRStatus.sweep(t) == wt)
    #expect(!FileManager.default.fileExists(atPath: wt))
    #expect(!WorkbenchGit.branchExists(repo, "fix"), "the merged branch goes with it")
    #expect(ClairTodo.parse(path: card, text: try String(contentsOfFile: card, encoding: .utf8)).worktree == nil)
  }
}
