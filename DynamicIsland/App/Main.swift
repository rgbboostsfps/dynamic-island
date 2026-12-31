import AppKit
import SwiftUI

@main
enum Main {
    /// NSApplication does not keep its delegate alive, so it is stored here.
    private static let delegate = AppDelegate()

    static func main() {
        let app = NSApplication.shared
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var island: IslandController?
    private var statusItem: NSStatusItem?
    private var simulator: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Unit tests load inside this app and must not put anything on screen.
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }

        let island = IslandController()
        self.island = island

        let menu = NSMenu()
        #if DEBUG
        island.onShowSimulator = { [weak self] in self?.showSimulator() }
        menu.addItem(withTitle: "Show Simulator", action: #selector(showSimulator), keyEquivalent: "").target = self
        menu.addItem(.separator())
        #endif
        menu.addItem(withTitle: "Quit Dynamic Island", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "capsule.fill", accessibilityDescription: "Dynamic Island")
        item.menu = menu
        statusItem = item

        #if DEBUG
        showSimulator()
        #endif
    }

    #if DEBUG
    @objc private func showSimulator() {
        guard let island else { return }
        if simulator == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SimulatorView(model: island.model)))
            window.title = "Island Simulator"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.acceptsMouseMovedEvents = true
            window.center()
            simulator = window
        }
        NSApp.activate()
        simulator?.makeKeyAndOrderFront(nil)
    }
    #endif
}
