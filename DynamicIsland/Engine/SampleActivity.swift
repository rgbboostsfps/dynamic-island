import Foundation

/// Stand-in content until the real features arrive from milestone 3 on.
nonisolated struct SampleActivity: Equatable, Sendable, Identifiable {
    enum Kind: Sendable { case track, timer }

    static let trackLength: TimeInterval = 214

    /// Starting an activity with an ID that is already running restarts that one.
    let id: String
    let kind: Kind
    let length: TimeInterval
    private var startedAt: Date
    private var pausedAt: Date?

    init(_ kind: Kind, id: String? = nil, length: TimeInterval? = nil, now: Date = .now) {
        self.kind = kind
        self.id = id ?? (kind == .track ? "track" : "timer")
        self.length = length ?? (kind == .track ? Self.trackLength : 5 * 60)
        startedAt = now
    }

    var isPaused: Bool { pausedAt != nil }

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
