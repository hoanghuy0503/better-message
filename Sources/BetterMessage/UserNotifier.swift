import AppKit
import BetterMessageCore
import UserNotifications

/// Shows macOS notifications and reports clicks on them.
@MainActor
final class UserNotifier: NSObject {
    private let center = UNUserNotificationCenter.current()
    private let onClick: (ChatThread?) -> Void

    /// - Parameter onClick: gets the chat the notification was about, if that is known.
    init(onClick: @escaping (ChatThread?) -> Void) {
        self.onClick = onClick
        super.init()
        center.delegate = self
    }

    /// Asks for permission, once. Returns false if notifications are turned off.
    ///
    /// That is not always the user's choice: quitting the app before answering counts as a "no".
    func requestPermission() async -> Bool {
        switch await permission() {
        case .denied:
            return false
        case .notDetermined:
            // The badge is asked for now because macOS shows this question only once.
            await withCheckedContinuation { continuation in
                center.requestAuthorization(options: [.alert, .sound, .badge]) { @Sendable _, _ in continuation.resume() }
            }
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
        if let thread = alert.thread {
            content.threadIdentifier = thread.id
            content.userInfo = ["thread": thread.path]
        }
        post(content)
    }

    /// Checks macOS's side without needing a message. Returns false if notifications are turned off.
    func sendTest() async -> Bool {
        guard await permission() != .denied else { return false }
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

    /// Xcode 16 does not let the notification center or the settings themselves cross threads.
    private func permission() async -> UNAuthorizationStatus {
        await withCheckedContinuation { continuation in
            center.getNotificationSettings { @Sendable settings in continuation.resume(returning: settings.authorizationStatus) }
        }
    }

    private func post(_ content: UNMutableNotificationContent) {
        content.sound = .default
        center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    private func handleClick(_ thread: ChatThread?) { onClick(thread) }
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
        let path = response.notification.request.content.userInfo["thread"] as? String
        await handleClick(path.flatMap(ChatThread.init(path:)))
    }
}
