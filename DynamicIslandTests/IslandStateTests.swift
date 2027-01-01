import XCTest
@testable import DynamicIsland

/// One group per rule that decides what the island shows.
final class IslandStateTests: XCTestCase {
    private let t0 = Date(timeIntervalSinceReferenceDate: 0)
    private func at(_ seconds: TimeInterval) -> Date { t0 + seconds }

    private func state(_ ids: String...) -> IslandState {
        var state = IslandState()
        for id in ids { state.start(.timer(id: id, now: t0)) }
        return state
    }

    // MARK: Q-1 Compact for one, minimal for several

    func testNothingIsIdleAndOneIsCompact() {
        XCTAssertEqual(state().presentation, .idle)
        XCTAssertEqual(state("a").presentation, .compact("a"))
    }

    func testTwoAndThreeAreMinimal() {
        XCTAssertEqual(state("a", "b").presentation, .minimal(attached: "b", bubbles: ["a"]))
        XCTAssertEqual(state("a", "b", "c").presentation, .minimal(attached: "c", bubbles: ["b", "a"]))
    }

    func testFourthActivityWaitsAndReturns() {
        var s = state("a", "b", "c", "d")
        XCTAssertEqual(s.presentation, .minimal(attached: "d", bubbles: ["c", "b"]))
        s.end("d", now: t0)
        XCTAssertEqual(s.presentation, .minimal(attached: "c", bubbles: ["b", "a"]))
    }

    func testEndingDownToOneIsCompactAgain() {
        var s = state("a", "b")
        s.end("b", now: t0)
        XCTAssertEqual(s.presentation, .compact("a"))
    }

    // MARK: Q-2 Most recently started or used is attached

    func testOpeningMakesAnActivityTheAttachedOne() {
        var s = state("a", "b", "c")
        s.open("a", now: t0)
        XCTAssertEqual(s.presentation, .expanded("a", accessory: nil))
        s.close(now: t0)
        XCTAssertEqual(s.presentation, .minimal(attached: "a", bubbles: ["c", "b"]))
    }

    func testUsingABubbleAttachesIt() {
        var s = state("a", "b")
        s.change("a", countsAsUse: true) { _ in }
        XCTAssertEqual(s.presentation, .minimal(attached: "a", bubbles: ["b"]))
    }

    func testRestartingDoesNotDuplicate() {
        var s = state("a", "b")
        s.start(.timer(id: "a", now: t0))
        XCTAssertEqual(s.activities.map(\.id), ["a", "b"])
    }

    // MARK: Q-3 Alert priority

    func testAlertsAppearInPriorityOrder() {
        var s = state()
        s.fire(.charging(percent: 50), now: t0)
        s.fire(.headphones(name: "Pods", battery: 80), now: t0)
        s.fire(.lowBattery(percent: 10), now: t0)
        s.fire(.timerFinished, now: t0)
        XCTAssertEqual(s.presentation, .alert(.timerFinished, accessory: nil))
        s.dismiss(.timerFinished, now: at(60))
        XCTAssertEqual(s.presentation, .alert(.lowBattery(percent: 10), accessory: nil))
        s.advance(to: at(65))
        XCTAssertEqual(s.presentation, .alert(.headphones(name: "Pods", battery: 80), accessory: nil))
        s.advance(to: at(68))
        XCTAssertEqual(s.presentation, .alert(.charging(percent: 50), accessory: nil))
        s.advance(to: at(71))
        XCTAssertEqual(s.presentation, .idle)
        XCTAssertNil(s.nextDeadline)
    }

    func testLevelOutranksHeadphonesButNotLowBattery() {
        var s = state()
        s.fire(.headphones(name: "Pods", battery: nil), now: t0)
        s.fire(.brightness(level: 0.5), now: t0)
        XCTAssertEqual(s.presentation, .alert(.brightness(level: 0.5), accessory: nil))
        s.fire(.lowBattery(percent: 20), now: t0)
        XCTAssertEqual(s.presentation, .alert(.lowBattery(percent: 20), accessory: nil))
    }

    func testInterruptedAlertResumesWithItsRemainingTime() {
        var s = state()
        s.fire(.charging(percent: 50), now: t0)
        s.fire(.volume(level: 0.5, isMuted: false), now: at(1))
        s.advance(to: at(2.6))
        XCTAssertEqual(s.presentation, .alert(.charging(percent: 50), accessory: nil))
        XCTAssertEqual(s.nextDeadline!.timeIntervalSince(t0), 4.6, accuracy: 0.001)
    }

    func testOldKeyPressIsNotShownLate() {
        var s = state()
        s.fire(.lowBattery(percent: 20), now: t0)
        s.fire(.volume(level: 0.5, isMuted: false), now: t0)
        s.advance(to: at(5))
        XCTAssertEqual(s.presentation, .idle)
    }

    // MARK: Q-4 Repeats update in place

    func testRepeatUpdatesAndRestartsCountdownWithoutQueueing() {
        var s = state()
        s.fire(.charging(percent: 50), now: t0)
        s.fire(.charging(percent: 51), now: at(2))
        XCTAssertEqual(s.presentation, .alert(.charging(percent: 51), accessory: nil))
        s.advance(to: at(3))
        XCTAssertEqual(s.presentation, .alert(.charging(percent: 51), accessory: nil))
        s.advance(to: at(5))
        XCTAssertEqual(s.presentation, .idle)
    }

    // MARK: Q-5 Volume and brightness replace each other

    func testVolumeAndBrightnessShareOneSlot() {
        var s = state()
        s.fire(.volume(level: 0.5, isMuted: false), now: t0)
        s.fire(.brightness(level: 0.7), now: at(0.1))
        XCTAssertEqual(s.presentation, .alert(.brightness(level: 0.7), accessory: nil))
        s.fire(.volume(level: 0.6, isMuted: false), now: at(0.2))
        XCTAssertEqual(s.presentation, .alert(.volume(level: 0.6, isMuted: false), accessory: nil))
        s.advance(to: at(1.8))
        XCTAssertEqual(s.presentation, .idle)
    }

    // MARK: Q-6 Alerts never close an open activity

    func testEveryAlertLeavesTheOpenActivityOpen() {
        let alerts: [IslandAlert] = [
            .timerFinished, .lowBattery(percent: 10), .volume(level: 1, isMuted: true),
            .brightness(level: 0), .headphones(name: "Pods", battery: nil), .charging(percent: 1),
        ]
        for alert in alerts {
            var s = state("a")
            s.open("a", now: t0)
            s.fire(alert, now: t0)
            XCTAssertEqual(s.presentation, .expanded("a", accessory: alert))
        }
    }

    func testLevelShowsAtOnceInsideAnOpenActivity() {
        var s = state("a")
        s.open("a", now: t0)
        s.fire(.lowBattery(percent: 10), now: t0)
        s.fire(.volume(level: 0.4, isMuted: false), now: at(1))
        XCTAssertEqual(s.presentation, .expanded("a", accessory: .volume(level: 0.4, isMuted: false)))
        s.advance(to: at(2.6))
        XCTAssertEqual(s.presentation, .expanded("a", accessory: .lowBattery(percent: 10)))
    }

    func testLevelShowsInsideTheFinishedTimer() {
        var s = state()
        s.fire(.timerFinished, now: t0)
        s.fire(.volume(level: 0.4, isMuted: false), now: t0)
        XCTAssertEqual(s.presentation, .alert(.timerFinished, accessory: .volume(level: 0.4, isMuted: false)))
        s.advance(to: at(1.6))
        XCTAssertEqual(s.presentation, .alert(.timerFinished, accessory: nil))
    }

    // MARK: Alerts hand back to exactly what was showing

    func testAlertReturnsToThePreviousPresentation() {
        for ids in [[], ["a"], ["a", "b"], ["a", "b", "c"]] {
            var s = IslandState()
            for id in ids { s.start(.timer(id: id, now: t0)) }
            let before = s
            s.fire(.charging(percent: 50), now: t0)
            XCTAssertNotEqual(s.presentation, before.presentation)
            s.advance(to: at(3))
            XCTAssertEqual(s, before)
        }
    }

    // MARK: Hiding (X-3)

    func testHiddenActivityReturnsOnlyWhenRestarted() {
        var s = state("a", "b")
        s.hide("b", now: t0)
        XCTAssertEqual(s.presentation, .compact("a"))
        s.open("b", now: t0)
        XCTAssertEqual(s.presentation, .compact("a"))
        s.start(.timer(id: "b", now: t0))
        XCTAssertEqual(s.presentation, .minimal(attached: "b", bubbles: ["a"]))
    }

    func testEndingOrHidingTheOpenActivityClosesIt() {
        var s = state("a", "b")
        s.open("b", now: t0)
        s.hide("b", now: t0)
        XCTAssertEqual(s.presentation, .compact("a"))
        s.open("a", now: t0)
        s.end("a", now: t0)
        XCTAssertEqual(s.presentation, .idle)
    }

    /// A track change or a new position must not reorder activities or bring back a hidden one.
    func testUpdatesKeepOrderAndHiding() {
        var s = state("a", "b")
        s.change("a") { $0.content = .timer(TimerCountdown(length: 9, startedAt: self.t0)) }
        XCTAssertEqual(s.presentation, .minimal(attached: "b", bubbles: ["a"]))
        s.hide("a", now: t0)
        s.change("a", countsAsUse: true) { _ in }
        XCTAssertEqual(s.presentation, .compact("b"))
    }

    func testTimerPauseFreezesTime() {
        var timer = TimerCountdown(length: 60, startedAt: t0)
        timer.togglePause(now: at(10))
        XCTAssertEqual(timer.remaining(at: at(50)), 50)
        timer.togglePause(now: at(50))
        XCTAssertEqual(timer.remaining(at: at(55)), 45)
    }
}
