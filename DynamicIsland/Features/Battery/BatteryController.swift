import Foundation
import IOKit.ps

/// Listens for power changes. macOS announces them, so nothing polls.
final class BatteryController {
    private let model: IslandModel
    private var rules = BatteryRules()
    private var source: CFRunLoopSource?

    init(model: IslandModel) {
        self.model = model
    }

    /// The controller lives as long as the app, so the callback's pointer to it stays valid.
    func start() {
        guard source == nil else { return }
        let context = Unmanaged.passUnretained(self).toOpaque()
        source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let controller = Unmanaged<BatteryController>.fromOpaque(context).takeUnretainedValue()
            // The source is attached to the main run loop below.
            MainActor.assumeIsolated { controller.check() }
        }, context)?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes) }
        check()
    }

    func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        source = nil
        rules = BatteryRules()
    }

    private func check() {
        guard let reading = Self.read() else { return }
        let actions = rules.update(reading)
        guard !actions.isEmpty else { return }
        model.update { state in
            for action in actions {
                switch action {
                case .alert(let alert): state.fire(alert)
                case .clearLowBattery: state.dismiss(.lowBattery)
                }
            }
        }
    }

    /// Nil on a Mac without a built-in battery.
    static func read() -> BatteryReading? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            guard let details = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  details[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let current = details[kIOPSCurrentCapacityKey] as? Int,
                  let maximum = details[kIOPSMaxCapacityKey] as? Int, maximum > 0 else { continue }
            return BatteryReading(percent: Int((Double(current) / Double(maximum) * 100).rounded()),
                                  isPluggedIn: details[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue)
        }
        return nil
    }
}
