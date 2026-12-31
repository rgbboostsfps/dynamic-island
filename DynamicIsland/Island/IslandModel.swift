import SwiftUI

/// Holds the state on screen and decides how each change is animated.
@Observable
final class IslandModel {
    private(set) var state = IslandState()
    private(set) var swipeOffset: CGFloat = 0
    /// What the fingers are dragging: the island itself or one of the bubbles.
    private(set) var swipeTarget: IslandState.HoverTarget = .body
    var metrics = IslandMetrics(notch: CGSize(width: 220, height: 38))

    private static let extraHeightKey = "compactExtraHeight"

    /// Set by eye in the simulator and remembered between launches.
    var compactExtraHeight: CGFloat {
        get { metrics.compactExtraHeight }
        set {
            metrics.compactExtraHeight = newValue
            UserDefaults.standard.set(Double(newValue), forKey: Self.extraHeightKey)
        }
    }

    init() {
        if let saved = UserDefaults.standard.object(forKey: Self.extraHeightKey) as? Double {
            metrics.compactExtraHeight = saved
        }
    }

    // Debug switches, set from the simulator.
    var slowMotion = false
    var forceReduceMotion = false
    var highlightShape = false

    var systemReduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    var reduceMotion: Bool { systemReduceMotion || forceReduceMotion }

    @ObservationIgnored private var observers: [() -> Void] = []

    var layout: IslandLayout { metrics.layout(for: state, swells: !reduceMotion) }

    /// Called after every change of the state.
    func addObserver(_ observer: @escaping () -> Void) { observers.append(observer) }

    /// Applies slow motion to any animation used by the island.
    func paced(_ animation: Animation) -> Animation {
        slowMotion ? animation.speed(0.15) : animation
    }

    func update(_ change: (inout IslandState) -> Void) {
        var next = state
        change(&next)
        guard next != state else { return }
        withAnimation(animation(from: state.presentation, to: next.presentation)) {
            state = next
            swipeOffset = 0
        }
        observers.forEach { $0() }
    }

    /// Follows the fingers directly while swiping; springs back when released.
    func setSwipe(_ offset: CGFloat, on target: IslandState.HoverTarget? = nil, animated: Bool = false) {
        if let target { swipeTarget = target }
        guard offset != swipeOffset else { return }
        withAnimation(animated ? paced(.spring(duration: 0.35, bounce: 0.15)) : nil) {
            swipeOffset = offset
        }
    }

    private func animation(from old: IslandState.Presentation, to new: IslandState.Presentation) -> Animation {
        if reduceMotion { return paced(.easeInOut(duration: 0.2)) }
        switch (old, new) {
        case (.idle, .idle), (.compact, .compact), (.alert, .alert), (.expanded, .expanded),
             (.timerPicker, .timerPicker):
            return paced(.spring(duration: 0.3, bounce: 0.3))
        case (_, .expanded), (_, .timerPicker), (.idle, .compact), (_, .alert):
            return paced(.spring(duration: 0.45, bounce: 0.24))
        case (_, .minimal), (.minimal, .compact):
            return paced(.spring(duration: 0.55, bounce: 0.2))
        default:
            return paced(.spring(duration: 0.35, bounce: 0.06))
        }
    }
}
