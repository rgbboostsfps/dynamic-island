import CoreGraphics
import Foundation
import XCTest
@testable import DynamicIsland

final class IslandLayoutTests: XCTestCase {
    private let metrics = IslandMetrics(notch: CGSize(width: 220, height: 38))

    private func state(_ ids: String...) -> IslandState {
        var state = IslandState()
        for id in ids { state.start(SampleActivity(.timer, id: id)) }
        return state
    }

    func testIdleMatchesTheNotchExactly() {
        let outline = metrics.layout(for: state()).outline
        XCTAssertEqual(outline.leading, 110)
        XCTAssertEqual(outline.trailing, 110)
        XCTAssertEqual(outline.height, 38)
    }

    /// Otherwise hovering a bubble would open the island, find the pointer outside it, and close it again.
    func testOpenIslandCoversEveryBubble() {
        var s = state("a", "b", "c")
        let bubbles = metrics.layout(for: s).bubbles
        s.open("a")
        XCTAssertGreaterThan(metrics.layout(for: s).outline.trailing, bubbles.centerX(1) + bubbles.radius(1))
    }

    func testMergedBubblesStayInsideTheIsland() {
        for s in [state(), state("a")] {
            let layout = metrics.layout(for: s)
            for index in 0..<2 {
                XCTAssertLessThan(layout.bubbles.centerX(index) + layout.bubbles.radius(index), layout.outline.trailing)
            }
        }
    }

    func testPointerTargets() {
        let s = state("a", "b", "c")
        let layout = metrics.layout(for: s)
        func target(_ x: CGFloat, _ y: CGFloat = 19) -> IslandState.HoverTarget? {
            metrics.target(at: CGPoint(x: 260 + x, y: y), layout: layout, state: s)
        }
        XCTAssertEqual(target(-130), .body)
        XCTAssertEqual(target(layout.bubbles.centerX(0)), .bubble("b"))
        XCTAssertEqual(target(layout.bubbles.centerX(1)), .bubble("a"))
        XCTAssertNil(target(113), "gap between island and bubble")
        XCTAssertNil(target(-160), "menu bar beside the island")
        XCTAssertNil(target(0, 60), "below the island")
    }

    func testAlertRowMakesTheOpenIslandTaller() {
        var s = state("a")
        s.open("a")
        let before = metrics.layout(for: s).outline.height
        s.fire(.volume(level: 0.5, isMuted: false))
        XCTAssertEqual(metrics.layout(for: s).outline.height, before + IslandMetrics.accessoryHeight)
    }
}
