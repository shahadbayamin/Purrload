import Foundation
import UserNotifications

/// Native macOS notifications for download completion/failure.
extension NotificationCenter {

    static func requestNotificationAuthorization() {
        UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func postDownloadDone(title: String, success: Bool) {
        Task { @MainActor in
            guard SettingsStore.shared.notificationsEnabled else { return }
            let content = UNMutableNotificationContent()
            content.title = success ? L("notify.done_title") : L("notify.failed_title")
            content.body = title
            content.sound = success ? .default : nil
            let request = UNNotificationRequest(identifier: UUID().uuidString,
                                                content: content, trigger: nil)
            UNUserNotificationCenter.current().add(request)
        }
    }
}
