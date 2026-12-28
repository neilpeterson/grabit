import XCTest
@testable import Grabit

final class FilenameFormatterTests: XCTestCase {
    private let formatter = FilenameFormatter(timeZone: TimeZone(identifier: "UTC")!)
    // 2026-12-28 10:51:32 UTC
    private let date = Date(timeIntervalSince1970: 1_798_455_092)

    func testFormatsBaseName() {
        XCTAssertEqual(formatter.baseName(for: date), "Grabit 2026-12-28 at 10.51.32")
    }

    func testReturnsPlainNameWhenNoCollision() {
        let name = formatter.filename(for: date, fileExtension: "png") { _ in false }
        XCTAssertEqual(name, "Grabit 2026-12-28 at 10.51.32.png")
    }

    func testAddsCounterSuffixOnCollisions() {
        let existing: Set<String> = [
            "Grabit 2026-12-28 at 10.51.32.png",
            "Grabit 2026-12-28 at 10.51.32 (1).png",
        ]
        let name = formatter.filename(for: date, fileExtension: "png") { existing.contains($0) }
        XCTAssertEqual(name, "Grabit 2026-12-28 at 10.51.32 (2).png")
    }
}
