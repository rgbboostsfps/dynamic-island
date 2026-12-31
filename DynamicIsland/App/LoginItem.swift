import Observation
import ServiceManagement

/// Opens the app at login, through the same list the user sees in System Settings.
@Observable
final class LoginItem {
    private(set) var isOn = false
    /// macOS is waiting for the user to allow it in System Settings.
    private(set) var needsApproval = false
    private(set) var problem: String?

    init() { refresh() }

    /// The user can also change this in System Settings, so it is read again whenever the window appears.
    func refresh() {
        let status = SMAppService.mainApp.status
        isOn = status == .enabled || status == .requiresApproval
        needsApproval = status == .requiresApproval
    }

    func set(_ on: Bool) {
        problem = nil
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            problem = error.localizedDescription
        }
        refresh()
        // Registering reports an error when approval is needed, which is explained separately.
        if needsApproval { problem = nil }
    }

    func openSystemSettings() { SMAppService.openSystemSettingsLoginItems() }
}
