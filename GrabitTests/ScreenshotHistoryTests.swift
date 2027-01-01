import XCTest
@testable import Grabit

@MainActor
final class ScreenshotHistoryTests: XCTestCase {
    func testKeepsNewestUpToLimitAcrossLaunchesAndClears() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        func contents(_ history: ScreenshotHistory) throws -> [UInt8] { try history.items.map { try Data(contentsOf: $0.url)[0] } }
        func files() throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: directory.path) }
        var limit = 10
        let history = ScreenshotHistory(directory: directory) { limit }
        XCTAssertTrue(history.items.isEmpty)
        for value in 0..<12 { try history.add(Data([UInt8(value)])) }
        XCTAssertEqual(try contents(history), Array(2..<12))
        XCTAssertEqual(try files().count, 10)

        let permissions = { (path: String) in try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int }
        XCTAssertEqual(try permissions(directory.path), 0o700)
        XCTAssertEqual(try permissions(history.items[0].url.path), 0o600)

        try Data().write(to: directory.appendingPathComponent("notes.png"))
        let reopened = ScreenshotHistory(directory: directory) { limit }
        XCTAssertEqual(reopened.items.map(\.date), history.items.map(\.date))

        limit = 3
        XCTAssertEqual(try contents(reopened), [9, 10, 11])
        try reopened.add(Data([12]))
        XCTAssertEqual(try contents(reopened), [10, 11, 12])
        try reopened.removeAll()
        XCTAssertTrue(reopened.items.isEmpty)
        XCTAssertEqual(try files(), ["notes.png"], "Only Grabit's own screenshots are deleted")
    }

    func testCaptureIsDeliveredWhenHistoryCannotBeWritten() throws {
        let blocked = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data().write(to: blocked)
        let name = "GrabitTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        let board = NSPasteboard.withUniqueName()
        defer {
            board.releaseGlobally()
            defaults.removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(at: blocked)
        }
        let settings = SettingsStore(defaults: defaults)
        settings.value.output = .clipboard
        settings.value.sound = false
        settings.value.confirmation = false
        let coordinator = CaptureCoordinator(settings: settings, history: ScreenshotHistory(directory: blocked) { 10 })
        let context = try XCTUnwrap(CGContext(data: nil, width: 10, height: 10, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        XCTAssertThrowsError(try coordinator.deliver(XCTUnwrap(context.makeImage()), pasteboard: board)) { error in
            guard case GrabitError.partialOutput = error else { return XCTFail("Unexpected error: \(error)") }
        }
        XCTAssertNotNil(board.data(forType: .png))
    }
}
