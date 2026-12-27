import AppKit
import ServiceManagement

/// Opening the app when the user logs in to the Mac. macOS keeps this setting, not the app.
@MainActor
enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    static func toggle() throws {
        let app = SMAppService.mainApp
        if app.status == .enabled { return try app.unregister() }
        do {
            try app.register()
        } catch {
            // The user turned it off in System Settings, and only there it can be allowed again.
            guard app.status == .requiresApproval else { throw error }
        }
        if app.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }

    /// Whether macOS has just opened the app because the user logged in. Only known during launch.
    static var hasOpenedApp: Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent, event.eventID == kAEOpenApplication else { return false }
        return event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }
}
