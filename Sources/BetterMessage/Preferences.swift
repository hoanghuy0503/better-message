import BetterMessageCore
import Foundation

@MainActor
enum Preferences {
    /// Shows only the sender's name in notifications.
    static var hidesMessagePreviews: Bool {
        get { UserDefaults.standard.bool(forKey: "HidesMessagePreviews") }
        set { UserDefaults.standard.set(newValue, forKey: "HidesMessagePreviews") }
    }

    /// Shows the private composer, so that others do not see when the user is typing.
    static var hidesTyping: Bool {
        get { UserDefaults.standard.bool(forKey: "HidesTyping") }
        set { UserDefaults.standard.set(newValue, forKey: "HidesTyping") }
    }

    /// Shows Facebook's top bar on message pages. It holds the account menu, and with it "Log out".
    static var showsTopBar: Bool {
        get { UserDefaults.standard.bool(forKey: "ShowsTopBar") }
        set { UserDefaults.standard.set(newValue, forKey: "ShowsTopBar") }
    }

    static var zoom: PageZoom {
        get { PageZoom(UserDefaults.standard.object(forKey: "PageZoom") as? Double ?? 1) }
        set { UserDefaults.standard.set(newValue.level, forKey: "PageZoom") }
    }

    /// Stops the reminder at launch that notifications are turned off.
    static var skipsNotificationReminder: Bool {
        get { UserDefaults.standard.bool(forKey: "SkipsNotificationReminder") }
        set { UserDefaults.standard.set(newValue, forKey: "SkipsNotificationReminder") }
    }
}
