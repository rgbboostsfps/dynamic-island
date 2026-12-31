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

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var music: MusicController?
    private var timers: TimerController?
    private var battery: BatteryController?
    private var musicAccessItem: NSMenuItem?
    private var island: IslandController?
    private var statusItem: NSStatusItem?
    private var simulator: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Unit tests load inside this app and must not put anything on screen.
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }

        let model = IslandModel()
        let music = MusicController(model: model)
        let timers = TimerController(model: model)
        let battery = BatteryController(model: model)
        let island = IslandController(model: model, music: music, timers: timers)
        self.timers = timers
        self.battery = battery
        self.music = music
        self.island = island

        let menu = NSMenu()
        menu.delegate = self
        let access = menu.addItem(withTitle: "Allow Music Control…", action: #selector(openAutomationSettings), keyEquivalent: "")
        access.target = self
        access.toolTip = "Turn on Music under Dynamic Island in Privacy & Security, Automation."
        access.isHidden = true
        musicAccessItem = access

        let timerMenu = NSMenu()
        for minutes in TimerController.presets {
            let item = timerMenu.addItem(withTitle: minutes == 1 ? "1 Minute" : "\(minutes) Minutes",
                                         action: #selector(startPreset), keyEquivalent: "")
            item.target = self
            item.tag = minutes
        }
        timerMenu.addItem(.separator())
        timerMenu.addItem(withTitle: "Custom…", action: #selector(openTimerPicker), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Start Timer", action: nil, keyEquivalent: "").submenu = timerMenu
        menu.addItem(.separator())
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
        timers.start()
        battery.start()
        music.start()

        #if DEBUG
        showSimulator()
        #endif
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        musicAccessItem?.isHidden = music?.isPermissionDenied != true
    }

    @objc private func startPreset(_ item: NSMenuItem) { timers?.startTimer(seconds: Double(item.tag) * 60) }
    @objc private func openTimerPicker() { island?.model.update { $0.openPicker() } }

    @objc private func openAutomationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }

    #if DEBUG
    @objc private func showSimulator() {
        guard let island, let timers else { return }
        if simulator == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SimulatorView(model: island.model, timers: timers)))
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
