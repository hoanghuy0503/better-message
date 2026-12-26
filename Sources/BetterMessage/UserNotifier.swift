import AppKit
import BetterMessageCore
import UserNotifications

/// Shows macOS notifications and reports clicks on them.
@MainActor
final class UserNotifier: NSObject {
    private let center = UNUserNotificationCenter.current()
    private let onClick: (MessageAlert.Target?) -> Void

    init(onClick: @escaping (MessageAlert.Target?) -> Void) {
        self.onClick = onClick
        super.init()
        center.delegate = self
    }

    /// Asks for permission, once. Returns false if notifications are turned off.
    ///
    /// That is not always the user's choice: quitting the app before answering counts as a "no".
    func requestPermission() async -> Bool {
        switch await center.notificationSettings().authorizationStatus {
        case .denied:
            return false
        case .notDetermined:
            // The badge is asked for now because macOS shows this question only once.
            _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
            return true
        default:
            return true
        }
    }

    func show(_ alert: MessageAlert) {
        let showsText = !Preferences.hidesMessagePreviews && !alert.text.isEmpty
        let content = UNMutableNotificationContent()
        content.title = alert.sender.isEmpty ? "Better Message" : alert.sender
        content.body = showsText ? alert.text : localized("New message")
        switch alert.target {
        case .thread(let thread):
            content.threadIdentifier = thread.id
            content.userInfo = ["thread": thread.path]
        case .pageNotification(let id):
            content.userInfo = ["pageNotification": id]
        }
        post(content)
    }

    /// Checks macOS's side without needing a message. Returns false if notifications are turned off.
    func sendTest() async -> Bool {
        guard await center.notificationSettings().authorizationStatus != .denied else { return false }
        let content = UNMutableNotificationContent()
        content.title = "Better Message"
        content.body = localized("Notifications are working.")
        post(content)
        return true
    }

    /// - Parameter isReminder: whether the app shows this by itself, so the user can turn it off.
    func explainTurnedOff(in window: NSWindow, isReminder: Bool) async {
        let alert = NSAlert()
        alert.messageText = localized("Notifications are turned off")
        alert.informativeText = localized("Allow notifications for Better Message in System Settings to hear about new messages.")
        alert.addButton(withTitle: localized("Open System Settings"))
        alert.addButton(withTitle: localized("Not Now"))
        alert.showsSuppressionButton = isReminder
        alert.suppressionButton?.title = localized("Don't show this again")

        let answer = await alert.beginSheetModal(for: window)
        if alert.suppressionButton?.state == .on { Preferences.skipsNotificationReminder = true }
        if answer == .alertFirstButtonReturn {
            let settings = "x-apple.systempreferences:com.apple.Notifications-Settings.extension"
            NSWorkspace.shared.open(URL(string: "\(settings)?id=\(Bundle.main.bundleIdentifier ?? "")")!)
        }
    }

    private func post(_ content: UNMutableNotificationContent) {
        content.sound = .default
        center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    private func handleClick(_ target: MessageAlert.Target?) { onClick(target) }
}

extension UserNotifier: UNUserNotificationCenterDelegate {
    /// `NotificationEngine` has already left out the chat being read, so the rest is always shown.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else { return }
        let info = response.notification.request.content.userInfo
        let target: MessageAlert.Target? = if let thread = (info["thread"] as? String).flatMap(ChatThread.init(path:)) {
            .thread(thread)
        } else {
            (info["pageNotification"] as? Int).map { .pageNotification(id: $0) }
        }
        await handleClick(target)
    }
}
