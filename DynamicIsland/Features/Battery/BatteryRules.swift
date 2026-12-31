import Foundation

nonisolated struct BatteryReading: Equatable, Sendable {
    var percent: Int
    var isPluggedIn: Bool
}

/// Decides which battery changes are worth an alert. Knows nothing about the system, so it can be tested.
nonisolated struct BatteryRules {
    enum Action: Equatable {
        case alert(IslandAlert)
        case clearLowBattery
    }

    static let lowLevels = [20, 10]

    private var last: BatteryReading?
    /// The lowest warning already given since the charger was unplugged.
    private var warnedLevel = Int.max

    mutating func update(_ new: BatteryReading) -> [Action] {
        defer { last = new }
        let level = Self.lowLevels.filter { new.percent <= $0 }.min()

        guard let last else {
            // Whatever is true at launch is not news.
            if !new.isPluggedIn, let level { warnedLevel = level }
            return []
        }
        if new.isPluggedIn {
            warnedLevel = .max
            return last.isPluggedIn ? [] : [.clearLowBattery, .alert(.charging(percent: new.percent))]
        }
        if let level, level < warnedLevel {
            warnedLevel = level
            return [.alert(.lowBattery(percent: new.percent))]
        }
        return last.isPluggedIn ? [.alert(.unplugged(percent: new.percent))] : []
    }
}
