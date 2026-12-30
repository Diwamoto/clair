import XCTest

@testable import ClairWorkspace

final class ClairAgentSkillTests: XCTestCase {
  func testShippedSkillMatchesRepoSkill() throws {
    let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../../.agents/skills/clair-agents/SKILL.md")
    XCTAssertEqual(ClairAgentSkill.markdown, try String(contentsOf: repo, encoding: .utf8))
  }

  func testInstallWritesEverySkill() throws {
    let home = URL.temporaryDirectory.appending(path: "clair-skill-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: home) }
    XCTAssertFalse(ClairSkills.isInstalled(home: home))
    try ClairSkills.install(home: home)
    XCTAssertTrue(ClairSkills.isInstalled(home: home))
    for s in ClairSkills.all {
      XCTAssertEqual(try String(contentsOf: ClairSkills.file(s.name, home: home), encoding: .utf8), s.markdown)
    }
  }

  func testUninstallRemovesOnlyUnmodifiedSkills() throws {
    let home = URL.temporaryDirectory.appending(path: "clair-skill-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: home) }
    let target = ClairSkills.file(ClairAgentSkill.name, home: home)
    try ClairSkills.install(home: home)
    try ClairSkills.uninstall(home: home)
    XCTAssertFalse(FileManager.default.fileExists(atPath: target.deletingLastPathComponent().path))
    try ClairSkills.install(home: home)
    try "mine".write(to: target, atomically: true, encoding: .utf8)
    try ClairSkills.uninstall(home: home)
    XCTAssertTrue(FileManager.default.fileExists(atPath: target.path))
  }
}
