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
}
