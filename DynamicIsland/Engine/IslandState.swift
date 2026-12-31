import Foundation

/// Stand-in content for milestone 1. Real features replace it from milestone 3 on.
nonisolated struct SampleActivity: Equatable, Sendable {
    enum Kind: Sendable { case track, timer }

    static let trackLength: TimeInterval = 214
    static let timerLength: TimeInterval = 5 * 60

    let id = UUID()
    let kind: Kind
    private var startedAt: Date
    private var pausedAt: Date?

    init(_ kind: Kind, now: Date = .now) {
        self.kind = kind
        startedAt = now
    }

    var isPaused: Bool { pausedAt != nil }
    var length: TimeInterval { kind == .track ? Self.trackLength : Self.timerLength }

    func elapsed(at now: Date) -> TimeInterval {
        min(max((pausedAt ?? now).timeIntervalSince(startedAt), 0), length)
    }

    func remaining(at now: Date) -> TimeInterval { length - elapsed(at: now) }

    mutating func togglePause(now: Date = .now) {
        if let pausedAt {
            startedAt += now.timeIntervalSince(pausedAt)
            self.pausedAt = nil
        } else {
            pausedAt = now
        }
    }

    mutating func restart(now: Date = .now) {
        startedAt = now
        if pausedAt != nil { pausedAt = now }
    }
}

/// What the island shows. No UI code here, so the rules can be tested on their own.
nonisolated struct IslandState: Equatable, Sendable {
    enum Presentation: Sendable { case idle, compact, expanded }

    private(set) var activity: SampleActivity?
    private(set) var isHidden = false
    private(set) var isOpen = false
    var isHovering = false

    var visibleActivity: SampleActivity? { isHidden ? nil : activity }

    var presentation: Presentation {
        guard visibleActivity != nil else { return .idle }
        return isOpen ? .expanded : .compact
    }

    /// Starting an activity also brings back one that was swiped away.
    mutating func start(_ new: SampleActivity) {
        activity = new
        isHidden = false
    }

    mutating func end() {
        activity = nil
        isHidden = false
        isOpen = false
    }

    mutating func hide() {
        guard activity != nil else { return }
        isHidden = true
        isOpen = false
    }

    mutating func open() {
        if visibleActivity != nil { isOpen = true }
    }

    mutating func close() { isOpen = false }
    mutating func togglePause() { activity?.togglePause() }
    mutating func restartActivity() { activity?.restart() }
}
