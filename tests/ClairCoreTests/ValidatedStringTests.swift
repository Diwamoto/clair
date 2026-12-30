import XCTest

@testable import ClairAgent
@testable import ClairDaemonKit
@testable import ClairMobileKit
@testable import ClairShared
@testable import ClairTransport
@testable import ClairWorkspace

/// The wire contract of every identifier that shares `ClairValidatedString`: a bare string, checked again when decoded,
/// failing with the type's own error rather than a `DecodingError`.
final class ValidatedStringTests: XCTestCase {
  private func check<T: ClairValidatedString, E: Error & Equatable>(
    _ type: T.Type, _ good: String, bad: String = "", _ error: E, line: UInt = #line
  ) throws {
    let value = try T(good)
    XCTAssertEqual(value.rawValue, good, line: line)
    XCTAssertEqual(value.description, good, line: line)
    XCTAssertEqual(T(rawValue: good), value, line: line)
    XCTAssertNil(T(rawValue: bad), line: line)
    XCTAssertEqual(try JSONEncoder().encode([value]), try JSONEncoder().encode([good]), line: line)
    XCTAssertEqual(try JSONDecoder().decode([T].self, from: JSONEncoder().encode([good])), [value], line: line)
    XCTAssertThrowsError(try JSONDecoder().decode([T].self, from: JSONEncoder().encode([bad])), line: line) {
      XCTAssertEqual($0 as? E, error, line: line)
    }
    XCTAssertThrowsError(try JSONDecoder().decode([T].self, from: Data("[1]".utf8)), line: line) {
      XCTAssertTrue($0 is DecodingError, line: line)
    }
  }

  func testWireFormAndErrors() throws {
    let hex = String(repeating: "ab", count: 32)
    try check(ProjectID.self, "p", ProtocolError.invalidIdentifier(.project))
    try check(WorktreeID.self, "w", bad: " w", ProtocolError.invalidIdentifier(.worktree))
    try check(SessionID.self, "s", bad: "s\n", ProtocolError.invalidIdentifier(.session))
    try check(OperationID.self, "o", ProtocolError.invalidIdentifier(.operation))
    try check(EventID.self, "e", ProtocolError.invalidIdentifier(.event))
    try check(ClairHostID.self, "h", ClairTransportError.invalidIdentifier)
    try check(ClairDeviceID.self, "d", ClairTransportError.invalidIdentifier)
    try check(ClairConnectionID.self, "c", ClairTransportError.invalidIdentifier)
    try check(ClairPairingID.self, "p", ClairTransportError.invalidIdentifier)
    try check(ClairChallengeID.self, "c", ClairTransportError.invalidIdentifier)
    try check(ClairHostFingerprint.self, hex, bad: hex.uppercased(), ClairTransportError.invalidFingerprint)
    try check(ClairProviderID.self, "opencode", bad: "Open Code", ClairAgentError.invalidProviderID)
    try check(ClairProviderVersion.self, "1.0", ClairAgentError.invalidProviderVersion)
    try check(ClairJournalSubscriberID.self, "s", ClairSessionJournalError.invalidSubscriberID)
    try check(ClairCertificateFingerprint.self, hex, bad: "ab", ClairMobileClientError.invalidHandshake)
    try check(ClairWorkspacePath.self, "a/b", bad: "../a", ClairWorkspaceError.pathEscapesRoot)
    XCTAssertEqual(try ClairCertificateFingerprint(hex.uppercased()).rawValue, hex)
  }
}
