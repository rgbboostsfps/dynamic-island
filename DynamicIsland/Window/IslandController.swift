import AppKit

/// Places the panel over the notch and turns pointer input into state changes.
final class IslandController: NSObject {
    let model: IslandModel
    var onShowSettings: () -> Void = {}
    var hidesInFullScreen = false {
        didSet { updateVisibility() }
    }

    /// How long the pointer rests on the island before it opens, so passing over it does nothing.
    private static let openDelay = Duration.milliseconds(140)
    /// How long the pointer may leave before the island closes.
    private static let closeDelay = Duration.milliseconds(280)
    private static let swipeThreshold: CGFloat = 60

    private let container: IslandContainerView
    private let panel: IslandPanel
    private let timers: TimerController
    private var fullScreenObservation: NSKeyValueObservation?
    private var isShown = false
    private var monitors: [Any] = []
    private var openTask: Task<Void, Never>?
    private var closeTask: Task<Void, Never>?
    private var alertTask: Task<Void, Never>?
    private var alertDeadline: Date?
    private var isMenuOpen = false
    /// A press that began on the island, such as dragging the progress bar. It may leave the island without closing it.
    private var isPressing = false
    private var menuTarget = IslandState.HoverTarget.body

    private enum Swipe { case none, undecided(CGSize), horizontal(CGFloat), ignored }
    private var swipe = Swipe.none
    private var swipeTarget = IslandState.HoverTarget.body

    init(model: IslandModel, music: MusicController, timers: TimerController) {
        self.model = model
        self.timers = timers
        container = IslandContainerView(model: model, music: music, timers: timers)
        panel = IslandPanel(content: container)
        super.init()
        container.onPointerMove = { [weak self] in self?.pointerMoved() }
        model.addObserver { [weak self] in self?.stateChanged() }
        installMonitors()

        NotificationCenter.default.addObserver(
            self, selector: #selector(reposition),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(reposition), name: NSWorkspace.didWakeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(accessibilityChanged),
                              name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(updateVisibility),
                              name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        // Follows whichever app is in front, not only this one.
        fullScreenObservation = NSApp.observe(\.currentSystemPresentationOptions) { [weak self] _, _ in
            DispatchQueue.main.async { self?.updateVisibility() }
        }
        reposition()
    }

    @objc private func reposition() {
        guard let notch = NotchGeometry.current() else {
            updateVisibility()
            return
        }
        model.metrics.notch = notch.size
        let canvas = IslandMetrics.canvas
        panel.setFrame(CGRect(x: notch.topCenter.x - canvas.width / 2, y: notch.topCenter.y - canvas.height,
                              width: canvas.width, height: canvas.height), display: true)
        updateVisibility()
        if isShown { panel.orderFrontRegardless() }
        updateClickThrough()
    }

    /// Hidden without a notch, and in full screen if the user wants that. A finished timer always shows,
    /// because its sound needs something to dismiss.
    @objc private func updateVisibility() {
        let isFullScreen = NSApp.currentSystemPresentationOptions.contains(.fullScreen)
        let show = NotchGeometry.current() != nil
            && (!hidesInFullScreen || !isFullScreen || model.state.hasAlert(.timerFinished))
        guard show != isShown else { return }
        isShown = show
        if show { panel.orderFrontRegardless() }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            panel.animator().alphaValue = show ? 1 : 0
        } completionHandler: { [weak self] in
            // It may have been shown again during the fade.
            MainActor.assumeIsolated {
                guard let self, !self.isShown else { return }
                self.panel.orderOut(nil)
            }
        }
        updateClickThrough()
    }

    @objc private func accessibilityChanged() {
        model.systemReduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    private func stateChanged() {
        if !isPressing { updateClickThrough() }
        scheduleAlertEnd()
        updateVisibility()
    }

    /// One timer, and only while an alert is counting down.
    private func scheduleAlertEnd() {
        let deadline = model.state.nextDeadline
        guard deadline != alertDeadline else { return }
        alertTask?.cancel()
        alertDeadline = deadline
        guard let deadline else { return }
        alertTask = after(.seconds(max(deadline.timeIntervalSinceNow, 0))) { controller in
            controller.alertDeadline = nil
            controller.model.update { $0.advance(to: max(.now, deadline)) }
        }
    }

    // MARK: Pointer

    /// The panel is larger than the island. Outside the black shape it must let clicks through,
    /// and then it no longer receives events itself, so a global monitor watches for the pointer's return.
    private func installMonitors() {
        let moves: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        monitors = [
            NSEvent.addGlobalMonitorForEvents(matching: moves) { [weak self] _ in self?.pointerMoved() },
            NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] _ in self?.clickedElsewhere() },
            NSEvent.addLocalMonitorForEvents(matching: moves.union(clicks).union([.leftMouseUp, .scrollWheel])) { [weak self] event in
                guard let self else { return event }
                return self.handleLocal(event)
            },
        ].compactMap { $0 }
    }

    /// Returns nil to stop the event from going any further.
    private func handleLocal(_ event: NSEvent) -> NSEvent? {
        switch event.type {
        case .mouseMoved, .leftMouseDragged:
            pointerMoved()
        case .leftMouseUp where isPressing:
            // Checked after the release has been handled, because the pointer may now be outside.
            Task { pointerMoved() }
        case .scrollWheel where event.window === panel:
            scrolled(event)
        case .rightMouseDown where event.window === panel:
            showMenu(for: event)
            return nil
        case .leftMouseDown where event.window === panel:
            if event.modifierFlags.contains(.control) {
                showMenu(for: event)
                return nil
            }
            // A click opens right away instead of waiting for the hover delay.
            isPressing = true
            if let id = openable(pointerTarget()) {
                open(id)
            } else if model.state.presentation == .idle, timers.isOn {
                // The empty notch opens on a click only, so resting the pointer there does nothing.
                model.update { $0.openPicker() }
            }
        default:
            break
        }
        return event
    }

    private func pointerTarget() -> IslandState.HoverTarget? {
        guard isShown else { return nil }
        let pointer = NSEvent.mouseLocation
        // Pushed against the top edge, the pointer can report a position just above the screen.
        let point = CGPoint(x: pointer.x - panel.frame.minX, y: max(panel.frame.maxY - pointer.y, 0.5))
        return model.metrics.target(at: point, layout: model.layout, state: model.state)
    }

    /// The activity that hovering or clicking would open. Alerts and open activities have none.
    private func openable(_ target: IslandState.HoverTarget?) -> String? {
        switch (target, model.state.presentation) {
        case (.body, .compact(let id)), (.body, .minimal(let id, _)), (.bubble(let id), .minimal): id
        default: nil
        }
    }

    private func updateClickThrough() {
        let passesThrough = pointerTarget() == nil
        if panel.ignoresMouseEvents != passesThrough { panel.ignoresMouseEvents = passesThrough }
    }

    private func pointerMoved() {
        guard !isMenuOpen else { return }
        if isPressing {
            guard NSEvent.pressedMouseButtons == 0 else { return }
            isPressing = false
        }
        updateClickThrough()
        let target = pointerTarget()
        if target != model.state.hover { cancelOpening() }

        if let target {
            closeTask?.cancel()
            closeTask = nil
            // Dragging a window or file past the notch should not open it.
            guard NSEvent.pressedMouseButtons == 0 else { return }
            model.update { $0.hover = target }
            if openTask == nil, let id = openable(target) {
                openTask = after(Self.openDelay) { $0.open(id) }
            }
        } else if model.state.hover != nil {
            model.update { $0.hover = nil }
            if model.state.isOpen {
                closeTask = after(Self.closeDelay) { $0.close() }
            }
        }
    }

    private func after(_ delay: Duration, _ action: @escaping (IslandController) -> Void) -> Task<Void, Never> {
        Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            action(self)
        }
    }

    private func cancelOpening() {
        openTask?.cancel()
        openTask = nil
    }

    private func open(_ id: String) {
        cancelOpening()
        model.update {
            $0.open(id)
            $0.hover = .body
        }
    }

    private func close() {
        cancelOpening()
        closeTask?.cancel()
        closeTask = nil
        model.update { $0.close() }
    }

    /// Hides the activity, or dismisses the alert, that the target shows.
    private func hide(_ target: IslandState.HoverTarget) {
        cancelOpening()
        model.update { state in
            switch (target, state.presentation) {
            case (.bubble(let id), .minimal), (.body, .compact(let id)), (.body, .minimal(let id, _)),
                 (.body, .expanded(let id, _)):
                state.hide(id)
            case (_, .alert(let alert, _)):
                state.dismiss(alert.slot)
            case (_, .timerPicker):
                state.close()
            default:
                break
            }
        }
    }

    private func clickedElsewhere() {
        guard !isMenuOpen, pointerTarget() == nil else { return }
        close()
    }

    // MARK: Swipe to hide

    private func scrolled(_ event: NSEvent) {
        // Only trackpad gestures have phases. The coasting afterwards has none and is ignored.
        if event.phase.contains(.began) {
            swipeTarget = pointerTarget() ?? .body
            swipe = model.state.presentation == .idle ? .ignored : .undecided(.zero)
        }
        if event.phase.contains(.ended) || event.phase.contains(.cancelled) {
            swipe = .none
            model.setSwipe(0, animated: true)
            return
        }
        guard event.phase.contains(.began) || event.phase.contains(.changed) else { return }

        switch swipe {
        case .none, .ignored:
            break
        case .undecided(let sum):
            let total = CGSize(width: sum.width + event.scrollingDeltaX, height: sum.height + event.scrollingDeltaY)
            if hypot(total.width, total.height) < 6 {
                swipe = .undecided(total)
            } else if abs(total.width) > abs(total.height) {
                swipe = .horizontal(total.width)
                cancelOpening()
            } else {
                swipe = .ignored
            }
        case .horizontal(let sum):
            let total = sum + event.scrollingDeltaX
            if abs(total) >= Self.swipeThreshold {
                swipe = .ignored
                hide(swipeTarget)
            } else {
                swipe = .horizontal(total)
                model.setSwipe(total * 0.6, on: swipeTarget)
            }
        }
    }

    // MARK: Menu

    private func showMenu(for event: NSEvent) {
        cancelOpening()
        closeTask?.cancel()
        closeTask = nil

        menuTarget = pointerTarget() ?? .body
        let menu = NSMenu()
        if model.state.presentation != .idle {
            menu.addItem(withTitle: "Hide", action: #selector(hideFromMenu), keyEquivalent: "").target = self
        }
        menu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Dynamic Island", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")

        isMenuOpen = true
        menu.popUp(positioning: nil, at: container.convert(event.locationInWindow, from: nil), in: container)
        isMenuOpen = false
        pointerMoved()
    }

    @objc private func hideFromMenu() { hide(menuTarget) }
    @objc private func showSettings() { onShowSettings() }
}
