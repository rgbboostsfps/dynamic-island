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
    private let settings = AppSettings()
    private let login = LoginItem()
    private var island: IslandController?
    private var music: MusicController?
    private var timers: TimerController?
    private var battery: BatteryController?

    private var statusItem: NSStatusItem?
    private var timerItem: NSMenuItem?
    private var musicAccessItem: NSMenuItem?
    private var settingsWindow: NSWindow?
    private var simulator: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Unit tests load inside this app and must not put anything on screen.
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        quitOtherCopies()

        let model = IslandModel()
        let music = MusicController(model: model)
        let timers = TimerController(model: model)
        let island = IslandController(model: model, music: music, timers: timers)
        self.music = music
        self.timers = timers
        self.island = island
        battery = BatteryController(model: model)
        island.onShowSettings = { [weak self] in self?.showSettings() }

        makeMenu()
        settings.onChange = { [weak self] in self?.applySettings() }
        applySettings()
    }

    /// Two copies would both draw over the notch, so the one started last takes over.
    private func quitOtherCopies() {
        guard let id = Bundle.main.bundleIdentifier else { return }
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: id) where app != .current {
            app.terminate()
        }
    }

    private func applySettings() {
        settings.isMusicOn ? music?.start() : music?.stop()
        settings.isBatteryOn ? battery?.start() : battery?.stop()
        settings.areTimersOn ? timers?.start() : timers?.stop()
        timerItem?.isHidden = !settings.areTimersOn
        island?.hidesInFullScreen = settings.hidesInFullScreen
    }

    // MARK: Menu bar

    private func makeMenu() {
        let menu = NSMenu()
        menu.delegate = self
        func add(_ title: String, _ action: Selector?, key: String = "", to target: NSMenu) -> NSMenuItem {
            let item = target.addItem(withTitle: title, action: action, keyEquivalent: key)
            item.target = self
            return item
        }

        let presets = NSMenu()
        for minutes in TimerController.presets {
            add(minutes == 1 ? "1 Minute" : "\(minutes) Minutes", #selector(startPreset), to: presets).tag = minutes
        }
        presets.addItem(.separator())
        _ = add("Custom…", #selector(openTimerPicker), to: presets)
        let timerItem = add("Start Timer", nil, to: menu)
        timerItem.submenu = presets
        self.timerItem = timerItem

        musicAccessItem = add("Allow Music Control…", #selector(openAutomationSettings), to: menu)
        _ = add("Settings…", #selector(showSettings), key: ",", to: menu)
        #if DEBUG
        _ = add("Show Simulator", #selector(showSimulator), to: menu)
        #endif
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Dynamic Island", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "capsule.fill", accessibilityDescription: "Dynamic Island")
        item.menu = menu
        statusItem = item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        musicAccessItem?.isHidden = !(settings.isMusicOn && music?.permission == .denied)
    }

    @objc private func startPreset(_ item: NSMenuItem) { timers?.startTimer(seconds: Double(item.tag) * 60) }
    @objc private func openTimerPicker() { island?.model.update { $0.openPicker() } }

    @objc private func openAutomationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Windows

    @objc private func showSettings() {
        guard let music else { return }
        login.refresh()
        music.recheckPermission()
        if settingsWindow == nil {
            settingsWindow = makeWindow("Dynamic Island Settings", SettingsView(
                settings: settings, login: login, music: music,
                openAutomationSettings: { [weak self] in self?.openAutomationSettings() }))
        }
        show(settingsWindow)
    }

    private func makeWindow(_ title: String, _ view: some View) -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.title = title
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.acceptsMouseMovedEvents = true
        window.center()
        return window
    }

    private func show(_ window: NSWindow?) {
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    #if DEBUG
    @objc private func showSimulator() {
        guard let island, let timers else { return }
        if simulator == nil {
            simulator = makeWindow("Island Simulator", SimulatorView(model: island.model, timers: timers))
        }
        show(simulator)
    }
    #endif
}
