import XCTest

@testable import ClairWorkspace

final class DateTextTests: XCTestCase {
  /// The formatters are shared, so read and write from many threads at once.
  func testReadsBothFormsAndWritesOneFromAnyThread() {
    let whole = Date(timeIntervalSince1970: 1_798_682_400)
    DispatchQueue.concurrentPerform(iterations: 2000) { _ in
      XCTAssertEqual(DateText.iso(whole), "2026-12-31T02:00:00Z")
      XCTAssertEqual(DateText.date(iso: "2026-12-31T02:00:00Z"), whole)
      XCTAssertEqual(DateText.date(iso: "2026-12-31T02:00:00.500Z"), whole.addingTimeInterval(0.5))
      XCTAssertNil(DateText.date(iso: "yesterday"))
    }
  }
}
