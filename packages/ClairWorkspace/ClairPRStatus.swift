import Foundation

/// ADR-0042: Clair reads a card's PR itself (`gh pr view <url> --json state,statusCheckRollup`) and writes what it saw
/// to the card's `ci`, so a "done" card says whether its PR is real and its CI passed without asking the agent.
public enum ClairPRStatus {
  public static let fields = "state,statusCheckRollup"

  /// A card worth reading again: a GitHub PR that has not merged or closed yet.
  public static func needsCheck(_ t: ClairTodo) -> Bool {
    guard let pr = t.pr, pr.hasPrefix("https://github.com/"), pr.contains("/pull/") else { return false }
    return t.ci != "merged" && t.ci != "closed"
  }

  /// passing / failing / pending / none / merged / closed, or nil when the reply is not `gh pr view`'s JSON.
  public static func ci(from json: Data) -> String? {
    guard let o = try? JSONSerialization.jsonObject(with: json) as? [String: Any], let state = o["state"] as? String else { return nil }
    if state == "MERGED" { return "merged" }
    if state == "CLOSED" { return "closed" }
    // A check run carries status + conclusion; a commit status context carries state.
    let checks = (o["statusCheckRollup"] as? [[String: Any]]) ?? []
    guard !checks.isEmpty else { return "none" }
    let failed: Set<String> = ["FAILURE", "CANCELLED", "TIMED_OUT", "ACTION_REQUIRED", "STARTUP_FAILURE", "ERROR"]
    if checks.contains(where: { failed.contains($0["conclusion"] as? String ?? "") || failed.contains($0["state"] as? String ?? "") }) { return "failing" }
    let running = checks.contains { c in
      if let status = c["status"] as? String { return status != "COMPLETED" }
      return ["PENDING", "EXPECTED"].contains(c["state"] as? String ?? "")
    }
    return running ? "pending" : "passing"
  }

  /// Writes `ci` into the card's file as it is now on disk (an agent may have written it since it was listed).
  /// Returns whether the file changed.
  @discardableResult
  public static func record(_ ci: String, path: String) -> Bool {
    guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { return false }
    let t = ClairTodo.parse(path: path, text: text)
    guard t.ci != ci else { return false }
    return (try? t.with { $0.ci = ci }.save()) != nil
  }
}
