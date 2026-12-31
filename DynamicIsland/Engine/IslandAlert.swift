import Foundation

/// Something brief that takes over the island for a few seconds.
nonisolated enum IslandAlert: Equatable, Sendable {
    case timerFinished
    case lowBattery(percent: Int)
    case volume(level: Double, isMuted: Bool)
    case brightness(level: Double)
    case headphones(name: String, battery: Int?)
    case charging(percent: Int)
    case unplugged(percent: Int)

    /// Alerts in the same slot replace each other. Raw values are the priority, lowest number first.
    enum Slot: Int, Sendable {
        case timerFinished, lowBattery, level, headphones, charging
    }

    var slot: Slot {
        switch self {
        case .timerFinished: .timerFinished
        case .lowBattery: .lowBattery
        case .volume, .brightness: .level
        case .headphones: .headphones
        case .charging, .unplugged: .charging
        }
    }

    /// Seconds on screen. Nil stays until dismissed.
    var duration: TimeInterval? {
        switch self {
        case .timerFinished: nil
        case .lowBattery: 5
        case .volume, .brightness: 1.6
        case .unplugged: 2
        case .headphones, .charging: 3
        }
    }
}
