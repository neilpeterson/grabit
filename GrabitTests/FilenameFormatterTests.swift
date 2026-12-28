import XCTest
@testable import Grabit

final class FilenameFormatterTests: XCTestCase {
    private let formatter = FilenameFormatter(timeZone: TimeZone(identifier: "UTC")!)
    // 2026-12-28 10:51:32 UTC
    private let date = Date(timeIntervalSince1970: 1_798_455_092)

    func testFormatsBaseName() {
        XCTAssertEqual(formatter.baseName(for: date), "Grabit 2026-12-28 at 10.51.32")
    }

    func testCustomPatternAndCollisionsInSelectedDirectory() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let custom = FilenameFormatter(timeZone: formatter.timeZone, pattern: "Demo {time} - {date}")
        let writer = FileWriter(directory: directory, formatter: custom)
        let first = try writer.writePNG(Data([1]), date: date)
        defer { try? FileManager.default.removeItem(at: directory) }
        let next = try writer.writePNG(Data([2]), date: date)
        XCTAssertEqual(first.lastPathComponent, "Demo 10.51.32 - 2026-12-28.png")
        XCTAssertEqual(next.lastPathComponent, "Demo 10.51.32 - 2026-12-28 (1).png")
        XCTAssertEqual(try Data(contentsOf: first), Data([1]))
    }

    func testRejectsPatternsThatCouldEscapeFolderOrHideFile() {
        for pattern in ["../capture", "nested/name", "  ", ".hidden", "file:name", "bad\nname"] {
            XCTAssertFalse(FilenameFormatter.isValid(pattern), pattern)
        }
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
