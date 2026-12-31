import Foundation
import XCTest
@testable import DynamicIsland

final class BatteryAndTimerTests: XCTestCase {
    private let t0 = Date(timeIntervalSinceReferenceDate: 0)

    /// Feeds readings in order and returns what the last one caused.
    private func last(_ readings: (Int, Bool)...) -> [BatteryRules.Action] {
        var rules = BatteryRules()
        return readings.map { rules.update(BatteryReading(percent: $0.0, isPluggedIn: $0.1)) }.last!
    }

    // MARK: Battery

    func testNothingIsAnnouncedAtLaunch() {
        XCTAssertEqual(last((50, false)), [])
        XCTAssertEqual(last((50, true)), [])
        XCTAssertEqual(last((8, false)), [])
        XCTAssertEqual(last((8, false), (7, false)), [])
    }

    func testPluggingInAndOut() {
        XCTAssertEqual(last((50, false), (50, true)), [.clearLowBattery, .alert(.charging(percent: 50))])
        XCTAssertEqual(last((50, false), (50, true), (51, true)), [])
        XCTAssertEqual(last((50, true), (50, false)), [.alert(.unplugged(percent: 50))])
        XCTAssertLessThan(IslandAlert.unplugged(percent: 50).duration!, IslandAlert.charging(percent: 50).duration!)
    }

    func testLowWarningsComeOncePerDischarge() {
        XCTAssertEqual(last((21, false), (20, false)), [.alert(.lowBattery(percent: 20))])
        XCTAssertEqual(last((21, false), (20, false), (19, false)), [])
        // The reading can wobble by a percent.
        XCTAssertEqual(last((21, false), (20, false), (21, false), (20, false)), [])
        XCTAssertEqual(last((21, false), (20, false), (10, false)), [.alert(.lowBattery(percent: 10))])
        XCTAssertEqual(last((21, false), (20, false), (10, false), (9, false)), [])
    }

    func testDroppingPastBothLevelsWarnsOnce() {
        XCTAssertEqual(last((30, false), (9, false)), [.alert(.lowBattery(percent: 9))])
        XCTAssertEqual(last((30, false), (9, false), (8, false)), [])
    }

    func testChargingResetsTheWarnings() {
        XCTAssertEqual(last((21, false), (20, false), (20, true), (30, true), (30, false), (20, false)),
                       [.alert(.lowBattery(percent: 20))])
        XCTAssertEqual(last((15, true), (15, false)), [.alert(.lowBattery(percent: 15))])
    }

    // MARK: Timers

    func testEndDateMovesByThePause() {
        var timer = TimerCountdown(length: 60, startedAt: t0)
        XCTAssertEqual(timer.endDate, t0 + 60)
        timer.togglePause(now: t0 + 10)
        XCTAssertNil(timer.endDate)
        timer.togglePause(now: t0 + 40)
        XCTAssertEqual(timer.endDate, t0 + 90)
    }

    func testTimersSurviveSavingAndLoading() throws {
        var paused = TimerCountdown(length: 60, startedAt: t0)
        paused.togglePause(now: t0 + 10)
        for timer in [TimerCountdown(length: 300, startedAt: t0), paused] {
            XCTAssertEqual(try JSONDecoder().decode(TimerCountdown.self, from: JSONEncoder().encode(timer)), timer)
        }
    }

    // MARK: Timer panel

    func testPickerStaysOpenDuringAlertsAndCloses() {
        var s = IslandState()
        s.openPicker(now: t0)
        XCTAssertEqual(s.presentation, .timerPicker(accessory: nil))
        s.fire(.volume(level: 0.5, isMuted: false), now: t0)
        XCTAssertEqual(s.presentation, .timerPicker(accessory: .volume(level: 0.5, isMuted: false)))
        s.advance(to: t0 + 2)
        s.start(.timer(id: "a", now: t0))
        XCTAssertEqual(s.presentation, .timerPicker(accessory: nil))
        s.close(now: t0)
        XCTAssertEqual(s.presentation, .compact("a"))
    }

    func testPickerAndActivityReplaceEachOther() {
        var s = IslandState()
        s.start(.timer(id: "a", now: t0))
        s.open("a", now: t0)
        s.openPicker(now: t0)
        XCTAssertEqual(s.presentation, .timerPicker(accessory: nil))
        s.open("a", now: t0)
        s.close(now: t0)
        XCTAssertEqual(s.presentation, .compact("a"))
    }

    func testFinishedTimerWaitsForDismissal() {
        var s = IslandState()
        s.fire(.timerFinished, now: t0)
        s.advance(to: t0 + 86_400)
        XCTAssertTrue(s.hasAlert(.timerFinished))
        s.dismiss(.timerFinished, now: t0)
        XCTAssertFalse(s.hasAlert(.timerFinished))
        XCTAssertEqual(s.presentation, .idle)
    }
}
