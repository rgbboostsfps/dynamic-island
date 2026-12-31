import Foundation

/// Something that lasts for a while and lives in the island.
nonisolated struct IslandActivity: Equatable, Sendable, Identifiable {
    enum Content: Equatable, Sendable {
        case music(MusicPlayback)
        case timer(TimerCountdown)
    }

    /// Starting an activity with an ID that is already running restarts that one.
    let id: String
    var content: Content

    static func timer(id: String, length: TimeInterval = 5 * 60, now: Date = .now) -> IslandActivity {
        IslandActivity(id: id, content: .timer(TimerCountdown(length: length, startedAt: now)))
    }
}

nonisolated struct MusicTrack: Equatable, Hashable, Sendable {
    var title: String
    var artist: String
    var album: String
    /// Zero when unknown, for example for radio.
    var duration: TimeInterval
}

/// A track and where it is. The position is calculated from the last known one, so nothing has to poll Music.
nonisolated struct MusicPlayback: Equatable, Sendable {
    var track: MusicTrack
    private(set) var isPlaying: Bool
    private var position: TimeInterval
    private var measuredAt: Date

    init(track: MusicTrack, isPlaying: Bool, position: TimeInterval, measuredAt: Date = .now) {
        self.track = track
        self.isPlaying = isPlaying
        self.position = position
        self.measuredAt = measuredAt
    }

    /// The moment the track would have started if it had played without a break. Keeps the seconds display in step.
    var virtualStart: Date { measuredAt - position }

    func elapsed(at now: Date) -> TimeInterval {
        let value = max(isPlaying ? position + now.timeIntervalSince(measuredAt) : position, 0)
        return track.duration > 0 ? min(value, track.duration) : value
    }

    mutating func setPlaying(_ playing: Bool, now: Date = .now) {
        seek(to: elapsed(at: now), now: now)
        isPlaying = playing
    }

    mutating func seek(to seconds: TimeInterval, now: Date = .now) {
        position = max(seconds, 0)
        measuredAt = now
    }

    /// True when a fresh reading says nothing new, so the island need not be redrawn.
    func agrees(with other: MusicPlayback, at now: Date) -> Bool {
        track == other.track && isPlaying == other.isPlaying && abs(elapsed(at: now) - other.elapsed(at: now)) < 0.75
    }
}

/// Stores dates, not a counter, so sleep and relaunching cannot make it drift.
nonisolated struct TimerCountdown: Equatable, Codable, Sendable {
    let length: TimeInterval
    /// Moves forward by the length of every pause.
    private(set) var startedAt: Date
    private var pausedAt: Date?

    init(length: TimeInterval, startedAt: Date = .now) {
        self.length = length
        self.startedAt = startedAt
    }

    var isPaused: Bool { pausedAt != nil }
    /// Nil while paused.
    var endDate: Date? { isPaused ? nil : startedAt + length }

    func remaining(at now: Date) -> TimeInterval {
        length - min(max((pausedAt ?? now).timeIntervalSince(startedAt), 0), length)
    }

    mutating func togglePause(now: Date = .now) {
        if let pausedAt {
            startedAt += now.timeIntervalSince(pausedAt)
            self.pausedAt = nil
        } else {
            pausedAt = now
        }
    }
}
