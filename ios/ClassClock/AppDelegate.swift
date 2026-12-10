import UIKit
import UserNotifications

@main
final class AppDelegate: UIResponder, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    var window: UIWindow?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.setNotificationCategories([
            UNNotificationCategory(
                identifier: NativeReminderScheduler.categoryIdentifier,
                actions: [
                    UNNotificationAction(
                        identifier: NativeReminderScheduler.snoozeActionIdentifier,
                        title: "Snooze 10 minutes",
                        options: []
                    ),
                    UNNotificationAction(
                        identifier: NativeReminderScheduler.dismissActionIdentifier,
                        title: "Dismiss",
                        options: [.destructive]
                    )
                ],
                intentIdentifiers: [],
                options: []
            )
        ])

        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = ClassClockWebViewController()
        window.makeKeyAndVisible()
        self.window = window
        return true
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        Task { await NativeReminderScheduler.shared.refreshStoredSchedule() }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        switch response.actionIdentifier {
        case NativeReminderScheduler.snoozeActionIdentifier:
            await NativeReminderScheduler.shared.snooze(from: response.notification)
        case NativeReminderScheduler.dismissActionIdentifier:
            center.removeDeliveredNotifications(withIdentifiers: [response.notification.request.identifier])
        default:
            break
        }
    }
}
