import AppKit
import SwiftUI

/// Transparent window over the notch. It can never take keyboard focus from the app in use.
final class IslandPanel: NSPanel {
    init(content: NSView) {
        super.init(contentRect: CGRect(origin: .zero, size: IslandMetrics.canvas),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        contentView = content
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        ignoresMouseEvents = true
        animationBehavior = .none
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// AppKit normally pushes windows below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Hosts the island and reports pointer movement even while another app is active.
final class IslandContainerView: NSView {
    var onPointerMove: () -> Void = {}

    init(model: IslandModel, music: MusicController, timers: TimerController) {
        super.init(frame: CGRect(origin: .zero, size: IslandMetrics.canvas))
        let host = FirstClickHostingView(rootView: IslandRootView(model: model, music: music, timers: timers))
        host.sizingOptions = []
        host.safeAreaRegions = []
        host.frame = bounds
        host.autoresizingMask = [.width, .height]
        addSubview(host)
        addTrackingArea(NSTrackingArea(rect: .zero,
                                       options: [.activeAlways, .inVisibleRect, .mouseMoved, .mouseEnteredAndExited],
                                       owner: self))
    }

    required init?(coder: NSCoder) { fatalError("Not used") }

    override func mouseEntered(with event: NSEvent) { onPointerMove() }
    override func mouseMoved(with event: NSEvent) { onPointerMove() }
    override func mouseExited(with event: NSEvent) { onPointerMove() }
}

/// Buttons react to the first click, without the click only activating the window.
private final class FirstClickHostingView: NSHostingView<IslandRootView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
