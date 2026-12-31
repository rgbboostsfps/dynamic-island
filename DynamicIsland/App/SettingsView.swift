import SwiftUI

struct SettingsView: View {
    @Bindable var settings: AppSettings
    let login: LoginItem
    let music: MusicController
    let openAutomationSettings: () -> Void

    var body: some View {
        Form {
            Section("General") {
                Toggle("Open at login", isOn: Binding(get: { login.isOn }, set: { login.set($0) }))
                if login.needsApproval {
                    LabeledContent("Waiting for your approval in System Settings") {
                        Button("Open Settings") { login.openSystemSettings() }
                    }
                }
                if let problem = login.problem {
                    Text(problem).font(.callout).foregroundStyle(.red)
                }
                Toggle(isOn: $settings.hidesInFullScreen) {
                    Text("Hide in full screen")
                    Text("A finished timer still appears.")
                }
            }
            Section("Features") {
                Toggle(isOn: $settings.isMusicOn) {
                    Text("Apple Music")
                    Text("Shows what is playing, with controls.")
                }
                if settings.isMusicOn {
                    LabeledContent("Permission to control Music") {
                        switch music.permission {
                        case .unknown: Text("Checked when Music is open")
                        case .allowed: Text("Allowed")
                        case .denied: Button("Allow in Settings") { openAutomationSettings() }
                        }
                    }
                }
                Toggle(isOn: $settings.isBatteryOn) {
                    Text("Battery")
                    Text("Shows when you plug in or unplug, and at 20% and 10%.")
                }
                Toggle(isOn: $settings.areTimersOn) {
                    Text("Timers")
                    Text("Click the empty notch to start one. Turning this off cancels running timers.")
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
        // The user may have changed these in System Settings meanwhile.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            login.refresh()
            music.recheckPermission()
        }
    }
}
