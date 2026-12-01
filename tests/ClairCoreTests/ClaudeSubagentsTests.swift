import XCTest
@testable import ClairWorkspace

final class ClaudeSubagentsTests: XCTestCase {
  func testListsMetaFilesAndSkipsMalformed() throws {
    let home = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let dir = home.appending(path: ".claude/projects/-tmp-x/abc-1/subagents")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    try Data().write(to: home.appending(path: ".claude/projects/-tmp-x/abc-1.jsonl"))
    func write(_ name: String, _ text: String) throws { try text.write(to: dir.appending(path: name), atomically: true, encoding: .utf8) }
    try write("agent-a1.meta.json", #"{"agentType":"web-fetch","description":"Fetch docs","model":"haiku","spawnDepth":1,"finished":true}"#)
    try write("agent-a1.jsonl", "")
    try write("agent-b2.meta.json", #"{"agentType":"Explore","description":"Find call sites","spawnDepth":2}"#)
    try write("agent-b2.jsonl", "")
    try write("agent-c3.meta.json", "{not json")

    let list = ClaudeSubagents.list(session: "abc-1", home: home)
    XCTAssertEqual(Set(list.map(\.id)), ["a1", "b2"])
    let a = try XCTUnwrap(list.first { $0.id == "a1" }), b = try XCTUnwrap(list.first { $0.id == "b2" })
    XCTAssertTrue(a.finished); XCTAssertFalse(b.finished)
    XCTAssertEqual(b.depth, 2); XCTAssertEqual(a.description, "Fetch docs"); XCTAssertEqual(a.model, "haiku")
    XCTAssertEqual(ClaudeSubagents.list(session: "missing", home: home), [])
  }
}
