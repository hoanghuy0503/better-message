import Foundation

@MainActor
enum Preferences {
    /// Shows only the sender's name in notifications.
    static var hidesMessagePreviews: Bool {
        get { UserDefaults.standard.bool(forKey: "HidesMessagePreviews") }
        set { UserDefaults.standard.set(newValue, forKey: "HidesMessagePreviews") }
    }

    /// Stops the reminder at launch that notifications are turned off.
    static var skipsNotificationReminder: Bool {
        get { UserDefaults.standard.bool(forKey: "SkipsNotificationReminder") }
        set { UserDefaults.standard.set(newValue, forKey: "SkipsNotificationReminder") }
    }
}
