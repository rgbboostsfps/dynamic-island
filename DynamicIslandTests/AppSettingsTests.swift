import XCTest
@testable import DynamicIsland

@MainActor
final class AppSettingsTests: XCTestCase {
    func testDefaultsAndRemembering() throws {
        let name = "settings-test-" + UUID().uuidString
        let store = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { store.removePersistentDomain(forName: name) }

        let settings = AppSettings(store: store)
        XCTAssertTrue(settings.isMusicOn && settings.isBatteryOn && settings.areTimersOn)
        XCTAssertFalse(settings.hidesInFullScreen)

        var changes = 0
        settings.onChange = { changes += 1 }
        settings.isMusicOn = false
        settings.hidesInFullScreen = true
        XCTAssertEqual(changes, 2)

        let next = AppSettings(store: store)
        XCTAssertFalse(next.isMusicOn)
        XCTAssertTrue(next.isBatteryOn)
        XCTAssertTrue(next.hidesInFullScreen)
    }
}
