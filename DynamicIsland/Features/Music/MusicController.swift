import AppKit
import Observation

/// Keeps the island in step with the Music app, and passes the player's buttons on to it.
@Observable
final class MusicController {
    static let activityID = "music"
    /// Paused music leaves the island after this long.
    private static let pausedLimit = Duration.seconds(30)

    private(set) var artwork: Artwork?
    private(set) var permission = Permission.unknown

    enum Permission { case unknown, allowed, denied }

    @ObservationIgnored private let model: IslandModel
    @ObservationIgnored private var isOn = false
    @ObservationIgnored private var observesModel = false
    @ObservationIgnored private let script = MusicScript()
    @ObservationIgnored private var artworkTrack: MusicTrack?
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var artworkTask: Task<Void, Never>?
    @ObservationIgnored private var pausedTask: Task<Void, Never>?
    @ObservationIgnored private var resyncTask: Task<Void, Never>?
    @ObservationIgnored private var trackEndTask: Task<Void, Never>?

    init(model: IslandModel) {
        self.model = model
    }

    func start() {
        guard !isOn else { return }
        isOn = true
        // Music announces every play, pause and track change, so there is no need to keep asking.
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(playerChanged), name: Notification.Name("com.apple.Music.playerInfo"),
            object: nil, suspensionBehavior: .deliverImmediately)
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(appLaunched), name: NSWorkspace.didLaunchApplicationNotification, object: nil)
        workspace.addObserver(self, selector: #selector(appQuit), name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        if !observesModel {
            observesModel = true
            model.addObserver { [weak self] in self?.updateResync() }
        }
        refresh()
    }

    func stop() {
        guard isOn else { return }
        isOn = false
        DistributedNotificationCenter.default().removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        leave()
    }

    func recheckPermission() { refresh() }

    // MARK: Changes in Music

    @objc private func playerChanged(_ notification: Notification) {
        if notification.userInfo?["Player State"] as? String == "Stopped" {
            leave()
        } else {
            refresh()
        }
    }

    @objc private func appLaunched(_ notification: Notification) {
        if isMusic(notification) { refresh(after: .seconds(2)) }
    }

    @objc private func appQuit(_ notification: Notification) {
        if isMusic(notification) { leave() }
    }

    private func isMusic(_ notification: Notification) -> Bool {
        let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        return app?.bundleIdentifier == MusicScript.bundleID
    }

    /// Music often announces the same change several times, so only the last one is acted on.
    private func refresh(after delay: Duration = .milliseconds(60)) {
        refreshTask?.cancel()
        guard isOn else { return }
        refreshTask = Task { [weak self, script] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            do {
                let playback = try await script.playback()
                guard !Task.isCancelled else { return }
                self?.permission = .allowed
                if let playback { self?.show(playback) } else { self?.leave() }
            } catch MusicError.notPermitted {
                self?.permission = .denied
                self?.leave()
            } catch MusicError.notRunning {
                self?.leave()
            } catch {
                // Music was busy. What is shown stays until its next announcement.
            }
        }
    }

    private var current: MusicPlayback? { playback(Self.activityID) }

    private func playback(_ id: String) -> MusicPlayback? {
        guard case .music(let playback)? = model.state.activity(id)?.content else { return nil }
        return playback
    }

    private func show(_ playback: MusicPlayback) {
        if let current {
            if !current.agrees(with: playback, at: .now) {
                model.update {
                    $0.change(Self.activityID, countsAsUse: playback.isPlaying && !current.isPlaying) {
                        $0.content = .music(playback)
                    }
                }
            }
        } else if playback.isPlaying {
            model.update { $0.start(IslandActivity(id: Self.activityID, content: .music(playback))) }
        } else {
            // Music that was already paused has nothing to announce.
            return
        }
        loadArtwork(for: playback.track)
        updateTimers()
    }

    private func leave() {
        for task in [refreshTask, artworkTask, pausedTask, resyncTask, trackEndTask] { task?.cancel() }
        pausedTask = nil
        resyncTask = nil
        artworkTrack = nil
        model.update { $0.end(Self.activityID) }
    }

    private func loadArtwork(for track: MusicTrack) {
        guard track != artworkTrack else { return }
        artworkTrack = track
        artworkTask?.cancel()
        artworkTask = Task { [weak self, script] in
            // Right after a track change the picture can still be on its way.
            for delay in [0, 1, 3] {
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled else { return }
                let artwork = try? await script.artwork()
                guard !Task.isCancelled else { return }
                self?.artwork = artwork
                if artwork != nil { return }
            }
        }
    }

    // MARK: Timers, only while there is something to time

    private func updateTimers() {
        guard let current else { return }
        trackEndTask?.cancel()
        if current.isPlaying {
            pausedTask?.cancel()
            pausedTask = nil
            // In case the announcement of the next track gets lost.
            if current.track.duration > 0 {
                let left = current.track.duration - current.elapsed(at: .now)
                trackEndTask = Task { [weak self] in
                    try? await Task.sleep(for: .seconds(left + 1.5))
                    if !Task.isCancelled { self?.refresh() }
                }
            }
        } else if pausedTask == nil {
            pausedTask = Task { [weak self] in
                try? await Task.sleep(for: Self.pausedLimit)
                // Never take the player away while it is open.
                while !Task.isCancelled, self?.model.state.openID == Self.activityID {
                    try? await Task.sleep(for: .seconds(3))
                }
                if !Task.isCancelled { self?.leave() }
            }
        }
        updateResync()
    }

    /// While the player is open, checks now and then that the progress bar still matches Music.
    private func updateResync() {
        guard model.state.openID == Self.activityID else {
            resyncTask?.cancel()
            resyncTask = nil
            return
        }
        guard resyncTask == nil else { return }
        resyncTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.refresh()
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    // MARK: Buttons

    func togglePlay(_ id: String) {
        // The button reacts at once; Music's own announcement follows and corrects it if needed.
        model.update {
            $0.change(id, countsAsUse: true) {
                guard case .music(var playback) = $0.content else { return }
                playback.setPlaying(!playback.isPlaying)
                $0.content = .music(playback)
            }
        }
        if id == Self.activityID {
            updateTimers()
            perform { try await $0.send(.playPause) }
        }
    }

    func next(_ id: String) {
        id == Self.activityID ? perform { try await $0.send(.next) } : seek(id, to: 0)
    }

    func back(_ id: String) {
        id == Self.activityID ? perform { try await $0.send(.back) } : seek(id, to: 0)
    }

    func seek(_ id: String, to seconds: TimeInterval) {
        model.update {
            $0.change(id, countsAsUse: true) {
                guard case .music(var playback) = $0.content else { return }
                playback.seek(to: seconds)
                $0.content = .music(playback)
            }
        }
        if id == Self.activityID {
            updateTimers()
            perform { try await $0.seek(to: seconds) }
        }
    }

    func openMusic() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: MusicScript.bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    private func perform(_ action: @escaping @Sendable (MusicScript) async throws -> Void) {
        // A reading taken before this command would briefly undo it on screen.
        refreshTask?.cancel()
        Task { [weak self, script] in
            try? await action(script)
            self?.refresh(after: .milliseconds(350))
        }
    }
}
