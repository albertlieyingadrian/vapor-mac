import AppKit
import Foundation
import UserNotifications
import VaporMacCore

/// Bundle-guarded wrapper around `UNUserNotificationCenter`.
@MainActor
final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    var isPopoverOpen = false
    var onNotificationClick: (@MainActor () -> Void)?

    /// True only when running inside a proper `.app` bundle with a bundle identifier.
    static var isBundledApp: Bool {
        Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil
    }

    private override init() {
        super.init()
    }

    func registerDelegateIfBundled() {
        guard Self.isBundledApp else { return }
        UNUserNotificationCenter.current().delegate = self
    }

    func requestAuthorization() async -> Bool {
        guard Self.isBundledApp else { return false }
        do {
            return try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound])
        } catch {
            return false
        }
    }

    func post(_ intent: NotificationIntent) {
        guard Self.isBundledApp else { return }
        let content = UNMutableNotificationContent()
        content.title = intent.title
        content.body = intent.body
        content.sound = .default
        content.categoryIdentifier = intent.category

        let request = UNNotificationRequest(
            identifier: intent.identifier,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        let open = await MainActor.run { self.isPopoverOpen }
        return open ? [] : [.banner, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        await MainActor.run {
            NSApplication.shared.activate(ignoringOtherApps: true)
            self.onNotificationClick?()
        }
    }
}
