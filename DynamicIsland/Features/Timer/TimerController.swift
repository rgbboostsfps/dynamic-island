import AppKit

/// Starts timers, notices when they finish, and remembers them between launches.
final class TimerController {
    static let presets = [1, 5, 10, 25]
    static let customRange = 1...180
    private static let storageKey = "runningTimers"
    /// The sound repeats until dismissed, but not longer than this.
    private static let soundLimit = Duration.seconds(12)

    private struct SavedTimer: Codable, Equatable {
        var id: String
        var countdown: TimerCountdown
    }

    private let model: IslandModel
    private(set) var isOn = false
    private var observesModel = false
    private var saved: [SavedTimer] = []
    private var finishTask: Task<Void, Never>?
    private var soundTask: Task<Void, Never>?
    private let sound = NSSound(named: "Glass")

    init(model: IslandModel) {
        self.model = model
    }

    /// Brings back timers from the last launch. Any that ran out meanwhile finish now.
    func start() {
        guard !isOn else { return }
        isOn = true
        let data = UserDefaults.standard.data(forKey: Self.storageKey)
        saved = data.flatMap { try? JSONDecoder().decode([SavedTimer].self, from: $0) } ?? []
        let restored = saved
        model.update { state in
            for timer in restored.reversed() {
                state.start(IslandActivity(id: timer.id, content: .timer(timer.countdown)))
            }
        }
        if !observesModel {
            observesModel = true
            model.addObserver { [weak self] in self?.stateChanged() }
        }

        // After sleep or a clock change, the wait below may be off.
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(clockMayHaveMoved), name: NSWorkspace.didWakeNotification, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(clockMayHaveMoved), name: .NSSystemClockDidChange, object: nil)
        finishDueTimers()
    }

    /// Cancels every timer.
    func stop() {
        guard isOn else { return }
        let ids = running.map(\.id)
        model.update { state in
            if state.isPickerOpen { state.close() }
            for id in ids { state.end(id) }
            state.dismiss(.timerFinished)
        }
        isOn = false
        finishTask?.cancel()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
    }

    func startTimer(seconds: TimeInterval) {
        model.update {
            $0.close()
            $0.start(.timer(id: "timer " + UUID().uuidString, length: seconds))
        }
    }

    // MARK: Following the state

    private var running: [SavedTimer] {
        model.state.activities.compactMap { activity in
            guard case .timer(let countdown) = activity.content else { return nil }
            return SavedTimer(id: activity.id, countdown: countdown)
        }
    }

    private func stateChanged() {
        guard isOn else { return }
        if !model.state.hasAlert(.timerFinished) { stopSound() }
        let running = running
        guard running != saved else { return }
        saved = running
        UserDefaults.standard.set(try? JSONEncoder().encode(running), forKey: Self.storageKey)
        scheduleFinish()
    }

    /// One wait, for whichever timer ends first.
    private func scheduleFinish() {
        finishTask?.cancel()
        guard let next = running.compactMap(\.countdown.endDate).min() else { return }
        finishTask = Task { [weak self] in
            // This clock keeps running while the Mac sleeps.
            try? await Task.sleep(for: .seconds(max(next.timeIntervalSinceNow, 0)), clock: .continuous)
            if !Task.isCancelled { self?.finishDueTimers() }
        }
    }

    @objc private func clockMayHaveMoved(_ notification: Notification) {
        Task { @MainActor [weak self] in self?.finishDueTimers() }
    }

    private func finishDueTimers() {
        // A hair of tolerance, so waking slightly early still counts.
        let now = Date.now + 0.02
        let due = running.filter { $0.countdown.endDate.map { $0 <= now } ?? false }
        if !due.isEmpty {
            model.update { state in
                for timer in due { state.end(timer.id) }
                state.fire(.timerFinished)
            }
            playSound()
        }
        scheduleFinish()
    }

    // MARK: Sound

    private func playSound() {
        stopSound()
        sound?.loops = true
        sound?.play()
        soundTask = Task { [weak self] in
            try? await Task.sleep(for: Self.soundLimit)
            if !Task.isCancelled { self?.stopSound() }
        }
    }

    private func stopSound() {
        soundTask?.cancel()
        soundTask = nil
        if sound?.isPlaying == true { sound?.stop() }
    }
}
