import Foundation
import Observation

/// The user's choices, remembered between launches.
@Observable
final class AppSettings {
    var isMusicOn: Bool { didSet { save(isMusicOn, "musicOn") } }
    var isBatteryOn: Bool { didSet { save(isBatteryOn, "batteryOn") } }
    var areTimersOn: Bool { didSet { save(areTimersOn, "timersOn") } }
    var hidesInFullScreen: Bool { didSet { save(hidesInFullScreen, "hidesInFullScreen") } }

    /// Called after any change, so features can start or stop.
    @ObservationIgnored var onChange: () -> Void = {}
    @ObservationIgnored private let store: UserDefaults

    init(store: UserDefaults = .standard) {
        self.store = store
        func load(_ key: String, default value: Bool) -> Bool { store.object(forKey: key) as? Bool ?? value }
        isMusicOn = load("musicOn", default: true)
        isBatteryOn = load("batteryOn", default: true)
        areTimersOn = load("timersOn", default: true)
        hidesInFullScreen = load("hidesInFullScreen", default: false)
    }

    private func save(_ value: Bool, _ key: String) {
        store.set(value, forKey: key)
        onChange()
    }
}
