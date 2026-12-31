import AppKit

/// Places the panel over the notch and turns pointer input into state changes.
final class IslandController: NSObject {
    let model = IslandModel()
    var onShowSimulator: (() -> Void)?

    /// How long the pointer rests on the island before it opens, so passing over it does nothing.
    private static let openDelay = Duration.milliseconds(140)
    /// How long the pointer may leave before the island closes.
    private static let closeDelay = Duration.milliseconds(280)
    private static let swipeThreshold: CGFloat = 60

    private let container: IslandContainerView
    private let panel: IslandPanel
    private var monitors: [Any] = []
    private var openTask: Task<Void, Never>?
    private var closeTask: Task<Void, Never>?
    private var isMenuOpen = false

    private enum Swipe { case none, undecided(CGSize), horizontal(CGFloat), ignored }
    private var swipe = Swipe.none

    override init() {
        container = IslandContainerView(model: model)
        panel = IslandPanel(content: container)
        super.init()
        container.onPointerMove = { [weak self] in self?.pointerMoved() }
        model.onStateChange = { [weak self] in self?.updateClickThrough() }
        installMonitors()

        NotificationCenter.default.addObserver(
            self, selector: #selector(reposition),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(reposition), name: NSWorkspace.didWakeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(accessibilityChanged),
                              name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        reposition()
    }

    @objc private func reposition() {
        guard let notch = NotchGeometry.current() else {
            panel.orderOut(nil)
            return
        }
        model.metrics.notch = notch.size
        let canvas = IslandMetrics.canvas
        panel.setFrame(CGRect(x: notch.topCenter.x - canvas.width / 2, y: notch.topCenter.y - canvas.height,
                              width: canvas.width, height: canvas.height), display: true)
        panel.orderFrontRegardless()
        updateClickThrough()
    }

    @objc private func accessibilityChanged() {
        model.systemReduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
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
            NSEvent.addLocalMonitorForEvents(matching: moves.union(clicks).union(.scrollWheel)) { [weak self] event in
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
            if model.state.presentation == .compact { open() }
        default:
            break
        }
        return event
    }

    private func isPointerInside() -> Bool {
        guard panel.isVisible else { return false }
        let pointer = NSEvent.mouseLocation
        // Pushed against the top edge, the pointer can report a position just above the screen.
        let point = CGPoint(x: pointer.x - panel.frame.minX, y: max(panel.frame.maxY - pointer.y, 0.5))
        return IslandShape(outline: model.outline)
            .path(in: CGRect(origin: .zero, size: IslandMetrics.canvas))
            .contains(point)
    }

    private func updateClickThrough() {
        let passesThrough = !isPointerInside()
        if panel.ignoresMouseEvents != passesThrough { panel.ignoresMouseEvents = passesThrough }
    }

    private func pointerMoved() {
        guard !isMenuOpen else { return }
        updateClickThrough()
        let isInside = !panel.ignoresMouseEvents

        if isInside {
            closeTask?.cancel()
            closeTask = nil
            // Dragging a window or file past the notch should not open it.
            guard NSEvent.pressedMouseButtons == 0 else { return }
            model.update { $0.isHovering = true }
            if model.state.presentation == .compact, openTask == nil {
                openTask = after(Self.openDelay) { $0.open() }
            }
        } else if model.state.isHovering {
            cancelOpening()
            model.update { $0.isHovering = false }
            if model.state.presentation == .expanded {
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

    private func open() {
        cancelOpening()
        model.update { $0.open() }
    }

    private func close() {
        cancelOpening()
        closeTask?.cancel()
        closeTask = nil
        model.update { $0.close() }
    }

    private func hide() {
        cancelOpening()
        model.update { $0.hide() }
    }

    private func clickedElsewhere() {
        guard !isMenuOpen, !isPointerInside() else { return }
        close()
    }

    // MARK: Swipe to hide

    private func scrolled(_ event: NSEvent) {
        // Only trackpad gestures have phases. The coasting afterwards has none and is ignored.
        if event.phase.contains(.began) {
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
                hide()
            } else {
                swipe = .horizontal(total)
                model.setSwipe(total * 0.6)
            }
        }
    }

    // MARK: Menu

    private func showMenu(for event: NSEvent) {
        cancelOpening()
        closeTask?.cancel()
        closeTask = nil

        let menu = NSMenu()
        if model.state.visibleActivity != nil {
            menu.addItem(withTitle: "Hide", action: #selector(hideFromMenu), keyEquivalent: "").target = self
        }
        if onShowSimulator != nil {
            menu.addItem(withTitle: "Show Simulator", action: #selector(showSimulator), keyEquivalent: "").target = self
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Dynamic Island", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")

        isMenuOpen = true
        menu.popUp(positioning: nil, at: container.convert(event.locationInWindow, from: nil), in: container)
        isMenuOpen = false
        pointerMoved()
    }

    @objc private func hideFromMenu() { hide() }
    @objc private func showSimulator() { onShowSimulator?() }
}
