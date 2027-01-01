import XCTest
@testable import Grabit

final class AppVersionTests: XCTestCase {
    func testShowsVersionAndBuild() {
        XCTAssertEqual(AppVersion(info: ["CFBundleShortVersionString": "1.2.3", "CFBundleVersion": "45"]).text,
                       "Version 1.2.3 (45)")
        XCTAssertEqual(AppVersion(info: [:]).text, "Version unknown (unknown)")
        XCTAssertFalse(AppVersion().text.contains("unknown"), "The app must include its version")
    }
}
